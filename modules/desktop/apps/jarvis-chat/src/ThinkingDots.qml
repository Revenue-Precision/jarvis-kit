import QtQuick
import QtQuick.Layouts

// "Jarvis is working…" with three pulsing dots.
RowLayout {
    spacing: 10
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
        text: qsTr("Jarvis is working… press Esc to stop")
        color: theme.muted
        font.pixelSize: 12
    }
}
