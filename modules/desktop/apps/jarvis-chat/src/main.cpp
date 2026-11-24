// jarvis-chat — a friendly chat window over Jarvis (Claude Code), for people
// who would rather not use a terminal.

#include <QFontDatabase>
#include <QGuiApplication>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QUrl>
#include <cstdio>

#include "backend.h"
#include "connections.h"
#include "kit.h"
#include "theme.h"
#include "translator.h"

#ifdef Q_OS_MACOS
#include <QApplication>
#include "dialogfilepicker.h"
using Application = QApplication;  // the native file panel comes through Qt Widgets
using Picker = DialogFilePicker;
#else
#include "portalfilepicker.h"
using Application = QGuiApplication;
using Picker = PortalFilePicker;
#endif

int main(int argc, char *argv[]) {
    for (int i = 1; i < argc; ++i) {
        const QByteArray arg(argv[i]);
        if (arg == "--version") {
            std::puts("jarvis-chat 0.4.0");
            return 0;
        }
        if (arg == "--help" || arg == "-h") {
            std::puts("Usage: jarvis-chat\nA chat window over Jarvis (Claude Code). Settings shows where "
                      "conversations are kept.");
            return 0;
        }
    }

    // Opened from the Finder, the app has a bare PATH; Claude Code and the
    // tools it runs need the person's own.
    BackendPaths::adoptLoginShellPath();

    Application app(argc, argv);
    app.setApplicationName("jarvis-chat");
    app.setApplicationDisplayName("Jarvis");
    app.setApplicationVersion("0.4.0");

    // Matches the window to jarvis-chat.desktop, so the compositor (Wayland
    // app_id) and the launcher pick up the installed icon.
    app.setDesktopFileName("jarvis-chat");
    app.setWindowIcon(QIcon::fromTheme("jarvis-chat"));

    QQuickStyle::setStyle("Material");

    // Installed before anything is translated, and every qsTr() binding is
    // re-evaluated when the Omarchy language changes.
    Translator translator;
    app.installTranslator(&translator);

    Theme theme;
    Picker picker;
    Backend backend(BackendPaths::defaults(), &picker);
    Kit kit;
    Connections connections;
    backend.setSpeechLanguage(translator.language());
    QObject::connect(&translator, &Translator::changed, &backend,
                     [&] { backend.setSpeechLanguage(translator.language()); });

    QQmlApplicationEngine engine;
    QObject::connect(&translator, &Translator::changed, &engine, &QQmlEngine::retranslate);
    engine.rootContext()->setContextProperty("translator", &translator);
    engine.rootContext()->setContextProperty("theme", &theme);
    engine.rootContext()->setContextProperty("backend", &backend);
    engine.rootContext()->setContextProperty("kit", &kit);
    engine.rootContext()->setContextProperty("connections", &connections);
    // Shortcut labels: Qt maps Ctrl to Command on a Mac, so say so.
#ifdef Q_OS_MACOS
    engine.rootContext()->setContextProperty("mod", QStringLiteral("⌘"));
    engine.rootContext()->setContextProperty("isMac", true);
#else
    engine.rootContext()->setContextProperty("mod", QStringLiteral("Ctrl+"));
    engine.rootContext()->setContextProperty("isMac", false);
#endif
    engine.rootContext()->setContextProperty("monoFont",
                                             QFontDatabase::systemFont(QFontDatabase::FixedFont).family());
    engine.load(QUrl("qrc:/Main.qml"));
    if (engine.rootObjects().isEmpty())
        return 1;
    backend.checkSignIn();

    return app.exec();
}
