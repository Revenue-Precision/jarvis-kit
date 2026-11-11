#pragma once

#include <QHash>
#include <QString>
#include <QStringList>

// The touchpad gestures Swipes manages and how they reach Hyprland. Each
// gesture is a slot named by finger count and direction ("3-horizontal",
// "4-up"), holding the id of the action it runs ("desktops", "windows").
namespace Gestures {

using Map = QHash<QString, QString>;

// Where the settings live and what applies them. Tests point every path at a
// temporary directory and leave hyprctl empty, so nothing touches the desktop.
struct Paths {
    QString settings;  // ~/.config/swipes/gestures.json, the source of truth
    QString lua;       // ~/.config/hypr/swipes.lua, generated from it
    QString hyprland;  // ~/.config/hypr/hyprland.lua, which must require it
    QString hyprctl;   // empty outside Hyprland
};

Paths defaultPaths();

QStringList slotNames();
QStringList actionsFor(const QString &slot);
QStringList presetNames();

// Every slot set, unknown names and actions dropped to "none".
Map preset(const QString &name);
QString matchingPreset(const Map &gestures);

Map read(const QString &path);
QString lua(const Map &gestures);

// Whether hyprland.lua loads swipes.lua.
bool included(const QString &hyprland);

// Saves the settings and the Lua, then has Hyprland reload so the gestures
// work at once. A false return carries what went wrong in error.
bool apply(const Paths &paths, const Map &gestures, QString *error);

// Adds the require line to hyprland.lua (once), after writing swipes.lua so
// the require never points at a missing file.
bool enable(const Paths &paths, const Map &gestures, QString *error);

}  // namespace Gestures
