import QtQuick
import "."

// A card for mixed dashboard content: surface, a 1 pt border, radius 10, no
// shadow; the border strengthens on hover when `hoverable`.
//     MacCard { width: 360; implicitHeight: col.implicitHeight + 32; Column { id: col; x: 16; y: 16 ... } }
Rectangle {
    id: root
    property bool hoverable: false
    readonly property bool hovered: hover.hovered
    radius: Mac.radius.card
    color: theme.surface
    border.width: 1
    border.color: hoverable && hover.hovered ? theme.borderStrong : theme.border
    HoverHandler { id: hover; enabled: root.hoverable }
}
