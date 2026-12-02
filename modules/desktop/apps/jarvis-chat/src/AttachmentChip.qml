import QtQuick
import QtQuick.Layouts

// A file going along with a message, shown by its name.
// Mac (SPEC 4.2): 28 tall, radius 6, fillSubtle, no border.
Rectangle {
    id: chip
    property string path
    property bool removable: false
    signal removed()

    implicitWidth: chipRow.implicitWidth + (isMac ? 16 : 18)
    implicitHeight: 28
    radius: isMac ? 6 : Math.min(6, theme.radius)
    color: isMac ? theme.fillSubtle : theme.surface
    border.color: isMac ? "transparent" : theme.selection
    border.width: isMac ? 0 : 1

    RowLayout {
        id: chipRow
        anchors.centerIn: parent
        spacing: 6
        IconGlyph { name: isMac ? "doc" : "file"; size: 13; color: isMac ? theme.text2 : theme.muted }
        Text {
            text: backend.fileName(chip.path)
            color: isMac ? theme.text : theme.foreground
            font.pixelSize: 12
            elide: Text.ElideMiddle
            Layout.maximumWidth: 220
        }
        IconGlyph {
            visible: chip.removable
            name: isMac ? "x" : "close"; size: 12
            color: closeHover.hovered ? (isMac ? theme.text : theme.strong) : (isMac ? theme.text3 : theme.muted)
            HoverHandler { id: closeHover; cursorShape: isMac ? Qt.ArrowCursor : Qt.PointingHandCursor }
            TapHandler { onTapped: chip.removed() }
        }
    }
}
