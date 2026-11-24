import QtQuick
import QtQuick.Layouts

// A row in a Jarvis view: a quiet box that lights up under the pointer when
// it does something on click.
Rectangle {
    id: card
    property bool clickable: false
    default property alias content: inner.data
    signal clicked()

    Layout.fillWidth: true
    implicitHeight: inner.implicitHeight + 24
    radius: theme.radius
    color: clickable && hover.hovered ? theme.selection : theme.surface
    border.color: clickable && hover.hovered ? Qt.alpha(theme.accent, 0.5) : Qt.alpha(theme.selection, 0.9)

    ColumnLayout {
        id: inner
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 14
        anchors.rightMargin: 12
        spacing: 4
    }
    HoverHandler { id: hover; enabled: card.clickable; cursorShape: Qt.PointingHandCursor }
    TapHandler { enabled: card.clickable; onTapped: card.clicked() }
}
