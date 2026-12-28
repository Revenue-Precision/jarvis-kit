import QtQuick
import QtQuick.Controls
import "mac"
import "mac/Keys.js" as KeyNames

// The Mac window's one sidebar (SPEC 4.1), in place of the rail and the chat
// list: New Chat, the Jarvis views with their counts, the chats grouped by
// date, and a quiet status line with the Settings gear. The chats with an
// agent are under the Agents row, behind its chevron, closed until it is
// clicked or one of them is opened. Linux keeps KitRail and ConversationSidebar.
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
    // A view's key ("⌘3"), from the window (Main.macViewKey); shown on the row on hover.
    property var keyFor: null
    function viewKey(id) { return root.keyFor ? KeyNames.label(root.keyFor(id)) : "" }
    // Linux (the Mac look there): Commands, Controls, Connections and the Guide have rows of
    // their own at the bottom, as the default look's rail has; a Mac has them in Settings.
    readonly property bool showMore: Qt.platform.os !== "osx" && Qt.platform.os !== "macos" && !Mac.windows   // Linux only: Windows has them in Settings too
    readonly property var moreViews: [
        { id: "commands", icon: "slash", label: qsTr("Commands"), show: true },
        { id: "controls", icon: "toggle", label: qsTr("Controls"), show: kit.available },
        { id: "connections", icon: "plug", label: qsTr("Connections"), show: true },
        { id: "guide", icon: "book", label: qsTr("Guide"), show: true },
    ].filter(v => v.show)

    // The search field is in the list's header, always there under "Chats" (the list makes the header; null until it
    // has). ⌘F puts the cursor in it. The list is filtered while there is something to look for.
    readonly property var filterField: flick.headerItem ? flick.headerItem.filter : null
    readonly property bool filtering: backend.searchQuery.length > 0
    function showFilter() {
        if (!filterField) return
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
            filterField.focus = false
        }
        backend.searchQuery = ""
    }

    color: theme.sidebar
    Accessible.role: Accessible.Pane
    Accessible.name: qsTr("Sidebar")

    // The views (Controls, Connections, Commands and Guide live in Settings,
    // the palette and Help on a Mac).
    readonly property string usageNote: {
        const parts = []
        const spend = kit.available && kit.todayStats ? (kit.todayStats.cost || 0) : 0
        if (spend > 0) parts.push("$" + (spend >= 100 ? Math.round(spend) : spend.toFixed(2)))
        if (agyUsage.state === "ok" && agyUsage.peak > 0) parts.push(qsTr("agy %1%").arg(Math.round(agyUsage.peak * 100)))
        return parts.join(" · ")
    }
    readonly property var views: [
        { id: "today", icon: "sun", label: qsTr("Today"), show: kit.available },
        { id: "work", icon: "work", label: qsTr("Work"), show: kit.hasWork, count: kit.prs.length },
        { id: "agents", icon: "agents", label: qsTr("Agents"), show: kit.available, badge: activity.running || kit.status.agents || 0 },
        { id: "night", icon: "moon", label: qsTr("Night"), show: kit.hasNight, count: kit.night.length },
        // today's spend and agy's fullest limit, as the default look's HUD shows them
        { id: "usage", icon: "chart", label: qsTr("Usage"), show: kit.available || agyUsage.installed, note: root.usageNote },
        // a dot while today's question waits for an answer
        { id: "foryou", icon: "tray", label: qsTr("For You"), show: kit.hasHuman || kit.hasInterview, count: kit.humanOpen,
          dot: !!kit.question.waiting },
        // runs that failed today
        { id: "timeline", icon: "list", label: qsTr("Timeline"), show: activity.available, badge: activity.failedToday },
        { id: "pictures", icon: "image", label: qsTr("Pictures"), show: backend.showPictures },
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
    // A chat with an agent is under the Agents row, not among your own chats. While you
    // search, every chat that matches is in the one list (an agent's has the Agents symbol).
    readonly property var agentChats: root.filtering ? [] : root.chats.filter(c => c.agent)
    readonly property var ownChats: root.filtering ? root.chats : root.chats.filter(c => !c.agent)
    property bool agentsOpen: false          // closed until its chevron is clicked, or one of them is opened
    property bool agentsAll: false           // past the first few
    readonly property int agentsShort: 6
    readonly property bool agentsBusy: agentChats.some(c => c.running)
    readonly property bool agentsUnread: agentChats.some(c => c.unread)
    // Opening a chat with an agent shows where it is: its rows open. Once per chat that comes on
    // screen (closing them again while it is open is yours to do), and not for the chat the
    // window starts on.
    property string agentLookedAt: ""        // the chat on screen, once it was seen whether it is an agent's
    function showAgentChat() {
        const id = backend.currentId
        if (id === agentLookedAt) return
        if (id.length === 0) { agentLookedAt = ""; return }
        const at = root.chats.findIndex(c => c.id === id)
        if (at < 0) return                   // not saved yet, or not among what a search found: when the list changes
        agentLookedAt = id
        if (!root.chats[at].agent) return
        agentsOpen = true
        if (root.agentChats.findIndex(c => c.id === id) >= agentsShort) agentsAll = true
    }
    onChatsChanged: showAgentChat()
    Connections {
        target: backend
        function onCurrentChanged() { root.showAgentChat() }
    }
    function chatRowOf(kind, key, title, chat) {
        return { kind: kind, key: key, chatId: chat ? chat.id : "", title: title,
                 running: !!(chat && chat.running), unread: !!(chat && chat.unread), agent: !!(chat && chat.agent) }
    }
    readonly property var agentRows: {
        if (!root.agentsOpen) return []
        const list = root.agentsAll ? root.agentChats : root.agentChats.slice(0, root.agentsShort)
        return list.map(c => root.chatRowOf("chat", "chat:" + c.id, c.title || "", c))
    }
    // What the list shows, top to bottom. Each row has every key (`shown` is a ListModel).
    readonly property var rows: {
        const list = root.ownChats
        const out = []
        let last = -1
        const row = root.chatRowOf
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
    function followRows() { follow(shown, root.shownRows, root.rows) }
    // The chats under the Agents row follow theirs the same way.
    ListModel { id: agentShown }
    property var agentShownRows: []
    onAgentRowsChanged: follow(agentShown, root.agentShownRows, root.agentRows)
    function follow(into, have, want) {
        for (let i = 0; i < want.length; ++i) {
            const w = want[i]
            if (i < have.length && have[i].key === w.key) {
                const h = have[i]
                if (h.title !== w.title) into.setProperty(i, "title", w.title)
                if (h.running !== w.running) into.setProperty(i, "running", w.running)
                if (h.unread !== w.unread) into.setProperty(i, "unread", w.unread)
                have[i] = w
                continue
            }
            let at = -1
            for (let j = i + 1; j < have.length && at < 0; ++j)
                if (have[j].key === w.key) at = j
            if (at < 0) {
                into.insert(i, w)
                have.splice(i, 0, w)
            } else {
                into.move(at, i, 1)
                have.splice(i, 0, have.splice(at, 1)[0])
                --i   // now in place: compare its title and marks
            }
        }
        if (have.length > want.length) {
            into.remove(want.length, have.length - want.length)
            have.length = want.length
        }
    }

    // The counts come in without visiting the views first.
    Component.onCompleted: {
        followRows()
        follow(agentShown, root.agentShownRows, root.agentRows)
        agentLookedAt = backend.currentId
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
    // the band above the list, beside the traffic lights, moves the window like a title bar
    MacWindowDrag {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: root.topInset
    }

    ListView {
        id: flick
        anchors.top: parent.top
        anchors.topMargin: root.topInset
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.rightMargin: 1
        anchors.bottom: more.top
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
                readonly property var shownViews: root.views.filter(v => v.show)
                readonly property int agentsAt: shownViews.findIndex(v => v.id === "agents")

                MacSidebarRow {
                    width: parent.width
                    icon: "compose"
                    text: qsTr("New Chat")
                    shortcut: KeyNames.label("⌘N")
                    windowActive: root.windowActive
                    onClicked: root.newChatRequested()
                }
                // The views; the chats with an agent sit right under Agents, in a list of their own
                // (so a count changing in a view's row never rebuilds them).
                Repeater {
                    model: column.agentsAt < 0 ? column.shownViews : column.shownViews.slice(0, column.agentsAt + 1)
                    delegate: viewRow
                }
                Repeater {
                    model: agentShown
                    Item {
                        id: nested
                        required property string chatId
                        required property string title
                        required property bool running
                        required property bool unread
                        width: column.width
                        height: nestedRow.height
                        MacSidebarRow {
                            id: nestedRow
                            objectName: "agentChat-" + nested.chatId
                            width: parent.width
                            indent: 24   // its title under the word Agents
                            text: nested.title || qsTr("Untitled chat")
                            toolTip: text
                            selected: root.current === "chat" && nested.chatId === backend.currentId
                            running: nested.running
                            unread: nested.unread && !selected
                            windowActive: root.windowActive
                            onClicked: root.chatChosen(nested.chatId)
                            onContextMenu: (x, y) => {
                                chatMenu.chatId = nested.chatId
                                chatMenu.chatTitle = nested.title
                                chatMenu.chatRunning = nested.running
                                chatMenu.popupAt(this, x, y)
                            }
                        }
                    }
                }
                MacSidebarRow {
                    objectName: "agentChatsMore"
                    visible: root.agentsOpen && root.agentChats.length > root.agentsShort
                    width: column.width
                    indent: 24
                    dimmed: true
                    text: root.agentsAll ? qsTr("Show Fewer") : qsTr("Show All (%1)").arg(root.agentChats.length)
                    windowActive: root.windowActive
                    onClicked: root.agentsAll = !root.agentsAll
                }
                Repeater {
                    model: column.agentsAt < 0 ? [] : column.shownViews.slice(column.agentsAt + 1)
                    delegate: viewRow
                }
                Component {
                    id: viewRow
                    MacSidebarRow {
                        id: view
                        required property var modelData
                        // Agents has the chats with an agent under it
                        readonly property bool nests: modelData.id === "agents" && root.agentChats.length > 0
                        objectName: "sidebarView-" + modelData.id
                        width: column.width
                        icon: modelData.icon
                        text: modelData.label
                        selected: root.current === modelData.id
                        count: modelData.count || 0
                        badge: modelData.badge || 0
                        note: modelData.note || ""
                        shortcut: root.viewKey(modelData.id)
                        expandable: nests
                        expanded: root.agentsOpen
                        // folded away: say here that one of them is still answering, or has a new reply
                        running: nests && !root.agentsOpen && root.agentsBusy
                        unread: (nests && !root.agentsOpen && root.agentsUnread) || !!modelData.dot
                        windowActive: root.windowActive
                        onClicked: root.viewChosen(modelData.id)
                        onToggled: root.agentsOpen = !root.agentsOpen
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
                    width: parent.width
                    placeholderText: qsTr("Find a Chat")
                    onTextChanged: backend.searchQuery = text
                    onEscapePressed: root.hideFilter()
                    onAccepted: {
                        const first = root.rows.find(r => r.kind === "chat")
                        if (first) root.chatChosen(first.chatId)
                    }
                }
                Item { width: 1; height: 6 }
            }
        }

        delegate: Item {
            id: rowLoader
            required property string kind
            required property string chatId
            required property string title
            required property bool running
            required property bool unread
            required property bool agent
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
                    // an agent's chat is in this list only while you search: its symbol says whose it is
                    icon: rowLoader.agent ? "agents" : ""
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
                visible: root.ownChats.length === 0
                topPadding: 2
                text: root.filtering && root.filterField.text.length > 0 ? qsTr("No chats match “%1”.").arg(root.filterField.text)
                                                                          : qsTr("Your chats show up here.")
                color: theme.text2
                font: Mac.font.callout
                wrapMode: Text.Wrap
            }
        }
    }

    // Linux: the utilities, pinned above the status line (the default look's rail has them at its foot).
    Column {
        id: more
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 10
        anchors.rightMargin: 11
        anchors.bottom: footer.top
        visible: root.showMore
        height: visible ? implicitHeight : 0
        Rectangle { width: parent.width; height: 1; color: theme.separator; visible: more.visible }
        Item { width: 1; height: 4 }
        Repeater {
            model: root.showMore ? root.moreViews : []
            MacSidebarRow {
                required property var modelData
                objectName: "sidebarView-" + modelData.id
                width: more.width
                icon: modelData.icon
                text: modelData.label
                selected: root.current === modelData.id
                shortcut: root.viewKey(modelData.id)
                windowActive: root.windowActive
                onClicked: root.viewChosen(modelData.id)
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
        // Windows has no wake word or gestures to be off: the line is there only while Jarvis speaks or you focus.
        readonly property bool off: kit.available && !isWindows && !s.wake && !s.gestures
        readonly property string line: !kit.available ? ""
            : s.speaking ? qsTr("Speaking")
            : (s.focus || "") !== "" ? s.focus
            : isWindows ? ""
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
