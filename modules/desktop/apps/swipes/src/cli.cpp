#include "cli.h"

#include <QJsonDocument>
#include <QJsonObject>
#include <cstdio>

#include "actions.h"

namespace {

const char *Usage =
    "Usage: swipes [command]\n"
    "\n"
    "Touchpad gestures for Hyprland, like the swipes on Windows and macOS.\n"
    "\n"
    "Commands:\n"
    "  open                          Open the Swipes window (the default)\n"
    "  list [--json]                 Show what each swipe does\n"
    "  set <3|4> <horizontal|up|down> <action>\n"
    "                                Change one swipe\n"
    "  preset <windows|mac|off>      Use a whole set of swipes\n"
    "  enable                        Have Hyprland load the swipes (adds one line\n"
    "                                to ~/.config/hypr/hyprland.lua)\n"
    "  do <recent-app|show-desktop>  Run a gesture action now\n"
    "\n"
    "Actions for horizontal: none, desktops, apps\n"
    "Actions for up and down: none, windows, desktop, maximise, launcher, menu\n";

int fail(const QString &message) {
    std::fprintf(stderr, "swipes: %s\n", qPrintable(message));
    return 1;
}

int list(const Gestures::Paths &paths, bool json) {
    const Gestures::Map gestures = Gestures::read(paths.settings);
    const bool enabled = Gestures::included(paths.hyprland);
    if (json) {
        QJsonObject object;
        for (const auto &slot : Gestures::slotNames())
            object.insert(slot, gestures.value(slot));
        const QJsonObject out{{"gestures", object},
                              {"preset", Gestures::matchingPreset(gestures)},
                              {"enabled", enabled}};
        std::printf("%s", QJsonDocument(out).toJson().constData());
        return 0;
    }
    for (const auto &slot : Gestures::slotNames())
        std::printf("%-14s %s\n", qPrintable(slot), qPrintable(gestures.value(slot)));
    const QString preset = Gestures::matchingPreset(gestures);
    std::printf("\npreset: %s\n", qPrintable(preset.isEmpty() ? "custom" : preset));
    if (!enabled)
        std::printf("Hyprland isn't loading these yet; run `swipes enable`.\n");
    return 0;
}

int save(const Gestures::Paths &paths, const Gestures::Map &gestures) {
    QString error;
    if (!Gestures::apply(paths, gestures, &error))
        return fail(error);
    if (!Gestures::included(paths.hyprland))
        std::fprintf(stderr, "swipes: saved, but Hyprland isn't loading these yet; run `swipes enable`.\n");
    return 0;
}

}  // namespace

namespace Cli {

bool handles(const QString &command) {
    return QStringList{"list", "set", "preset", "enable", "do", "help", "--help", "-h"}.contains(command);
}

int run(const QStringList &arguments, const Gestures::Paths &paths) {
    const QString command = arguments.value(0);
    if (command == "help" || command == "--help" || command == "-h") {
        std::printf("%s", Usage);
        return 0;
    }
    if (command == "list")
        return list(paths, arguments.contains("--json"));

    if (command == "set") {
        const QString slot = arguments.value(1) + "-" + arguments.value(2), action = arguments.value(3);
        if (!Gestures::slotNames().contains(slot))
            return fail("no swipe called '" + arguments.mid(1, 2).join(' ') + "'; use 3 or 4, then horizontal, up, or down");
        if (!Gestures::actionsFor(slot).contains(action))
            return fail(QString("'%1' isn't an action for %2; use one of: %3")
                            .arg(action, slot, Gestures::actionsFor(slot).join(", ")));
        Gestures::Map gestures = Gestures::read(paths.settings);
        gestures[slot] = action;
        return save(paths, gestures);
    }

    if (command == "preset") {
        if (!Gestures::presetNames().contains(arguments.value(1)))
            return fail("no preset called '" + arguments.value(1) + "'; use windows, mac, or off");
        return save(paths, Gestures::preset(arguments.value(1)));
    }

    if (command == "enable") {
        QString error;
        return Gestures::enable(paths, Gestures::read(paths.settings), &error) ? 0 : fail(error);
    }

    if (command == "do") {
        if (paths.hyprctl.isEmpty())
            return fail("Hyprland isn't running");
        const Hyprctl hyprctl(paths.hyprctl);
        QString error;
        const QString action = arguments.value(1);
        if (action == "recent-app")
            return Actions::recentApp(hyprctl, &error) ? 0 : fail(error);
        if (action == "show-desktop")
            return Actions::showDesktop(hyprctl, &error) ? 0 : fail(error);
        return fail("no action called '" + action + "'; use recent-app or show-desktop");
    }

    std::fprintf(stderr, "swipes: unknown command '%s'\n\n%s", qPrintable(command), Usage);
    return 1;
}

}  // namespace Cli
