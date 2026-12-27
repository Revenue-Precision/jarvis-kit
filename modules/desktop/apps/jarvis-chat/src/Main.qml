import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import QtQml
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
    // A real Mac (not the Mac look on Linux): what differs by system, not by look.
    readonly property bool onMac: Qt.platform.os === "osx" || Qt.platform.os === "macos"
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
                                        || (paletteLoader.item !== null && paletteLoader.item.opened)
                                        || (settingsWindowLoader.item !== null && settingsWindowLoader.item.visible === true)

    function focusComposer() { composer.focusInput() }
    function toggleSidebar() {
        if (isMac) { toggleMacSidebar(); return }   // the palette's Show or Hide the Sidebar
        if (sidebarVisible) { sidebarOpen = false; sidebarPeek = false }
        else { sidebarOpen = true; sidebarPeek = compact }
    }
    function showView(name) {
        // Asking for Pictures by name (jarvis-image, --view pictures) switches the hidden page on.
        if (name === "pictures" && !backend.showPictures) backend.showPictures = true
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

    // The command palette: the Mac one (MacCommandPalette.qml) or the Linux one, filled from paletteEntries().
    function openPalette() {
        notifications.close()
        if (isMac) { if (paletteLoader.item) paletteLoader.item.open(); return }
        palette.openWith(paletteEntries())
    }
    // A line for the person: the Mac toast, or the Linux toast stack.
    function say(message, ok) {
        if (isMac) toast.show(message, ok === true)
        else toasts.message(message, ok === true)
    }
    function toggleNotifications() {
        if (notifications.opened) notifications.close()
        else { palette.close(); if (paletteLoader.item) paletteLoader.item.close(); notifications.open() }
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
        if (typeof models !== "undefined" && models.installed)
            list.push({ label: qsTr("Settings › Models: connect other models"), icon: "sliders", group: app, run: () => openSettings("models") })
        list.push({ label: qsTr("Keyboard shortcuts"), hint: "F1", icon: "keyboard", group: app, home: true, run: () => { helpVisible = true } })
        list.push({ label: qsTr("Check connections again"), icon: "refresh", run: () => connections.refresh() })
        list.push({ label: qsTr("Quit"), hint: mod + "Q", icon: "close", run: () => Qt.quit() })
        return list
    }
    // The Mac palette's first rows while the inspector is open: its actions by name.
    function inspectorRows() {
        if (!inspector.opened) return []
        const list = []
        if (inspector.canRestart && !inspector.restarted)
            list.push({ title: qsTr("Restart This Run"), icon: "retry", run: () => inspector.restart() })
        if (inspector.prUrl.length > 0)
            list.push({ title: qsTr("Open Its Pull Request"), icon: "work", run: () => Qt.openUrlExternally(inspector.prUrl) })
        if (inspector.canReview)
            list.push({ title: inspector.reviewed ? qsTr("Mark as Not Reviewed") : qsTr("Mark Reviewed"), icon: "check",
                        run: () => inspector.toggleReviewed() })
        list.push({ title: qsTr("Ask Jarvis About This"), icon: "compose", run: () => askAbout(inspector.title, inspector.filePath) })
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
        "foryou": qsTr("For You"), "timeline": qsTr("Timeline"),
        "today": qsTr("Today"), "work": qsTr("Work"), "agents": qsTr("Agents"), "night": qsTr("Night"),
        "usage": qsTr("Usage"), "pictures": qsTr("Pictures"), "commands": qsTr("Commands"), "controls": qsTr("Controls"),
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
    // The conversation that holds a Claude session (its id). A session that was never a chat here
    // (one started in a terminal) has no conversation: say so, and stay where the window is.
    function openSessionChat(session) {
        if (backend.openSession(session)) showView("chat")
        else say(qsTr("That session isn't one of the conversations here. It may be running in a terminal."), false)
    }
    // A new chat that carries on from a report (a job's result, a brief): the
    // report attached, in the job's own folder when it had one, ready to type.
    function continueFromReport(path) {
        startNewChat()
        backend.newChatIn(kit.reportFolder(path))
        backend.attachUrls(["file://" + path])
        composer.setText(qsTr("About the attached report:") + " ")
        focusComposer()
    }
    // Settings › Models is one screen on both looks (the Linux Settings panel has no models page).
    function openSettings(tab) {
        if (isMac || tab === "models") {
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
    // Mac: ⌘F finds a chat in the sidebar, ⌘1–⌘7 go to the views, ⌃⌘S shows or
    // hides the sidebar, ⌘R refreshes the view.
    Shortcut {
        sequence: "Ctrl+F"; context: Qt.ApplicationShortcut; enabled: isMac
        onActivated: { win.macSidebarOpen = true; macSidebarLoader.item.showFilter() }
    }
    // The Mac look's view keys: ⌘1–⌘8 on a Mac; on Linux the same and Ctrl+8/9/0 for
    // Pictures (when enabled), Commands, Controls, Connections, with Alt and plain digit too.
    readonly property var macViewKeys: backend.showPictures
        ? ["today", "work", "agents", "night", "usage", "foryou", "timeline", "pictures", "commands", "controls"]
        : ["today", "work", "agents", "night", "usage", "foryou", "timeline", "commands", "controls", "connections"]
    function macViewShown(name) {
        return name === "today" || name === "agents" ? kit.available
             : name === "work" ? kit.hasWork : name === "night" ? kit.hasNight
             : name === "usage" ? kit.available || agyUsage.installed
             : name === "foryou" ? kit.hasHuman || kit.hasInterview
             : name === "timeline" ? activity.available
             : name === "pictures" ? backend.showPictures
             : name === "controls" ? kit.available
             : true
    }
    // "⌘3" for a view's key in the Mac look (MacToolTip and the palette show it as Ctrl+3 on Linux), or "".
    function macViewKey(name) {
        const i = macViewKeys.indexOf(name)
        if (i < 0 || ((onMac || isWindows) && i > 7)) return ""
        return "⌘" + String((i + 1) % 10)
    }
    Instantiator {
        model: isMac && !win.onMac && !isWindows ? 10 : 0
        delegate: QtObject {
            required property int index
            readonly property string key: String((index + 1) % 10)
            readonly property string name: win.macViewKeys[index]
            property Shortcut withMod: Shortcut {
                sequences: ["Ctrl+" + key, "Alt+" + key]
                context: Qt.ApplicationShortcut
                enabled: win.macViewShown(name)
                onActivated: { notifications.close(); win.showView(name) }
            }
            property Shortcut plain: Shortcut {
                sequence: key
                context: Qt.ApplicationShortcut
                enabled: !win.typing && !win.overlayOpen && win.macViewShown(name)
                onActivated: win.showView(name)
            }
        }
    }
    Repeater {
        model: isMac && (win.onMac || isWindows) ? [["Ctrl+1", "today", kit.available], ["Ctrl+2", "work", kit.hasWork], ["Ctrl+3", "agents", kit.available],
                        ["Ctrl+4", "night", kit.hasNight], ["Ctrl+5", "usage", kit.available],
                        ["Ctrl+6", "foryou", kit.hasHuman || kit.hasInterview], ["Ctrl+7", "timeline", activity.available],
                        ["Ctrl+8", "pictures", backend.showPictures]] : []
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
    Shortcut { sequences: ["Ctrl+P", "Ctrl+Shift+P"]; context: Qt.ApplicationShortcut; onActivated: !isMac && palette.opened ? palette.close() : win.openPalette() }
    Shortcut { sequence: "Ctrl+J"; context: Qt.ApplicationShortcut; onActivated: win.toggleNotifications() }
    // Views by number (Linux): Ctrl+1…9, 0 anywhere; plain 1…9, 0 when not typing. (The Mac shell has ⌘1–⌘7 above.)
    Instantiator {
        model: isMac ? 0 : 10
        delegate: Shortcut {
            required property int index
            readonly property string key: String((index + 1) % 10)
            sequences: ["Ctrl+" + key, "Alt+" + key]
            context: Qt.ApplicationShortcut
            onActivated: if (index < win.viewOrder.length) { palette.close(); notifications.close(); win.showView(win.viewOrder[index]) }
        }
    }
    Instantiator {
        model: isMac ? 0 : 10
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
            // Mac: this shortcut also takes Esc in the Settings window, which
            // closes its open pop-up, else the window itself.
            if (isMac && settingsWindowLoader.item && settingsWindowLoader.item.active) settingsWindowLoader.item.handleEscape()
            else if (palette.opened) palette.close()
            else if (notifications.opened) notifications.close()
            else if (win.helpVisible) win.helpVisible = false
            // Mac: an open menu, pop-up button menu, sheet, the delete sheet or the palette
            // closes first (one Esc may close, on top), and nothing else happens.
            else if (isMac && theme.closeTopPopup(win.Overlay.overlay)) {}
            else if (paletteLoader.item && paletteLoader.item.opened) paletteLoader.item.close()
            else if (reader.opened) reader.close()
            else if (inspector.opened) { inspector.close(); if (win.view !== "chat" && viewLoader.item && viewLoader.item.focusList) viewLoader.item.focusList() }
            else if (settings.opened) settings.close()
            else if ((win.view === "agents" || win.view === "pictures") && viewLoader.item && viewLoader.item.closeTop && viewLoader.item.closeTop()) {}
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
        function onProblem(message) { win.say(message, false) }
        function onCurrentChanged() { messages.followEnd = true }
        function onSettingsChanged() { if (!backend.showPictures && win.view === "pictures") win.showView("chat") }
        // A chat left answering in the background is done.
        function onFinishedElsewhere(id, title, ok) {
            const name = title.length > 0 ? title : qsTr("Untitled chat")
            if (ok) win.say(qsTr("Jarvis answered in “%1”.").arg(name), true)
            else win.say(qsTr("“%1” stopped before Jarvis could finish.").arg(name), false)
        }
    }
    Connections {
        target: typeof pictures !== "undefined" ? pictures : null
        function onProblem(message) { win.say(message, false) }
        function onDone(message) { win.say(message, true) }
    }
    Connections {
        target: kit
        function onProblem(message) { win.say(message, false) }
        function onDone(message) { win.say(message, true) }
        // An agent, opened as a chat in place of a terminal.
        function onAgentChatReady(about) {
            if (!backend.startAgentChat(about)) return
            win.showView("chat")
            win.focusComposer()
        }
    }
    Connections {
        target: connections
        function onProblem(message) { win.say(message, false) }
        function onDone(message) { win.say(message, true) }
    }
    Connections {
        target: kit
        // The timeline opens on Progress where this install tracks projects.
        property bool done: false
        function onBetterChanged() {
            if (done || !(kit.better.projects || []).length) return
            done = true
            if (activity.filter === "all" && win.view !== "timeline") activity.filter = "progress"
        }
        Component.onCompleted: kit.loadBetter()
    }
    Connections {
        target: activity
        // Mac: run notifications reach the desktop (the island and Notification Centre), not a toast.
        // On Linux in the Mac look they come as toasts, as in the default look.
        function onNotify(notification) { if (!isMac || !win.onMac) toasts.push(notification) }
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
    // Settings › Models: what a change there said.
    Connections {
        target: typeof models !== "undefined" ? models : null
        function onProblem(message) { win.say(message, false) }
        function onDone(message) { win.say(message, true) }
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
        // "jarvis-chat --conversation SESSION" (a click on a session in Needs You): that conversation.
        function onConversationRequested(session) {
            win.openSessionChat(session)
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
                    keyFor: (view) => win.macViewKey(view)
                }
            }

            // Linux: the rail of views, the HUD over the content, the chat list.
            KitRail {
                id: rail
                visible: !isMac
                Layout.fillHeight: true
                Layout.preferredWidth: isMac ? 0 : implicitWidth
                current: win.view
                onChosen: (view) => win.showView(view)
            }

            Rectangle {
                visible: !isMac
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
                    visible: !isMac
                    Layout.fillWidth: true
                    Layout.preferredHeight: isMac ? 0 : implicitHeight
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
                        visible: !isMac && win.sidebarVisible && win.view === "chat"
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

                        // Mac: the content's own background and, above the view or the chat, the
                        // toolbar row (before the content, so Tab and VoiceOver go sidebar,
                        // toolbar, content).
                        Rectangle {
                            visible: isMac
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.right: win.compact ? parent.right : inspector.left
                            color: win.macViewItem && win.macViewItem.macBackground !== undefined ? win.macViewItem.macBackground
                                                                                                  : theme.background
                        }
                        Loader {
                            id: macToolbarLoader
                            active: isMac
                            visible: isMac
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.right: win.compact ? parent.right : inspector.left
                            height: isMac ? Mac.size.toolbar : 0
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
                                // Linux: the notification centre's bell (a Mac has Notification Centre)
                                showBell: !win.onMac && activity.available
                                unread: activity.unread
                                notificationsOpen: notifications.opened
                                onNotificationsRequested: win.toggleNotifications()
                            }
                        }

                        Loader {
                            id: viewLoader
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.right: win.compact ? parent.right : inspector.left
                            // Mac: under the toolbar row
                            anchors.topMargin: isMac ? Mac.size.toolbar : 0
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
                                           : win.view === "pictures" ? picturesView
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
                            anchors.topMargin: isMac ? Mac.size.toolbar : 0

                            ColumnLayout {
                                anchors.fill: parent
                                spacing: 0

                                ChatHeader {
                                    visible: !isMac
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
                        // The run and report inspector (For you, Timeline, the HUD), on both looks.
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

        // Linux: toasts stack in the top-right corner, under the HUD.
        ToastStack {
            id: toasts
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: (isMac ? Mac.size.toolbar : hud.height) + theme.sp(8)
            anchors.rightMargin: theme.sp(12)
            width: Math.min(320, parent.width - 120)
            z: 10
            onOpened: (action) => win.openAction(action)
        }
        // Mac: the one toast, centred on the content (Toast.qml).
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
    // ⌘K and ⌘, on a Mac (MacCommandPalette.qml, SettingsWindow.qml).
    Loader {
        id: paletteLoader
        active: isMac
        sourceComponent: MacCommandPalette { objectName: "palette"; shell: win }
    }
    Loader {
        id: settingsWindowLoader
        active: false
        sourceComponent: SettingsWindow { shell: win }
    }

    SettingsPanel { id: settings; objectName: "settings"; onClosed: win.focusComposer() }
    ReaderPopup { id: reader; objectName: "reader"; onContinueRequested: (path) => win.continueFromReport(path) }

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
    // The Agents tab remembers Map, Cards or List while the window is open.
    property string agentsMode: "map"
    // A report to read: the Mac reader sheet, or the inspector beside the view.
    function readReport(title, markdown, path) { if (isMac) reader.show(title, markdown, path); else inspector.showText(title, markdown, path) }
    Component {
        id: agentsView
        AgentsView {
            appTheme: theme
            mode: win.agentsMode
            onModeChanged: win.agentsMode = mode
            onReadRequested: (title, markdown, path) => win.readReport(title, markdown, path)
        }
    }
    Component { id: nightView; NightView { onReadRequested: (title, markdown, path) => win.readReport(title, markdown, path) } }
    Component { id: usageView; UsageView {} }
    Component { id: picturesView; PicturesView {} }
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
        const session = typeof viewRequests !== "undefined" && viewRequests.initialConversation ? viewRequests.initialConversation : ""
        if (session) openSessionChat(session)
        else if (agent) openAgentChat(agent.split(":")[0], agent.split(":").slice(1).join(":"))
        else if (report) continueFromReport(report)
        else if (asked) showView(asked)
        else focusComposer()
        // The window froze and was opened again (watchdog.h): back on the chat it had open, and it says so.
        if (typeof restartedAfterFreeze !== "undefined" && restartedAfterFreeze) {
            if (!session && !agent && !report && !asked && restartedConversation) openChat(restartedConversation)
            Qt.callLater(() => say(qsTr("Jarvis Chat froze and reopened itself. If a reply was cut short, send “continue”."), false))
        }
    }
}
