#include "gestures.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>

namespace Gestures {

Paths defaultPaths() {
    const QString config = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
    Paths paths;
    paths.settings = config + "/swipes/gestures.json";
    paths.lua = config + "/hypr/swipes.lua";
    paths.hyprland = config + "/hypr/hyprland.lua";
    if (!qEnvironmentVariableIsEmpty("HYPRLAND_INSTANCE_SIGNATURE"))
        paths.hyprctl = QStandardPaths::findExecutable("hyprctl");
    return paths;
}

QStringList slotNames() {
    return {"3-horizontal", "3-up", "3-down", "4-horizontal", "4-up", "4-down"};
}

QStringList actionsFor(const QString &slot) {
    if (slot.endsWith("-horizontal"))
        return {"none", "desktops", "apps"};
    return {"none", "windows", "desktop", "maximise", "launcher", "menu"};
}

QStringList presetNames() { return {"windows", "mac", "off"}; }

Map preset(const QString &name) {
    Map gestures;
    for (const auto &slot : slotNames())
        gestures.insert(slot, "none");

    // Windows 11's defaults: three fingers flip to the last app, open Task
    // View, and show the desktop; four fingers switch virtual desktops.
    if (name == "windows") {
        gestures["3-horizontal"] = "apps";
        gestures["3-up"] = "windows";
        gestures["3-down"] = "desktop";
        gestures["4-horizontal"] = "desktops";
        gestures["4-up"] = "windows";
        gestures["4-down"] = "desktop";
    }
    // macOS's defaults: three fingers move between Spaces and open Mission
    // Control. App Exposé (three down) is off by default on a Mac too.
    if (name == "mac") {
        gestures["3-horizontal"] = "desktops";
        gestures["3-up"] = "windows";
    }
    return gestures;
}

QString matchingPreset(const Map &gestures) {
    for (const auto &name : presetNames())
        if (preset(name) == gestures)
            return name;
    return {};
}

Map read(const QString &path) {
    Map gestures = preset("off");
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
        return gestures;
    const QJsonObject object = QJsonDocument::fromJson(file.readAll()).object();
    for (const auto &slot : slotNames()) {
        const QString action = object.value(slot).toString();
        if (actionsFor(slot).contains(action))
            gestures[slot] = action;
    }
    return gestures;
}

static QString call(const QString &action) {
    // Hyprland runs these when the swipe ends. Anything that needs to look at
    // the windows first goes through `swipes do`, where it can be tested.
    if (action == "maximise")
        return R"(hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" })))";
    const QHash<QString, QString> commands{
        {"apps", "swipes do recent-app"},
        {"desktop", "swipes do show-desktop"},
        {"windows", "switcher show"},
        {"launcher", "omarchy-shell omarchy.dock apps"},
        {"menu", "omarchy-menu toggle root"},
    };
    return QString("hl.exec_cmd(\"%1\")").arg(commands.value(action));
}

static QString gesture(const QString &fingers, const QString &direction, const QString &action) {
    return QString("hl.gesture({ fingers = %1, direction = \"%2\", action = %3 })\n")
        .arg(fingers, direction, action);
}

QString lua(const Map &gestures) {
    QString out =
        "-- Touchpad gestures, written by Swipes. Change them in the Swipes app or\n"
        "-- with `swipes set`; edits made here are replaced.\n\n";
    for (const auto &slot : slotNames()) {
        const QString action = gestures.value(slot, "none");
        if (action == "none" || !actionsFor(slot).contains(action))
            continue;
        const QString fingers = slot.section('-', 0, 0), direction = slot.section('-', 1);
        const QString function = "function() " + call(action) + " end";
        if (action == "desktops")
            // Hyprland's own workspace swipe, which follows the fingers.
            out += gesture(fingers, "horizontal", "\"workspace\"");
        else if (direction == "horizontal")
            out += gesture(fingers, "left", function) + gesture(fingers, "right", function);
        else
            out += gesture(fingers, direction, function);
    }
    return out;
}

bool included(const QString &hyprland) {
    QFile file(hyprland);
    if (!file.open(QIODevice::ReadOnly))
        return false;
    static const QRegularExpression require(R"re(^\s*require\s*\(?\s*["']hypr\.swipes["'])re",
                                            QRegularExpression::MultilineOption);
    return require.match(QString::fromUtf8(file.readAll())).hasMatch();
}

// Written beside the target and renamed over it, so a crash never leaves a
// half-written config for Hyprland to choke on.
static bool save(const QString &path, const QByteArray &contents, QString *error) {
    // Follow a symlinked config (dotfile managers) rather than replacing it.
    const QFileInfo info(path);
    const QString target = info.isSymLink() ? info.canonicalFilePath() : path;
    QDir().mkpath(QFileInfo(target).absolutePath());
    QSaveFile file(target);
    if (file.open(QIODevice::WriteOnly) && file.write(contents) == contents.size() && file.commit())
        return true;
    if (error)
        *error = QObject::tr("Couldn't save %1: %2").arg(path, file.errorString());
    return false;
}

static QByteArray hyprctl(const QString &program, const QStringList &arguments) {
    QProcess process;
    process.start(program, arguments);
    if (!process.waitForFinished(3000)) {
        process.kill();
        process.waitForFinished();
        return {};
    }
    return process.readAllStandardOutput();
}

static bool reload(const Paths &paths, QString *error) {
    if (paths.hyprctl.isEmpty() || !included(paths.hyprland))
        return true;
    hyprctl(paths.hyprctl, {"reload", "config-only"});
    const QString errors = QString::fromUtf8(hyprctl(paths.hyprctl, {"configerrors"})).trimmed();
    if (errors.isEmpty())
        return true;
    if (error)
        *error = QObject::tr("Hyprland reported a problem with its config: %1").arg(errors);
    return false;
}

bool apply(const Paths &paths, const Map &gestures, QString *error) {
    QJsonObject object;
    for (const auto &slot : slotNames())
        object.insert(slot, gestures.value(slot, "none"));
    return save(paths.settings, QJsonDocument(object).toJson(), error)
        && save(paths.lua, lua(gestures).toUtf8(), error)
        && reload(paths, error);
}

bool enable(const Paths &paths, const Map &gestures, QString *error) {
    if (!save(paths.lua, lua(gestures).toUtf8(), error))
        return false;
    if (!included(paths.hyprland)) {
        QFile file(paths.hyprland);
        if (!file.open(QIODevice::ReadOnly)) {
            if (error)
                *error = QObject::tr("Couldn't read %1.").arg(paths.hyprland);
            return false;
        }
        QByteArray contents = file.readAll();
        file.close();
        if (!contents.isEmpty() && !contents.endsWith('\n'))
            contents += '\n';
        contents += "\n-- Touchpad gestures from the Swipes app (~/.config/hypr/swipes.lua).\n"
                    "require(\"hypr.swipes\")\n";
        if (!save(paths.hyprland, contents, error))
            return false;
    }
    return apply(paths, gestures, error);
}

}  // namespace Gestures
