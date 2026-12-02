import QtQuick

// Jarvis's little avatar: the accent ring with a "J". On a Mac, the new mark
// (SPEC 4.3): a dot inside two equal open rings, gaps at 12 and 6 o'clock,
// the listening sign; `markColor` tints it (the accent by default, text3 on
// the empty chat).
Item {
    id: root
    property real size: 28
    property color markColor: theme.accent
    width: size
    height: size

    Rectangle {
        visible: !isMac
        anchors.fill: parent
        radius: root.size / 2
        color: Qt.alpha(theme.accent, 0.16)
        border.color: Qt.alpha(theme.accent, 0.7)
        border.width: 1.5
        Text {
            anchors.centerIn: parent
            text: "J"
            color: theme.accent
            font.pixelSize: Math.round(root.size * 0.5)
            font.weight: Font.Bold
        }
    }

    IconGlyph {
        visible: isMac
        anchors.centerIn: parent
        name: "mark"
        size: root.size
        // the rings keep a 1.5 stroke on the 20 grid at any size
        lineWidth: 1.5 / 1.6 * 2
        color: root.markColor
    }
}
