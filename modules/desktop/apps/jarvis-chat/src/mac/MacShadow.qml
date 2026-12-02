import QtQuick
import "."

// A soft shadow behind a rounded surface: place it under the surface with the
// same geometry and radius.
//     MacShadow { anchors.fill: card; radius: Mac.radius.popover; shadow: Mac.shadow.popover }
// The blur is QtQuick.Effects' RectangularShadow (Qt 6.9; the Mac build has
// it), loaded through a Loader. Where Qt lacks it, or the scene graph draws in
// software, a few stacked translucent outlines stand in for the blur.
Item {
    id: root
    property real radius: Mac.radius.popover
    property var shadow: Mac.shadow.popover
    readonly property real blur: shadow ? shadow.blur : 0
    readonly property real offsetY: shadow ? shadow.y : 0
    readonly property color shadowColor: shadow ? shadow.color : "transparent"
    readonly property bool effect: effectLoader.status === Loader.Ready

    Loader {
        id: effectLoader
        anchors.fill: parent
        active: root.visible && root.blur > 0 && GraphicsInfo.api !== GraphicsInfo.Software
        source: "MacShadowEffect.qml"
        onLoaded: {
            item.radius = Qt.binding(() => root.radius)
            item.offsetY = Qt.binding(() => root.offsetY)
            item.blur = Qt.binding(() => root.blur)
            item.shadowColor = Qt.binding(() => root.shadowColor)
        }
    }

    // the stand-in: rings that grow and fade
    Repeater {
        model: root.effect || root.blur <= 1 ? 0 : 8
        Rectangle {
            required property int index
            readonly property real spread: root.blur * 0.55 * (index + 1) / 8
            x: -spread
            y: -spread + root.offsetY
            width: root.width + 2 * spread
            height: root.height + 2 * spread
            radius: root.radius + spread
            color: Qt.rgba(root.shadowColor.r, root.shadowColor.g, root.shadowColor.b, root.shadowColor.a * 0.45 / 8)
        }
    }
}
