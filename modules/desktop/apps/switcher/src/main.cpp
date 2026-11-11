// switcher — Alt+Tab with live window previews, on every screen.
//
// `switcher next` (bound to Alt+Tab) hands its command to a resident daemon
// over a Unix socket and exits, so each press costs a socket write rather
// than a Qt start-up. With no daemon running, the first call becomes it.

#include <QCoreApplication>
#include <QDir>
#include <QGuiApplication>
#include <QIcon>
#include <QLocalServer>
#include <QLocalSocket>
#include <QProcess>
#include <QQmlContext>
#include <QQmlEngine>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QThread>
#include <QTimer>
#include <cerrno>
#include <cstdio>
#include <cstring>
#include <fcntl.h>
#include <sys/file.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>

#include "capturer.h"
#include "hyprland.h"
#include "icons.h"
#include "overlays.h"
#include "switcher.h"
#include "theme.h"
#include "thumbnails.h"
#include "translator.h"

namespace {

const char *Usage =
    "Usage: switcher [command]\n"
    "\n"
    "Alt+Tab with live window previews for Hyprland.\n"
    "\n"
    "Commands:\n"
    "  next     Open the switcher on the previous window, or move to the next one (default)\n"
    "  prev     Open the switcher on the oldest window, or move to the previous one\n"
    "  show     Open the switcher and keep it open until Enter, a click, or Escape\n"
    "  daemon   Start the background process without opening anything\n"
    "  quit     Stop the background process\n"
    "\n"
    "Bind next and prev to Alt+Tab and Alt+Shift+Tab; letting go of Alt switches.\n";

QString runtimeDirectory() {
    const QString runtime = qEnvironmentVariable("XDG_RUNTIME_DIR");
    return runtime.isEmpty() ? QDir::tempPath() : runtime;
}

QString socketPath() { return runtimeDirectory() + "/switcher.sock"; }

// Plain POSIX rather than QLocalSocket, so a press doesn't wait on Qt.
bool sendToDaemon(const QByteArray &command) {
    const QByteArray path = socketPath().toLocal8Bit();
    sockaddr_un address{};
    address.sun_family = AF_UNIX;
    if (size_t(path.size()) >= sizeof(address.sun_path))
        return false;
    std::memcpy(address.sun_path, path.constData(), size_t(path.size()));
    const int fd = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
    if (fd < 0)
        return false;
    const QByteArray line = command + "\n";
    const bool sent = ::connect(fd, reinterpret_cast<sockaddr *>(&address), sizeof(address)) == 0 &&
                      write(fd, line.constData(), size_t(line.size())) == line.size();
    close(fd);
    return sent;
}

// Held for the daemon's whole life, so two presses racing to start it can't
// both become the daemon.
int takeDaemonLock() {
    const QByteArray path = (runtimeDirectory() + "/switcher.lock").toLocal8Bit();
    const int fd = open(path.constData(), O_CREAT | O_RDWR | O_CLOEXEC, 0600);
    if (fd >= 0 && flock(fd, LOCK_EX | LOCK_NB) == 0)
        return fd;
    if (fd >= 0)
        close(fd);
    return -1;
}

// Omarchy sets the icon theme for GTK; Qt without a platform theme falls back
// to hicolor, which has few app icons.
void followIconTheme() {
    if (!QIcon::themeName().isEmpty() && QIcon::themeName() != "hicolor")
        return;
    QProcess gsettings;
    gsettings.start("gsettings", {"get", "org.gnome.desktop.interface", "icon-theme"});
    if (gsettings.waitForFinished(1000) && gsettings.exitCode() == 0) {
        const QString name = QString::fromUtf8(gsettings.readAllStandardOutput()).trimmed().remove('\'');
        if (!name.isEmpty())
            QIcon::setThemeName(name);
    }
    QIcon::setFallbackThemeName("hicolor");
}

}

