import QtQuick
import ".."
import "."

// A Mac pop-up button: 24 tall with the accent chevron box (Language,
// Density). `plain` makes it borderless text with a grey chevron, as for
// "Default · High ⌄" and "Tue 1 Dec ⌄".
//   model: a list of strings, or of objects with `text` (and anything else)
//     MacPopUpButton { model: ["English", "Português"]; currentIndex: 0; onActivated: (i) => ... }
// An object with `separator: true` is a line between items.
Item {
    id: root
    property var model: []
    property int currentIndex: 0
    property bool plain: false
    // shown instead of the current item's text (a plain pop-up's own label)
    property string displayText: ""
    property int menuWidth: 0
    readonly property string currentText: displayText.length > 0 ? displayText : textAt(currentIndex)
    signal activated(int index)

    function textAt(i) {
        const it = model && i >= 0 && i < model.length ? model[i] : undefined
        return it === undefined ? "" : typeof it === "string" ? it : (it.text || "")
    }
    function popup() {
        const items = []
        for (let i = 0; i < model.length; ++i)
            items.push(model[i] && model[i].separator ? { separator: true } : { text: textAt(i), checked: i === currentIndex })
        menu.model = items
        menu.minimumWidth = Math.max(root.menuWidth, root.width + 10)
        menu.popupAt(root, -5, root.plain ? root.height + 4 : -5 - 22 * Math.max(0, currentIndex))
    }

    implicitHeight: Mac.size.popUp
    implicitWidth: row.implicitWidth + (plain ? 12 : 16)
    activeFocusOnTab: enabled
    opacity: enabled ? 1 : 0.4
    Accessible.role: Accessible.ComboBox
    Accessible.ignored: typeof isMac !== "undefined" && !isMac   // Linux: not in the accessibility tree
    Accessible.name: currentText
    Accessible.focusable: true
    Accessible.onPressAction: if (enabled) popup()
    Keys.onSpacePressed: popup()
    Keys.onDownPressed: popup()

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
        visible: !root.plain && !theme.dark
        anchors.fill: bg
        anchors.topMargin: 0.5
        anchors.bottomMargin: -0.5
        radius: bg.radius
        color: Mac.shadow.control.color
    }
    Rectangle {
        id: bg
        anchors.fill: parent
        radius: Mac.radius.row
        color: root.plain ? (hover.hovered ? theme.fillHover : "transparent")
             : theme.dark ? Qt.rgba(1, 1, 1, 0.10) : theme.surface
        border.width: !root.plain && !theme.dark ? 1 : 0
        border.color: theme.borderStrong
    }
    Row {
        id: row
        anchors.left: parent.left
        anchors.leftMargin: root.plain ? 6 : 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.plain ? 4 : 8
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.currentText
            color: theme.text
            font: Mac.font.body
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            radius: 4
            color: root.plain ? "transparent" : theme.accent
            IconGlyph {
                anchors.centerIn: parent
                name: root.plain ? "chevD" : "updown"
                size: root.plain ? 10 : 12
                lineWidth: root.plain ? 2.5 : 2.6
                color: root.plain ? theme.text2 : theme.onAccent
            }
        }
    }
    HoverHandler { id: hover; enabled: root.enabled }
    TapHandler { enabled: root.enabled; onTapped: root.popup() }

    MacMenu {
        id: menu
        onTriggered: (index) => { root.currentIndex = index; root.activated(index) }
    }
}
