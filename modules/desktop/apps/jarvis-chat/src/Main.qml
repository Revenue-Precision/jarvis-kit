import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import QtQml

ApplicationWindow {
    id: win
    width: 1100
    height: 760
    minimumWidth: 640
    minimumHeight: 460
    visible: true
    title: backend.currentTitle.length > 0 ? qsTr("%1 — Jarvis").arg(backend.currentTitle) : qsTr("Jarvis")
    color: theme.background

    Material.theme: theme.dark ? Material.Dark : Material.Light
    Material.accent: theme.accent
    Material.primary: theme.accent
    Material.background: theme.background
    Material.foreground: theme.foreground
    Material.roundedScale: theme.radius

    property bool helpVisible: false
    // "chat", or one of the Jarvis views in the rail (KitRail).
    property string view: "chat"
    // The rail's views in order: what the number keys jump to.
    readonly property var viewOrder: rail.order
    // Typing in a text field: plain keys (digits, ?) are text, not shortcuts.
    readonly property bool typing: activeFocusItem !== null && activeFocusItem.cursorPosition !== undefined
    // The chat list folds away in a narrow window; Ctrl+B and Ctrl+K bring it back.
    // Narrow windows (a tiled half-screen, a laptop split): the chat list
    // folds away, the HUD keeps only what matters, the inspector floats over
    // the content instead of squeezing it.
    readonly property bool compact: width < 960
    // Set by the screenshot helper: shots don't count as a visit.
    property bool shooting: false
    property bool sidebarOpen: true
    property bool sidebarPeek: false
    readonly property bool sidebarVisible: sidebarOpen && (!compact || sidebarPeek)
    readonly property bool overlayOpen: helpVisible || settings.opened || palette.opened || notifications.opened

    function focusComposer() { composer.focusInput() }
    function toggleSidebar() {
        if (sidebarVisible) { sidebarOpen = false; sidebarPeek = false }
        else { sidebarOpen = true; sidebarPeek = compact }
    }
    function showView(name) {
        if (view !== name) {
            view = name
            stageIn.restart()
        }
        if (name === "chat") focusComposer()
        else Qt.callLater(() => {
            if (viewLoader.item && viewLoader.item.focusList) viewLoader.item.focusList()
            else viewLoader.forceActiveFocus()
        })
    }
    function showTimeline(filter) {
        activity.query = ""
        activity.filter = filter || "all"
        showView("timeline")
    }
    // Where a timeline entry, toast or notification leads.
    function openAction(action) {
        if (!action) return
        if (action.type === "chat") {
            backend.openConversation(action.target)
            showView("chat")
        } else if (action.type === "url" && action.target) {
            Qt.openUrlExternally(action.target)
        } else if (action.type === "file") {
            const found = activity.items.find(i => i.action && i.action.type === "file" && i.action.target === action.target)
            inspector.show(found || { action: action })
        } else if (action.type === "job") {
            openJob(action.target)
        }
    }
    // An agent run's details, in the inspector beside whatever is showing.
    function openJob(id, entry) {
        const e = entry || activity.items.find(i => i.job === id || (i.action && i.action.type === "job" && i.action.target === id))
        inspector.show(e || { kind: "run", action: { type: "job", target: id } })
    }
    // Any entry: chats open in the chat, the rest in the inspector.
    function openEntry(entry) {
        const action = entry.action || {}
        if (action.type === "chat") openAction(action)
        else if (action.type === "job" || action.type === "file") inspector.show(entry)
        else if (action.type === "url") inspector.show(entry)
        else inspector.show(entry)
    }
    // A step from For you: its run's report (with the run's actions), the
    // report file, or a Hub task's details, in the inspector.
    function openStep(item) {
        if (item.source === "hub") {
            inspector.showText(item.project + " · " + item.text, (item.detail || "").length > 0 ? item.detail : item.text)
            return
        }
        const run = activity.entry("job:" + item.ref)
        if (run && run.id) inspector.show(run)
        else if ((item.report || "").length > 0) inspector.show({ kind: "", title: item.project || item.text, action: { type: "file", target: item.report } })
        else if ((item.url || "").length > 0) Qt.openUrlExternally(item.url)
    }
    // For you is read on start and every two minutes (reports and the Hub change slowly).
    Timer {
        interval: 120000
        repeat: true
        running: kit.hasHuman
        triggeredOnStart: true
        onTriggered: { kit.loadHuman(false); kit.loadLoop() }
    }
    // The daily question: a file read, so every 30 seconds.
    Timer {
        interval: 30000
        repeat: true
        running: kit.hasInterview
        triggeredOnStart: true
        onTriggered: kit.loadQuestion()
    }

    // "Ask Jarvis about this": a new chat with the report attached.
    function askAbout(title, path) {
        inspector.close()
        showView("chat")
        startNewChat()
        if (path.length > 0) backend.attachUrls(["file://" + path])
        composer.setText(qsTr("About “%1”: ").arg(title))
    }
    // The recap on the next start begins where this visit ends: noted every
    // minute while the window is in use, and on closing.
    Timer {
        interval: 60000
        repeat: true
        running: win.active && activity.available && !win.shooting
        onTriggered: activity.markVisited()
    }
    onClosing: if (!shooting) activity.markVisited()

    function openPalette() {
        notifications.close()
        palette.openWith(paletteEntries())
    }
    function toggleNotifications() {
        if (notifications.opened) notifications.close()
        else { palette.close(); notifications.open() }
    }
    // Everything the palette can do, built fresh each time it opens.
    function paletteEntries() {
        const list = []
        // Shown with nothing typed, in this order, under these headers.
        const suggested = qsTr("Suggested"), recent = qsTr("Recent activity"), chats = qsTr("Recent chats")
        const go = qsTr("Go to"), app = qsTr("App")
        // What's open in the inspector comes first: its actions by name.
        if (inspector.opened) {
            const here = qsTr("Open in the panel")
            if (inspector.canRestart && !inspector.restarted)
                list.push({ label: qsTr("Restart this run"), icon: "refresh", group: here, home: true, run: () => inspector.restart() })
            if (inspector.prUrl.length > 0)
                list.push({ label: qsTr("Open its pull request"), icon: "git", group: here, home: true, run: () => Qt.openUrlExternally(inspector.prUrl) })
            if (inspector.canReview)
                list.push({ label: inspector.reviewed ? qsTr("Mark as not reviewed") : qsTr("Mark reviewed"), icon: "check",
                            group: here, home: true, run: () => inspector.toggleReviewed() })
            list.push({ label: qsTr("Ask Jarvis about this"), icon: "chat", group: here, home: true,
                        run: () => askAbout(inspector.title, inspector.filePath) })
        }
        list.push({ label: qsTr("New chat"), hint: mod + "N", icon: "plus", group: suggested, home: true, run: () => startNewChat() })
        list.push({ label: qsTr("Notifications"), hint: mod + "J", icon: "bell", group: suggested, home: true, run: () => toggleNotifications() })
        if (kit.question.waiting)
            list.push({ label: qsTr("Answer today's question: %1").arg(kit.question.text), icon: "chat", group: suggested, home: true,
                        run: () => showView("foryou") })
        else if (kit.hasInterview && !kit.question.asked && !kit.questionBusy)
            list.push({ label: qsTr("Ask today's question now"), icon: "chat", section: qsTr("For you"),
                        run: () => { kit.askQuestionNow(); showView("foryou") } })
        if (kit.hasHuman && kit.humanOpen > 0)
            list.push({ label: qsTr("For you: %1 waiting").arg(kit.humanOpen), icon: "inbox", group: suggested, home: true,
                        run: () => showView("foryou") })
        if (kit.hasHuman)
            for (const step of kit.human.filter(i => i.open).slice(0, 30))
                list.push({ label: step.text, hint: qsTr("for you"), icon: "inbox", section: qsTr("For you"), run: () => { showView("foryou"); openStep(step) } })
        if (view === "chat" && !backend.busy && backend.entries.count > 0)
            list.push({ label: qsTr("Ask the last message again"), icon: "refresh", group: suggested, home: true,
                        run: () => { backend.retry(); focusComposer() } })
        if (activity.available) {
            const r = activity.recap
            const seen = {}
            const latest = (r.running || []).concat(activity.notifications).filter(e => {
                if (!e || seen[e.id]) return false
                seen[e.id] = true
                return true
            })
            for (const e of latest.slice(0, 5))
                list.push({ label: e.title, hint: e.status === "running" ? qsTr("running") : Qt.formatDateTime(new Date(e.time), "ddd HH:mm"),
                            icon: e.status === "running" ? "play" : e.status === "bad" ? "alert" : "timeline",
                            group: recent, home: true, run: () => openEntry(e) })
        }
        const convs = backend.conversations.slice(0, 25)
        for (let i = 0; i < convs.length; ++i) {
            const c = convs[i]
            list.push({ label: c.title, hint: qsTr("chat"), icon: "chat", group: chats, home: i < 4,
                        run: () => { backend.openConversation(c.id); showView("chat") } })
        }
        for (let i = 0; i < rail.shown.length; ++i) {
            const v = rail.shown[i]
            list.push({ label: qsTr("Go to") + " " + v.label, hint: i < 10 ? mod + rail.keyFor(i) : " ", icon: v.icon,
                        group: go, home: true, run: () => showView(v.id) })
        }
        list.push({ label: qsTr("Mark all notifications read"), icon: "check", run: () => activity.markAllRead() })
        const filters = [["runs", qsTr("agent runs")], ["prs", qsTr("PRs")], ["alerts", qsTr("alerts")], ["briefs", qsTr("briefs")], ["chats", qsTr("chats")]]
        for (const f of filters)
            list.push({ label: qsTr("Timeline: only %1").arg(f[1]), icon: "timeline", section: qsTr("Timeline"), run: () => showTimeline(f[0]) })
        for (const m of backend.models)
            list.push({ label: qsTr("Model: %1").arg(m.id === "" ? qsTr("Default") : m.label), hint: backend.model === m.id ? qsTr("current") : m.group === "Antigravity" ? qsTr("Antigravity") : "",
                        icon: "bot", section: qsTr("Model"), run: () => { backend.model = m.id } })
        for (const level of backend.efforts)
            list.push({ label: qsTr("Effort: %1").arg(level === "" ? qsTr("Default") : level), hint: backend.effort === level ? qsTr("current") : "",
                        icon: "sliders", section: qsTr("Effort"), run: () => { backend.effort = level } })
        if (backend.canOpenTerminal && backend.currentId.length > 0)
            list.push({ label: qsTr("Continue this chat in the terminal"), icon: "terminal", run: () => backend.openInTerminal() })
        if (backend.canReadAloud)
            list.push({ label: backend.readAloud ? qsTr("Stop reading replies aloud") : qsTr("Read replies aloud"), icon: "volume",
                        run: () => { backend.readAloud = !backend.readAloud } })
        if (kit.available) {
            const s = kit.status
            const switches = [["voice", qsTr("voice")], ["wake", qsTr("the wake word")], ["gestures", qsTr("gestures")],
                              ["saver", qsTr("battery saver")], ["theme", qsTr("the live background")], ["nudges", qsTr("nudges")]]
            for (const sw of switches) {
                const on = !!s[sw[0]]
                list.push({ label: (on ? qsTr("Turn off %1") : qsTr("Turn on %1")).arg(sw[1]), icon: "toggle", section: qsTr("Controls"),
                            run: () => kit.setSwitch(sw[0], !on) })
            }
            if ((s.focus || "") === "") {
                list.push({ label: qsTr("Focus for 25 minutes"), icon: "clock", run: () => kit.startFocus(25) })
                list.push({ label: qsTr("Focus for 60 minutes"), icon: "clock", run: () => kit.startFocus(60) })
            } else {
                list.push({ label: qsTr("End focus"), icon: "stop", run: () => kit.stopFocus() })
            }
            list.push({ label: qsTr("Where was I?"), icon: "history", run: () => kit.whereWasI() })
            list.push({ label: qsTr("Look at the screen"), icon: "eye", run: () => kit.look() })
            list.push({ label: qsTr("Stop talking"), icon: "stop", run: () => kit.stopSpeaking() })
            list.push({ label: qsTr("Open the Jarvis terminal"), icon: "terminal", run: () => kit.openJarvisTerminal() })
            for (const a of kit.agents)
                list.push({ label: qsTr("Open agent: %1").arg(a.title), hint: a.repo, icon: "bot", section: qsTr("Agents"),
                            run: () => kit.openAgent(a.name) })
        }
        list.push({ label: qsTr("Settings"), hint: mod + ",", icon: "sliders", group: app, home: true, run: () => settings.open() })
        list.push({ label: qsTr("Keyboard shortcuts"), hint: "F1", icon: "keyboard", group: app, home: true, run: () => { helpVisible = true } })
        list.push({ label: qsTr("Check connections again"), icon: "refresh", run: () => connections.refresh() })
        list.push({ label: qsTr("Quit"), hint: mod + "Q", icon: "close", run: () => Qt.quit() })
        return list
    }
    // The palette's last row: a new chat that asks the typed text.
    function askJarvis(text) {
        showView("chat")
        startNewChat()
        backend.send(text)
    }
    // A command or example from the rail's views, into the message box.
    function usePrompt(text) {
        view = "chat"
        composer.setText(text)
        focusComposer()
    }
    function startNewChat() {
        backend.newChat()
        composer.clear()
        focusComposer()
    }

    // Plain Q would quit while typing a message, so quitting is Ctrl+Q here.
    Shortcut { sequence: "Ctrl+Q"; context: Qt.ApplicationShortcut; onActivated: Qt.quit() }
    // "?" only reaches this when the message box doesn't have focus (it types
    // a question mark there); F1 and Ctrl+/ work everywhere.
    Shortcut { sequences: ["?", "F1", "Ctrl+/"]; context: Qt.ApplicationShortcut; onActivated: win.helpVisible = !win.helpVisible }
    Shortcut { sequence: "Ctrl+N"; context: Qt.ApplicationShortcut; enabled: !backend.busy; onActivated: win.startNewChat() }
    Shortcut {
        sequence: "Ctrl+K"; context: Qt.ApplicationShortcut
        onActivated: { win.sidebarOpen = true; win.sidebarPeek = true; sidebar.focusSearch() }
    }
    Shortcut { sequence: "Ctrl+,"; context: Qt.ApplicationShortcut; onActivated: settings.open() }
    Shortcut { sequence: "Ctrl+O"; context: Qt.ApplicationShortcut; onActivated: backend.pickAttachments() }
    Shortcut {
        sequence: "Ctrl+D"; context: Qt.ApplicationShortcut; enabled: backend.canDictate
        onActivated: composer.dictate()
    }
    Shortcut { sequence: "Ctrl+B"; context: Qt.ApplicationShortcut; onActivated: win.toggleSidebar() }
    Shortcut { sequences: ["Ctrl+P", "Ctrl+Shift+P"]; context: Qt.ApplicationShortcut; onActivated: palette.opened ? palette.close() : win.openPalette() }
    Shortcut { sequence: "Ctrl+J"; context: Qt.ApplicationShortcut; onActivated: win.toggleNotifications() }
    // Views by number: Ctrl+1…9, 0 anywhere; plain 1…9, 0 when not typing.
    Instantiator {
        model: 10
        delegate: Shortcut {
            required property int index
            readonly property string key: String((index + 1) % 10)
            sequences: ["Ctrl+" + key, "Alt+" + key]
            context: Qt.ApplicationShortcut
            onActivated: if (index < win.viewOrder.length) { palette.close(); notifications.close(); win.showView(win.viewOrder[index]) }
        }
    }
    Instantiator {
        model: 10
        delegate: Shortcut {
            required property int index
            sequence: String((index + 1) % 10)
            context: Qt.ApplicationShortcut
            enabled: !win.typing && !win.overlayOpen
            onActivated: if (index < win.viewOrder.length) win.showView(win.viewOrder[index])
        }
    }
    Shortcut {
        sequence: "Esc"; context: Qt.ApplicationShortcut
        onActivated: {
            if (palette.opened) palette.close()
            else if (notifications.opened) notifications.close()
            else if (win.helpVisible) win.helpVisible = false
            else if (inspector.opened) { inspector.close(); if (win.view !== "chat" && viewLoader.item && viewLoader.item.focusList) viewLoader.item.focusList() }
            else if (settings.opened) settings.close()
            else if (win.view !== "chat") win.showView("chat")
            else if (backend.busy) backend.stop()
            else if (sidebar.searching || win.sidebarPeek) { sidebar.clearSearch(); win.sidebarPeek = false; win.focusComposer() }
            else win.focusComposer()
        }
    }

    Connections {
        target: backend
        function onProblem(message) { toasts.message(message, false) }
        function onCurrentChanged() { messages.followEnd = true }
    }
    Connections {
        target: kit
        function onProblem(message) { toasts.message(message, false) }
    }
    Connections {
        target: connections
        function onProblem(message) { toasts.message(message, false) }
        function onDone(message) { toasts.message(message, true) }
    }
    Connections {
        target: activity
        function onNotify(notification) { toasts.push(notification) }
    }

    // The HUD's numbers: switches every 15s, today's spend and agy's limits every minute, PRs
    // every half hour (it asks GitHub about every repo).
    Timer { interval: 15000; running: kit.available; repeat: true; triggeredOnStart: true; onTriggered: kit.refresh() }
    // Antigravity's limits ride on the same minute (agy reads them locally, no AI call).
    Timer {
        interval: 60000; running: kit.available || agyUsage.installed; repeat: true; triggeredOnStart: true
        onTriggered: { kit.loadTodayStats(); agyUsage.refresh() }
    }
    Timer { interval: 1800000; running: kit.hasWork; repeat: true; triggeredOnStart: true; onTriggered: kit.loadWork() }

    // Right-to-left languages mirror the window; the Translator sets the
    // application's layout direction.
    Item {
        anchors.fill: parent
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true

        RowLayout {
            anchors.fill: parent
            spacing: 0

            KitRail {
                id: rail
                Layout.fillHeight: true
                Layout.preferredWidth: implicitWidth
                current: win.view
                onChosen: (view) => win.showView(view)
            }

            Rectangle {
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                color: theme.border
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                Hud {
                    id: hud
                    Layout.fillWidth: true
                    notificationsOpen: notifications.opened
                    compact: win.compact
                    onViewRequested: (view) => win.showView(view)
                    onTimelineRequested: (filter) => win.showTimeline(filter)
                    onPaletteRequested: win.openPalette()
                    onNotificationsRequested: win.toggleNotifications()
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 0

                    ConversationSidebar {
                        id: sidebar
                        Layout.fillHeight: true
                        Layout.preferredWidth: 272
                        visible: win.sidebarVisible && win.view === "chat"
                        onChosen: { win.sidebarPeek = false; win.focusComposer() }
                        onNewChatRequested: win.startNewChat()
                        onSettingsRequested: settings.open()
                    }

                    Rectangle {
                        Layout.fillHeight: true
                        Layout.preferredWidth: 1
                        color: theme.border
                        visible: sidebar.visible
                    }

                    // The view area slides in a touch on every switch (140ms).
                    Item {
                        id: stage
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        transform: Translate { id: stageShift }
                        ParallelAnimation {
                            id: stageIn
                            NumberAnimation { target: stage; property: "opacity"; from: 0.35; to: 1; duration: 140; easing.type: Easing.OutCubic }
                            NumberAnimation { target: stageShift; property: "x"; from: 14; to: 0; duration: 140; easing.type: Easing.OutCubic }
                        }

                        Loader {
                            id: viewLoader
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.right: win.compact ? parent.right : inspector.left
                            focus: win.view !== "chat"
                            visible: win.view !== "chat"
                            active: visible
                            sourceComponent: win.view === "timeline" ? timelineView
                                           : win.view === "foryou" ? forYouView
                                           : win.view === "today" ? todayView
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
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.right: win.compact ? parent.right : inspector.left

                            ColumnLayout {
                                anchors.fill: parent
                                spacing: 0

                                ChatHeader {
                                    Layout.fillWidth: true
                                    scrolledContent: messages.visible && messages.contentY - messages.originY > 2
                                    onSettingsRequested: settings.open()
                                    onSidebarToggled: win.toggleSidebar()
                                }

                                Item {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true

                                    WelcomePane {
                                        anchors.fill: parent
                                        visible: backend.entries.count === 0
                                        onEntryChosen: (entry) => win.openEntry(entry)
                                        onTimelineRequested: win.showTimeline("all")
                                        onProjectRequested: (project) => { win.showTimeline("all"); activity.query = project }
                                        onForYouRequested: win.showView("foryou")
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
                                        onEditRequested: (text) => { composer.setText(text); win.focusComposer() }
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
                                anchors.margins: theme.sp(8)
                                visible: drop.containsDrag
                                color: theme.accentSoft
                                border.color: theme.accentBorder
                                border.width: 1.5
                                radius: theme.radiusLg
                                Text {
                                    anchors.centerIn: parent
                                    text: qsTr("Drop to attach")
                                    color: theme.strong
                                    font.pixelSize: theme.textBase
                                    font.weight: Font.Medium
                                }
                            }
                        }

                        // In a narrow window the inspector floats: a soft edge shadow.
                        Rectangle {
                            visible: win.compact && inspector.visible
                            anchors.right: inspector.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: theme.sp(20)
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0; color: "transparent" }
                                GradientStop { position: 1; color: Qt.alpha(theme.shadow, Qt.color(theme.shadow).a * 0.6) }
                            }
                        }
                        Inspector {
                            id: inspector
                            floating: win.compact
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            onAskRequested: (title, path) => win.askAbout(title, path)
                        }
                    }
                }
            }
        }

        // Toasts stack in the top-right corner, under the HUD.
        ToastStack {
            id: toasts
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: hud.height + theme.sp(8)
            anchors.rightMargin: theme.sp(12)
            width: Math.min(320, parent.width - 120)
            z: 10
            onOpened: (action) => win.openAction(action)
        }
    }

    SettingsPanel { id: settings; objectName: "settings"; onClosed: win.focusComposer() }

    CommandPalette { id: palette; onClosed: if (win.view === "chat") win.focusComposer(); onAskRequested: (text) => win.askJarvis(text); onAddStepRequested: (text) => { kit.addHuman(text); win.showView("foryou") } }
    NotificationCenter { id: notifications; onEntryOpened: (action) => win.openAction(action) }

    Component {
        id: timelineView
        TimelineView {
            onEntryOpened: (entry) => {
                const action = entry.action || {}
                if (action.type === "chat") win.openAction(action)
                else win.openEntry(entry)
            }
            // With the inspector open, ↑/↓ walk through the entries in it.
            onCurrentEntryChanged: (entry) => { if (inspector.opened && entry && (entry.action || {}).type !== "chat") inspector.show(entry) }
        }
    }
    Component { id: todayView; TodayView {} }
    Component { id: forYouView; ForYouView { onOpenRequested: (item) => win.openStep(item) } }
    Component { id: workView; WorkView {} }
    Component { id: agentsView; AgentsView { onReadRequested: (title, markdown) => inspector.showText(title, markdown) } }
    Component { id: nightView; NightView { onReadRequested: (title, markdown) => inspector.showText(title, markdown) } }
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

    Component.onCompleted: focusComposer()
}
