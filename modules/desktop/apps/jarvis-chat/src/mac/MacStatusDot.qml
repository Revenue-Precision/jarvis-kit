import QtQuick
import "."

// The one status language (SPEC 2.4): an 8 pt mark.
//   status: "working" (accent with a pulsing 3 pt halo), "needs" (orange),
//           "failed" (red), "done" (green), "idle" (grey ring), "off" (grey dash)
//     MacStatusDot { status: agent.running ? "working" : "idle" }
Item {
    id: root
    property string status: "idle"
    implicitWidth: Mac.size.dot
    implicitHeight: Mac.size.dot
    Accessible.role: Accessible.StaticText
    Accessible.ignored: typeof isMac !== "undefined" && !isMac   // Linux: not in the accessibility tree
    Accessible.name: status === "working" ? qsTr("Working") : status === "needs" ? qsTr("Needs you")
                   : status === "failed" ? qsTr("Failed") : status === "done" ? qsTr("Done")
                   : status === "off" ? qsTr("Off") : qsTr("Idle")

    Rectangle {
        id: halo
        visible: root.status === "working"
        anchors.centerIn: parent
        width: 14
        height: 14
        radius: 7
        color: theme.accentSubtle
        SequentialAnimation on opacity {
            running: halo.visible && !Mac.motion.reduced
            loops: Animation.Infinite
            NumberAnimation { from: 1; to: 0.35; duration: 900; easing.type: Easing.InOutSine }
            NumberAnimation { from: 0.35; to: 1; duration: 900; easing.type: Easing.InOutSine }
        }
    }
    Rectangle {
        visible: root.status !== "off"
        anchors.centerIn: parent
        width: 8
        height: 8
        radius: 4
        color: root.status === "working" ? theme.accent : root.status === "needs" ? theme.warning
             : root.status === "failed" ? theme.danger : root.status === "done" ? theme.success : "transparent"
        border.width: root.status === "idle" ? 1.5 : 0
        border.color: theme.idle
    }
    Rectangle {
        visible: root.status === "off"
        anchors.centerIn: parent
        width: 8
        height: 2
        radius: 1
        color: theme.idle
        opacity: 0.6
    }
}
