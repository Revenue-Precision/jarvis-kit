import QtQuick

// Soft elevation for floating things (popups, toasts, the palette): a few
// stacked translucent layers that fade outward, offset a little downward, so
// the edge reads as depth rather than a heavy border. Cheap enough for the
// software renderer. Put it first inside the floating item.
Item {
    id: shadow
    property real radius: theme.radiusLg
    property int spread: 14
    property int offset: 6
    property real strength: 1
    anchors.fill: parent
    z: -1
    Repeater {
        model: 6
        Rectangle {
            required property int index
            readonly property real grow: shadow.spread * (index + 1) / 6
            anchors.fill: parent
            anchors.margins: -grow
            anchors.topMargin: -grow + shadow.offset * (index + 1) / 6
            anchors.bottomMargin: -grow - shadow.offset * (index + 1) / 6
            radius: shadow.radius + grow
            // Layers add up toward the edge, so each one is faint.
            color: Qt.alpha(theme.shadow, Qt.color(theme.shadow).a * shadow.strength / 7)
        }
    }
}
