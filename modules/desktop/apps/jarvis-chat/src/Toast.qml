import QtQuick
import QtQuick.Layouts

// Says what went wrong, at the bottom of the window, for a few seconds.
Rectangle {
    id: root
    function show(message) {
        label.text = message
        opacity = 1
        timer.restart()
    }

    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom
    anchors.bottomMargin: 120
    width: Math.min(row.implicitWidth + 32, parent.width - 48)
    height: row.implicitHeight + 20
    radius: theme.radius
    color: theme.surface
    border.color: Qt.alpha(theme.danger, 0.6)
    opacity: 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: 180 } }

    RowLayout {
        id: row
        anchors.centerIn: parent
        width: parent.width - 32
        spacing: 10
        IconGlyph { name: "alert"; color: theme.danger; size: 16 }
        Text {
            id: label
            Layout.fillWidth: true
            color: theme.strong
            font.pixelSize: 13
            wrapMode: Text.Wrap
        }
    }
    Timer { id: timer; interval: 6000; onTriggered: root.opacity = 0 }
    TapHandler { onTapped: root.opacity = 0 }
}
