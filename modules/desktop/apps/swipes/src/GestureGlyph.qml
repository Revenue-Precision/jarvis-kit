import QtQuick

// A little touchpad with one dot per finger and the way they move.
Rectangle {
    id: glyph
    property int fingers: 3
    property string direction: "horizontal"
    property color tint: "white"

    implicitWidth: 60
    implicitHeight: 38
    radius: Math.min(4, theme.radius)
    color: "transparent"
    border.color: Qt.rgba(1, 1, 1, 0.22)
    border.width: 1

    Row {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: glyph.direction === "horizontal" ? -6 : 0
        anchors.horizontalCenterOffset: glyph.direction === "horizontal" ? 0 : -8
        spacing: 3
        Repeater {
            model: glyph.fingers
            Rectangle { width: 6; height: 6; radius: 3; color: glyph.tint }
        }
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.horizontalCenterOffset: glyph.direction === "horizontal" ? 0 : (glyph.fingers === 3 ? 14 : 18)
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: glyph.direction === "horizontal" ? 8 : 0
        text: glyph.direction === "horizontal" ? "←  →" : glyph.direction === "up" ? "↑" : "↓"
        color: glyph.tint
        font.pixelSize: 13
        font.bold: true
    }
}
