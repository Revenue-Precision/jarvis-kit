// jarvis-chat — a friendly chat window over Jarvis (Claude Code), for people
// who would rather not use a terminal.

#include <QFont>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QQmlExpression>
#include <QThread>
#include <QTimer>
#include <QUrl>
#include <cstdio>
#include <memory>

#include <QTimer>

#include "activity.h"
#include "agyusage.h"
#include "backend.h"
#include "connections.h"
#include "models.h"
#include "kit.h"
#include "pictures.h"
#include "shots.h"
#include "theme.h"
#include "translator.h"
#include "viewrequests.h"
#include "watchdog.h"

#ifdef Q_OS_MACOS
#include <QApplication>
#include "dialogfilepicker.h"
using Application = QApplication;  // the native file panel comes through Qt Widgets
using Picker = DialogFilePicker;
bool jarvisMacUnifyTitleBar(QWindow *window);  // theme_mac.mm
#elif defined(Q_OS_WIN)
#include <QApplication>
#include "dialogfilepicker.h"
using Application = QApplication;  // Windows has no desktop portal: its own file dialog, through Qt Widgets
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
            std::puts("jarvis-chat 0.15.0");
            return 0;
        }
        if (arg == "--help" || arg == "-h") {
            std::printf("Usage: jarvis-chat [--view VIEW] [--agent-chat KIND:AGENT] [--continue-report FILE] [--conversation SESSION]\nA chat window over Jarvis (Claude "
                        "Code). Settings shows where conversations are kept.\n  --view VIEW  open on one of the views "
                        "(%s); when the window is already open, it comes forward on that view\n"
                        "  --agent-chat KIND:AGENT  open a chat with one of the kit's agents (talk:<id>, resume:<id> "
                        "for a scheduled agent, session:<name> for a product agent); jarvis-agents and jarvis-agent "
                        "use it\n"
                        "  --continue-report FILE  open a new chat that carries on from a report (a job's result, a "
                        "brief): the report is attached, in the job's folder\n"
                        "  --conversation SESSION  come forward on the conversation that holds that Claude session "
                        "(its id); jarvis-needs uses it\n",
                        qPrintable(ViewRequests::views().join(", ")));
            return 0;
        }
    }
    QStringList arguments;
    for (int i = 0; i < argc; ++i)
        arguments << QString::fromLocal8Bit(argv[i]);
    QString viewError;
    const QString initialView = ViewRequests::parse(arguments, &viewError);
    const QString initialAgent = viewError.isEmpty() ? ViewRequests::parseAgent(arguments, &viewError) : QString();
    const QString initialReport = viewError.isEmpty() ? ViewRequests::parseReport(arguments, &viewError) : QString();
    const QString initialConversation = viewError.isEmpty() ? ViewRequests::parseConversation(arguments, &viewError) : QString();
    if (!viewError.isEmpty()) {
        std::fprintf(stderr, "jarvis-chat: %s\n", qPrintable(viewError));
        return 2;
    }

    Application app(argc, argv);
    // Already open (or still starting): hand it the view and stop here.
    // Otherwise this window listens now, before the slow start below (the
    // login shell's PATH can take seconds on a Mac), so a launch made while
    // it starts is handed over instead of opening a second window.
    ViewRequests viewRequests(initialView);
    viewRequests.setInitialAgent(initialAgent);
    viewRequests.setInitialReport(initialReport);
    viewRequests.setInitialConversation(initialConversation);
    if (viewRequests.start() == ViewRequests::HandedOver)
        return 0;

    // Opened from the Finder, the app has a bare PATH; Claude Code and the
    // tools it runs need the person's own.
    BackendPaths::adoptLoginShellPath();

    app.setApplicationName("jarvis-chat");
    app.setApplicationDisplayName("Jarvis");
    app.setApplicationVersion("0.15.0");

    // Matches the window to jarvis-chat.desktop, so the compositor (Wayland
    // app_id) and the launcher pick up the installed icon.
    app.setDesktopFileName("jarvis-chat");
    app.setWindowIcon(QIcon::fromTheme("jarvis-chat"));

    // The look: on a Mac, and on Windows, the controls are drawn by the app's own
    // Mac components (src/mac) over the plain Basic style, in the system font
    // (Windows keeps Material with JARVIS_CHAT_LOOK=classic). Linux has Material,
    // with the app's own tooltips (src/JarvisStyle falls back to Material for
    // everything else) and Inter, and can opt into the Mac look with
    // JARVIS_CHAT_LOOK=mac (kit.env or the environment).
#if defined(Q_OS_MACOS) || defined(Q_OS_WIN)
    const bool macLook = Theme::macLook();
