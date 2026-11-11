#include "hyprland.h"

#include <QFileInfo>
#include <QHash>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocalSocket>
#include <QRegularExpression>
#include <algorithm>
#include <climits>

QVariantMap WindowInfo::toVariant() const {
    return {{"address", address}, {"title", title},         {"appClass", appClass},
            {"monitor", monitor}, {"workspace", workspace}, {"focusOrder", focusOrder}};
}

namespace Hyprland {

QString socketPath() {
    const QString signature = qEnvironmentVariable("HYPRLAND_INSTANCE_SIGNATURE");
    const QString runtime = qEnvironmentVariable("XDG_RUNTIME_DIR");
    const QString path = runtime + "/hypr/" + signature + "/.socket.sock";
    // Hyprland before 0.40 kept its sockets in /tmp.
    return QFileInfo::exists(path) ? path : "/tmp/hypr/" + signature + "/.socket.sock";
}

QByteArray request(const QByteArray &command, int timeoutMs) {
    QLocalSocket socket;
    socket.connectToServer(socketPath());
    if (!socket.waitForConnected(timeoutMs))
        return {};
    socket.write(command);
    if (!socket.waitForBytesWritten(timeoutMs))
        return {};
    // Hyprland answers and then closes the connection, so read until it does.
    QByteArray reply;
    while (socket.state() == QLocalSocket::ConnectedState && socket.waitForReadyRead(timeoutMs))
        reply += socket.readAll();
    reply += socket.readAll();
    return reply;
}

QList<WindowInfo> parseWindows(const QByteArray &clientsJson, const QByteArray &monitorsJson) {
    QHash<int, QString> monitorNames;
    for (const auto &value : QJsonDocument::fromJson(monitorsJson).array()) {
        const auto monitor = value.toObject();
        monitorNames.insert(monitor.value("id").toInt(), monitor.value("name").toString());
    }

    QList<WindowInfo> windows;
    for (const auto &value : QJsonDocument::fromJson(clientsJson).array()) {
        const auto client = value.toObject();
        // Hidden windows are the inactive tabs of a group; the group's visible
        // tab stands for them, as it does on screen.
        if (!client.value("mapped").toBool(true) || client.value("hidden").toBool(false))
            continue;
        WindowInfo window;
        window.address = client.value("address").toString();
        if (!isValidAddress(window.address))
            continue;
        window.title = client.value("title").toString();
        window.appClass = client.value("class").toString();
        if (window.appClass.isEmpty())
            window.appClass = client.value("initialClass").toString();
        window.monitor = monitorNames.value(client.value("monitor").toInt(-1));
        window.workspace = client.value("workspace").toObject().value("name").toString();
        const int order = client.value("focusHistoryID").toInt(-1);
        window.focusOrder = order < 0 ? INT_MAX : order;
        windows << window;
    }
    std::stable_sort(windows.begin(), windows.end(),
                     [](const WindowInfo &a, const WindowInfo &b) { return a.focusOrder < b.focusOrder; });
    return windows;
}

QString focusedMonitor(const QByteArray &monitorsJson) {
    for (const auto &value : QJsonDocument::fromJson(monitorsJson).array()) {
        const auto monitor = value.toObject();
        if (monitor.value("focused").toBool())
            return monitor.value("name").toString();
    }
    return {};
}

bool isValidAddress(const QString &address) {
    static const QRegularExpression valid("^0x[0-9a-fA-F]{1,16}$");
    return valid.match(address).hasMatch();
}

int restoreWorkspace(const QByteArray &clientsJson, const QByteArray &monitorsJson, const QString &address) {
    // The switcher shows a minimised window on the screen it belongs to, so
    // it comes back to the workspace showing on that screen.
    int monitorId = -1;
    for (const auto &value : QJsonDocument::fromJson(clientsJson).array()) {
        const auto client = value.toObject();
        if (client.value("address").toString() == address &&
            client.value("workspace").toObject().value("name").toString() == MinimizedWorkspace)
            monitorId = client.value("monitor").toInt(-1);
    }
    if (monitorId < 0)
        return -1;
    for (const auto &value : QJsonDocument::fromJson(monitorsJson).array()) {
        const auto monitor = value.toObject();
        if (monitor.value("id").toInt(-2) == monitorId) {
            const int id = monitor.value("activeWorkspace").toObject().value("id").toInt(-1);
            return id >= 1 ? id : -1;
        }
    }
    return -1;
}

bool focus(const QString &address) {
    if (!isValidAddress(address))
        return false;
    const QByteArray target = "window = \"address:" + address.toLatin1() + "\"";

    // A window minimised to Omarchy's dock comes back onto a workspace, as
    // the dock brings it back, rather than Hyprland just showing the hidden
    // minimised workspace over everything.
    const int workspace = restoreWorkspace(request("j/clients"), request("j/monitors"), address);
    if (workspace >= 1)
        request("dispatch hl.dsp.window.move({ workspace = \"" + QByteArray::number(workspace) + "\", " + target + " })");

    // Hyprland 0.56 takes Lua dispatch expressions; older releases take the
    // classic dispatcher, so fall back to it the way Omarchy's scripts do.
    bool focused = request("dispatch hl.dsp.focus({ " + target + " })").trimmed() == "ok";
    if (!focused)
        focused = request("dispatch focuswindow address:" + address.toLatin1()).trimmed() == "ok";

    // Focus alone leaves a floating window where it was in the stack, so a
    // window switched to could stay behind the one switched from. Raise it,
    // as Omarchy's own Alt+Tab and its dock do.
    if (focused)
        request("dispatch hl.dsp.window.alter_zorder({ mode = \"top\", " + target + " })");
    return focused;
}

}
