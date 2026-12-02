import QtQuick
import ".."
import "."

// A toolbar item (SPEC 2.3): borderless, 28 tall, radius 6, a fill on hover; a
// 16 symbol in text2, an optional 13 label in text, an optional count in
// text2 and a chevron when it opens a menu. Main actions get symbol + label;
// the rest are symbol only with a tooltip that names them and gives the key.
//     MacToolbarButton { icon: "retry"; text: "Where Was I?"; onClicked: kit.whereWasI() }
//     MacToolbarButton { icon: "eye"; toolTip: "Look at This Window"; shortcut: "⌃⌥L"; onClicked: kit.look() }
//     MacToolbarButton { icon: "timer"; text: "Focus"; menu: true; onClicked: focusMenu.popupBelow(this) }
Item {
    id: root
    property string icon: ""
    property string text: ""
    property string count: ""        // "4": a plain grey count after the label
    property bool menu: false        // a chevron: it opens a menu
    property bool active: false      // the symbol in the accent (an open inspector)
    property string toolTip: ""
    property string shortcut: ""
    readonly property bool hovered: hover.hovered
    signal clicked()

    implicitHeight: Mac.size.toolbarItem
    implicitWidth: text.length > 0 || menu ? row.implicitWidth + 16 : Mac.size.toolbarItem
    activeFocusOnTab: enabled
    opacity: enabled ? 1 : 0.4
    Accessible.role: menu ? Accessible.ButtonMenu : Accessible.Button
    Accessible.ignored: typeof isMac !== "undefined" && !isMac   // Linux: not in the accessibility tree
    Accessible.name: text.length > 0 ? (count.length > 0 ? text + " " + count : text) : toolTip
    Accessible.description: text.length > 0 && toolTip !== text ? toolTip : ""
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
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 5
        IconGlyph {
            visible: root.icon.length > 0
            anchors.verticalCenter: parent.verticalCenter
            name: root.icon
            size: 16
            color: root.active ? theme.accent : theme.text2
        }
        Text {
            visible: root.text.length > 0
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            color: theme.text
            font: Mac.font.body
        }
        Text {
            visible: root.count.length > 0
            anchors.verticalCenter: parent.verticalCenter
            text: root.count
            color: theme.text2
            font: Mac.font.body
        }
        IconGlyph {
            visible: root.menu
            anchors.verticalCenter: parent.verticalCenter
            name: "chevD"
            size: 10
            lineWidth: 2.5
            color: theme.text2
        }
    }
    HoverHandler { id: hover; enabled: root.enabled }
    TapHandler { id: tap; enabled: root.enabled; onTapped: root.clicked() }
    MacToolTip {
        visible: hover.hovered && (root.toolTip.length > 0 || (root.text.length === 0 && root.shortcut.length > 0))
        text: root.toolTip.length > 0 ? root.toolTip : root.text
        shortcut: root.shortcut
    }
}
