import QtQuick
import QtQuick.Layouts
import "mac"

// A row in a Jarvis view: a quiet box that lights up under the pointer when
// it does something on click. On a Mac (theme.mac): a card of the Mac look,
// radius 10, a hairline border that strengthens on hover, no fill change.
Rectangle {
    id: card
    readonly property bool mac: theme.mac === true
    property bool clickable: false
    default property alias content: inner.data
    signal clicked()

    Layout.fillWidth: true
    implicitHeight: inner.implicitHeight + (mac ? 28 : 24)
    radius: mac ? Mac.radius.card : theme.radius
    color: mac ? theme.surface : clickable && hover.hovered ? theme.selection : theme.surface
    border.color: mac ? (clickable && hover.hovered ? theme.borderStrong : theme.border)
                      : clickable && hover.hovered ? Qt.alpha(theme.accent, 0.5) : Qt.alpha(theme.selection, 0.9)

    ColumnLayout {
        id: inner
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: card.mac ? 16 : 14
        anchors.rightMargin: card.mac ? 16 : 12
        spacing: 4
    }
    HoverHandler { id: hover; enabled: card.clickable; cursorShape: card.mac ? Qt.ArrowCursor : Qt.PointingHandCursor }
    TapHandler { enabled: card.clickable; onTapped: card.clicked() }
}
