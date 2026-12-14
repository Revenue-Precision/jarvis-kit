import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import "mac"
import "chat"

ApplicationWindow {
    id: win
    width: isMac ? 1120 : 1100
    height: 760
    minimumWidth: isMac ? 720 : 640
    minimumHeight: isMac ? 480 : 460
    visible: true
    // On a Mac the window title is the view's or the chat's own, with no "— Jarvis".
    // Windows keeps its own title bar, so the app's name stays in it (and in the taskbar).
    title: isMac && !isWindows ? macTitle
                 : isMac ? (macTitle.length > 0 && macTitle !== qsTr("Jarvis") ? qsTr("%1 — Jarvis").arg(macTitle) : qsTr("Jarvis"))
                 : backend.currentTitle.length > 0 ? qsTr("%1 — Jarvis").arg(backend.currentTitle) : qsTr("Jarvis")
    color: theme.background
    // Mac: the content runs under the title bar (Qt 6.9's flags; theme_mac.mm
    // adds the 52 pt band). Older Qt ignores the names it doesn't have.
    flags: isMac && macUnifiedTitleBar ? (Qt.Window | Qt.ExpandedClientAreaHint | Qt.NoTitleBarBackgroundHint) : Qt.Window

    Material.theme: theme.dark ? Material.Dark : Material.Light
    Material.accent: theme.accent
    Material.primary: theme.accent
    Material.background: theme.background
    Material.foreground: theme.foreground
    Material.roundedScale: theme.radius

    property bool helpVisible: false
    // "chat", or one of the Jarvis views in the rail (KitRail).
    property string view: "chat"
    // The chat list folds away in a narrow window; Ctrl+B and Ctrl+K bring it back.
    property bool sidebarOpen: true
    property bool sidebarPeek: false
    readonly property bool sidebarVisible: sidebarOpen && (width >= 760 || sidebarPeek)
    readonly property bool overlayOpen: helpVisible || settings.opened || reader.opened

    function focusComposer() { composer.focusInput() }
    function toggleSidebar() {
        if (isMac) { toggleMacSidebar(); return }   // the palette's Show or Hide the Sidebar
        if (sidebarVisible) { sidebarOpen = false; sidebarPeek = false }
        else { sidebarOpen = true; sidebarPeek = width < 760 }
    }
    function showView(name) {
        view = name
        if (name === "chat") focusComposer()
    }
    // A command or example from the rail's views, into the message box.
    function usePrompt(text) {
        view = "chat"
        composer.setText(text)
        focusComposer()
    }
    // From any view: the new chat is what shows (on a Mac the sidebar's New Chat is there
    // on every page).
    function startNewChat() {
        backend.newChat()
        composer.clear()
        showView("chat")
    }

    // ---- The Mac shell (SPEC 4.1); Linux keeps the rail and the chat list ----
    // The views a Mac view may set on its root item, read by the toolbar:
    //   property string macTitle        the toolbar's (and window's) title
    //   property Component macToolbar   its toolbar items (trailing), e.g. a Row of MacToolbarButton
    //   property color macBackground    theme.canvas for dashboards (Today, Agents, Usage)
    //   property bool macScrolled       true once the content scrolls under the toolbar (hairline)
    //   signal refreshRequested()       ⌘R (KitPage already has it)
    property bool macSidebarOpen: true
    // Mac: the Basic style's own controls (until each view uses src/mac) take the palette's colours.
    // The palette is held in a property of its own, set once: `target: win.palette` is read
    // again each time any colour in the palette changes, so ten of these set one another off
    // and each round walks every item in the window, which took seconds at start-up with a
    // few hundred chats in the sidebar.
    property var macPalette: null   // (set when the window is complete, below)
    Binding { target: win.macPalette; property: "window"; value: theme.background; when: isMac && win.macPalette !== null }
    Binding { target: win.macPalette; property: "windowText"; value: theme.text; when: isMac && win.macPalette !== null }
    Binding { target: win.macPalette; property: "base"; value: theme.surface; when: isMac && win.macPalette !== null }
    Binding { target: win.macPalette; property: "text"; value: theme.text; when: isMac && win.macPalette !== null }
    Binding { target: win.macPalette; property: "button"; value: theme.dark ? "#3A3A3C" : "#FFFFFF"; when: isMac && win.macPalette !== null }
    Binding { target: win.macPalette; property: "buttonText"; value: theme.text; when: isMac && win.macPalette !== null }
    Binding { target: win.macPalette; property: "highlight"; value: theme.accent; when: isMac && win.macPalette !== null }
    Binding { target: win.macPalette; property: "highlightedText"; value: theme.onAccent; when: isMac && win.macPalette !== null }
    Binding { target: win.macPalette; property: "placeholderText"; value: theme.text3; when: isMac && win.macPalette !== null }
    Binding { target: win.macPalette; property: "mid"; value: theme.dark ? "#48484A" : "#D1D1D6"; when: isMac && win.macPalette !== null }
    // The view or the chat on screen: the toolbar row and the background follow it.
    readonly property Item macContent: view === "chat" ? chatArea : viewLoader
    readonly property var macViewItem: view !== "chat" && viewLoader.item ? viewLoader.item : null
    readonly property var viewNames: ({
        "today": qsTr("Today"), "work": qsTr("Work"), "agents": qsTr("Agents"), "night": qsTr("Night"),
        "usage": qsTr("Usage"), "commands": qsTr("Commands"), "controls": qsTr("Controls"),
        "connections": qsTr("Connections"), "guide": qsTr("Jarvis Guide")
    })
    readonly property string macTitle: view === "chat"
        ? (backend.currentTitle.length > 0 ? backend.currentTitle : qsTr("New Chat"))
        : (macViewItem && macViewItem.macTitle ? macViewItem.macTitle : (viewNames[view] || qsTr("Jarvis")))
    // The shell API the palette and the Settings window call (CommandPalette.qml, SettingsWindow.qml).
    // (A chat that is still answering keeps going when another one is opened.)
    function openChat(id) {
        backend.openConversation(id)
        showView("chat")
    }
    // One of the kit's agents as a chat (kind: talk, resume or session). The
    // chat opens once the kit has said what the agent is (kit.agentChatReady).
    function openAgentChat(kind, id) { kit.agentChat(kind, id) }
    // A new chat that carries on from a report (a job's result, a brief): the
    // report attached, in the job's own folder when it had one, ready to type.
    function continueFromReport(path) {
        startNewChat()
        backend.newChatIn(kit.reportFolder(path))
        backend.attachUrls(["file://" + path])
        composer.setText(qsTr("About the attached report:") + " ")
        focusComposer()
    }
    function openPalette() { if (paletteLoader.item) paletteLoader.item.open() }
    function openSettings(tab) {
        if (isMac) {
            settingsWindowLoader.active = true
            settingsWindowLoader.item.open(tab || "general")
        } else {
            settings.open()
        }
    }
    function showShortcuts() { helpVisible = true }
    function toggleMacSidebar() { macSidebarOpen = !macSidebarOpen }
    // Renderer only (the harness's pictures and the tests call it): the delete sheet for the first chat.
    function renderConfirmDelete() { if (isMac) macSidebarLoader.item.askDeleteFirst() }
    // Renderer only (the harness's pictures and the tests call it): closes every overlay after a picture.
    function renderCloseOverlays() {
        if (paletteLoader.item) paletteLoader.item.close()
        if (settingsWindowLoader.item) settingsWindowLoader.item.close()
        if (isMac && macSidebarLoader.item) macSidebarLoader.item.closeOverlays()
        helpVisible = false
    }

    // ---- Mac: where a toast may sit (Toast.qml) ----
    // The Agents page in the Plain look and its inspector pane (docked or floating at the
    // page's right; the page says how wide it is).
    readonly property var macAgentsPage: isMac && view === "agents" && viewLoader.item && viewLoader.item.macPlain ? viewLoader.item : null
    readonly property bool macInspectorOpen: macAgentsPage !== null && (macAgentsPage.panelShown || macAgentsPage.suggestionsShown)
    readonly property real macInspectorWidth: macInspectorOpen ? macAgentsPage.macInspectorWidth : 0
    // The toast never sits on the inspector: it is centred on the page left of it, or, when
    // that is too narrow for a sentence (a small window with the sidebar open, the inspector
    // floating), on everything left of the inspector, over the sidebar's list with the
    // sidebar's footer kept clear.
    readonly property bool macToastOverSidebar: macInspectorOpen && macSidebarOpen && macAgentsPage.width - macInspectorWidth < 320
    // The chat: while a toast shows, the conversation makes room for it (and 8 above it) over
    // the composer, so the last reply's Copy, Ask Again, Read Aloud and time stay in sight.
    readonly property real macToastRoom: isMac && view === "chat" && toast.visible && !ChatLayout.welcomeVisible ? toast.height + 8 : 0
    property real macToastRoomShown: macToastRoom
    Behavior on macToastRoomShown { enabled: isMac; NumberAnimation { duration: Mac.motion.base; easing.type: Easing.OutCubic } }
    onMacToastRoomShownChanged: if (isMac && messages.followEnd) messages.toEnd()
    Binding {
        target: messages; property: "bottomMargin"
        when: isMac && win.macToastRoomShown > 0
        value: ChatLayout.composerHeight + 32 + win.macToastRoomShown
        restoreMode: Binding.RestoreBindingOrValue
    }

    // Plain Q would quit while typing a message, so quitting is Ctrl+Q here.
    Shortcut { sequence: "Ctrl+Q"; context: Qt.ApplicationShortcut; onActivated: Qt.quit() }
    // "?" only reaches this when the message box doesn't have focus (it types
    // a question mark there); F1 and Ctrl+/ work everywhere.
    // On the Agents tab's map and cards, "?" shows that view's keys instead.
    Shortcut {
        sequence: "?"; context: Qt.ApplicationShortcut
        onActivated: {
            if (win.view === "agents" && viewLoader.item && viewLoader.item.toggleKeys && viewLoader.item.toggleKeys()) return
            win.helpVisible = !win.helpVisible
        }
    }
    Shortcut { sequences: ["F1", "Ctrl+/"]; context: Qt.ApplicationShortcut; onActivated: win.helpVisible = !win.helpVisible }
    // (Omarchy's chat list still waits for the answer before another chat; the Mac sidebar doesn't.)
    Shortcut { sequence: "Ctrl+N"; context: Qt.ApplicationShortcut; enabled: isMac || !backend.busy; onActivated: win.startNewChat() }
    Shortcut {
        sequence: "Ctrl+K"; context: Qt.ApplicationShortcut
        onActivated: {
            if (isMac) { win.openPalette(); return }
            win.sidebarOpen = true; win.sidebarPeek = true; sidebar.focusSearch()
        }
    }
    Shortcut { sequence: "Ctrl+,"; context: Qt.ApplicationShortcut; onActivated: win.openSettings() }
    // Mac: ⌘F finds a chat in the sidebar, ⌘1–⌘5 go to the views, ⌃⌘S shows or
    // hides the sidebar, ⌘R refreshes the view.
    Shortcut {
        sequence: "Ctrl+F"; context: Qt.ApplicationShortcut; enabled: isMac
        onActivated: { win.macSidebarOpen = true; macSidebarLoader.item.showFilter() }
    }
    Repeater {
        model: isMac ? [["Ctrl+1", "today", kit.available], ["Ctrl+2", "work", kit.hasWork], ["Ctrl+3", "agents", kit.available],
                        ["Ctrl+4", "night", kit.hasNight], ["Ctrl+5", "usage", kit.available]] : []
        Item {
            required property var modelData
            Shortcut {
                sequence: modelData[0]; context: Qt.ApplicationShortcut; enabled: modelData[2]
                onActivated: win.showView(modelData[1])
            }
        }
    }
    // (Windows keeps Win+Ctrl+S for itself: the sidebar is Ctrl+B there.)
    Shortcut { sequence: "Meta+Ctrl+S"; context: Qt.ApplicationShortcut; enabled: isMac && !isWindows; onActivated: win.toggleMacSidebar() }
    Shortcut {
        sequence: "Ctrl+R"; context: Qt.ApplicationShortcut; enabled: isMac && win.macViewItem !== null
        onActivated: if (win.macViewItem.refreshRequested) win.macViewItem.refreshRequested()
    }
    Shortcut { sequence: "Ctrl+O"; context: Qt.ApplicationShortcut; onActivated: backend.pickAttachments() }
    Shortcut {
        sequence: "Ctrl+D"; context: Qt.ApplicationShortcut; enabled: backend.canDictate
        onActivated: composer.dictate()
    }
    Shortcut { sequence: "Ctrl+B"; context: Qt.ApplicationShortcut; onActivated: isMac ? win.toggleMacSidebar() : win.toggleSidebar() }
    Shortcut {
        sequence: "Esc"; context: Qt.ApplicationShortcut
        onActivated: {
            // Mac: this shortcut also takes Esc in the Settings window, which
            // closes its open pop-up, else the window itself.
            if (isMac && settingsWindowLoader.item && settingsWindowLoader.item.active) settingsWindowLoader.item.handleEscape()
            else if (win.helpVisible) win.helpVisible = false
            // Mac: an open menu, pop-up button menu, sheet, the delete sheet or the palette
            // closes first (one Esc may close, on top), and nothing else happens.
            else if (isMac && theme.closeTopPopup(win.Overlay.overlay)) {}
            else if (paletteLoader.item && paletteLoader.item.opened) paletteLoader.item.close()
            else if (reader.opened) reader.close()
            else if (settings.opened) settings.close()
            else if (win.view === "agents" && viewLoader.item && viewLoader.item.closeTop && viewLoader.item.closeTop()) {}
            // Mac: a modal pop-up Esc doesn't close keeps Esc from the rest (the view, the reply).
            else if (isMac && theme.modalPopupOpen(win.Overlay.overlay)) {}
            else if (win.view !== "chat") win.showView("chat")
            else if (backend.busy) backend.stop()
            else if (isMac && macSidebarLoader.item && macSidebarLoader.item.filtering) { macSidebarLoader.item.hideFilter(); win.focusComposer() }
            else if (!isMac && (sidebar.searching || win.sidebarPeek)) { sidebar.clearSearch(); win.sidebarPeek = false; win.focusComposer() }
            else win.focusComposer()
        }
    }

    Connections {
        target: backend
        function onProblem(message) { toast.show(message) }
        function onCurrentChanged() { messages.followEnd = true }
        // A chat left answering in the background is done.
        function onFinishedElsewhere(id, title, ok) {
            const name = title.length > 0 ? title : qsTr("Untitled chat")
            if (ok) toast.show(qsTr("Jarvis answered in “%1”.").arg(name), true)
            else toast.show(qsTr("“%1” stopped before Jarvis could finish.").arg(name))
        }
    }
    Connections {
        target: kit
        function onProblem(message) { toast.show(message) }
        function onDone(message) { toast.show(message, true) }
        // An agent, opened as a chat in place of a terminal.
        function onAgentChatReady(about) {
            if (!backend.startAgentChat(about)) return
            win.showView("chat")
            win.focusComposer()
        }
    }
    Connections {
        target: connections
        function onProblem(message) { toast.show(message) }
        function onDone(message) { toast.show(message, true) }
    }
    // Settings › Models: what a change there said.
    Connections {
        target: typeof models !== "undefined" ? models : null
        function onProblem(message) { toast.show(message) }
        function onDone(message) { toast.show(message, true) }
    }
    // "jarvis-chat --view agents" while this window is open: come forward on that view.
    Connections {
        target: typeof viewRequests !== "undefined" ? viewRequests : null
        function onViewRequested(view) {
            win.showView(view)
            if (win.visibility === Window.Minimized || win.visibility === Window.Hidden) win.showNormal()
            win.raise()
            win.requestActivate()
        }
        // "jarvis-chat --agent-chat talk:eod" (the kit's jarvis-agents talk): a chat with that agent.
        function onAgentRequested(kind, id) {
            win.openAgentChat(kind, id)
            if (win.visibility === Window.Minimized || win.visibility === Window.Hidden) win.showNormal()
            win.raise()
            win.requestActivate()
        }
        // "jarvis-chat --continue-report FILE" (the reading window's Continue in Chat).
        function onReportRequested(path) {
            win.continueFromReport(path)
            if (win.visibility === Window.Minimized || win.visibility === Window.Hidden) win.showNormal()
            win.raise()
            win.requestActivate()
        }
    }

    // Right-to-left languages mirror the window; the Translator sets the
    // application's layout direction.
    Item {
        anchors.fill: parent
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // Mac: the one sidebar (MacSidebar.qml), collapsible.
            Loader {
                id: macSidebarLoader
                active: isMac
                visible: isMac && win.macSidebarOpen
                Layout.fillHeight: true
                Layout.preferredWidth: isMac ? Mac.size.sidebar : 0
                sourceComponent: MacSidebar {
                    current: win.view
                    topInset: macUnifiedTitleBar ? Mac.size.toolbar : 12
                    windowActive: win.active
                    onViewChosen: (view) => win.showView(view)
                    onChatChosen: (id) => win.openChat(id)
                    onNewChatRequested: win.startNewChat()
                    onSettingsRequested: win.openSettings()
                }
            }

            KitRail {
                visible: !isMac
                Layout.fillHeight: true
                Layout.preferredWidth: implicitWidth
                current: win.view
                onChosen: (view) => win.showView(view)
            }

            Rectangle {
                visible: !isMac
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                color: theme.selection
            }

            ConversationSidebar {
                id: sidebar
                Layout.fillHeight: true
                Layout.preferredWidth: 272
                visible: !isMac && win.sidebarVisible && win.view === "chat"
                onChosen: { win.sidebarPeek = false; win.focusComposer() }
                onNewChatRequested: win.startNewChat()
                onSettingsRequested: settings.open()
            }

            Rectangle {
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                color: theme.selection
                visible: sidebar.visible
            }

            // Mac: the content's own background and, above the view or the chat, the toolbar
            // row. They hang off this empty slot just before the content, so Tab and VoiceOver
            // go sidebar, toolbar, content (in the same item order as at f70f8e6), while the
            // views and the chat stay direct children of this row, as on Linux at e4f88d8.
            Item {
                id: macTopSlot
                visible: isMac
                Layout.fillHeight: true
                Layout.preferredWidth: 0
                Layout.maximumWidth: 0
                Rectangle {
                    visible: isMac
                    x: win.macContent.x - parent.x
                    width: win.macContent.width
                    height: parent.height
                    color: win.macViewItem && win.macViewItem.macBackground !== undefined ? win.macViewItem.macBackground
                                                                                          : theme.background
                }
                Loader {
                    id: macToolbarLoader
                    active: isMac
                    visible: isMac
                    x: win.macContent.x - parent.x
                    width: win.macContent.width
                    height: Mac.size.toolbar
                    sourceComponent: MacToolbar {
                        // a chat without a title yet is a "New Chat", as the window's title says
                        title: win.view === "chat" ? win.macTitle
                                                   : (win.macViewItem && win.macViewItem.macTitle ? win.macViewItem.macTitle : "")
                        trailing: win.view === "chat" ? macChatToolbar
                                : win.macViewItem && win.macViewItem.macToolbar ? win.macViewItem.macToolbar : null
                        scrolled: win.view === "chat" ? false : !!(win.macViewItem && win.macViewItem.macScrolled)
                        sidebarOpen: win.macSidebarOpen
                        leadingInset: !win.macSidebarOpen && macUnifiedTitleBar ? Mac.size.trafficLightsInset : 12
                        onSidebarToggled: win.toggleMacSidebar()
                        onPaletteRequested: win.openPalette()
                    }
                }
            }

            // The content (Linux keeps e4f88d8's layout: the view or the chat fills the row).
            Loader {
                id: viewLoader
                Layout.fillWidth: true
                Layout.fillHeight: true
                // Mac: under the toolbar row
                Layout.topMargin: isMac ? Mac.size.toolbar : 0
                visible: win.view !== "chat"
                active: visible
                sourceComponent: win.view === "today" ? todayView
                               : win.view === "work" ? workView
                               : win.view === "agents" ? agentsView
                               : win.view === "night" ? nightView
                               : win.view === "usage" ? usageView
                               : win.view === "commands" ? commandsView
                               : win.view === "controls" ? controlsView
                               : win.view === "connections" ? connectionsView
                               : win.view === "guide" ? guideView
                               : null
            }

            Item {
                id: chatArea
                visible: win.view === "chat"
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.topMargin: isMac ? Mac.size.toolbar : 0

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0

                    ChatHeader {
                        visible: !isMac
                        Layout.fillWidth: true
                        onSettingsRequested: settings.open()
                        onSidebarToggled: win.toggleSidebar()
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        WelcomePane {
                            anchors.fill: parent
                            visible: backend.entries.count === 0
                            onPromptChosen: (text, sendNow) => {
                                if (sendNow) backend.send(text)
                                else composer.setText(text)
                                win.focusComposer()
                            }
                        }

                        MessageList {
                            id: messages
                            anchors.fill: parent
                            visible: backend.entries.count > 0
                        }
                    }

                    Composer {
                        id: composer
                        Layout.fillWidth: true
                    }
                }

                DropArea {
                    id: drop
                    anchors.fill: parent
                    keys: ["text/uri-list"]
                    onDropped: (event) => {
                        backend.attachUrls(event.urls)
                        event.acceptProposedAction()
                        win.focusComposer()
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 12
                    visible: drop.containsDrag
                    color: Qt.alpha(theme.accent, 0.08)
                    border.color: theme.accent
                    border.width: 2
                    radius: theme.radius
                    Text {
                        anchors.centerIn: parent
                        text: qsTr("Drop to attach")
                        color: theme.accent
                        font.pixelSize: 18
                        font.weight: Font.DemiBold
                    }
                }
            }

        }

        Toast {
            id: toast
            // Mac: centred on the content, right of the sidebar; in a conversation 16 above the
            // composer; in the empty chat at the bottom or under the toolbar, clear of the welcome's
            // controls (Toast.qml).
            contentLeft: isMac && win.macSidebarOpen && !win.macToastOverSidebar ? Mac.size.sidebar : 0
            overComposer: win.view === "chat"
            // Mac, Agents: left of the inspector, docked or floating, never on it.
            contentRight: win.macInspectorWidth
            bottomClear: win.macToastOverSidebar ? Mac.size.sidebarFooter : 0
        }
    }
    Component { id: macChatToolbar; MacChatToolbar {} }
    // ⌘K and ⌘, on a Mac (CommandPalette.qml, SettingsWindow.qml).
    Loader {
        id: paletteLoader
        active: isMac
        sourceComponent: CommandPalette { objectName: "palette"; shell: win }
    }
    Loader {
        id: settingsWindowLoader
        active: false
        sourceComponent: SettingsWindow { shell: win }
    }

    SettingsPanel { id: settings; objectName: "settings"; onClosed: win.focusComposer() }
    ReaderPopup { id: reader; objectName: "reader"; onContinueRequested: (path) => win.continueFromReport(path) }

    Component { id: todayView; TodayView {} }
    Component { id: workView; WorkView {} }
    // The Agents tab remembers Map, Cards or List while the window is open.
    property string agentsMode: "map"
    Component {
        id: agentsView
        AgentsView {
            appTheme: theme
            mode: win.agentsMode
            onModeChanged: win.agentsMode = mode
            onReadRequested: (title, markdown, path) => reader.show(title, markdown, path)
        }
    }
    Component { id: nightView; NightView { onReadRequested: (title, markdown, path) => reader.show(title, markdown, path) } }
    Component { id: usageView; UsageView {} }
    Component { id: commandsView; CommandsView { onPromptChosen: (text) => win.usePrompt(text) } }
    Component { id: controlsView; ControlsView {} }
    Component { id: connectionsView; ConnectionsView {} }
    Component {
        id: guideView
        GuideView {
            onPromptChosen: (text) => win.usePrompt(text)
            onViewRequested: (view) => win.showView(view)
            onShortcutsRequested: win.helpVisible = true
        }
    }

    HelpOverlay {
        anchors.fill: parent
        visible: win.helpVisible
        onDismissed: { win.helpVisible = false; win.focusComposer() }
    }

    Component.onCompleted: {
        if (isMac) macPalette = win.palette
        const asked = typeof viewRequests !== "undefined" ? viewRequests.initialView : ""
        const agent = typeof viewRequests !== "undefined" && viewRequests.initialAgent ? viewRequests.initialAgent : ""
        const report = typeof viewRequests !== "undefined" && viewRequests.initialReport ? viewRequests.initialReport : ""
        if (agent) openAgentChat(agent.split(":")[0], agent.split(":").slice(1).join(":"))
        else if (report) continueFromReport(report)
        else if (asked) showView(asked)
        else focusComposer()
    }
}
