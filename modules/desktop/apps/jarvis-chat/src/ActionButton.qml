import QtQuick
import QtQuick.Layouts
import "mac"

// A button: filled with the accent for the one thing to do next, or a quiet
// outlined one for the rest. An icon is optional. On a Mac (theme.mac) it is a
// Mac push button: primary on the accent, the rest the bordered secondary, 28
// tall (small 24), no bold (SPEC 2.3).
Rectangle {
    id: root
    readonly property bool mac: theme.mac === true
    property string text
    property string icon
    property bool primary: true
    property bool small: false
    // A primary button's fill and text: the accent, or e.g. danger for Delete.
    property color fill: theme.accent
    property color fillText: theme.accentForeground
    signal clicked()

    implicitWidth: content.implicitWidth + (mac ? (small ? 20 : 24) : small ? theme.sp(16) : theme.sp(20))
    implicitHeight: mac ? (small ? Mac.size.buttonSmall : Mac.size.button) : small ? theme.controlHeightSm : theme.controlHeight
    Layout.preferredWidth: implicitWidth
    Layout.preferredHeight: implicitHeight
    radius: mac ? (small ? Mac.radius.row : Mac.radius.button) : theme.radiusSm + 1
    opacity: enabled ? 1 : mac ? 0.4 : 0.5
    color: mac ? (primary ? root.fill : theme.dark ? Qt.rgba(1, 1, 1, 0.10) : theme.surface)
         : primary ? (hover.hovered && enabled ? Qt.lighter(fill, theme.dark ? 1.08 : 1.1) : fill)
                   : (hover.hovered && enabled ? theme.hover : "transparent")
    border.width: mac && (primary || theme.dark) ? 0 : 1
    border.color: mac ? theme.borderStrong : primary ? "transparent" : hover.hovered && enabled ? theme.borderStrong : theme.border
    activeFocusOnTab: enabled && visible
    Keys.onReturnPressed: if (enabled) root.clicked()
    Keys.onSpacePressed: if (enabled) root.clicked()
    scale: !mac && tap.pressed ? 0.98 : 1
    Behavior on scale { NumberAnimation { duration: 70 } }
    Behavior on color { enabled: !root.mac; ColorAnimation { duration: 90 } }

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
        spacing: theme.sp(4)
        IconGlyph {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.icon.length > 0
            name: root.icon
            size: root.small ? 12 : 13
            color: root.primary ? label.color : theme.muted
        }
        Text {
            id: label
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            color: root.primary ? root.fillText : root.mac ? theme.text : theme.strong
            font.pixelSize: root.mac ? (root.small ? 12 : 13) : root.small ? theme.textSm : theme.textMd
            font.weight: root.mac ? (root.primary ? Font.Medium : Font.Normal) : Font.Medium
        }
    }
    FocusRing {}
    HoverHandler { id: hover; cursorShape: root.enabled && !root.mac ? Qt.PointingHandCursor : Qt.ArrowCursor }
    TapHandler { id: tap; enabled: root.enabled; onTapped: root.clicked() }
}
