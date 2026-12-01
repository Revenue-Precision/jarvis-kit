import QtQuick
import QtQuick.Controls

// An on/off switch in the agents view's look. It shows `value` and asks for a
// change through toggled(); it never keeps its own state.
Item {
    id: toggle
    property string text
    property string tip
    property bool value: false
    signal toggled(bool on)

    implicitWidth: track.width + 10 + label.implicitWidth
    implicitHeight: 24

    Rectangle {
        id: track
        anchors.verticalCenter: parent.verticalCenter
        width: 32
        height: 16
        radius: 8
        color: toggle.value ? crew.tint(crew.cyan, 0.35) : "transparent"
        border.color: toggle.value ? crew.cyan : crew.line
        Rectangle {
            width: 10
            height: 10
            radius: 5
            anchors.verticalCenter: parent.verticalCenter
            x: toggle.value ? parent.width - width - 3 : 3
            color: toggle.value ? crew.cyan : crew.dim
            Behavior on x { NumberAnimation { duration: 120 } }
        }
    }
    Text {
        id: label
        anchors.left: track.right
        anchors.leftMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        text: toggle.text
        font.family: crew.font
        font.pixelSize: 12
        color: crew.text
    }
    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    TapHandler { onTapped: toggle.toggled(!toggle.value) }
    ToolTip.visible: hover.hovered && toggle.tip.length > 0
    ToolTip.text: toggle.tip
    ToolTip.delay: 500
}