#else
    QString look = qEnvironmentVariable("JARVIS_CHAT_LOOK");
    if (look.isEmpty())
        look = KitPaths::kitEnv(KitPaths::defaults().config, "JARVIS_CHAT_LOOK");
    const bool macLook = look.trimmed().toLower() == "mac";
#endif
    QQuickStyle::setStyle(macLook ? "Basic" : "JarvisStyle");

    // Inter (SIL OFL, bundled): a UI face with even rhythm, open shapes and
    // tabular figures, the same everywhere the app runs (on a Mac the Mac look keeps
    // the system font).
    for (const char *weight : {"Regular", "Medium", "SemiBold", "Bold"})
        QFontDatabase::addApplicationFont(QString(":/fonts/Inter-%1.ttf").arg(weight));
    // The Mac look on Linux takes Inter too: left to the desktop it got whatever font the
    // session hands Qt (on Omarchy a wide monospace one), not the UI face the look is drawn for.
#if defined(Q_OS_MACOS) || defined(Q_OS_WIN)
    const bool useInter = false;
#else
    const bool useInter = true;
#endif
    if (useInter && QFontDatabase::families().contains("Inter")) {
        QFont font("Inter");
        font.setPixelSize(13);
        font.setHintingPreference(QFont::PreferNoHinting);
        app.setFont(font);
    }
#ifdef Q_OS_WIN
    if (macLook) {
        // Windows 11's own face has the Medium and Semibold weights the design uses; Windows 10 keeps Segoe UI.
        for (const char *family : {"Segoe UI Variable Text", "Segoe UI Variable"}) {
            if (QFontDatabase::hasFamily(family)) {
                QFont font = app.font();
                font.setFamily(QString::fromLatin1(family));
                app.setFont(font);
                break;
            }
        }
    }
#endif

    // Installed before anything is translated, and every qsTr() binding is
    // re-evaluated when the Omarchy language changes.
    Translator translator;
    app.installTranslator(&translator);

    // JARVIS_CHAT_THEME_DIR: another Omarchy theme folder (for screenshots in light mode).
    Theme theme(qEnvironmentVariable("JARVIS_CHAT_THEME_DIR"));
    theme.setMacLook(macLook);
    Picker picker;
    Picker picturesPicker;
    Backend backend(BackendPaths::defaults(), &picker);
    Pictures pictures(PicturesPaths::defaults(), &picturesPicker);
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
    Models models;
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
    engine.rootContext()->setContextProperty("models", &models);
    engine.rootContext()->setContextProperty("pictures", &pictures);
    engine.rootContext()->setContextProperty("viewRequests", &viewRequests);
    // isMac says the Mac design is drawn: on a Mac, and on Windows (see
    // Theme::macLook). What only macOS has (⌘ and the other key glyphs, the
    // unified title bar, the island, the Jarvis menu) asks isWindows as well.
    // JARVIS_CHAT_AS=windows on a Mac draws the window as Windows gets it
    // (its keys, wording and standard title bar), for pictures and checks.
#ifdef Q_OS_MACOS
    const bool asWindows = qEnvironmentVariable("JARVIS_CHAT_AS") == "windows";
    // Shortcut labels: Qt maps Ctrl to Command on a Mac, so say so.
    engine.rootContext()->setContextProperty("mod", asWindows ? QStringLiteral("Ctrl+") : QStringLiteral("⌘"));
    // The content runs under a transparent, 52 pt unified title bar (theme_mac.mm);
    // JARVIS_NATIVE_TITLEBAR=1 keeps the standard title bar instead.
    const bool unified = qEnvironmentVariable("JARVIS_NATIVE_TITLEBAR") != "1" && !asWindows;
#else
    const bool asWindows = false;
    const bool unified = false;
    Q_UNUSED(asWindows)
    engine.rootContext()->setContextProperty("mod", QStringLiteral("Ctrl+"));
#endif
    engine.rootContext()->setContextProperty("isMac", macLook);
    engine.rootContext()->setContextProperty("macUnifiedTitleBar", unified);
    engine.rootContext()->setContextProperty("monoFont", theme.monoFamily());
    // Windows: the Omarchy-only switches (wake word, gestures, HUD, nudges) are left out, and its keys are Win+Alt.
#ifdef Q_OS_WIN
    engine.rootContext()->setContextProperty("isWindows", true);
#else
    engine.rootContext()->setContextProperty("isWindows", asWindows);
