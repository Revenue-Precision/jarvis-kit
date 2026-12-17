import QtQuick

// One day of a project: better (filled, with a tick), shipped (half filled:
// out, but nobody has confirmed it), none (a short dash), open (a ring: today's
// aim, not marked yet) or "" (no record: a faint dot).
Item {
    id: root
    property string status
    property int size: 14
    property bool alarm: false   // a stuck project's days without progress, in red
    implicitWidth: size
    implicitHeight: size

    Rectangle {
        anchors.fill: parent
        visible: root.status === "better" || root.status === "shipped" || root.status === "open"
        radius: width / 2
        color: root.status === "better" ? theme.good : "transparent"
        border.width: root.status === "better" ? 0 : 1.5
        border.color: root.status === "open" ? theme.accent : theme.warn
    }
    Item {   // the left half
        visible: root.status === "shipped"
        width: root.size / 2
        height: root.size
        clip: true
        Rectangle { width: root.size; height: root.size; radius: width / 2; color: theme.warn }
    }
    IconGlyph {
        anchors.centerIn: parent
        visible: root.status === "better"
        name: "check"
        size: Math.round(root.size * 0.72)
        color: theme.background
    }
    Rectangle {
        anchors.centerIn: parent
        visible: root.status === "none" || root.status === ""
        width: root.status === "none" ? Math.round(root.size * 0.64) : 3
        height: root.status === "none" ? 2 : 3
        radius: height / 2
        color: root.status !== "none" ? theme.border : root.alarm ? theme.danger : theme.muted
    }
}
