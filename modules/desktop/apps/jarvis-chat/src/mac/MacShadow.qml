import QtQuick
import "."

// A soft shadow behind a rounded surface: place it under the surface with the
// same geometry and radius.
//     MacShadow { anchors.fill: card; radius: Mac.radius.popover; shadow: Mac.shadow.popover }
// The blur needs QtQuick.Effects (RectangularShadow, Qt 6.9; the Mac build has
// it). Where Qt lacks it the effect doesn't load and the surface keeps only its
// hairline, which every design already has.
Item {
    id: root
    property real radius: Mac.radius.popover
    property var shadow: Mac.shadow.popover

    Loader {
        anchors.fill: parent
        active: root.visible && root.shadow && root.shadow.color !== undefined
        source: "MacShadowEffect.qml"
        onLoaded: {
            item.radius = Qt.binding(() => root.radius)
            item.offsetY = Qt.binding(() => root.shadow ? root.shadow.y : 0)
            item.blur = Qt.binding(() => root.shadow ? root.shadow.blur : 0)
            item.shadowColor = Qt.binding(() => root.shadow ? root.shadow.color : "transparent")
        }
    }
}
