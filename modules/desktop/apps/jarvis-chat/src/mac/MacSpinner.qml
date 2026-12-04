import QtQuick
import QtQuick.Shapes
import "."

// A small spinner (12 pt in rows, 10 in tags). Spinners keep turning with
// Reduce Motion, as on a Mac.
Item {
    id: root
    property real size: 12
    property color color: theme.text2
    property bool running: visible
    implicitWidth: size
    implicitHeight: size

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: "transparent"
        border.width: 1.5
        border.color: theme.fillPressed
    }
    Shape {
        anchors.fill: parent
        ShapePath {
            strokeColor: root.color
            strokeWidth: 1.5
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: root.size / 2
                centerY: root.size / 2
                radiusX: root.size / 2 - 0.75
                radiusY: root.size / 2 - 0.75
                startAngle: -90
                sweepAngle: 90
            }
        }
        RotationAnimation on rotation {
            running: root.running
            from: 0
            to: 360
            duration: 900
            loops: Animation.Infinite
        }
    }
}
