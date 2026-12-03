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

    readonly property bool filtering: filter.visible
    function showFilter() {
        filter.visible = true
        filter.forceActiveFocus()
        filter.selectAll()
    }
    // Renderer only (Main.renderConfirmDelete, for the harness's pictures and the tests): the delete sheet for the first chat.
    function askDeleteFirst() {
        const first = backend.conversations[0]
        if (first) confirmDelete.ask(first.id, first.title)
    }
    function closeOverlays() { confirmDelete.close(); chatMenu.close() }
    function hideFilter() {
        filter.clear()
        filter.visible = false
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
    readonly property var rows: {
        const list = backend.conversations
        const out = []
        let last = -1
        // the unsent draft, once there are chats to put it above (with none, only
        // "Your chats show up here." shows)
        if (root.current === "chat" && backend.currentId.length === 0 && !root.filtering && list.length > 0)
            out.push({ kind: "draft" })
        for (let i = 0; i < list.length; ++i) {
            const g = root.filtering ? 0 : dayGroup(list[i].updated || 0)
            if (g !== last && g > 0) out.push({ kind: "group", label: root.groupNames[g] })
            last = g
            out.push({ kind: "chat", id: list[i].id, title: list[i].title,
                       running: !!list[i].running, unread: !!list[i].unread })
        }
        return out
    }

    // The counts come in without visiting the views first.
    Component.onCompleted: {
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

    Flickable {
        id: flick
        anchors.top: parent.top
        anchors.topMargin: root.topInset
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.rightMargin: 1
        anchors.bottom: footer.top
        contentHeight: column.implicitHeight + 8
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; width: 7 }

        Column {
            id: column
            x: 10
            width: flick.width - 20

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
                    if (first) root.chatChosen(first.id)
                }
            }
            Item { width: 1; height: filter.visible ? 6 : 0 }

            Repeater {
                model: root.rows
                Loader {
                    id: rowLoader
                    required property var modelData
                    width: column.width
                    sourceComponent: modelData.kind === "group" ? groupLabel
                                   : modelData.kind === "draft" ? draftRow : chatRow
                    Component {
                        id: groupLabel
                        Item {
                            height: 28
                            Text {
                                x: 10
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 3
                                text: rowLoader.modelData.label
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
                            text: rowLoader.modelData.title || qsTr("Untitled chat")
                            toolTip: text
                            selected: root.current === "chat" && rowLoader.modelData.id === backend.currentId
                            // still answering, or answered while another chat was open
                            running: rowLoader.modelData.running
                            unread: rowLoader.modelData.unread && !selected
                            windowActive: root.windowActive
                            onClicked: root.chatChosen(rowLoader.modelData.id)
                            onContextMenu: (x, y) => {
                                chatMenu.chatId = rowLoader.modelData.id
                                chatMenu.chatTitle = rowLoader.modelData.title
                                chatMenu.chatRunning = rowLoader.modelData.running === true
                                chatMenu.popupAt(this, x, y)
                            }
                        }
                    }
                }
            }

            Text {
                x: 10
                width: parent.width - 20
                visible: backend.conversations.length === 0
                topPadding: 2
                text: root.filtering && filter.text.length > 0 ? qsTr("No chats match “%1”.").arg(filter.text)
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
