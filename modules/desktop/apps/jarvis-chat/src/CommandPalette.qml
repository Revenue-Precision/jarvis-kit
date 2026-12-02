import QtQuick
import QtQuick.Controls
import "mac"

// The command palette, ⌘K on a Mac (SPEC 4.11): one field that reaches every
// view, chat, Settings pane and window command. (A first version: the palette
// builder fills in agents, slash commands and match highlighting.)
//
// It talks to the window only through `shell` (Main.qml), whose functions are:
//   shell.showView(name)        "chat", "today", "work", "agents", "night", "usage",
//                               "commands", "controls", "connections", "guide"
//   shell.openChat(id)          a saved chat
//   shell.startNewChat()
//   shell.openSettings(tab)     "general", "controls", "connections", "commands", "guide"
//   shell.usePrompt(text)       text into the message box
//   shell.toggleSidebar()
//   shell.showShortcuts()
Popup {
    id: root
    property var shell
    property int selected: 0

    parent: Overlay.overlay
    width: Math.min(640, (parent ? parent.width : 640) - 48)
    x: parent ? Math.round((parent.width - width) / 2) : 0
    y: 150
    padding: 0
    modal: false
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    onOpened: { field.text = ""; field.forceActiveFocus(); selected = firstSelectable(0, 1) }

    enter: Transition {
        ParallelAnimation {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 150; easing.type: Easing.OutCubic }
            NumberAnimation { property: "scale"; from: Mac.motion.move > 0 ? 0.98 : 1; to: 1; duration: 150; easing.type: Easing.OutCubic }
        }
    }
    exit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: Mac.motion.exit } }

    background: Item {
        MacShadow { anchors.fill: parent; radius: Mac.radius.popover; shadow: Mac.shadow.palette }
        Rectangle {
            anchors.fill: parent
            radius: Mac.radius.popover
            color: theme.popover
            border.width: 0.5
            border.color: Mac.shadow.hairline
        }
    }

    // ---- what it can reach ----
    readonly property var goTo: [
        { title: qsTr("Chat"), icon: "bubble", run: () => shell.showView("chat"), show: true },
        { title: qsTr("Today"), icon: "sun", keys: "⌘1", run: () => shell.showView("today"), show: kit.available },
        { title: qsTr("Work"), icon: "work", keys: "⌘2", run: () => shell.showView("work"), show: kit.hasWork },
        { title: qsTr("Agents"), icon: "agents", keys: "⌘3", run: () => shell.showView("agents"), show: kit.available },
        { title: qsTr("Night"), icon: "moon", keys: "⌘4", run: () => shell.showView("night"), show: kit.hasNight },
        { title: qsTr("Usage"), icon: "chart", keys: "⌘5", run: () => shell.showView("usage"), show: kit.available },
        { title: qsTr("Commands"), subtitle: qsTr("Slash commands, skills and things to ask"), icon: "slash",
          run: () => shell.showView("commands"), show: true },
        { title: qsTr("Controls"), subtitle: qsTr("Voice, wake word, gestures, HUD, nudges"), icon: "sliders",
          run: () => shell.showView("controls"), show: kit.available },
        { title: qsTr("Connections"), subtitle: qsTr("Gmail, Calendar, GitHub, Vercel, the Hub"), icon: "plug",
          run: () => shell.showView("connections"), show: true },
        { title: qsTr("Jarvis Guide"), subtitle: qsTr("How to use Jarvis"), icon: "book", run: () => shell.showView("guide"), show: true },
    ]
    readonly property var actions: [
        { title: qsTr("New Chat"), icon: "compose", keys: "⌘N", run: () => shell.startNewChat(), show: !backend.busy },
        { title: qsTr("Show or Hide the Sidebar"), icon: "sidebar", keys: "⌃⌘S", run: () => shell.toggleSidebar(), show: true },
        { title: qsTr("Keyboard Shortcuts"), icon: "keyboard", keys: "⌘/", run: () => shell.showShortcuts(), show: true },
    ]
    readonly property var settingsPanes: [
        { title: qsTr("Settings"), subtitle: qsTr("General"), icon: "gear", keys: "⌘,", run: () => shell.openSettings("general"), show: true },
        { title: qsTr("Controls Settings"), icon: "sliders", run: () => shell.openSettings("controls"), show: kit.available },
        { title: qsTr("Connections Settings"), icon: "plug", run: () => shell.openSettings("connections"), show: true },
    ]

    function matches(item, q) {
        if (!q) return true
        const t = (item.title + " " + (item.subtitle || "")).toLowerCase()
        return q.split(/\s+/).every(w => t.indexOf(w) >= 0)
    }
    readonly property var rows: {
        const q = field.text.trim().toLowerCase()
        const out = []
        function group(name, items) {
            const shown = items.filter(i => i.show !== false && matches(i, q))
            if (shown.length === 0) return
            out.push({ header: name })
            for (const i of shown) out.push(i)
        }
        group(qsTr("Go to"), goTo)
        group(qsTr("Commands"), actions)
        const chats = backend.conversations
            .filter(c => !q || (c.title || "").toLowerCase().indexOf(q) >= 0)
            .slice(0, q ? 8 : 5)
            .map(c => ({ title: c.title || qsTr("Untitled chat"), icon: "bubble", run: () => shell.openChat(c.id) }))
        group(qsTr("Chats"), chats)
        group(qsTr("Settings"), settingsPanes)
        return out
    }
    onRowsChanged: selected = firstSelectable(0, 1)

    function firstSelectable(from, step) {
        for (let i = from; i >= 0 && i < rows.length; i += step)
            if (!rows[i].header) return i
        return -1
    }
    function move(step) {
        const next = firstSelectable(selected + step, step)
        if (next >= 0) { selected = next; list.positionViewAtIndex(next, ListView.Contain) }
    }
    function activate(index) {
        const row = rows[index]
        if (!row || row.header) return
        close()
        row.run()
    }

    contentItem: Column {
        // the field
        Item {
            width: parent.width
            height: 52
            IconGlyph {
                id: magnifier
                x: 18
                anchors.verticalCenter: parent.verticalCenter
                name: "search"
                size: 18
                color: theme.text2
            }
            TextInput {
                id: field
                anchors.left: magnifier.right
                anchors.leftMargin: 12
                anchors.right: parent.right
                anchors.rightMargin: 18
                anchors.verticalCenter: parent.verticalCenter
                color: theme.text
                font: Mac.font.paletteInput
                selectionColor: theme.accentSubtle
                selectedTextColor: theme.text
                clip: true
                Keys.onUpPressed: root.move(-1)
                Keys.onDownPressed: root.move(1)
                Keys.onReturnPressed: root.activate(root.selected)
                Keys.onEnterPressed: root.activate(root.selected)
                Text {
                    anchors.fill: parent
                    verticalAlignment: Text.AlignVCenter
                    visible: field.text.length === 0
                    text: qsTr("Search or type a command")
                    color: theme.text3
                    font: Mac.font.paletteInput
                }
            }
        }
        Rectangle { width: parent.width; height: 1; color: theme.separator }

        ListView {
            id: list
            width: parent.width
            height: Math.min(contentHeight + 12, 360)
            topMargin: 6
            bottomMargin: 6
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.rows
            delegate: Item {
                id: entry
                required property var modelData
                required property int index
                readonly property bool isHeader: !!modelData.header
                readonly property bool lit: index === root.selected
                width: list.width
                height: isHeader ? 26 : 36
                Text {
                    visible: entry.isHeader
                    x: 20
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 6
                    text: entry.modelData.header || ""
                    color: theme.text2
                    font: Mac.font.sectionLabel
                }
                Rectangle {
                    visible: !entry.isHeader && entry.lit
                    x: 8
                    width: parent.width - 16
                    height: parent.height
                    radius: Mac.radius.row
                    color: theme.accent
                }
                IconGlyph {
                    id: rowIcon
                    visible: !entry.isHeader
                    x: 20
                    anchors.verticalCenter: parent.verticalCenter
                    name: entry.modelData.icon || "doc"
                    size: 16
                    color: entry.lit ? theme.onAccent : theme.text2
                }
                // the title, then its subtitle in callout text2 on the same line
                Text {
                    id: rowTitle
                    visible: !entry.isHeader
                    anchors.left: rowIcon.right
                    anchors.leftMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, keys.x - x - 10)
                    text: entry.modelData.title || ""
                    color: entry.lit ? theme.onAccent : theme.text
                    font: Mac.font.body
                    elide: Text.ElideRight
                }
                Text {
                    visible: !entry.isHeader && !!entry.modelData.subtitle
                    anchors.left: rowTitle.right
                    anchors.leftMargin: 8
                    anchors.right: keys.left
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: entry.modelData.subtitle || ""
                    color: entry.lit ? Qt.alpha(theme.onAccent, 0.8) : theme.text2
                    font: Mac.font.callout
                    elide: Text.ElideRight
                }
                Text {
                    id: keys
                    visible: !entry.isHeader
                    anchors.right: parent.right
                    anchors.rightMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    text: entry.modelData.keys || ""
                    color: entry.lit ? Qt.alpha(theme.onAccent, 0.8) : theme.text2
                    font: Mac.font.callout
                }
                HoverHandler { enabled: !entry.isHeader; onHoveredChanged: if (hovered) root.selected = entry.index }
                TapHandler { enabled: !entry.isHeader; onTapped: root.activate(entry.index) }
            }
            Text {
                anchors.centerIn: parent
                visible: root.rows.length === 0
                text: qsTr("No results")
                color: theme.text2
                font: Mac.font.body
            }
        }

        // the footer: keycaps live here only
        Rectangle { width: parent.width; height: 1; color: theme.separator }
        Item {
            width: parent.width
            height: 32
            Row {
                x: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                MacKeycap { text: "↑"; small: true }
                MacKeycap { text: "↓"; small: true }
                Text { text: qsTr("Choose"); color: theme.text2; font: Mac.font.callout; anchors.verticalCenter: parent.verticalCenter }
                Item { width: 8; height: 1 }
                MacKeycap { text: "↩"; small: true }
                Text { text: qsTr("Open"); color: theme.text2; font: Mac.font.callout; anchors.verticalCenter: parent.verticalCenter }
            }
            Row {
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                MacKeycap { text: "esc"; small: true }
                Text { text: qsTr("Close"); color: theme.text2; font: Mac.font.callout; anchors.verticalCenter: parent.verticalCenter }
            }
        }
    }
}
