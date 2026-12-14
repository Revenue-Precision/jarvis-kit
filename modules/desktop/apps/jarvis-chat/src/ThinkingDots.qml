import QtQuick
import QtQuick.Layouts

// "Working · 12s · Esc to stop" with three pulsing dots, counting up so a
// long step never looks frozen.
RowLayout {
    id: root
    spacing: 10
    property real started: Date.now()
    property int seconds: 0
    onVisibleChanged: if (visible) { started = Date.now(); seconds = 0 }
    Timer {
        running: root.visible
        repeat: true
        interval: 1000
        onTriggered: root.seconds = Math.round((Date.now() - root.started) / 1000)
    }
    Row {
        spacing: 4
        Repeater {
            model: 3
            Rectangle {
                required property int index
                width: 7; height: 7; radius: 3.5
                color: theme.accent
                opacity: 0.25
                SequentialAnimation on opacity {
                    loops: Animation.Infinite
                    running: visible
                    PauseAnimation { duration: index * 160 }
                    NumberAnimation { to: 1; duration: 320 }
                    NumberAnimation { to: 0.25; duration: 320 }
                    PauseAnimation { duration: (2 - index) * 160 }
                }
            }
        }
    }
    Text {
        text: root.seconds < 60 ? qsTr("Working · %1s").arg(root.seconds)
                                : qsTr("Working · %1m %2s").arg(Math.floor(root.seconds / 60)).arg(root.seconds % 60)
        color: theme.muted
        font.pixelSize: theme.textSm
        font.features: { "tnum": 1 }
    }
    Keycap { text: "Esc" }
    Text {
        text: qsTr("to stop")
        color: theme.subtle
        font.pixelSize: theme.textSm
    }
}
