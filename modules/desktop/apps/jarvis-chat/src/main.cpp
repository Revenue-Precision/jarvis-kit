// jarvis-chat — a friendly chat window over Jarvis (Claude Code), for people
// who would rather not use a terminal.

#include <QGuiApplication>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QUrl>
#include <cstdio>

#include "backend.h"
#include "portalfilepicker.h"
#include "theme.h"
#include "translator.h"

int main(int argc, char *argv[]) {
    for (int i = 1; i < argc; ++i) {
        const QByteArray arg(argv[i]);
        if (arg == "--version") {
            std::puts("jarvis-chat 0.1.0");
            return 0;
        }
        if (arg == "--help" || arg == "-h") {
            std::puts("Usage: jarvis-chat\nA chat window over Jarvis (Claude Code). Conversations are kept in "
                      "~/.local/share/jarvis-chat/.");
            return 0;
        }
    }

    QGuiApplication app(argc, argv);
    app.setApplicationName("jarvis-chat");
    app.setApplicationDisplayName("Jarvis");
    app.setApplicationVersion("0.1.0");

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
    PortalFilePicker picker;
    Backend backend(BackendPaths::defaults(), &picker);

    QQmlApplicationEngine engine;
    QObject::connect(&translator, &Translator::changed, &engine, &QQmlEngine::retranslate);
    engine.rootContext()->setContextProperty("translator", &translator);
    engine.rootContext()->setContextProperty("theme", &theme);
    engine.rootContext()->setContextProperty("backend", &backend);
    engine.load(QUrl("qrc:/Main.qml"));
    if (engine.rootObjects().isEmpty())
        return 1;

    return app.exec();
}
