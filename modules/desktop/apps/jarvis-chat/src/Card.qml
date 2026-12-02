import QtQuick
import QtQuick.Layouts

// A row in a Jarvis view: one step up from the canvas, with a hairline edge.
// When it does something on click it lifts a little more under the pointer.
Rectangle {
    id: card
    property bool clickable: false
    default property alias content: inner.data
    signal clicked()

    Layout.fillWidth: true
    implicitHeight: inner.implicitHeight + theme.sp(20)
    radius: theme.radiusLg
    color: clickable && hover.hovered ? theme.surface2 : theme.surface
    border.color: clickable && hover.hovered ? theme.borderStrong : theme.border
    activeFocusOnTab: clickable
    Keys.onReturnPressed: if (clickable) card.clicked()
    Keys.onSpacePressed: if (clickable) card.clicked()
    Behavior on color { ColorAnimation { duration: 90 } }

    ColumnLayout {
        id: inner
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: theme.sp(12)
        anchors.rightMargin: theme.sp(12)
        spacing: theme.sp(4)
    }
    FocusRing {}
    HoverHandler { id: hover; enabled: card.clickable; cursorShape: Qt.PointingHandCursor }
    TapHandler { enabled: card.clickable; onTapped: card.clicked() }
}
