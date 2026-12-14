import QtQuick

// The keyboard focus ring: a soft accent outline just outside its parent,
// shown only while the parent has focus, so the parent keeps its own quiet
// border. Put it inside anything focusable.
Rectangle {
    property Item target: parent
    property real gap: 2
    anchors.fill: parent
    anchors.margins: -gap - 1
    radius: (target && target.radius !== undefined ? target.radius : theme.radius) + gap + 1
    color: "transparent"
    border.width: 2
    border.color: Qt.alpha(theme.accent, 0.6)
    visible: target && target.activeFocus
    z: 100
}
