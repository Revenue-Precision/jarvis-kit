import QtQuick
import QtQuick.Layouts

// A plain button in the theme's colors: filled with the accent for the one
// thing to do next, or quiet for the rest. An icon is optional.
Rectangle {
    id: root
    property string text
    property string icon
    property bool primary: true
    property bool small: false
    signal clicked()

    implicitWidth: content.implicitWidth + (small ? 20 : 28)
    implicitHeight: small ? 28 : 34
    Layout.preferredWidth: implicitWidth
    Layout.preferredHeight: implicitHeight
    radius: Math.min(8, Math.max(theme.radius, 4))
    opacity: enabled ? 1 : 0.55
    color: primary ? (hover.hovered && enabled ? Qt.lighter(theme.accent, 1.08) : theme.accent)
                   : (hover.hovered && enabled ? theme.selection : "transparent")
    border.color: primary ? "transparent" : theme.selection

    Row {
        id: content
        anchors.centerIn: parent
        spacing: 6
        IconGlyph {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.icon.length > 0
            name: root.icon
            size: root.small ? 13 : 15
            color: label.color
        }
        Text {
            id: label
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            color: root.primary ? theme.accentForeground : theme.strong
            font.family: theme.font || Qt.application.font.family; font.pixelSize: root.small ? 12 : 13
            font.weight: Font.DemiBold
        }
    }
    HoverHandler { id: hover; cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor }
    TapHandler { enabled: root.enabled; onTapped: root.clicked() }
}
