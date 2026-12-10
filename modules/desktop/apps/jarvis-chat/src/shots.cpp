#include "shots.h"

#include <QCoreApplication>
#include <QDir>
#include <QGuiApplication>
#include <QImage>
#include <QMetaObject>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QTimer>
#include <QVariant>

#include "backend.h"

namespace {
struct Step {
    QString name;
    QString view;      // the window's view property; empty leaves it
    QString action;    // "", "chat", "help", "settings", "palette", "notifications", "model-menu",
                       // "settings:<tab>" (the Mac look's Settings window, shot on its own)
};

QList<Step> steps(QObject *root, bool macLook) {
    QList<Step> list{{"chat-welcome", "chat", "new"}, {"chat-conversation", "chat", "chat"}};
    if (macLook) {
        list.append({"chat-model-menu-welcome", "chat", "model-menu-new"});
        list.append({"chat-model-menu", "chat", "model-menu"});
    }
    // Every view the window knows, in rail order (the overhauled window lists
    // them in viewOrder; the older one only has the fixed set).
    QStringList views = root->property("viewOrder").toStringList();
    if (views.isEmpty())
        views = {"today", "work", "agents", "night", "usage", "commands", "controls", "connections", "guide"};
    for (const QString &view : views)
        if (view != "chat")
            list.append({view, view, ""});
    list.append({"overlay-help", "chat", "help"});
    if (macLook) {
        for (const char *tab : {"general", "voice", "island", "connections", "models", "agents", "shortcuts", "advanced"})
            list.append({QString("settings-%1").arg(tab), "chat", QString("settings:%1").arg(tab)});
    } else {
        list.append({"overlay-settings", "chat", "settings"});
    }
    if (root->property("viewOrder").isValid()) {
        list.append({"overlay-palette", "chat", "palette"});
        list.append({"overlay-notifications", "chat", "notifications"});
    }
    if (root->findChild<QObject *>("inspector"))
        list.append({"timeline-inspector", "timeline", "inspector"});
    return list;
}
}

bool startScreenshots(QQmlApplicationEngine &engine) {
    const QString folder = qEnvironmentVariable("JARVIS_CHAT_SHOTS");
    if (folder.isEmpty() || engine.rootObjects().isEmpty())
        return false;
    QDir().mkpath(folder);
    auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
    if (!window)
        return false;
    const QStringList size = qEnvironmentVariable("JARVIS_CHAT_SHOTS_SIZE", "1280x820").split('x');
    window->resize(size.value(0).toInt(), size.value(1).toInt());
    window->setProperty("shooting", true);  // shots aren't a visit

    auto *backend = qobject_cast<Backend *>(engine.rootContext()->contextProperty("backend").value<QObject *>());
    const bool macLook = engine.rootContext()->contextProperty("isMac").toBool();
    const QList<Step> list = steps(window, macLook);
    auto index = std::make_shared<int>(0);
    auto *timer = new QTimer(window);
    timer->setSingleShot(true);

    auto reset = [window] {
        window->setProperty("helpVisible", false);
        if (window->metaObject()->indexOfMethod("renderCloseOverlays()") >= 0)
            QMetaObject::invokeMethod(window, "renderCloseOverlays");
        if (QObject *switcher = window->findChild<QObject *>("modelSwitcher"))
            QMetaObject::invokeMethod(switcher, "closeMenu");
        for (const char *name : {"settings", "palette", "notifications", "inspector"})
            if (QObject *popup = window->findChild<QObject *>(name))
                QMetaObject::invokeMethod(popup, "close");
    };
    // The newest run with a report, for the inspector shot.
    auto *activity = engine.rootContext()->contextProperty("activity").value<QObject *>();
    auto prepare = [=](const Step &step) {
        reset();
        if (!step.view.isEmpty())
            window->setProperty("view", step.view);
        if ((step.action == "new" || step.action == "model-menu-new") && backend)
            backend->newChat();
        if ((step.action == "chat" || step.action == "model-menu") && backend && !backend->conversations().isEmpty())
            backend->openConversation(backend->conversations().first().toMap().value("id").toString());
        if (step.action == "inspector" && activity) {
            const QVariantList items = activity->property("items").toList();
            for (const QVariant &item : items)
                if (item.toMap().value("hasReport").toBool()) {
                    QMetaObject::invokeMethod(window, "openEntry", Q_ARG(QVariant, item));
                    break;
                }
        }
        if (step.action == "help")
            window->setProperty("helpVisible", true);
        if (step.action.startsWith("model-menu"))
            if (QObject *switcher = window->findChild<QObject *>("modelSwitcher"))
                QTimer::singleShot(300, switcher, [switcher] { QMetaObject::invokeMethod(switcher, "openMenu"); });
        if (step.action.startsWith("settings:"))
            QMetaObject::invokeMethod(window, "openSettings", Q_ARG(QVariant, step.action.mid(9)));
        // The palette fills itself when the window opens it.
        if (step.action == "palette" && window->metaObject()->indexOfMethod("openPalette()") >= 0)
            QMetaObject::invokeMethod(window, "openPalette");
        else
            for (const char *name : {"settings", "notifications"})
                if (step.action == name)
                    if (QObject *popup = window->findChild<QObject *>(name))
                        QMetaObject::invokeMethod(popup, "open");
    };

    QObject::connect(timer, &QTimer::timeout, window, [=] {
        // Grab the step that was prepared, then prepare the next one.
        if (*index > 0) {
            const Step &done = list.at(*index - 1);
            // The Mac look's Settings is a window of its own: that one is the picture.
            QQuickWindow *shot = window;
            if (done.action.startsWith("settings:"))
                for (QWindow *w : QGuiApplication::topLevelWindows())
                    if (w->objectName() == "settingsWindow" && w->isVisible())
                        if (auto *quick = qobject_cast<QQuickWindow *>(w))
                            shot = quick;
            const QImage image = shot->grabWindow();
            image.save(QString("%1/%2-%3.png").arg(folder).arg(*index, 2, 10, QChar('0')).arg(done.name));
        }
        if (*index >= list.size()) {
            QCoreApplication::quit();
            return;
        }
        prepare(list.at(*index));
        ++*index;
        timer->start(qEnvironmentVariableIntValue("JARVIS_CHAT_SHOTS_WAIT") > 0
                         ? qEnvironmentVariableIntValue("JARVIS_CHAT_SHOTS_WAIT")
                         : 2500);
    });
    timer->start(3000);  // let the first loads land
    return true;
}
