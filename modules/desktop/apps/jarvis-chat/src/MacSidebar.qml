import QtQuick
import QtQuick.Controls
import "mac"

// The Mac window's one sidebar (SPEC 4.1), in place of the rail and the chat
// list: New Chat, the Jarvis views with their counts, the chats grouped by
// date, and a quiet status line with the Settings gear. Linux keeps KitRail
// and ConversationSidebar.
Rectangle {
    id: root
    // "chat" or the view on screen; the selected row follows it.
    property string current: "chat"
    // The window's top band when the title bar is unified (the traffic lights
    // sit in it); 12 under a standard title bar.
    property int topInset: Mac.size.toolbar
    property bool windowActive: true
    signal viewChosen(string view)
    signal chatChosen(string id)
    signal newChatRequested()
    signal settingsRequested()

    // The search field is in the list's header (the list makes the header; null until it has).
    readonly property var filterField: flick.headerItem ? flick.headerItem.filter : null
    readonly property bool filtering: filterField !== null && filterField.visible
    function showFilter() {
        if (!filterField) return
        filterField.visible = true
        filterField.forceActiveFocus()
        filterField.selectAll()
    }
    // Renderer only (Main.renderConfirmDelete, for the harness's pictures and the tests): the delete sheet for the first chat.
    function askDeleteFirst() {
        const first = root.chats[0]
        if (first) confirmDelete.ask(first.id, first.title)
    }
    function closeOverlays() { confirmDelete.close(); chatMenu.close() }
    function hideFilter() {
        if (filterField) {
            filterField.clear()
            filterField.visible = false
        }
        backend.searchQuery = ""
    }

    color: theme.sidebar
    Accessible.role: Accessible.Pane
    Accessible.name: qsTr("Sidebar")

    // The views (Controls, Connections, Commands and Guide live in Settings,
    // the palette and Help on a Mac).
    readonly property var views: [
        { id: "today", icon: "sun", label: qsTr("Today"), show: kit.available },
        { id: "work", icon: "work", label: qsTr("Work"), show: kit.hasWork, count: kit.prs.length },
        { id: "agents", icon: "agents", label: qsTr("Agents"), show: kit.available, badge: kit.status.agents || 0 },
        { id: "night", icon: "moon", label: qsTr("Night"), show: kit.hasNight, count: kit.night.length },
        { id: "usage", icon: "chart", label: qsTr("Usage"), show: kit.available },
    ]

    // The chats in date groups: today's right under "Chats", then Yesterday,
    // Previous 7 Days and Older.
    function dayGroup(updated) {
        const now = new Date()
        const startOfToday = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime()
        const day = 24 * 3600 * 1000
        if (updated >= startOfToday) return 0
        if (updated >= startOfToday - day) return 1
        if (updated >= startOfToday - 7 * day) return 2
        return 3
    }
    readonly property var groupNames: ["", qsTr("Yesterday"), qsTr("Previous 7 Days"), qsTr("Older")]
    // The chats, read once each time the list changes (reading it asks the store again).
    readonly property var chats: backend.conversations
    // What the list shows, top to bottom. Each row has every key (`shown` is a ListModel).
    readonly property var rows: {
        const list = root.chats
        const out = []
        let last = -1
        function row(kind, key, title, chat) {
            return { kind: kind, key: key, chatId: chat ? chat.id : "", title: title,
                     running: !!(chat && chat.running), unread: !!(chat && chat.unread) }
        }
        // the unsent draft, once there are chats to put it above (with none, only
        // "Your chats show up here." shows)
        if (root.current === "chat" && backend.currentId.length === 0 && !root.filtering && list.length > 0)
            out.push(row("draft", "draft", ""))
        for (let i = 0; i < list.length; ++i) {
            const g = root.filtering ? 0 : dayGroup(list[i].updated || 0)
            if (g !== last && g > 0) out.push(row("group", "group:" + g, root.groupNames[g]))
            last = g
            out.push(row("chat", "chat:" + list[i].id, list[i].title || "", list[i]))
        }
        return out
    }
    // The rows on screen follow `rows` one change at a time: a row comes, goes, moves or
    // takes a new title. The others stay as they are, so opening a chat, starting a new one
    // or a reply arriving never rebuilds the list under the pointer (a row being clicked is
    // still there when the button comes up), however many chats there are.
    ListModel { id: shown }
    // What `shown` holds, row for row, as plain objects (cheaper to look through than the model).
    property var shownRows: []
    onRowsChanged: followRows()
    function followRows() {
        const want = root.rows, have = root.shownRows
        for (let i = 0; i < want.length; ++i) {
            const w = want[i]
            if (i < have.length && have[i].key === w.key) {
                const h = have[i]
                if (h.title !== w.title) shown.setProperty(i, "title", w.title)
                if (h.running !== w.running) shown.setProperty(i, "running", w.running)
                if (h.unread !== w.unread) shown.setProperty(i, "unread", w.unread)
                have[i] = w
                continue
            }
            let at = -1
            for (let j = i + 1; j < have.length && at < 0; ++j)
                if (have[j].key === w.key) at = j
            if (at < 0) {
                shown.insert(i, w)
                have.splice(i, 0, w)
            } else {
                shown.move(at, i, 1)
                have.splice(i, 0, have.splice(at, 1)[0])
                --i   // now in place: compare its title and marks
            }
        }
        if (have.length > want.length) {
            shown.remove(want.length, have.length - want.length)
            have.length = want.length
        }
    }

    // The counts come in without visiting the views first.
    Component.onCompleted: {
        followRows()
        if (kit.available) kit.refresh()
        if (kit.hasWork) kit.loadWork()
        if (kit.hasNight) kit.loadNight()
    }
    Timer {
        interval: 15000
        repeat: true
        running: kit.available && root.visible
        onTriggered: kit.refresh()
    }

    // the hairline on the content side
    Rectangle {
        anchors.right: parent.right
        width: 1
        height: parent.height
        color: theme.separator
    }

    // The chats are a list view: only the rows in view, and a few either side, exist, so the
    // window is as light with a thousand chats as with ten (every row used to be made at
    // start-up, and anything that walks the window's items walked them all). New Chat, the
    // views and the "Chats" label are the list's header and scroll with it, as before.
    ListView {
        id: flick
        anchors.top: parent.top
        anchors.topMargin: root.topInset
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.rightMargin: 1
        anchors.bottom: footer.top
        bottomMargin: 8
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        currentIndex: -1
        highlightFollowsCurrentItem: false
        keyNavigationEnabled: false
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 7 }
        model: shown

        header: Item {
            width: flick.width
            height: column.implicitHeight
            property alias filter: filter
            Column {
                id: column
                x: 10
                width: parent.width - 20

                MacSidebarRow {
                    width: parent.width
                    icon: "compose"
                    text: qsTr("New Chat")
                    shortcut: "⌘N"
                    windowActive: root.windowActive
                    onClicked: root.newChatRequested()
                }
                Repeater {
                    model: root.views.filter(v => v.show)
                    MacSidebarRow {
                        required property var modelData
                        width: column.width
                        icon: modelData.icon
                        text: modelData.label
                        selected: root.current === modelData.id
                        count: modelData.count || 0
                        badge: modelData.badge || 0
                        windowActive: root.windowActive
                        onClicked: root.viewChosen(modelData.id)
                    }
                }

                // "Chats"
                Item {
                    width: parent.width
                    height: 40
                    Text {
                        x: 10
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 7
                        text: qsTr("Chats")
                        color: theme.text2
                        font: Mac.font.sectionLabel
                    }
                }
                MacSearchField {
                    id: filter
                    visible: false
                    width: parent.width
                    placeholderText: qsTr("Find a Chat")
                    onTextChanged: backend.searchQuery = text
                    onEscapePressed: root.hideFilter()
                    onAccepted: {
                        const first = root.rows.find(r => r.kind === "chat")
                        if (first) root.chatChosen(first.chatId)
                    }
                }
                Item { width: 1; height: filter.visible ? 6 : 0 }
            }
        }

        delegate: Item {
            id: rowLoader
            required property string kind
            required property string chatId
            required property string title
            required property bool running
            required property bool unread
            width: flick.width
            height: rowBody.height
            Loader {
                id: rowBody
                x: 10
                width: parent.width - 20
                sourceComponent: rowLoader.kind === "group" ? groupLabel : rowLoader.kind === "draft" ? draftRow : chatRow
            }
            Component {
                id: groupLabel
                Item {
                    height: 28
                    Text {
                        x: 10
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 3
                        text: rowLoader.title
                        color: theme.text2
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }
                }
            }
            Component {
                id: draftRow
                MacSidebarRow {
                    text: qsTr("New Chat")
                    selected: true
                    windowActive: root.windowActive
                }
            }
            Component {
                id: chatRow
                MacSidebarRow {
                    text: rowLoader.title || qsTr("Untitled chat")
                    toolTip: text
                    selected: root.current === "chat" && rowLoader.chatId === backend.currentId
                    // still answering, or answered while another chat was open
                    running: rowLoader.running
                    unread: rowLoader.unread && !selected
                    windowActive: root.windowActive
                    onClicked: root.chatChosen(rowLoader.chatId)
                    onContextMenu: (x, y) => {
                        chatMenu.chatId = rowLoader.chatId
                        chatMenu.chatTitle = rowLoader.title
                        chatMenu.chatRunning = rowLoader.running
                        chatMenu.popupAt(this, x, y)
                    }
                }
            }
        }

        footer: Item {
            width: flick.width
            height: none.visible ? none.implicitHeight : 0
            Text {
                id: none
                x: 20
                width: parent.width - 40
                visible: root.chats.length === 0
                topPadding: 2
                text: root.filtering && root.filterField.text.length > 0 ? qsTr("No chats match “%1”.").arg(root.filterField.text)
                                                                          : qsTr("Your chats show up here.")
                color: theme.text2
                font: Mac.font.callout
                wrapMode: Text.Wrap
            }
        }
    }

    // The status line: what Jarvis is doing, quietly; colour only when
    // something is wrong. The gear opens Settings.
    Item {
        id: footer
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.rightMargin: 1
        anchors.bottom: parent.bottom
        height: Mac.size.sidebarFooter

        readonly property var s: kit.status
        readonly property bool off: kit.available && !s.wake && !s.gestures
        readonly property string line: !kit.available ? ""
            : s.speaking ? qsTr("Speaking")
            : (s.focus || "") !== "" ? s.focus
            : off ? qsTr("Camera and mic off")
            : s.wake ? qsTr("Listening for “Hey Jarvis”")
            : qsTr("Watching for gestures")

        IconGlyph {
            id: micIcon
            visible: footer.line.length > 0
            x: 18
            anchors.verticalCenter: parent.verticalCenter
            name: footer.off ? "wifioff" : footer.s.wake ? "mic" : "eye"
            size: 14
            color: footer.off ? theme.dangerText : theme.text2
        }
        Text {
            anchors.left: micIcon.right
            anchors.leftMargin: 8
            anchors.right: gear.left
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            text: footer.line
            color: footer.off ? theme.dangerText : theme.text2
            font: Mac.font.callout
            elide: Text.ElideRight
        }
        MacIconButton {
            id: gear
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            small: true
            icon: "gear"
            toolTip: qsTr("Settings")
            shortcut: "⌘,"
            onClicked: root.settingsRequested()
        }
    }

    MacMenu {
        id: chatMenu
        objectName: "chatMenu"
        property string chatId
        property string chatTitle
        property bool chatRunning: false
        // Stop Answering only for a chat that is answering: it can be stopped without opening it
        model: [{ text: qsTr("Open"), action: "open" }]
            .concat(chatRunning ? [{ text: qsTr("Stop Answering"), action: "stop" }] : [])
            .concat([{ separator: true }, { text: qsTr("Delete…"), destructive: true, action: "delete" }])
        onTriggered: (index, item) => {
            if (item.action === "open") root.chatChosen(chatId)
            else if (item.action === "stop") backend.stopConversation(chatId)
            else if (item.action === "delete") confirmDelete.ask(chatId, chatTitle)
        }
    }
    ConfirmDelete { id: confirmDelete; objectName: "confirmDelete" }
}
