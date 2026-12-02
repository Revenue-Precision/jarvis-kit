import QtQuick
import QtQuick.Effects

// Loaded only through MacShadow's Loader, so a Qt without QtQuick.Effects'
// RectangularShadow (before 6.9) still runs.
RectangularShadow {
    property real offsetY: 0
    property color shadowColor: "transparent"
    offset: Qt.vector2d(0, offsetY)
    color: shadowColor
    spread: 0
    cached: true
}
