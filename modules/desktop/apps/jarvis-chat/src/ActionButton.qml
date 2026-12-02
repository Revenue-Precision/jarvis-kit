import QtQuick
import QtQuick.Layouts
import "mac"

// A plain button in the theme's colors: filled with the accent for the one
// thing to do next, or quiet for the rest. An icon is optional. On a Mac
// (theme.mac) it is a Mac push button: primary on the accent, the rest the
// bordered secondary, 28 tall (small 24), no bold (SPEC 2.3).
Rectangle {
    id: root
    readonly property bool mac: theme.mac === true
    property string text
    property string icon
    property bool primary: true
    property bool small: false
    signal clicked()

    implicitWidth: content.implicitWidth + (mac ? (small ? 20 : 24) : small ? 20 : 28)
    implicitHeight: mac ? (small ? Mac.size.buttonSmall : Mac.size.button) : small ? 28 : 34
    Layout.preferredWidth: implicitWidth
    Layout.preferredHeight: implicitHeight
    radius: mac ? (small ? Mac.radius.row : Mac.radius.button) : Math.min(8, Math.max(theme.radius, 4))
    opacity: enabled ? 1 : mac ? 0.4 : 0.55
    color: mac ? (primary ? theme.accent : theme.dark ? Qt.rgba(1, 1, 1, 0.10) : theme.surface)
         : primary ? (hover.hovered && enabled ? Qt.lighter(theme.accent, 1.08) : theme.accent)
                   : (hover.hovered && enabled ? theme.selection : "transparent")
    border.width: mac && (primary || theme.dark) ? 0 : 1
    border.color: mac ? theme.borderStrong : primary ? "transparent" : theme.selection

    // The Mac hover and press fill.
    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        visible: root.mac && root.enabled && hover.hovered
        color: root.primary ? Qt.rgba(0, 0, 0, 0.08) : theme.fillHover
    }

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
            color: root.mac ? (root.primary ? theme.onAccent : theme.text) : root.primary ? theme.accentForeground : theme.strong
            font.family: root.mac ? Qt.application.font.family : theme.font || Qt.application.font.family; font.pixelSize: root.small ? 12 : 13
            font.weight: root.mac ? (root.primary ? Font.Medium : Font.Normal) : Font.DemiBold
        }
    }
    HoverHandler { id: hover; cursorShape: root.enabled && !root.mac ? Qt.PointingHandCursor : Qt.ArrowCursor }
    TapHandler { enabled: root.enabled; onTapped: root.clicked() }
}
