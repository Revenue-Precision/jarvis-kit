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
    // Kept inside the window: a menu that would run off an edge flips to the other side
    // of its button, and one taller than the window gets shorter and scrolls.
    margins: 8
    implicitWidth: Math.max(minimumWidth, column.implicitWidth + 2 * padding)
    implicitHeight: column.implicitHeight + 2 * padding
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
            if (!it.separator && !it.header && it.enabled !== false) { root.highlighted = k; return }
        }
    }
    // The highlighted row stays in view when the arrow keys move past the visible part.
    onHighlightedChanged: {
        if (highlighted < 0) return
        let top = 0
        for (let i = 0; i < highlighted; ++i) top += rowHeight(model[i])
        const h = rowHeight(model[highlighted])
        if (top < flick.contentY) flick.contentY = top
        else if (top + h > flick.contentY + flick.height) flick.contentY = top + h - flick.height
    }
    // A heading row ({ header: true, text }) names the rows under it and can't be picked.
    function rowHeight(it) { return it.separator ? Mac.size.menuSeparator : it.header ? Mac.size.menuHeader : Mac.size.menuRow }
    function activate(index) {
        const it = root.model[index]
        if (!it || it.separator || it.header || it.enabled === false) return
        root.close()
        root.triggered(index, it)
    }

    contentItem: Flickable {
        id: flick
        focus: true
        clip: true
        implicitWidth: column.implicitWidth
        implicitHeight: column.implicitHeight
        contentWidth: width
        contentHeight: column.implicitHeight
        interactive: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: flick.interactive ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff }
        Keys.forwardTo: [column]
    Column {
        id: column
        width: flick.width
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
                readonly property bool lit: root.highlighted === index && !modelData.separator && !modelData.header && modelData.enabled !== false
                width: Math.max(column.width, implicitWidth)
                implicitWidth: modelData.separator ? 0 : rowContent.implicitWidth + 40 + (shortcutText.visible ? shortcutText.implicitWidth + 16 : 0)
                height: root.rowHeight(modelData)
                Accessible.role: modelData.separator ? Accessible.Separator : modelData.header ? Accessible.StaticText : Accessible.MenuItem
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
                    opacity: entry.modelData.enabled === false && !entry.modelData.header ? 0.4 : 1
                    IconGlyph {
                        visible: !entry.modelData.header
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
                        color: entry.lit ? theme.onAccent : entry.modelData.header ? theme.text2
                             : entry.modelData.destructive ? theme.dangerText : theme.text
                        font: entry.modelData.header ? Mac.font.sectionLabel : Mac.font.body
                    }
                }
                Text {
                    id: shortcutText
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
}
