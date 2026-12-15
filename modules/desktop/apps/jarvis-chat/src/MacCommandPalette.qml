import QtQuick
import QtQuick.Controls
import "mac"
import "mac/Keys.js" as KeyNames

// The command palette, ⌘K on a Mac (SPEC 4.11, the `palette` picture): one
// field that reaches every view, the agents' actions, the window's commands,
// your slash commands and skills, the chats (titles and what was said) and
// every Settings tab. ↑ ↓ choose, ↩ opens or runs, ⌘↩ runs the selected
// agent now, esc closes; ⌘1–⌘5 still go straight to the views.
//
// It talks to the window only through `shell` (Main.qml), whose functions are:
//   shell.showView(name)        "chat", "today", "work", "agents", "night", "usage", "foryou", "timeline", "guide"
//   shell.openChat(id)          a saved chat
//   shell.startNewChat()
//   shell.openSettings(tab)     "general", "voice", "island", "connections", "models", "agents", "shortcuts", "advanced"
//   shell.usePrompt(text)       text into the message box
//   shell.toggleSidebar()       on a Mac the one sidebar (Main.qml)
//   shell.showShortcuts()
Popup {
    id: root
    property var shell
    property int selected: 0
    // what was typed, trimmed and in lower case; its words
    readonly property string query: field.text.trim().toLowerCase()
    readonly property var words: query.length > 0 ? query.split(/\s+/) : []
    // read when the palette opens
    property var slashCommands: []
    // the chats: all of them, and those the words find (in the title or in what was said)
    property var allChats: []
    property var foundChats: []

    parent: Overlay.overlay
    width: Math.min(640, (parent ? parent.width : 640) - 48)
    x: parent ? Math.round((parent.width - width) / 2) : 0
    // 150 from the top; in a short window just under the toolbar, and the list
    // never runs past the window's bottom
    y: parent && parent.height < 640 ? Mac.size.toolbar + 12 : 150
    readonly property real listRoom: (parent ? parent.height : 800) - y - 52 - 34 - 24
    padding: 0
    modal: false
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    onAboutToShow: {
        slashCommands = kit.slashCommands(backend.currentFolder)
        if (kit.hasAgentsView && !kit.agentsViewLoaded) kit.loadAgentsView()
        field.text = ""
        allChats = searchChats("")
        foundChats = allChats
    }
    onOpened: { field.forceActiveFocus(); selected = firstSelectable(0, 1) }
    onQueryChanged: if (opened) chatSearch.restart()

    // The chat search is the backend's (it looks inside the chats too), asked for these
    // words alone: the sidebar's own filter is not touched, and the answer is the
    // palette's to keep (the sidebar's list would change under it).
    function searchChats(words) { return backend.findChats(words) }
    Timer {
        id: chatSearch
        interval: 120
        onTriggered: root.foundChats = root.query.length > 0 ? root.searchChats(root.query) : root.allChats
    }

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

    // ⌘1–⌘5 (Main.qml) change the view while the palette is open: it closes.
    Connections {
        target: root.shell || null
        ignoreUnknownSignals: true
        function onViewChanged() { if (root.opened) root.close() }
    }

    // ---- helpers ----
    // Where a typed word starts a word of the text ("day" finds "End-of-day", not "today"), or -1.
    function wordAt(lower, w) {
        for (let at = lower.indexOf(w); at >= 0; at = lower.indexOf(w, at + 1))
            if (at === 0 || !/[a-z0-9\u00c0-\u024f]/.test(lower.charAt(at - 1)))
                return at
        return -1
    }
    function hasWords(text) {
        const lower = String(text || "").toLowerCase()
        return words.every(w => wordAt(lower, w) >= 0)
    }
    // A view's key from the window ("⌘8"), or "" where the window has none.
    function viewKey(view) { return shell && typeof shell.macViewKey === "function" ? shell.macViewKey(view) : "" }
    function matches(item) {
        // a row with `typed` waits for words (the long lists: switches, steps, filters)
        if (words.length === 0) return !item.typed
        return hasWords(item.title + " " + (item.subtitle || "") + " " + (item.keywords || ""))
    }
    function escaped(text) {
        return String(text).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
    }
    // The text with each typed word in Semibold (StyledText).
    function highlighted(text) {
        text = String(text || "")
        if (words.length === 0) return escaped(text)
        const lower = text.toLowerCase()
        const marks = []
        for (const w of words) {
            const at = wordAt(lower, w)
            if (at >= 0) marks.push([at, at + w.length])
        }
        marks.sort((a, b) => a[0] - b[0])
        let out = "", from = 0
        for (const m of marks) {
            if (m[0] < from) continue
            out += escaped(text.slice(from, m[0])) + "<b>" + escaped(text.slice(m[0], m[1])) + "</b>"
            from = m[1]
        }
        return out + escaped(text.slice(from))
    }
    function ago(ms) {
        if (!ms) return qsTr("Hasn't run yet")
        const minutes = Math.max(0, Math.round((Date.now() - ms) / 60000))
        if (minutes < 1) return qsTr("Ran just now")
        if (minutes < 60) return qsTr("Ran %1 min ago").arg(minutes)
        if (minutes < 60 * 24) return qsTr("Ran %1 h ago").arg(Math.round(minutes / 60))
        return qsTr("Ran %1 d ago").arg(Math.round(minutes / 1440))
    }
    function count(n, one, many) { return n === 1 ? one : many.arg(n) }
    // Type into the field (the tests and the renderer's pictures).
    function search(text) { field.text = text }

    // ---- what it can reach ----
    readonly property var goTo: [
        { title: qsTr("Today"), icon: "sun", keys: "⌘1", run: () => shell.showView("today"), show: kit.available,
          subtitle: qsTr("Your day, the morning brief and what agents did"), keywords: "home brief" },
        { title: qsTr("Work"), icon: "work", keys: "⌘2", run: () => shell.showView("work"), show: kit.hasWork,
          subtitle: kit.prs.length > 0 ? count(kit.prs.length, qsTr("1 pull request to review"), qsTr("%1 pull requests to review"))
                                       : qsTr("Pull requests and the backlog"), keywords: "pull request pr backlog review" },
        { title: qsTr("Agents"), icon: "agents", keys: "⌘3", run: () => shell.showView("agents"), show: kit.available,
          subtitle: kit.agentsView && kit.agentsView.waiting > 0 ? qsTr("%1 need you").arg(kit.agentsView.waiting)
                                                                 : qsTr("Every agent and background job"), keywords: "jobs map" },
        { title: qsTr("Night"), icon: "moon", keys: "⌘4", run: () => shell.showView("night"), show: kit.hasNight,
          subtitle: kit.night.length > 0 ? count(kit.night.length, qsTr("1 task on tonight's list"), qsTr("%1 tasks on tonight's list"))
                                         : qsTr("Work for tonight"), keywords: "tonight overnight" },
        { title: qsTr("Usage"), icon: "chart", keys: "⌘5", run: () => shell.showView("usage"), show: kit.available || agyUsage.installed,
          subtitle: qsTr("What Jarvis was used for, and what it cost"), keywords: "cost stats" },
        { title: qsTr("For You"), icon: "tray", keys: "⌘6", run: () => shell.showView("foryou"), show: kit.hasHuman || kit.hasInterview,
          subtitle: kit.humanOpen > 0 ? count(kit.humanOpen, qsTr("1 step only you can do"), qsTr("%1 steps only you can do"))
                                      : qsTr("Steps only you can do"), keywords: "human inbox steps loop" },
        { title: qsTr("Timeline"), icon: "list", keys: "⌘7", run: () => shell.showView("timeline"), show: activity.available,
          subtitle: qsTr("Everything that happened, newest first"), keywords: "activity history log" },
        { title: qsTr("Pictures"), icon: "image", keys: "⌘8", run: () => shell.showView("pictures"), show: backend.showPictures,
          subtitle: qsTr("Nano Banana picture studio"), keywords: "images studio generate banana" },
        { title: qsTr("Chat"), icon: "bubble", run: () => shell.showView("chat"), show: true,
          subtitle: backend.currentTitle.length > 0 ? backend.currentTitle : qsTr("The message box"), keywords: "message" },
        { title: qsTr("Jarvis Guide"), icon: "book", run: () => shell.showView("guide"), show: true,
          subtitle: qsTr("How to use Jarvis"), keywords: "help" },
        // Linux: the default look's views of their own (on a Mac they are Settings tabs, below)
        { title: qsTr("Commands"), icon: "slash", keys: root.viewKey("commands"), run: () => shell.showView("commands"),
          show: !KeyNames.onMac() && !isWindows, subtitle: qsTr("Slash commands, skills and things to ask"), keywords: "skills slash" },
        { title: qsTr("Controls"), icon: "toggle", keys: root.viewKey("controls"), run: () => shell.showView("controls"),
          show: !KeyNames.onMac() && !isWindows && kit.available, subtitle: qsTr("Voice, wake word, gestures, live background, nudges, animation"),
          keywords: "switches voice wake gestures saver motion animation" },
        { title: qsTr("Connections"), icon: "plug", keys: root.viewKey("connections"), run: () => shell.showView("connections"),
          show: !KeyNames.onMac() && !isWindows, subtitle: qsTr("Gmail, Calendar, GitHub, Vercel, the Hub, MCP servers"), keywords: "connect sign in links" },
    ]
    readonly property var windowCommands: [
        { title: qsTr("New Chat"), icon: "compose", keys: "⌘N", run: () => shell.startNewChat() },
        { title: qsTr("Show or Hide the Sidebar"), icon: "sidebar", keys: "⌃⌘S", run: () => shell.toggleSidebar(), show: true },
        { title: qsTr("Change Working Folder…"), icon: "folder", run: () => backend.pickFolder(), show: true,
          subtitle: backend.displayFolder, keywords: "directory project" },
        { title: qsTr("Continue in Terminal"), icon: "terminal", run: () => backend.openInTerminal(),
          show: backend.canOpenTerminal && backend.currentId.length > 0 && !backend.busy, subtitle: qsTr("This chat, in a terminal") },
        { title: backend.readAloud ? qsTr("Stop Reading Replies Aloud") : qsTr("Read Replies Aloud"), icon: "speaker",
          run: () => backend.readAloud = !backend.readAloud, show: backend.canReadAloud, keywords: "voice speak" },
        { title: qsTr("Stop Talking"), icon: "stop", keys: KeyNames.onMac() ? "⌃⌥." : "", run: () => kit.stopSpeaking(),
          show: kit.available && !!kit.status.speaking, keywords: "quiet" },
        { title: qsTr("Look at This Window"), icon: "eye", keys: KeyNames.onMac() && !isWindows ? "⌃⌥L" : "", run: () => kit.look(), show: kit.available,
          keywords: "window screenshot" },
        { title: qsTr("Where Was I?"), icon: "retry", run: () => kit.whereWasI(), show: kit.available, keywords: "resume context" },
        { title: qsTr("Keyboard Shortcuts"), icon: "keyboard", keys: "⌘/", run: () => shell.showShortcuts(), show: true, keywords: "keys help" },
        { title: qsTr("Notifications"), icon: "bell", keys: "⌘J", run: () => shell.toggleNotifications(), show: activity.available,
          subtitle: activity.unread > 0 ? qsTr("%1 unread").arg(activity.unread) : "", keywords: "bell unread alerts" },
        { title: qsTr("Mark All Notifications Read"), icon: "check", run: () => activity.markAllRead(),
          show: activity.available && activity.unread > 0, typed: true, keywords: "notifications bell" },
        { title: qsTr("Answer Today's Question"), icon: "bubble", run: () => shell.showView("foryou"),
          show: !!kit.question.waiting, subtitle: kit.question.text || "", keywords: "for you daily question" },
        { title: qsTr("Ask Today's Question Now"), icon: "bubble", run: () => { kit.askQuestionNow(); shell.showView("foryou") },
          show: kit.hasInterview && !kit.question.waiting && !kit.question.asked && !kit.questionBusy, typed: true,
          keywords: "for you daily question interview" },
        { title: qsTr("Ask the Last Message Again"), icon: "retry", run: () => { backend.retry(); shell.focusComposer() },
          show: shell && shell.view === "chat" && !backend.busy && backend.entries.count > 0, typed: true, keywords: "retry again" },
        { title: qsTr("Focus for 25 Minutes"), icon: "timer", run: () => kit.startFocus(25),
          show: kit.available && (kit.status.focus || "") === "", typed: true, keywords: "timer pomodoro" },
        { title: qsTr("Focus for 60 Minutes"), icon: "timer", run: () => kit.startFocus(60),
          show: kit.available && (kit.status.focus || "") === "", typed: true, keywords: "timer pomodoro hour" },
        { title: qsTr("End Focus"), icon: "stop", run: () => kit.stopFocus(),
          show: kit.available && (kit.status.focus || "") !== "", keywords: "timer" },
        { title: qsTr("Open the Jarvis Terminal"), icon: "terminal", run: () => kit.openJarvisTerminal(),
          show: kit.available, typed: true, keywords: "session claude main" },
        { title: qsTr("Check Connections Again"), icon: "retry", run: () => connections.refresh(), show: true, typed: true,
          keywords: "links refresh connect" },
        { title: qsTr("Quit Jarvis"), icon: "power", keys: "⌘Q", run: () => Qt.quit(), show: true, typed: true, keywords: "exit close" },
    ]
    // The kit's switches (the default look's Controls), by name: "Turn Off Voice".
    readonly property var switchRows: {
        if (!kit.available) return []
        const st = kit.status
        const names = [["voice", qsTr("Voice")], ["wake", qsTr("the Wake Word")], ["gestures", qsTr("Gestures")],
                       ["saver", qsTr("Battery Saver")], ["theme", qsTr("the Live Background")], ["nudges", qsTr("Nudges")]]
        return names.map(n => {
            const on = !!st[n[0]]
            return { title: (on ? qsTr("Turn Off %1") : qsTr("Turn On %1")).arg(n[1]), icon: "toggle", typed: true,
                     subtitle: on ? qsTr("On now") : qsTr("Off now"), keywords: "controls switch " + n[0],
                     run: () => kit.setSwitch(n[0], !on) }
        })
    }
    // The chat's model and effort by name: "Model: Opus 5.5", "Effort: High" (the model menu's rows).
    readonly property var modelRows: backend.models.map(m => ({
        title: qsTr("Model: %1").arg(m.id === "" ? qsTr("Default") : m.label), icon: "sparkle", typed: true,
        subtitle: backend.model === m.id ? qsTr("Current") : m.group === "Antigravity" ? qsTr("Antigravity") : "",
        keywords: "model switch " + (m.group || ""), run: () => { backend.model = m.id } }))
        .concat(backend.efforts.map(e => ({
        title: qsTr("Effort: %1").arg(e === "" ? qsTr("Default") : e), icon: "sparkle", typed: true,
        subtitle: backend.effort === e ? qsTr("Current") : "", keywords: "effort thinking", run: () => { backend.effort = e } })))
    // Timeline filters: "Timeline: Only PRs".
    readonly property var timelineRows: !activity.available ? [] : [
        ["runs", qsTr("Agent Runs")], ["prs", qsTr("PRs")], ["alerts", qsTr("Alerts")], ["briefs", qsTr("Briefs")], ["chats", qsTr("Chats")]
    ].map(f => ({ title: qsTr("Timeline: Only %1").arg(f[1]), icon: "list", typed: true, keywords: "filter",
                  run: () => shell.showTimeline(f[0]) }))
    readonly property var settingsTabs: [
        { title: qsTr("General Settings"), icon: "gear", keys: "⌘,", tab: "general",
          subtitle: qsTr("Working folder, language, reading aloud") },
        { title: qsTr("Voice Settings"), icon: "wave", tab: "voice", subtitle: qsTr("Voice replies, wake word, task nudges"),
          keywords: "controls mic" },
        { title: KeyNames.onMac() || isWindows ? qsTr("Island Settings") : qsTr("HUD and Animation Settings"), icon: "capsule", tab: "island",
          subtitle: KeyNames.onMac() || isWindows ? qsTr("The island, the rings, animation") : qsTr("The live background, animation"),
          keywords: "controls hud motion" },
        { title: qsTr("Connections Settings"), icon: "plug", tab: "connections",
          subtitle: qsTr("Gmail, Calendar, GitHub, Vercel, the Hub, MCP servers"), keywords: "connect sign in" },
        { title: qsTr("Models Settings"), icon: "sparkle", tab: "models",
          subtitle: qsTr("ChatGPT, Gemini, Grok, a model on this computer"), keywords: "connect api key ollama routing local llm" },
        { title: qsTr("Agents Settings"), icon: "agents", tab: "agents", subtitle: qsTr("Notes, improvements, which agents run here") },
        { title: qsTr("Shortcuts Settings"), icon: "keyboard", tab: "shortcuts", subtitle: qsTr("Keys, slash commands, things to ask"),
          keywords: "commands" },
        { title: qsTr("Advanced Settings"), icon: "adv", tab: "advanced", subtitle: qsTr("Hand gestures, battery saver, help"),
          keywords: "camera" },
    ]

    // An agent's actions; Run Now on ⌘↩ from any of them.
    function agentRows() {
        const v = kit.agentsView
        if (!kit.hasAgentsView || words.length === 0 || !v || !v.agents) return []
        const out = []
        for (const a of v.agents) {
            const name = a.name
            const nameLower = name.toLowerCase()
            // the agent's other actions only when the words go beyond its name ("talk", "report", "off")
            const beyondName = words.some(w => wordAt(nameLower, w) < 0)
            const run = () => kit.agentRun(a.id)
            const status = a.state === "running" ? qsTr("Running now") : a.state === "off" ? (Mac.windows ? Mac.pc(qsTr("Off on this Mac")) : (Qt.platform.os === "osx") ? qsTr("Off on this Mac") : qsTr("Off on this computer")) : ago(a.lastMs)
            const rows = [
                { title: qsTr("Run %1 Now").arg(name), subtitle: status, icon: "play", keys: "⌘↩", run: run, alt: run,
                  verb: qsTr("Run"), keywords: "agent", show: a.state !== "running" },
                { title: qsTr("Talk to %1").arg(name), subtitle: qsTr("A chat with a Claude that knows this agent"), icon: "compose",
                  run: () => kit.agentChat("talk", a.id), alt: run, keywords: "agent chat", secondary: true },
                { title: qsTr("Read %1’s Report").arg(name), subtitle: qsTr("The last run's full report"), icon: "doc",
                  run: () => kit.agentOpen(a.id), alt: run, keywords: "agent open", secondary: true, show: !!a.report },
                a.state === "off"
                    ? { title: qsTr("Switch %1 On").arg(name), subtitle: (Mac.windows ? Mac.pc(qsTr("Runs on its schedule on this Mac")) : (Qt.platform.os === "osx") ? qsTr("Runs on its schedule on this Mac") : qsTr("Runs on its schedule on this computer")), icon: "power",
                        run: () => kit.agentEnable(a.id), alt: run, keywords: "agent enable", secondary: true }
                    : { title: qsTr("Switch %1 Off").arg(name), subtitle: (Mac.windows ? Mac.pc(qsTr("Stops it running on this Mac")) : (Qt.platform.os === "osx") ? qsTr("Stops it running on this Mac") : qsTr("Stops it running on this computer")), icon: "power",
                        run: () => kit.agentDisable(a.id), alt: run, keywords: "agent disable", secondary: true },
            ]
            for (const r of rows)
                if (r.show !== false && (!r.secondary || beyondName) && matches(r)) out.push(r)
        }
        const suggest = { title: qsTr("Get Suggestions"), subtitle: qsTr("A review of every agent, a few minutes"), icon: "sparkle",
                          run: () => kit.agentsReview(""), keywords: "agents improve", show: !kit.reviewRunning }
        if (suggest.show && matches(suggest)) out.push(suggest)
        return out.slice(0, 8)
    }
    // The latest runs and announcements (running ones first): open in the panel.
    function activityRows() {
        if (!activity.available) return []
        const r = activity.recap || {}
        const seen = {}
        const latest = (r.running || []).concat(activity.notifications).filter(e => {
            if (!e || !e.id || seen[e.id]) return false
            seen[e.id] = true
            return true
        })
        return latest.slice(0, words.length === 0 ? 3 : 12).map(e => ({
            title: e.title || "", icon: e.status === "running" ? "play" : e.status === "bad" ? "alert" : "list",
            subtitle: e.status === "running" ? qsTr("Running") : Qt.formatDateTime(new Date(e.time), "ddd HH:mm"),
            keywords: (e.project || "") + " " + (e.kind || ""), run: () => shell.openEntry(e) }))
    }
    // The agents' Claude Code sessions (jarvis-agent open), in their terminal.
    function sessionRows() {
        if (words.length === 0 || !kit.available) return []
        return (kit.agents || []).map(a => ({ title: qsTr("Open %1 in Terminal").arg(a.title), subtitle: a.repo || "", icon: "terminal",
                                              keywords: "agent session " + a.name, run: () => kit.openAgent(a.name) }))
                                 .filter(r => matches(r)).slice(0, 6)
    }
    // The open steps in For You, by what they say.
    function stepRows() {
        if (words.length === 0 || !kit.hasHuman) return []
        return kit.human.filter(i => i.open).map(i => ({ title: i.text, subtitle: i.project || "", icon: "tray", keywords: "for you step",
                                                         run: () => { shell.showView("foryou"); shell.openStep(i) } }))
                        .filter(r => matches(r)).slice(0, 6)
    }
    function commandRows() {
        if (words.length === 0) return []
        const slash = query.startsWith("/")
        return slashCommands
            .map(c => ({ title: "/" + c.name, subtitle: c.description || "", icon: "slash", mono: true,
                         run: () => shell.usePrompt("/" + c.name + " ") }))
            .filter(c => slash ? c.title.toLowerCase().startsWith(query.split(/\s+/)[0]) : matches(c))
            .slice(0, slash ? 12 : 6)
    }
    function chatRows() {
        // found by the backend's search (titles and what was said)
        if (words.length === 0)
            return foundChats.slice(0, 5).map(c => ({ title: c.title || qsTr("Untitled chat"), icon: "bubble",
                                                      run: () => shell.openChat(c.id) }))
        // titles that match first; then at most three where the words are only in what was said
        const inTitle = [], inText = []
        for (const c of foundChats) {
            const title = c.title || qsTr("Untitled chat")
            if (hasWords(title)) inTitle.push({ title: title, icon: "bubble", run: () => shell.openChat(c.id) })
            else inText.push({ title: title, icon: "bubble", run: () => shell.openChat(c.id), subtitle: qsTr("Mentioned in the chat") })
        }
        return inTitle.slice(0, 6).concat(inText.slice(0, 3))
    }

    readonly property var rows: {
        const out = []
        // (the chats come from the backend's search, which matched them already, inside the chat too)
        function group(name, items, matched) {
            const shown = items.filter(i => i.show !== false && (matched || matches(i)))
            if (shown.length === 0) return
            out.push({ header: name })
            for (const i of shown) out.push(i)
        }
        // what is open in the inspector first: its actions by name
        if (shell && shell.inspectorRows) group(qsTr("Open in the Panel"), shell.inspectorRows())
        group(qsTr("Go to"), goTo)
        group(qsTr("Recent Activity"), activityRows())
        group(qsTr("Agents"), agentRows().concat(sessionRows()))
        group(qsTr("For You"), stepRows())
        group(qsTr("Commands"), windowCommands.concat(switchRows, timelineRows, modelRows, commandRows()))
        group(qsTr("Chats"), chatRows(), true)
        group(qsTr("Settings"), words.length === 0
              ? [{ title: qsTr("Settings"), subtitle: qsTr("Every setting, in its own window"), icon: "gear", keys: "⌘,",
                   run: () => shell.openSettings("general") }]
              : settingsTabs.map(t => Object.assign({ run: () => shell.openSettings(t.tab) }, t)))
        // the last rows: the typed words as a question for Jarvis, or a step for yourself
        if (words.length > 0) {
            const text = field.text.trim()
            const ask = [{ title: qsTr("Ask Jarvis: “%1”").arg(text), icon: "compose", subtitle: qsTr("A new chat"),
                           run: () => shell.askJarvis(text) }]
            if (kit.hasHuman)
                ask.push({ title: qsTr("Add to For You: “%1”").arg(text), icon: "tray", subtitle: qsTr("A step only you can do"),
                           run: () => { kit.addHuman(text); shell.showView("foryou") } })
            group(qsTr("Ask"), ask, true)
        }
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
    // Return: the row's own action; ⌘Return: its other one (an agent's Run Now).
    function activate(index) { perform(index, false) }
    function activateAlternate(index) { perform(index, true) }
    function perform(index, alternate) {
        const row = rows[index]
        if (!row || row.header) return
        const action = alternate ? row.alt : row.run
        if (!action) return
        close()
        action()
    }
    readonly property var current: selected >= 0 && selected < rows.length ? rows[selected] : null

    contentItem: Column {
        // the field
        Item {
            width: parent.width
            height: 52
            IconGlyph {
                id: magnifier
                x: 16
                anchors.verticalCenter: parent.verticalCenter
                name: "search"
                size: 18
                color: theme.text2
            }
            TextInput {
                id: field
                objectName: "paletteField"
                anchors.left: magnifier.right
                anchors.leftMargin: 12
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                color: theme.text
                font.pixelSize: Mac.font.paletteInput.pixelSize
                font.letterSpacing: -0.29
                selectionColor: theme.accentSubtle
                selectedTextColor: theme.text
                cursorDelegate: Rectangle { width: 1.5; color: theme.accent }
                clip: true
                Accessible.role: Accessible.EditableText
                Accessible.name: qsTr("Search or type a command")
                Accessible.searchEdit: true
                Keys.onUpPressed: root.move(-1)
                Keys.onDownPressed: root.move(1)
                Keys.onPressed: (event) => {
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        root.perform(root.selected, (event.modifiers & Qt.ControlModifier) !== 0)
                        event.accepted = true
                    } else if (event.key === Qt.Key_PageDown) {
                        root.move(6); event.accepted = true
                    } else if (event.key === Qt.Key_PageUp) {
                        root.move(-6); event.accepted = true
                    }
                }
                Text {
                    anchors.fill: parent
                    verticalAlignment: Text.AlignVCenter
                    visible: field.text.length === 0 && !field.preeditText
                    text: qsTr("Search or type a command")
                    color: theme.text3
                    font: field.font
                }
            }
        }
        Rectangle { width: parent.width; height: 1; color: theme.separator }

        // The list in a clipping box of its own: the symbols draw with Shape's
        // curve renderer, which a ListView's own clip doesn't hold back, so the
        // next row's symbol would show over the footer.
        Item {
            width: parent.width
            height: list.height
            clip: true
        ListView {
            id: list
            objectName: "paletteList"
            width: parent.width
            height: root.rows.length === 0 ? 72 : Math.max(108, Math.min(contentHeight + 12, 432, root.listRoom))
            Accessible.role: Accessible.List
            topMargin: 6
            bottomMargin: 6
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.rows
            ScrollBar.vertical: ScrollBar { policy: list.contentHeight + 12 > list.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff }
            delegate: Item {
                id: entry
                required property var modelData
                required property int index
                readonly property bool isHeader: !!modelData.header
                readonly property bool lit: index === root.selected
                readonly property color ink: lit ? theme.onAccent : theme.text
                readonly property color soft: lit ? Qt.alpha(theme.onAccent, 0.85) : theme.text2
                width: list.width
                height: isHeader ? (index === 0 ? 26 : 30) : 36
                Accessible.role: isHeader ? Accessible.StaticText : Accessible.ListItem
                Accessible.name: isHeader ? (modelData.header || "") : (modelData.title || "")
                Accessible.description: isHeader ? "" : [modelData.subtitle || "", Mac.windows ? Mac.keys(modelData.keys || "") : KeyNames.label(modelData.keys || "")].filter(s => s.length > 0).join(", ")
                Accessible.selected: lit
                Accessible.onPressAction: if (!isHeader) root.activate(index)
                Text {
                    visible: entry.isHeader
                    x: 16
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 5
                    text: entry.modelData.header || ""
                    color: theme.text2
                    font: Mac.font.sectionLabel
                }
                Rectangle {
                    visible: !entry.isHeader && entry.lit
                    x: 6
                    width: parent.width - 12
                    height: parent.height
                    radius: Mac.radius.row
                    color: theme.accent
                }
                IconGlyph {
                    id: rowIcon
                    visible: !entry.isHeader
                    x: 16 + 3
                    anchors.verticalCenter: parent.verticalCenter
                    name: entry.modelData.icon || "doc"
                    size: 16
                    color: entry.soft
                }
                // the title (the match in Semibold), then its subtitle in callout text2
                Text {
                    id: rowTitle
                    visible: !entry.isHeader
                    x: 16 + 32
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, keys.x - x - 16)
                    text: root.highlighted(entry.modelData.title)
                    textFormat: Text.StyledText
                    color: entry.ink
                    font: entry.modelData.mono ? Mac.font.code : Mac.font.body
                    elide: Text.ElideRight
                }
                Text {
                    visible: !entry.isHeader && !!entry.modelData.subtitle
                    anchors.left: rowTitle.right
                    anchors.leftMargin: 10
                    anchors.right: keys.left
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.highlighted(entry.modelData.subtitle)
                    textFormat: Text.StyledText
                    color: entry.soft
                    font: Mac.font.callout
                    elide: Text.ElideRight
                }
                Text {
                    id: keys
                    visible: !entry.isHeader
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    text: Mac.windows ? Mac.keys(entry.modelData.keys || "") : KeyNames.label(entry.modelData.keys || "")
                    color: entry.lit ? Qt.alpha(theme.onAccent, 0.8) : theme.text2
                    font.pixelSize: 12
                    font.letterSpacing: 0.5
                }
                HoverHandler { enabled: !entry.isHeader; onHoveredChanged: if (hovered) root.selected = entry.index }
                TapHandler { enabled: !entry.isHeader; onTapped: root.activate(entry.index) }
            }
            Text {
                anchors.centerIn: parent
                visible: root.rows.length === 0
                text: qsTr("No results for “%1”").arg(field.text.trim())
                color: theme.text2
                font: Mac.font.body
            }
        }
        }

        // the footer: keycaps live here only, with the selected row's actions
        Rectangle { width: parent.width; height: 1; color: theme.separator }
        Item {
            width: parent.width
            height: 32
            z: 1
            // an opaque fill (square at the top, the popover's corners at the
            // bottom), so nothing from the list can show through
            Rectangle { anchors.fill: parent; anchors.margins: 0.5; anchors.topMargin: 0; color: theme.popover; radius: Mac.radius.popover - 0.5 }
            Rectangle { width: parent.width - 1; x: 0.5; height: parent.height / 2; color: theme.popover }
            Row {
                x: 14
                anchors.verticalCenter: parent.verticalCenter
                spacing: 16
                Row {
                    spacing: 3
                    MacKeycap { text: "↑"; small: true }
                    MacKeycap { text: "↓"; small: true }
                    Text { leftPadding: 3; text: qsTr("Choose"); color: theme.text2; font: Mac.font.callout; anchors.verticalCenter: parent.verticalCenter }
                }
                Row {
                    spacing: 6
                    MacKeycap { text: "↩"; small: true }
                    Text {
                        text: root.current && root.current.verb ? root.current.verb : qsTr("Open")
                        color: theme.text2; font: Mac.font.callout; anchors.verticalCenter: parent.verticalCenter
                    }
                }
                Row {
                    visible: !!(root.current && root.current.alt && root.current.alt !== root.current.run)
                    spacing: 3
                    MacKeycap { text: "⌘"; small: true }
                    MacKeycap { text: "↩"; small: true }
                    Text { leftPadding: 3; text: qsTr("Run Now"); color: theme.text2; font: Mac.font.callout; anchors.verticalCenter: parent.verticalCenter }
                }
            }
            Row {
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                MacKeycap { text: "esc"; small: true }
                Text { text: qsTr("Close"); color: theme.text2; font: Mac.font.callout; anchors.verticalCenter: parent.verticalCenter }
            }
        }
    }
}
