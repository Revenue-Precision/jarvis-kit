import QtQuick
import QtQuick.Layouts

// A file going along with a message, shown by its name.
Rectangle {
    id: chip
    property string path
    property bool removable: false
    signal removed()

    implicitWidth: chipRow.implicitWidth + 18
    implicitHeight: 28
    radius: Math.min(6, theme.radius)
    color: theme.surface
    border.color: theme.selection

    RowLayout {
        id: chipRow
        anchors.centerIn: parent
        spacing: 6
        IconGlyph { name: "file"; size: 13; color: theme.muted }
        Text {
            text: backend.fileName(chip.path)
            color: theme.foreground
            font.pixelSize: 12
            elide: Text.ElideMiddle
            Layout.maximumWidth: 220
        }
        IconGlyph {
            visible: chip.removable
            name: "close"; size: 12
            color: closeHover.hovered ? theme.strong : theme.muted
            HoverHandler { id: closeHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: chip.removed() }
        }
    }
}
