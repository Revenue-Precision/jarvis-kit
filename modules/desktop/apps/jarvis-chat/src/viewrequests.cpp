#include "viewrequests.h"

#include <QLocalSocket>
#include <QTimer>

#ifdef Q_OS_UNIX
#include <unistd.h>
#endif

const QStringList &ViewRequests::views() {
    static const QStringList names{"chat",     "today",    "work",        "agents", "night",
                                   "usage",    "commands", "controls",    "connections", "guide"};
    return names;
}

QString ViewRequests::parse(const QStringList &args, QString *error) {
    QString view;
    bool asked = false;
    for (int i = 1; i < args.size(); ++i) {
        const QString &arg = args.at(i);
        if (arg == "--view") {
            asked = true;
            view = args.value(i + 1);
            ++i;
        } else if (arg.startsWith("--view=")) {
            asked = true;
            view = arg.mid(7);
        }
    }
    view = view.trimmed().toLower();
    if (!asked)
        return {};
    if (!views().contains(view)) {
        if (error)
            *error = view.isEmpty() ? QStringLiteral("--view needs the name of a view: %1.").arg(views().join(", "))
                                    : QStringLiteral("There's no view called \"%1\". The views are: %2.")
                                          .arg(view, views().join(", "));
        return {};
    }
    return view;
}

QString ViewRequests::defaultName() {
#ifdef Q_OS_UNIX
    return QStringLiteral("jarvis-chat-%1").arg(uint(getuid()));
#else
    return QStringLiteral("jarvis-chat-%1").arg(qEnvironmentVariable("USERNAME"));
#endif
}

bool ViewRequests::forward(const QString &view, const QString &name, int timeoutMs) {
    if (!views().contains(view))
        return false;
    QLocalSocket socket;
    socket.connectToServer(name);
    if (!socket.waitForConnected(timeoutMs))
        return false;
    socket.write(QByteArray("view ") + view.toUtf8() + "\n");
    if (!socket.waitForBytesWritten(timeoutMs))
        return false;
    // Wait for the window to say it has it, so a stale socket doesn't swallow the view.
    if (!socket.waitForReadyRead(timeoutMs))
        return false;
    const bool ok = socket.readAll().startsWith("ok");
    socket.disconnectFromServer();
    return ok;
}

ViewRequests::ViewRequests(const QString &initialView, QObject *parent)
    : QObject(parent), m_initialView(initialView) {
    connect(&m_server, &QLocalServer::newConnection, this, [this] {
        while (QLocalSocket *socket = m_server.nextPendingConnection()) {
            connect(socket, &QLocalSocket::disconnected, socket, &QObject::deleteLater);
            connect(socket, &QLocalSocket::readyRead, this, [this, socket] { readFrom(socket); });
            // Nothing sensible within a few seconds: let it go.
            QTimer::singleShot(5000, socket, [socket] { socket->abort(); });
            if (socket->bytesAvailable() > 0)
                readFrom(socket);
        }
    });
}

bool ViewRequests::listen(const QString &name) {
    // Someone answers there: another window, which keeps the name.
    QLocalSocket probe;
    probe.connectToServer(name);
    if (probe.waitForConnected(300)) {
        probe.disconnectFromServer();
        return false;
    }
    // Nobody answers: whatever is left there is from a window that ended.
    QLocalServer::removeServer(name);
    m_server.setSocketOptions(QLocalServer::UserAccessOption);
    return m_server.listen(name);
}

void ViewRequests::readFrom(QLocalSocket *socket) {
    if (!socket->canReadLine()) {
        if (socket->bytesAvailable() > 256)
            socket->abort();
        return;
    }
    const QString line = QString::fromUtf8(socket->readLine(256)).trimmed();
    const QString view = line.startsWith("view ") ? line.mid(5).trimmed() : QString();
    if (!views().contains(view)) {
        socket->write("no\n");
        socket->flush();
        socket->disconnectFromServer();
        return;
    }
    socket->write("ok\n");
    socket->flush();
    socket->disconnectFromServer();
    emit viewRequested(view);
}
