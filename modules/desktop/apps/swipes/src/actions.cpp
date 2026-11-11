#include "actions.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <algorithm>

QJsonValue Hyprctl::json(const QString &query) const {
    QProcess process;
    process.start(m_program, {"-j", query});
    if (!process.waitForFinished(3000) || process.exitCode() != 0)
        return {};
    const QJsonDocument document = QJsonDocument::fromJson(process.readAllStandardOutput());
    return document.isArray() ? QJsonValue(document.array()) : QJsonValue(document.object());
}

bool Hyprctl::eval(const QString &lua) const {
    QProcess process;
    process.start(m_program, {"eval", lua});
    return process.waitForFinished(3000) && process.exitCode() == 0;
}

namespace {

const QString Hidden = "swipes-desktop";
const QString Minimized = "special:minimized";

// hyprctl marks tags set at runtime with a trailing star.
bool hasTag(const QJsonObject &client, const QString &tag) {
    for (const auto &value : client.value("tags").toArray()) {
        QString name = value.toString();
        if (name.endsWith('*'))
            name.chop(1);
        if (name == tag)
            return true;
    }
    return false;
}

QString target(const QJsonObject &client) {
    return QString("window = \"address:%1\"").arg(client.value("address").toString());
}

QList<QJsonObject> clients(const Hyprctl &hyprctl) {
    QList<QJsonObject> list;
    for (const auto &value : hyprctl.json("clients").toArray())
        if (value.toObject().value("mapped").toBool(true))
            list << value.toObject();
    return list;
}

bool fail(QString *error, const QString &message) {
    if (error)
        *error = message;
    return false;
}

}  // namespace

namespace Actions {

bool recentApp(const Hyprctl &hyprctl, QString *error) {
    const auto list = clients(hyprctl);
    if (list.isEmpty())
        return fail(error, "couldn't list windows from Hyprland");

    // focusHistoryID 0 is the window in front; 1 is the one before it. Skip
    // anything on a special workspace (scratchpad, minimised) to match what
    // Windows does with minimised apps.
    for (const auto &client : list) {
        if (client.value("focusHistoryID").toInt(-1) != 1 || client.value("workspace").toObject().value("id").toInt() <= 0)
            continue;
        return hyprctl.eval(QString("hl.dispatch(hl.dsp.focus({ %1 }))\n"
                                    "hl.dispatch(hl.dsp.window.alter_zorder({ mode = \"top\", %1 }))\n")
                                .arg(target(client)))
            || fail(error, "Hyprland didn't accept the focus change");
    }
    return true;
}

bool showDesktop(const Hyprctl &hyprctl, QString *error) {
    const int workspace = hyprctl.json("activeworkspace").toObject().value("id").toInt();
    if (workspace <= 0)
        return true;
    const auto list = clients(hyprctl);
    // The tag Omarchy's dock reads, so hidden windows show there and its
    // restore puts each one back where it came from.
    const QString from = QString("omarchy-minimized-from-%1").arg(workspace);

    QList<QJsonObject> showing, hidden;
    for (const auto &client : list) {
        const auto space = client.value("workspace").toObject();
        if (space.value("id").toInt() == workspace)
            showing << client;
        else if (space.value("name").toString() == Minimized && hasTag(client, Hidden) && hasTag(client, from))
            hidden << client;
    }

    QString lua;
    if (!showing.isEmpty()) {
        // A window restored some other way (the dock, Alt+Tab) keeps our tag;
        // clear it so a later show desktop doesn't pull it back too.
        for (const auto &client : list)
            if (hasTag(client, Hidden) && client.value("workspace").toObject().value("name").toString() != Minimized)
                lua += QString("hl.dispatch(hl.dsp.window.tag({ tag = \"-%1\", %2 }))\n").arg(Hidden, target(client));
        for (const auto &client : showing)
            lua += QString("hl.dispatch(hl.dsp.window.tag({ tag = \"+%1\", %3 }))\n"
                           "hl.dispatch(hl.dsp.window.tag({ tag = \"+%2\", %3 }))\n"
                           "hl.dispatch(hl.dsp.window.move({ workspace = \"%4\", follow = false, %3 }))\n")
                       .arg(Hidden, from, target(client), Minimized);
        lua += QString("hl.dispatch(hl.dsp.focus({ workspace = \"%1\" }))\n").arg(workspace);
    } else if (!hidden.isEmpty()) {
        // Least recently used first, so the window that was in front ends up
        // in front again.
        std::sort(hidden.begin(), hidden.end(), [](const QJsonObject &a, const QJsonObject &b) {
            return a.value("focusHistoryID").toInt() > b.value("focusHistoryID").toInt();
        });
        for (const auto &client : hidden)
            lua += QString("hl.dispatch(hl.dsp.window.move({ workspace = \"%1\", follow = false, %2 }))\n"
                           "hl.dispatch(hl.dsp.window.tag({ tag = \"-%3\", %2 }))\n"
                           "hl.dispatch(hl.dsp.window.tag({ tag = \"-%4\", %2 }))\n"
                           "hl.dispatch(hl.dsp.window.alter_zorder({ mode = \"top\", %2 }))\n")
                       .arg(QString::number(workspace), target(client), Hidden, from);
        lua += QString("hl.dispatch(hl.dsp.focus({ %1 }))\n").arg(target(hidden.last()));
    } else {
        return true;
    }
    return hyprctl.eval(lua) || fail(error, "Hyprland didn't accept the window changes");
}

}  // namespace Actions
