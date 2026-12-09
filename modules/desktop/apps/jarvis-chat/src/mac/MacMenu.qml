import QtQuick
import QtQuick.Controls
import ".."
import "."

// A Mac menu (pop-up button menus, ⋯ menus, right-click menus): a popover
// with 22 pt rows, the hovered row in the accent, shortcuts on the right.
//   model: [{ text, shortcut, checked, enabled, separator, destructive, value }]
//     MacMenu {
//         id: menu
//         model: [{ text: "Rename…" }, { separator: true }, { text: "Delete…", destructive: true }]
//         onTriggered: (index, item) => ...
//     }
//     ... onClicked: menu.popupBelow(button)        // or menu.popupAt(item, x, y)
Popup {
    id: root
    property var model: []
    property int minimumWidth: 160
    property int highlighted: -1
    signal triggered(int index, var item)

    function popupBelow(item) { popupAt(item, 0, item.height + 4) }
    function popupAt(item, px, py) {
        parent = item
        x = px
        y = py
        highlighted = -1
        open()
    }

    padding: 5
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    implicitWidth: Math.max(minimumWidth, column.implicitWidth + 2 * padding)
    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Mac.motion.fast } }
    exit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: Mac.motion.exit } }

    background: Item {
        MacShadow { anchors.fill: parent; radius: 8; shadow: Mac.shadow.popover }
        Rectangle {
            anchors.fill: parent
            radius: 8
            color: theme.popover
            border.width: 0.5
            border.color: Mac.shadow.hairline
        }
    }

    function move(step) {
        const n = root.model.length
        for (let i = 1; i <= n; ++i) {
            const k = ((root.highlighted < 0 ? (step > 0 ? -1 : 0) : root.highlighted) + step * i + n) % n
            const it = root.model[k]
            if (!it.separator && it.enabled !== false) { root.highlighted = k; return }
        }
    }
    function activate(index) {
        const it = root.model[index]
        if (!it || it.separator || it.enabled === false) return
        root.close()
        root.triggered(index, it)
    }

    contentItem: Column {
        id: column
        focus: true
        Accessible.role: Accessible.PopupMenu
        Accessible.ignored: typeof isMac !== "undefined" && !isMac   // Linux: not in the accessibility tree
        Keys.onUpPressed: root.move(-1)
        Keys.onDownPressed: root.move(1)
        Keys.onReturnPressed: root.activate(root.highlighted)
        Keys.onEnterPressed: root.activate(root.highlighted)
        Repeater {
            model: root.model
            Item {
                id: entry
                required property var modelData
                required property int index
                readonly property bool lit: root.highlighted === index && !modelData.separator && modelData.enabled !== false
                // Windows writes a shortcut out (Ctrl+R), so the row makes room for it.
                readonly property real keysRoom: Mac.windows && shortcutLabel.visible ? shortcutLabel.implicitWidth + 34 : 40
                width: Math.max(column.width, rowContent.implicitWidth + keysRoom)
                implicitWidth: modelData.separator ? 0 : rowContent.implicitWidth + keysRoom
                height: modelData.separator ? 11 : 22
                Accessible.role: modelData.separator ? Accessible.Separator : Accessible.MenuItem
                Accessible.ignored: typeof isMac !== "undefined" && !isMac   // Linux: not in the accessibility tree
                Accessible.name: modelData.separator ? "" : (modelData.text || "")
                Accessible.description: Mac.keys(modelData.shortcut || "")
                Accessible.checkable: modelData.checked !== undefined
                Accessible.checked: !!modelData.checked
                Accessible.selected: lit
                Accessible.onPressAction: root.activate(index)

                Rectangle {
                    visible: !!entry.modelData.separator
                    anchors.verticalCenter: parent.verticalCenter
                    x: 9
                    width: parent.width - 18
                    height: 1
                    color: theme.separator
                }
                Rectangle {
                    visible: entry.lit
                    anchors.fill: parent
                    radius: 4
                    color: theme.accent
                }
                Row {
                    id: rowContent
                    visible: !entry.modelData.separator
                    x: 8
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6
                    opacity: entry.modelData.enabled === false ? 0.4 : 1
                    IconGlyph {
                        anchors.verticalCenter: parent.verticalCenter
                        name: "check"
                        size: 12
                        lineWidth: 2.4
                        opacity: entry.modelData.checked ? 1 : 0
                        color: entry.lit ? theme.onAccent : theme.text
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: entry.modelData.text || ""
                        color: entry.lit ? theme.onAccent : entry.modelData.destructive ? theme.dangerText : theme.text
                        font: Mac.font.body
                    }
                }
                Text {
                    id: shortcutLabel
                    visible: !!entry.modelData.shortcut && !entry.modelData.separator
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: Mac.keys(entry.modelData.shortcut || "")
                    color: entry.lit ? theme.onAccent : theme.text2
                    font: Mac.font.body
                }
                HoverHandler {
                    onHoveredChanged: if (hovered) root.highlighted = entry.index
                }
                TapHandler { onTapped: root.activate(entry.index) }
            }
        }
    }
}
