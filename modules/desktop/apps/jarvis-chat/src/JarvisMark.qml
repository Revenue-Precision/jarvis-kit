import QtQuick

// Jarvis's little avatar: a quiet disc with a "J" in the accent.
Rectangle {
    property real size: 28
    width: size
    height: size
    radius: size / 2
    color: theme.surface2
    border.color: theme.borderStrong
    Text {
        anchors.centerIn: parent
        text: "J"
        color: theme.accent
        font.pixelSize: Math.round(parent.size * 0.48)
        font.weight: Font.DemiBold
    }
}
