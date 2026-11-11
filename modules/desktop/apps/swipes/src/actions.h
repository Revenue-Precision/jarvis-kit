#pragma once

#include <QJsonValue>
#include <QString>
#include <QStringList>

// The gesture actions that look at the windows before acting, run by
// `swipes do <action>` when Hyprland sees the swipe. They talk to Hyprland
// only through hyprctl, so tests hand them a fake one.
class Hyprctl {
public:
    explicit Hyprctl(const QString &program) : m_program(program) {}

    QJsonValue json(const QString &query) const;
    // Runs a chunk of Lua in Hyprland in one call, so a swipe that moves many
    // windows is one round trip rather than several per window.
    bool eval(const QString &lua) const;

private:
    QString m_program;
};

namespace Actions {

// Focuses the window used just before this one, wherever it is, like a
// Windows three-finger sideways swipe. Swiping again flips back.
bool recentApp(const Hyprctl &hyprctl, QString *error);

// Like Windows' show desktop: hides every window on the current workspace
// to Omarchy's minimised workspace, or, with none left showing, brings back
// the ones it hid from here.
bool showDesktop(const Hyprctl &hyprctl, QString *error);

}  // namespace Actions
