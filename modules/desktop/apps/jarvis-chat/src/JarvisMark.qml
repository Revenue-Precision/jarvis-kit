import QtQuick

// Jarvis's little avatar: the accent ring with a "J".
Rectangle {
    property real size: 28
    width: size
    height: size
    radius: size / 2
    color: Qt.alpha(theme.accent, 0.16)
    border.color: Qt.alpha(theme.accent, 0.7)
    border.width: 1.5
    Text {
        anchors.centerIn: parent
        text: "J"
        color: theme.accent
        font.pixelSize: Math.round(parent.size * 0.5)
        font.weight: Font.Bold
    }
}