int main(int argc, char *argv[]) {
    const QByteArray command = argc > 1 ? QByteArray(argv[1]) : QByteArray("next");
    if (command == "help" || command == "--help" || command == "-h") {
        std::fputs(Usage, stdout);
        return 0;
    }
    if (command == "--version") {
        std::puts("switcher 0.1.2");
        return 0;
    }
    if (!QList<QByteArray>{"next", "prev", "show", "daemon", "quit"}.contains(command)) {
        std::fprintf(stderr, "switcher: unknown command '%s'\n\n%s", command.constData(), Usage);
        return 1;
    }
    if (qEnvironmentVariableIsEmpty("HYPRLAND_INSTANCE_SIGNATURE")) {
        std::fputs("switcher: Hyprland isn't running here (HYPRLAND_INSTANCE_SIGNATURE is unset)\n", stderr);
        return 1;
    }

    if (sendToDaemon(command))
        return 0;
    if (command == "quit")
        return 0;

    const int lock = takeDaemonLock();
    if (lock < 0) {
        // Another press is starting the daemon right now; hand it this one.
        for (int attempt = 0; attempt < 30; ++attempt) {
            usleep(100 * 1000);
            if (sendToDaemon(command))
                return 0;
        }
        std::fputs("switcher: the background process holds its lock but isn't answering\n", stderr);
        return 1;
    }

    QGuiApplication app(argc, argv);
    app.setApplicationName("switcher");
    app.setApplicationVersion("0.1.2");
    // Matches the overlays to switcher.desktop and its icon.
    app.setDesktopFileName("switcher");
    app.setQuitOnLastWindowClosed(false);
    followIconTheme();
    app.setWindowIcon(QIcon::fromTheme("switcher"));

    QQuickStyle::setStyle("Material");
    // The overlays dim the desktop rather than cover it.
    QQuickWindow::setDefaultAlphaBuffer(true);

    // Installed before anything is translated, and every qsTr() binding is
    // re-evaluated when the Omarchy language changes.
    Translator translator;
    app.installTranslator(&translator);

    Theme theme;
    auto *thumbnails = new ThumbnailProvider;
    Switcher switcher(thumbnails);
    QObject::connect(&switcher, &Switcher::openChanged, &theme, [&] {
        if (switcher.isOpen())
            theme.refreshRounding();
    });

    // Let the overlay unmap and the keyboard go back to Hyprland before
    // focusing, or the layer's exit can land focus where it was.
    QObject::connect(&switcher, &Switcher::focusRequested, &app, [](const QString &address) {
        QTimer::singleShot(20, [address] {
            if (!Hyprland::focus(address))
                std::fprintf(stderr, "switcher: Hyprland refused to focus %s\n", qPrintable(address));
        });
    });

    QThread captureThread;
    auto *capturer = new Capturer;
    capturer->moveToThread(&captureThread);
    QObject::connect(&captureThread, &QThread::finished, capturer, &QObject::deleteLater);
    QObject::connect(&switcher, &Switcher::captureRequested, capturer, &Capturer::capture);
    QObject::connect(capturer, &Capturer::captured, &switcher, &Switcher::onCaptured);
    QObject::connect(capturer, &Capturer::unavailable, &switcher, &Switcher::onCaptureUnavailable);
    captureThread.start();

    QQmlEngine engine;
    QObject::connect(&engine, &QQmlEngine::quit, &app, &QGuiApplication::quit);
    QObject::connect(&translator, &Translator::changed, &engine, &QQmlEngine::retranslate);
    engine.addImageProvider("thumb", thumbnails);
    engine.addImageProvider("icon", new IconProvider);
    engine.rootContext()->setContextProperty("translator", &translator);
    engine.rootContext()->setContextProperty("theme", &theme);
    engine.rootContext()->setContextProperty("backend", &switcher);

    Overlays overlays(&engine, &switcher);

    QLocalServer server;
    QLocalServer::removeServer(socketPath());
    server.setSocketOptions(QLocalServer::UserAccessOption);
    if (!server.listen(socketPath())) {
        std::fprintf(stderr, "switcher: can't listen on %s: %s\n", qPrintable(socketPath()),
                     qPrintable(server.errorString()));
        return 1;
    }
    QObject::connect(&server, &QLocalServer::newConnection, &server, [&] {
        while (QLocalSocket *client = server.nextPendingConnection()) {
            auto read = [&switcher, &app, client] {
                while (client->canReadLine()) {
                    const QString line = QString::fromUtf8(client->readLine()).trimmed();
                    if (line == "quit")
                        app.quit();
                    else if (line != "daemon")
                        switcher.command(line);
                }
            };
            QObject::connect(client, &QLocalSocket::readyRead, client, read);
            QObject::connect(client, &QLocalSocket::disconnected, client, [client, read] {
                read();
                client->deleteLater();
            });
            read();
        }
    });

    if (command != "daemon")
        QTimer::singleShot(0, &switcher, [&switcher, command] { switcher.command(QString::fromLatin1(command)); });

    const int result = app.exec();
    captureThread.quit();
    captureThread.wait();
    server.close();
    close(lock);
    return result;
}
