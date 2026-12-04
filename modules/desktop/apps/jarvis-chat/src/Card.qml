import QtQuick
import QtQuick.Layouts
import "mac"

// A row in a Jarvis view: one step up from the canvas, with a hairline edge.
// When it does something on click it lifts a little more under the pointer.
// On a Mac (theme.mac): a card of the Mac look, radius 10, a hairline border
// that strengthens on hover, no fill change.
Rectangle {
    id: card
    readonly property bool mac: theme.mac === true
    property bool clickable: false
    default property alias content: inner.data
    signal clicked()

    Layout.fillWidth: true
    implicitHeight: inner.implicitHeight + (mac ? 28 : theme.sp(20))
    radius: mac ? Mac.radius.card : theme.radiusLg
    color: mac ? theme.surface : clickable && hover.hovered ? theme.surface2 : theme.surface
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
        anchors.leftMargin: card.mac ? 16 : theme.sp(12)
        anchors.rightMargin: card.mac ? 16 : theme.sp(12)
        spacing: theme.sp(4)
    }
    FocusRing {}
    HoverHandler { id: hover; enabled: card.clickable; cursorShape: card.mac ? Qt.ArrowCursor : Qt.PointingHandCursor }
    TapHandler { enabled: card.clickable; onTapped: card.clicked() }
}
