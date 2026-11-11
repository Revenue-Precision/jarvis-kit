import QtQuick
import QtQuick.Controls

// A button drawn by hand, so "on" reads the same everywhere: filled with the
// theme accent when selected, outlined otherwise.
Rectangle {
    id: pill
    property alias text: label.text
    property bool selected: false
    signal clicked()

    implicitWidth: label.implicitWidth + 32
    implicitHeight: 36
    radius: Math.min(6, theme.radius)
    color: selected ? theme.accent : hover.hovered ? Qt.rgba(1, 1, 1, 0.08) : "transparent"
    border.width: selected ? 0 : 1
    border.color: Qt.rgba(1, 1, 1, 0.25)

    Label {
        id: label
        anchors.centerIn: parent
        color: pill.selected ? theme.accentForeground : "white"
        font.bold: pill.selected
    }

    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    TapHandler { onTapped: pill.clicked() }
}