#endif
    // The start before this one froze and was restarted (watchdog.h): the window says so, on the chat it had open.
    const QString freezes = BackendPaths::defaults().dataDirectory + "/freezes";
    const HangWatchdog::Restart restarted = HangWatchdog::takeRestart(freezes);
    engine.rootContext()->setContextProperty("restartedAfterFreeze", restarted.happened);
    engine.rootContext()->setContextProperty("restartedConversation", restarted.conversation);
    engine.load(QUrl("qrc:/Main.qml"));
    if (engine.rootObjects().isEmpty())
        return 1;
#ifdef Q_OS_MACOS
    if (unified) {
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        // Main.qml asks for Qt's full-size content flags where Qt has them
        // (6.9); this adds the transparent title bar and the 52 pt band.
        if (!jarvisMacUnifyTitleBar(window))
            engine.rootContext()->setContextProperty("macUnifiedTitleBar", false);
    }
#endif
    backend.checkSignIn();
    startScreenshots(engine);

    // Pictures of the app for the docs and the website (no effect unless set):
    //   JARVIS_CHAT_SNAPSHOT=out.png       draw the window into out.png after a few seconds, then quit
    //   JARVIS_CHAT_SNAPSHOT_SIZE=1280x800 the window's size first
    //   JARVIS_CHAT_SNAPSHOT_QML='…'       QML run on the window first (e.g. win.openChat("<id>"))
    // The window draws itself (QQuickWindow::grabWindow): no screen recording, nothing else on the screen.
    const QString snapshot = qEnvironmentVariable("JARVIS_CHAT_SNAPSHOT");
    if (!snapshot.isEmpty()) {
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        const QStringList size = qEnvironmentVariable("JARVIS_CHAT_SNAPSHOT_SIZE").split('x');
        if (window && size.size() == 2 && size[0].toInt() > 0 && size[1].toInt() > 0)
            window->resize(size[0].toInt(), size[1].toInt());
        const QString code = qEnvironmentVariable("JARVIS_CHAT_SNAPSHOT_QML");
        QTimer::singleShot(1500, &app, [&engine, code] {
            if (code.isEmpty())
                return;
            QQmlExpression expression(engine.rootContext(), engine.rootObjects().first(), code);
            expression.evaluate();
            if (expression.hasError())
                std::fprintf(stderr, "snapshot QML: %s\n", qPrintable(expression.error().toString()));
        });
        const int wait = qEnvironmentVariableIntValue("JARVIS_CHAT_SNAPSHOT_WAIT");
        QTimer::singleShot(wait > 0 ? wait : 6000, &app, [window, snapshot] {
            if (window && !window->grabWindow().save(snapshot))
                std::fprintf(stderr, "snapshot: couldn't write %s\n", qPrintable(snapshot));
            QCoreApplication::exit(0);
        });
    }

    // A window that stops answering is reported and opened again (watchdog.h). Not while pictures of
    // the app are being made: drawing those keeps the window's thread busy on purpose.
#ifdef Q_OS_MACOS
    const bool watchByDefault = true;
#else
    const bool watchByDefault = false;
#endif
    const QString kitConfig = KitPaths::defaults().config;
    std::unique_ptr<HangWatchdog> watchdog;
    if (snapshot.isEmpty() && qEnvironmentVariable("JARVIS_CHAT_SHOTS").isEmpty()
        && HangWatchdog::wanted(qEnvironmentVariable("JARVIS_CHAT_WATCHDOG"),
                                KitPaths::kitEnv(kitConfig, "JARVIS_CHAT_WATCHDOG"), watchByDefault)) {
        HangWatchdog::Options options;
        options.directory = freezes;
        options.limitMs = HangWatchdog::limitMs(qEnvironmentVariable("JARVIS_CHAT_WATCHDOG_SECONDS"),
                                                KitPaths::kitEnv(kitConfig, "JARVIS_CHAT_WATCHDOG_SECONDS"));
        options.relaunch = HangWatchdog::relaunchCommand(QCoreApplication::applicationFilePath());
        watchdog = std::make_unique<HangWatchdog>(options);
        watchdog->setConversation(backend.currentId());
        QObject::connect(&backend, &Backend::currentChanged, watchdog.get(),
                         [&] { watchdog->setConversation(backend.currentId()); });
        watchdog->start();
    }
    // JARVIS_CHAT_FREEZE_AFTER=30 stops the window's thread after that many seconds, for good: the
    // way to see the watchdog work (no effect unless set).
    const int freezeAfter = qEnvironmentVariableIntValue("JARVIS_CHAT_FREEZE_AFTER");
    if (freezeAfter > 0)
        QTimer::singleShot(freezeAfter * 1000, &app, [] { for (;;) QThread::sleep(3600); });

    return app.exec();
}
