import QtQuick

// A keyboard shortcut, set in a small recessed key.
Rectangle {
    id: key
    property string text
    implicitWidth: label.implicitWidth + 8
    implicitHeight: 16
    width: implicitWidth
    height: implicitHeight
    radius: 4
    color: theme.hover
    border.color: theme.border
    Text {
        id: label
        anchors.centerIn: parent
        text: key.text
        color: theme.muted
        font.pixelSize: 10
        font.weight: Font.Medium
        font.features: { "tnum": 1 }
    }
}
