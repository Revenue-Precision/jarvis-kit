#pragma once

#include <QByteArray>
#include <QList>
#include <QString>
#include <QVariantMap>

// One window as the switcher shows it. focusOrder is Hyprland's
// focusHistoryID: 0 is the window focused now, 1 the one before it, and so on.
struct WindowInfo {
    QString address;
    QString title;
    QString appClass;
    QString monitor;
    QString workspace;
    int focusOrder = 0;

    QVariantMap toVariant() const;
};

// Talks to Hyprland over its IPC socket directly rather than through hyprctl,
// since every Alt+Tab reads the window list and a process spawn per press
// adds latency the user can feel.
namespace Hyprland {

QString socketPath();
QByteArray request(const QByteArray &command, int timeoutMs = 1000);

// Mapped, visible windows in most-recently-used order, each tagged with the
// name of the monitor it belongs to.
QList<WindowInfo> parseWindows(const QByteArray &clientsJson, const QByteArray &monitorsJson);
QString focusedMonitor(const QByteArray &monitorsJson);

// Only Hyprland window addresses (0x followed by hex) are accepted, since the
// address is spliced into a Lua dispatch expression.
bool isValidAddress(const QString &address);

// Where Omarchy's dock keeps minimised windows.
inline const QString MinimizedWorkspace = QStringLiteral("special:minimized");

// The workspace a minimised window should come back to (the one showing on
// its own monitor), or -1 when the window isn't minimised.
int restoreWorkspace(const QByteArray &clientsJson, const QByteArray &monitorsJson, const QString &address);

// Focuses the window, first bringing it back if it was minimised.
bool focus(const QString &address);

}
