import QtQuick
import ".."
import "."

// A borderless icon button: 28 (small 24), radius 6, a 16 symbol in text2,
// a fill on hover. `active` draws the symbol in the accent (a toggle that's on).
//     MacIconButton { icon: "copy"; toolTip: "Copy"; onClicked: backend.copyText(text) }
Item {
    id: root
    property string icon
    property bool small: false
    property bool active: false
    property string toolTip: ""
    property string shortcut: ""
    property color iconColor: active ? theme.accent : hover.hovered ? theme.text : theme.text2
    readonly property bool hovered: hover.hovered
    signal clicked()

    implicitWidth: small ? Mac.size.iconButtonSmall : Mac.size.iconButton
    implicitHeight: implicitWidth
    activeFocusOnTab: enabled
    opacity: enabled ? 1 : 0.4
    // an icon-only button: its tooltip is its name
    Accessible.role: Accessible.Button
    Accessible.ignored: typeof isMac !== "undefined" && !isMac   // Linux: not in the accessibility tree
    Accessible.name: toolTip
    Accessible.checkable: active
    Accessible.checked: active
    Accessible.focusable: true
    Accessible.onPressAction: if (enabled) clicked()
    Keys.onSpacePressed: root.clicked()

    Rectangle {
        anchors.fill: parent
        anchors.margins: -3
        radius: Mac.radius.row + 3
        color: "transparent"
        border.width: 3
        border.color: theme.focusRing
        visible: root.activeFocus
    }
    Rectangle {
        anchors.fill: parent
        radius: Mac.radius.row
        color: tap.pressed ? theme.fillPressed : hover.hovered && root.enabled ? theme.fillHover : "transparent"
    }
    IconGlyph {
        anchors.centerIn: parent
        name: root.icon
        size: root.small ? 14 : 16
        color: root.iconColor
    }
    HoverHandler { id: hover; enabled: root.enabled }
    TapHandler { id: tap; enabled: root.enabled; onTapped: root.clicked() }
    MacToolTip {
        visible: root.toolTip.length > 0 && hover.hovered
        text: root.toolTip
        shortcut: root.shortcut
    }
}
