import QtQuick
import QtQuick.Layouts

// A button: filled with the accent for the one thing to do next, or a quiet
// outlined one for the rest. An icon is optional.
Rectangle {
    id: root
    property string text
    property string icon
    property bool primary: true
    property bool small: false
    // A primary button's fill and text: the accent, or e.g. danger for Delete.
    property color fill: theme.accent
    property color fillText: theme.accentForeground
    signal clicked()

    implicitWidth: content.implicitWidth + (small ? theme.sp(16) : theme.sp(20))
    implicitHeight: small ? theme.controlHeightSm : theme.controlHeight
    Layout.preferredWidth: implicitWidth
    Layout.preferredHeight: implicitHeight
    radius: theme.radiusSm + 1
    opacity: enabled ? 1 : 0.5
    color: primary ? (hover.hovered && enabled ? Qt.lighter(fill, theme.dark ? 1.08 : 1.1) : fill)
                   : (hover.hovered && enabled ? theme.hover : "transparent")
    border.color: primary ? "transparent" : hover.hovered && enabled ? theme.borderStrong : theme.border
    activeFocusOnTab: enabled && visible
    Keys.onReturnPressed: if (enabled) root.clicked()
    Keys.onSpacePressed: if (enabled) root.clicked()
    scale: tap.pressed ? 0.98 : 1
    Behavior on scale { NumberAnimation { duration: 70 } }
    Behavior on color { ColorAnimation { duration: 90 } }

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
            color: root.primary ? root.fillText : theme.strong
            font.pixelSize: root.small ? theme.textSm : theme.textMd
            font.weight: Font.Medium
        }
    }
    FocusRing {}
    HoverHandler { id: hover; cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor }
    TapHandler { id: tap; enabled: root.enabled; onTapped: root.clicked() }
}
