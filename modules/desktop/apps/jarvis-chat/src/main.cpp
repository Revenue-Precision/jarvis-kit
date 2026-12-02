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

#include <QTimer>

#include "activity.h"
#include "agyusage.h"
#include "backend.h"
#include "connections.h"
#include "kit.h"
#include "shots.h"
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
            std::puts("jarvis-chat 0.11.0");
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
    app.setApplicationVersion("0.11.0");

    // Matches the window to jarvis-chat.desktop, so the compositor (Wayland
    // app_id) and the launcher pick up the installed icon.
    app.setDesktopFileName("jarvis-chat");
    app.setWindowIcon(QIcon::fromTheme("jarvis-chat"));

    // Material, with the app's own tooltips (src/JarvisStyle falls back to
    // Material for everything else).
    QQuickStyle::setStyle("JarvisStyle");

    // Inter (SIL OFL, bundled): a UI face with even rhythm, open shapes and
    // tabular figures, the same everywhere the app runs.
    for (const char *weight : {"Regular", "Medium", "SemiBold", "Bold"})
        QFontDatabase::addApplicationFont(QString(":/fonts/Inter-%1.ttf").arg(weight));
    if (QFontDatabase::families().contains("Inter")) {
        QFont font("Inter");
        font.setPixelSize(13);
        font.setHintingPreference(QFont::PreferNoHinting);
        app.setFont(font);
    }

    // Installed before anything is translated, and every qsTr() binding is
    // re-evaluated when the Omarchy language changes.
    Translator translator;
    app.installTranslator(&translator);

    // JARVIS_CHAT_THEME_DIR: another Omarchy theme folder (for screenshots in light mode).
    Theme theme(qEnvironmentVariable("JARVIS_CHAT_THEME_DIR"));
    Picker picker;
    Backend backend(BackendPaths::defaults(), &picker);
    Kit kit;
    // Antigravity's limits beside Claude's, when agy is installed.
    AgyUsage agyUsage(BackendPaths::defaults().agy);
    Connections connections;
    // The timeline, notifications and the HUD's run counts.
    Activity activity(ActivityPaths::defaults(KitPaths::defaults().briefs,
                                              BackendPaths::defaults().dataDirectory + "/conversations"));
    QTimer chatsChanged;
    chatsChanged.setSingleShot(true);
    chatsChanged.setInterval(400);
    QObject::connect(&backend, &Backend::conversationsChanged, &chatsChanged, qOverload<>(&QTimer::start));
    QObject::connect(&chatsChanged, &QTimer::timeout, &activity, &Activity::reloadChats);
    backend.setSpeechLanguage(translator.language());
    QObject::connect(&translator, &Translator::changed, &backend,
                     [&] { backend.setSpeechLanguage(translator.language()); });

    QQmlApplicationEngine engine;
    engine.addImportPath("qrc:/");
    QObject::connect(&translator, &Translator::changed, &engine, &QQmlEngine::retranslate);
    engine.rootContext()->setContextProperty("translator", &translator);
    engine.rootContext()->setContextProperty("theme", &theme);
    engine.rootContext()->setContextProperty("backend", &backend);
    engine.rootContext()->setContextProperty("kit", &kit);
    engine.rootContext()->setContextProperty("agyUsage", &agyUsage);
    engine.rootContext()->setContextProperty("connections", &connections);
    engine.rootContext()->setContextProperty("activity", &activity);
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
    startScreenshots(engine);

    return app.exec();
}
