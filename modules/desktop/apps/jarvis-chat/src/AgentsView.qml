import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import "pages"

// The Agents tab. With the kit's jarvis-agents it opens on your scheduled
// agents at a glance: a Map of blocks around the Jarvis core, or Cards, each
// agent with its status, when it ran and runs next, what it did and the
// questions it has for you; click one for its panel. List is agent sessions
// and background jobs. Without jarvis-agents (no kit, or an older one) the tab
// is that list, with a line saying why.
//
// Two looks, for the whole tab: Plain (the window's own colours and font,
// light or dark) and HUD (a dark panel, cyan accent, bracketed blocks and a
// monospace font). jarvis-agents keeps the choice; Plain unless it says HUD.
//
// On a Mac the Plain look is the Mac page (SPEC 4.5 to 4.7, pages/MacAgents.qml):
// the head in the content, Map | Cards | List, Suggestions, New Agent and ⋯ in
// the toolbar, and an agent's panel or the suggestions in an inspector pane on
// the right instead of a pop-up. The HUD look stays as it is on every computer.
FocusScope {
    id: tab
    signal readRequested(string title, string markdown, string path)
    // The window's theme; inside the tab, `theme` is the tab's look (below).
    property var appTheme

    // ---- the look ----
    readonly property bool hud: kit.agentsTheme === "hud"
    readonly property bool dark: hud || appTheme.dark
    readonly property color bg: hud ? "#050a12" : appTheme.background
    readonly property color plate: hud ? "#0a1523" : appTheme.surface
    readonly property color plateHover: hud ? "#0e1d30" : Qt.tint(appTheme.surface, tint(accent, 0.07))
    readonly property color line: hud ? "#163452" : appTheme.selection
    readonly property color accent: hud ? "#5fd8ff" : appTheme.accent
    readonly property color onAccent: hud ? "#03141c" : appTheme.accentForeground
    readonly property color ink: hud ? "#e6faff" : appTheme.foreground
    readonly property color strong: hud ? "#e6faff" : appTheme.strong
    readonly property color dim: hud ? "#7aa3b8" : appTheme.muted
    readonly property color danger: hud ? "#ff5f57" : appTheme.danger
    // Status and line colours, readable on a light and a dark window.
    readonly property color ok: hud ? "#3ddc84" : dark ? "#4cc982" : "#1d8048"
    readonly property color bad: danger
    readonly property color idle: hud ? "#4f7286" : appTheme.muted
    // The four kinds of line (improve, note, question, your message) keep
    // their own colours in Plain whatever the window's accent (an amber or
    // gold accent would otherwise look like a question): blue, violet, amber
    // and the text colour. HUD keeps its cyan accent for improve.
    readonly property color improveColor: hud ? accent : dark ? "#6aa8ff" : "#1f62c9"
    readonly property color noteColor: hud ? "#b79cff" : dark ? "#c77dff" : "#8a3cc4"
    readonly property color askColor: hud ? "#ffb020" : dark ? "#f2a93b" : "#a35a00"
    readonly property color thinkColor: hud ? "#ffb547" : askColor
    readonly property color updateColor: hud ? "#e8e8ea" : appTheme.foreground
    readonly property color replyColor: hud ? "#7cf7d4" : dark ? "#74d3b4" : "#17795e"
    readonly property color youColor: hud ? "#c8c8cc" : appTheme.foreground
    readonly property color agentColor: hud ? "#9ee6b8" : appTheme.strong
    readonly property color field: hud ? "#050c15" : appTheme.background
    readonly property color drawer: hud ? "#060e18" : appTheme.background
    readonly property color rowColor: hud ? "#091320" : appTheme.surface
    readonly property color rowLine: hud ? "#132c45" : appTheme.selection
    readonly property color iconLine: hud ? "#1b3d5c" : appTheme.selection
    readonly property color iconHover: hud ? "#12304a" : tint(accent, 0.12)
    readonly property color iconInk: hud ? "#8fc6dc" : appTheme.muted
    readonly property color scrim: hud ? "#b3050a12" : Qt.rgba(0, 0, 0, dark ? 0.45 : 0.22)
    readonly property int radius: hud ? 4 : appTheme.radius
    // HUD: Jarvis's typeface where it's installed (Omarchy), else the system's monospace.
    readonly property string font: hud ? (Qt.fontFamilies().indexOf("JetBrainsMono Nerd Font") >= 0 ? "JetBrainsMono Nerd Font" : monoFont)
                                       : Qt.application.font.family
    // A colour at alpha a. The window's theme gives its colours as text
    // ("#rrggbb"), which has no .r .g .b; Qt.lighter(c, 1) reads either as a colour.
    function tint(c, a) { const k = Qt.lighter(c, 1.0); return Qt.rgba(k.r, k.g, k.b, a) }
    function stateColor(s) {
        return s === "running" ? accent : s === "failed" ? bad : s === "ok" ? ok : idle
    }
    // Text for a tooltip, which would read tags as formatting: agents and
    // suggestions write these, so they're never formatting.
    function flat(s) { return String(s || "").replace(/</g, "‹") }

    // Everything inside the tab (the List's pages too) reads `theme`: the
    // window's own in Plain, the HUD's colours in HUD.
    QtObject {
        id: theme
        readonly property color accent: tab.accent
        readonly property color accentForeground: tab.onAccent
        readonly property color background: tab.bg
        readonly property color surface: tab.plate
        readonly property color sidebar: tab.hud ? tab.bg : tab.appTheme.sidebar
        readonly property color foreground: tab.ink
        readonly property color strong: tab.strong
        readonly property color muted: tab.dim
        readonly property color selection: tab.line
        readonly property color danger: tab.danger
        readonly property bool dark: tab.dark
        readonly property int radius: tab.radius
        readonly property string font: tab.font
        // The rest the shared pieces (Card, KitPage, ActionButton, SectionTitle...) read:
        // the window's own sizes and type, and colours that follow the HUD when it is on.
        // Without these the List's cards had no height and stacked on top of each other.
        function sp(px) { return tab.appTheme.sp(px) }
        readonly property bool mac: !tab.hud && tab.appTheme.mac === true
        readonly property color canvas: tab.hud ? tab.bg : tab.appTheme.canvas
        readonly property color surface2: tab.hud ? tab.plateHover : tab.appTheme.surface2
        readonly property color surfaceRaised: tab.hud ? tab.plateHover : tab.appTheme.surfaceRaised
        readonly property color hover: tab.hud ? tab.plateHover : tab.appTheme.hover
        readonly property color fillHover: tab.hud ? tab.plateHover : tab.appTheme.fillHover
        readonly property color fillSelected: tab.hud ? tab.plateHover : tab.appTheme.fillSelected
        readonly property color border: tab.hud ? tab.line : tab.appTheme.border
        readonly property color borderStrong: tab.hud ? tab.accent : tab.appTheme.borderStrong
        readonly property color separator: tab.hud ? tab.line : tab.appTheme.separator
        readonly property color text: tab.ink
        readonly property color text2: tab.dim
        readonly property color text3: tab.dim
        readonly property color subtle: tab.hud ? tab.dim : tab.appTheme.subtle
        readonly property color good: tab.hud ? tab.ok : tab.appTheme.good
        readonly property color accentText: tab.hud ? tab.accent : tab.appTheme.accentText
        readonly property color onAccent: tab.onAccent
        readonly property color dangerText: tab.hud ? tab.danger : tab.appTheme.dangerText
        readonly property color warningText: tab.hud ? tab.danger : tab.appTheme.warningText
        readonly property int radiusSm: tab.hud ? 2 : tab.appTheme.radiusSm
        readonly property int radiusLg: tab.hud ? 6 : tab.appTheme.radiusLg
        readonly property int barHeight: tab.appTheme.barHeight
        readonly property int controlHeight: tab.appTheme.controlHeight
        readonly property int controlHeightSm: tab.appTheme.controlHeightSm
        readonly property int rowHeight: tab.appTheme.rowHeight
        readonly property int textXs: tab.appTheme.textXs
        readonly property int textSm: tab.appTheme.textSm
        readonly property int textMd: tab.appTheme.textMd
        readonly property int textBase: tab.appTheme.textBase
        readonly property int textReading: tab.appTheme.textReading
        readonly property bool compact: tab.appTheme.compact
    }

    // ---- the Mac page (Plain look on a Mac) ----
    readonly property bool macPlain: typeof isMac !== "undefined" && isMac && !hud
    // What the inspector pane shows: "", "agent" (the current agent) or "suggestions".
    property string macInspector: ""
    onMacInspectorChanged: selectedSuggestion = ""
    // The HUD look has its own pop-ups: the inspector closes when the look changes.
    onMacPlainChanged: if (!macPlain) { macInspector = ""; if (mode === "templates") mode = "map" }
    // Read by Main.qml's toolbar: no title in the toolbar, the canvas behind, the items below.
    readonly property string macTitle: ""
    readonly property var macBackground: macPlain ? (mode === "list" ? appTheme.background : appTheme.canvas) : undefined
    readonly property bool macScrolled: macPlain && !!macLoader.item && macLoader.item.scrolled
    property Component macToolbar: macPlain && kit.hasAgentsView ? macAgentsToolbar : null
    // The agent's panel or the suggestions, wherever they show (the pop-ups, or the Mac inspector).
    readonly property bool panelShown: macPlain ? macInspector === "agent" && current !== null : panel.opened
    readonly property bool suggestionsShown: macPlain ? macInspector === "suggestions" : suggestions.opened
    // Mac: the inspector pane's width while it shows, docked or floating (Main.qml keeps the
    // toast left of it).
    readonly property real macInspectorWidth: macPlain && macLoader.item && macLoader.item.inspectorOpen ? macLoader.item.inspectorWidth : 0
    readonly property var panelSuggestions: macPlain ? (current ? suggestionsFor(current.id) : []) : panel.suggestions
    function toggleSuggestions() {
        if (macPlain) macInspector = macInspector === "suggestions" ? "" : "suggestions"
        else if (suggestions.opened) suggestions.close()
        else suggestions.open()
    }
    function toggleInspector() {
        if (macInspector !== "") macInspector = ""
        else if (current) openPanel(currentId)
        else macInspector = "suggestions"
    }
    // ⌘R on a Mac (Main.qml calls it on the view).
    signal refreshRequested()
    onRefreshRequested: refresh()
    // New Agent: the kit's ready-made agents to switch on (AgentTemplates.qml), where
    // it has them (jarvis-routine, with Jarvis for Mac). Without them, and from
    // "Describe Your Own…" there, Jarvis makes one in the chat from what you tell it.
    // On the Templates page the ready-made ones are already in front of the person: there
    // New Agent is one of their own.
    function newAgent() {
        if (kit.hasAgentTemplates && !templatesMode) templatePicker.show()
        else describeAgent()
    }
    function describeAgent() {
        if (typeof win !== "undefined" && win.usePrompt) win.usePrompt(qsTr("Make me a new scheduled agent that "))
    }

    // ---- state ----
    property string mode: "map"          // map, cards or list; on a Mac (Plain) also templates
    // The Templates tab: the kit's ready-made agents, as a page (pages/MacAgentTemplates.qml).
    readonly property bool templatesMode: macPlain && mode === "templates"
    onTemplatesModeChanged: if (templatesMode) { macInspector = ""; loadTemplates() }
    function loadTemplates() {
        kit.loadAgentTemplates(typeof translator !== "undefined" && translator.language ? translator.language : "")
        // what is connected, so a template that needs Slack can say it isn't
        if (typeof connections !== "undefined" && connections && !connections.checking) connections.refresh()
    }
    property bool animate: true
    readonly property bool keysVisible: keys.opened
    property string currentId: ""
    property real now: Date.now()
    readonly property bool viewMode: kit.hasAgentsView && mode !== "list" && mode !== "templates"
    // The blocks are the groups (Your day, Reports, System...) or, when you sort by purpose,
    // your purposes (Marketing, Sales...) with the agents that have none under one last block.
    // Everything that draws blocks reads `groups` and each agent's `group`, whichever it is.
    readonly property var allAgents: kit.agentsView.agents || []
    readonly property var purposes: kit.agentsView.purposes || []
    readonly property string keptGroupBy: kit.agentsView.groupBy || "groups"
    onKeptGroupByChanged: askedGroupBy = ""
    property string askedGroupBy: ""     // what you just picked, until jarvis-agents has kept it
    readonly property string groupBy: askedGroupBy || keptGroupBy
    readonly property bool byPurpose: groupBy === "purpose"
    function setGroupBy(by) {
        if (by === groupBy) return
        askedGroupBy = by
        kit.setAgentsGroupBy(by)
    }
    readonly property var agents: byPurpose
        ? allAgents.map(function (a) { return Object.assign({}, a, { group: a.purpose || "other" }) })
        : allAgents
    readonly property var groups: {
        if (!byPurpose) return kit.agentsView.groups || []
        void translator.language
        const out = purposes.slice()
        if (allAgents.some(function (a) { return !a.purpose })) {
            const left = out.filter(function (g) { return g.side !== 1 }).length
            out.push({ key: "other", title: qsTr("No purpose yet"), side: left <= out.length - left ? 0 : 1 })
        }
        return out
    }
    // An agent's purpose, by name ("" without one).
    function purposeTitle(a) {
        if (!a || !a.purpose) return ""
        for (const g of purposes) if (g.key === a.purpose) return g.title
        return ""
    }
    // What the purpose menu offers for an agent: none, your purposes, a few to start
    // from while you have only a few, and one of your own. `name` is what is kept.
    function purposeChoices(a) {
        void translator.language
        const out = [{ text: qsTr("No Purpose"), name: "", checked: !a || !a.purpose }]
        if (purposes.length) out.push({ separator: true })
        for (const g of purposes) out.push({ text: g.title, name: g.title, checked: !!a && a.purpose === g.key })
        const have = purposes.map(function (g) { return g.title.toLowerCase() })
        const ideas = purposes.length < 4
            ? [qsTr("Marketing"), qsTr("Sales"), qsTr("Operations"), qsTr("Finance"), qsTr("Product"), qsTr("Support")]
                  .filter(function (t) { return have.indexOf(t.toLowerCase()) < 0 })
            : []
        if (ideas.length) out.push({ separator: true })
        for (const t of ideas) out.push({ text: t, name: t, checked: false })
        out.push({ separator: true })
        out.push({ text: qsTr("New Purpose…"), own: true, checked: false })
        return out
    }
    // Giving an agent a purpose shows it: the blocks become the purposes.
    function setPurpose(id, name) {
        kit.agentPurpose(id, name)
        if (String(name).trim().length > 0) setGroupBy("purpose")
    }
    readonly property real nextReviewMs: kit.agentsView.nextReviewMs || 0
    readonly property string you: kit.agentsView.you || ""
    // Suggestions that want something from you (not the ones being applied):
    // the Suggestions button and, when no question waits, the core count these.
    readonly property var waitingItems: kit.agentSuggestions.filter(function (s) { return s.status !== "applying" })
    // Questions waiting for your answer. "Waiting" in the header, on a block
    // and "for you" on the core all count these, from the same list, because a
    // question is the one thing that never goes ahead without you.
    readonly property var questionsWaiting: kit.agentSuggestions.filter(function (s) { return s.kind === "question" && s.status === "pending" })
    function questionsFor(id) { return questionsWaiting.filter(function (s) { return (s.to || s.agent) === id }).length }
    // The suggestion you're looking at: picked (clicked, or with the up and
    // down arrows) in the open panel or the suggestions. A and X act on it
    // and on nothing else.
    property string selectedSuggestion: ""
    readonly property var shownSuggestions: panelShown ? panelSuggestions : suggestionsShown ? kit.agentSuggestions : []
    readonly property var selected: {
        for (const s of shownSuggestions) if (s.id === selectedSuggestion) return s
        return null
    }
    // The agents in the order they're drawn: the left blocks, then the right. The Mac's Map
    // puts the groups where they fit the page, and says the order they then read in.
    readonly property var ordered: {
        const laidOut = macPlain && mode === "map" && macLoader.item ? macLoader.item.mapOrder : null
        if (laidOut && laidOut.length === agents.length) return laidOut
        const out = []
        for (let side = 0; side < 2; ++side)
            for (const g of groups)
                if (g.side === side)
                    for (const a of agentsIn(g.key)) out.push(a)
        return out
    }
    // A group's agents in the order they're drawn. On a Mac (Plain) the switched-off
    // ones go last, keeping the order otherwise; the HUD and Linux keep the file's order.
    function agentsIn(key) {
        const list = agents.filter(function (a) { return a.group === key })
        if (!macPlain) return list
        return list.filter(function (a) { return a.state !== "off" }).concat(list.filter(function (a) { return a.state === "off" }))
    }
    readonly property var current: {
        for (const a of agents) if (a.id === currentId) return a
        return null
    }

    Material.theme: dark ? Material.Dark : Material.Light
    Material.accent: accent
    Material.foreground: ink
    Material.background: bg

    // ---- words ----
    // These read `now` and the language, so they move on as time passes.
    function ago(ms) {
        void translator.language
        const m = Math.floor((now - ms) / 60000)
        if (m < 1) return qsTr("just now")
        if (m < 60) return qsTr("%n min ago", "", m)
        const h = Math.floor(m / 60)
        if (h < 24) return qsTr("%n h ago", "", h)
        const d = Math.floor(h / 24)
        if (d === 1) return qsTr("yesterday")
        if (d < 7) return qsTr("%n days ago", "", d)
        return new Date(ms).toLocaleString(Qt.locale(translator.language), "d MMM")
    }
    function ahead(ms) {
        void translator.language
        const m = Math.ceil((ms - now) / 60000)
        const at = new Date(ms)
        const clock = at.toLocaleTimeString(Qt.locale(translator.language), "HH:mm")
        if (m <= 0) return qsTr("any moment")
        if (m < 60) return qsTr("in %n min", "", m) + " · " + clock
        if (at.toDateString() === new Date(now).toDateString())
            return qsTr("today %1").arg(clock) + " · " + qsTr("in %n h", "", Math.round(m / 60))
        return at.toLocaleString(Qt.locale(translator.language), "ddd d MMM, HH:mm")
    }
    function aheadShort(ms) {
        void translator.language
        const m = Math.ceil((ms - now) / 60000)
        const at = new Date(ms)
        if (m <= 0) return qsTr("any moment")
        if (m < 60) return qsTr("in %n min", "", m)
        if (at.toDateString() === new Date(now).toDateString()) return at.toLocaleTimeString(Qt.locale(translator.language), "HH:mm")
        return at.toLocaleString(Qt.locale(translator.language), "ddd HH:mm")
    }
    function runLine(a) {
        // Switched off says so first, whenever it last ran.
        if (a.state === "off")
            return qsTr("switched off") + (a.lastMs > 0 ? "  ·  " + qsTr("ran %1").arg(ago(a.lastMs)) : "")
        return (a.state === "running" ? qsTr("running now")
                : a.lastMs > 0 ? qsTr("ran %1").arg(ago(a.lastMs)) : qsTr("not run yet"))
               + "  ·  " + (a.nextMs > 0 ? qsTr("next %1").arg(aheadShort(a.nextMs)) : qsTr("not scheduled"))
    }
    function panelTimes(a) {
        return (a.lastMs > 0 ? qsTr("Last ran %1").arg(ago(a.lastMs)) : qsTr("Hasn't run yet"))
               + "   ·   " + (a.state === "off" ? qsTr("Switched off on this computer")
                             : a.nextMs > 0 ? qsTr("Next %1").arg(ahead(a.nextMs)) : qsTr("Not scheduled"))
    }
    // Something there is to open about its last run: a report, or the session that did it.
    function canExplain(a) { return !!(a.report || a.sessionId) }
    // inPanel: the agent's own panel is open, so there's nothing more to open.
    function summaryOf(a, inPanel) {
        if (a.summary) return a.summary
        if (a.state === "failed")
            return canExplain(a) ? qsTr("The last run failed. Open it to see why.") : qsTr("The last run failed.")
        if (a.state === "off" && !inPanel)
            return qsTr("Switched off. Open it to switch it on.")
        return a.lastMs > 0 ? qsTr("No report from the last run.") : qsTr("It hasn't run yet.")
    }
    function nameOf(id) {
        for (const a of agents) if (a.id === id) return a.name
        if (id === "review") return qsTr("Review")
        if (id === "you") return you || qsTr("You")
        return id
    }
    function lastMessage(id) {
        const chat = kit.agentChats[id] || []
        return chat.length ? chat[chat.length - 1] : null
    }
    // Questions first, then the other suggestions about this agent.
    function suggestionsFor(id) {
        const mine = kit.agentSuggestions.filter(function (s) { return s.agent === id || s.to === id || s.from === id })
        return mine.filter(function (s) { return s.kind === "question" })
                   .concat(mine.filter(function (s) { return s.kind !== "question" }))
    }
    function busyWith(s) { return s.status === "applying" || kit.agentPending.indexOf(s.id) >= 0 }

    // ---- doing ----
    function refresh() {
        now = Date.now()
        kit.loadAgentsView()
        if (mode === "list" || !kit.hasAgentsView) { kit.loadAgents(); kit.refresh() }
    }
    function openPanel(id, focusAsk) {
        currentId = id
        if (macPlain) {
            macInspector = "agent"
            kit.loadAgentChat(id)
            if (focusAsk) Qt.callLater(function () { if (macLoader.item) macLoader.item.focusAsk() })
            return
        }
        panel.open()
        if (focusAsk) panel.focusAsk()
    }
    function openSuggestions() { if (macPlain) macInspector = "suggestions"; else suggestions.open() }
    // Talk and Resume open as a chat here (Main.qml starts it once the kit has
    // said what the agent is); the chat's Continue in Terminal still leads to a terminal.
    function talk(id) { if (id) kit.agentChat("talk", id) }
    function resume(id) {
        const a = agents.find(function (x) { return x.id === id })
        if (a && a.sessionId) kit.agentChat("resume", id)
    }
    function openReport(id) {
        const a = agents.find(function (x) { return x.id === id })
        if (a && a.report) kit.agentOpen(id)
    }
    // A and X: only the suggestion picked in what's open. With none picked
    // the key picks one (it shows; the next press acts); with no panel or
    // suggestions open it opens the suggestions.
    function approveSelected() {
        const s = selected
        if (!s) { pickFirst(function (x) { return x.kind !== "question" }); return }
        if (s.kind === "question" || busyWith(s)) return   // a question takes one of its own answers
        selectedSuggestion = ""
        kit.suggestionApply(s.id)
    }
    function skipSelected() {
        const s = selected
        if (!s) { pickFirst(function () { return true }); return }
        if (busyWith(s)) return
        selectedSuggestion = ""
        kit.suggestionSkip(s.id)
    }
    function pickFirst(fits) {
        if (!panelShown && !suggestionsShown) { openSuggestions(); return }
        for (const s of shownSuggestions)
            if (fits(s) && !busyWith(s)) { selectedSuggestion = s.id; return }
    }
    function moveSuggestion(step) {
        const list = shownSuggestions
        if (!list.length) return
        let i = list.findIndex(function (s) { return s.id === selectedSuggestion })
        i = i < 0 ? (step > 0 ? 0 : list.length - 1) : Math.max(0, Math.min(list.length - 1, i + step))
        selectedSuggestion = list[i].id
    }
    function setTheme(name) { if (name !== kit.agentsTheme) kit.setAgentsTheme(name) }
    function move(step) {
        const list = ordered
        if (!list.length) return
        let i = list.findIndex(function (a) { return a.id === currentId })
        i = i < 0 ? 0 : Math.max(0, Math.min(list.length - 1, i + step))
        currentId = list[i].id
        if (macPlain) { if (macLoader.item) macLoader.item.ensureVisible(currentId) }
        else if (mode === "cards") grid.positionViewAtIndex(i, GridView.Contain)
        else if (mode === "map") map.ensureVisible(currentId)
    }
    // Esc, from the window: the innermost thing open closes; false when nothing was.
    function closeTop() {
        if (keys.opened) { keys.close(); return true }
        if (templatePicker.opened) { templatePicker.dismiss(); return true }
        if (macPlain && macInspector === "agent" && macLoader.item && macLoader.item.askFocused) { macLoader.item.leaveAsk(); return true }
        if (macPlain && macInspector !== "") { macInspector = ""; forceActiveFocus(); return true }
        if (panel.opened && panel.askFocused) { panel.leaveAsk(); return true }
        if (panel.opened) { panel.close(); return true }
        if (suggestions.opened) { suggestions.close(); return true }
        return false
    }
    // "?", from the window: these keys, above whatever is open.
    function toggleKeys() {
        if (!viewMode) return false
        if (keys.opened) keys.close()
        else keys.open()
        return true
    }
    // The letter keys stand down while a text box has the keyboard.
    function typing() {
        const item = Window.activeFocusItem
        return !!item && item.cursorPosition !== undefined
    }
    function handleKey(event) {
        if (!kit.hasAgentsView || typing() || (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)))
            return
        const key = event.key
        let handled = true
        if (key === Qt.Key_R) refresh()
        else if (key === Qt.Key_H) setTheme(hud ? "plain" : "hud")
        else if (mode === "list" || mode === "templates") handled = false   // no agents to move among
        // Up and down pick a suggestion in the open panel (when it has some) or the suggestions.
        else if ((key === Qt.Key_Up || key === Qt.Key_Down) && (suggestionsShown || (panelShown && panelSuggestions.length > 0)))
            moveSuggestion(key === Qt.Key_Up ? -1 : 1)
        else if (key === Qt.Key_Left) move(-1)
        else if (key === Qt.Key_Right) move(1)
        else if (key === Qt.Key_Up) move(mode === "cards" ? -cardColumns : -1)
        else if (key === Qt.Key_Down) move(mode === "cards" ? cardColumns : 1)
        else if (key === Qt.Key_Space || key === Qt.Key_Return || key === Qt.Key_Enter) {
            if (macPlain && panelShown) macInspector = ""
            else if (!macPlain && panel.opened) panel.close()
            else { if (!current && ordered.length) currentId = ordered[0].id; if (current) openPanel(currentId) }
        }
        else if (key === Qt.Key_T) talk(currentId)
        else if (key === Qt.Key_L) resume(currentId)
        else if (key === Qt.Key_O) openReport(currentId)
        else if (key === Qt.Key_U) { if (current) openPanel(currentId, true) }
        else if (key === Qt.Key_S) kit.agentsReview(panelShown && current ? currentId : "")
        else if (key === Qt.Key_A) approveSelected()
        else if (key === Qt.Key_X) skipSelected()
        else if (key === Qt.Key_M) mode = mode === "map" ? "cards" : "map"
        else if (key === Qt.Key_G) setGroupBy(byPurpose ? "groups" : "purpose")
        else handled = false
        event.accepted = handled
    }
    Keys.onPressed: (event) => handleKey(event)
    // Cards in a row, for up and down: the Mac grid's or the old one's.
    readonly property int cardColumns: macPlain ? (macLoader.item ? macLoader.item.cardColumns : 3) : grid.columns

    Component.onCompleted: { refresh(); forceActiveFocus() }
    // Every 30 seconds while the tab shows; every 5 while a review runs, so
    // its suggestions show as soon as it's done.
    Timer {
        interval: kit.reviewRunning ? 5000 : 30000
        running: tab.visible
        repeat: true
        onTriggered: tab.refresh()
    }

    Rectangle {
        anchors.fill: parent
        color: tab.macPlain ? (tab.mode === "list" ? appTheme.background : appTheme.canvas) : tab.bg
        TapHandler { onTapped: tab.forceActiveFocus() }
    }

    // ---- without jarvis-agents: the list, as before ----
    Loader {
        anchors.fill: parent
        active: !kit.hasAgentsView
        sourceComponent: AgentsList {
            note: qsTr("The agents view (your scheduled agents on a map, with their reports and questions) needs a newer kit. Update the kit to get it.")
            onReadRequested: (title, markdown, path) => tab.readRequested(title, markdown, path)
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0
        visible: kit.hasAgentsView

        // ------------------------------------------------------ header
        Rectangle {
            id: header
            Layout.fillWidth: true
            Layout.preferredHeight: 56
            visible: !tab.macPlain
            color: tab.bg
            // Under about 680 px (the window at its narrowest) things tighten up.
            readonly property bool narrow: width < 680

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: header.narrow ? 14 : 20
                anchors.rightMargin: header.narrow ? 8 : 12
                spacing: header.narrow ? 6 : 10
                Text {
                    text: qsTr("Agents")
                    font.family: tab.font
                    font.pixelSize: tab.hud ? (header.narrow ? 15 : 18) : 15
                    font.bold: true
                    font.letterSpacing: tab.hud ? (header.narrow ? 2 : 4) : 0
                    font.capitalization: tab.hud ? Font.AllUppercase : Font.MixedCase
                    color: tab.hud ? tab.accent : tab.strong
                }
                // How many run and wait; it gives way first when room is short.
                Text {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    elide: Text.ElideRight
                    visible: kit.agentsViewLoaded && tab.agents.length > 0
                    // In a narrow window only what waits for you, rather than both cut short.
                    text: header.narrow && tab.questionsWaiting.length > 0
                          ? qsTr("%n waiting", "", tab.questionsWaiting.length)
                          : (kit.agentsView.running > 0 ? qsTr("%n running", "", kit.agentsView.running) : qsTr("%n scheduled", "", tab.agents.length))
                            + (tab.questionsWaiting.length > 0 ? "  ·  " + qsTr("%n waiting", "", tab.questionsWaiting.length) : "")
                    font.family: tab.font
                    font.pixelSize: 13
                    color: tab.questionsWaiting.length > 0 ? (tab.hud ? tab.askColor : tab.accent) : tab.ink
                    opacity: tab.questionsWaiting.length > 0 ? 0.9 : 0.55
                }
                Item { Layout.fillWidth: true; visible: !(kit.agentsViewLoaded && tab.agents.length > 0) }
                // Map | Cards | List
                Segmented {
                    model: [["map", qsTr("Map")], ["cards", qsTr("Cards")], ["list", qsTr("List")]]
                    current: tab.mode
                    pad: header.narrow ? 12 : 20
                    onPicked: (value) => { tab.mode = value; tab.refresh(); tab.forceActiveFocus() }
                }
                // Groups | Purpose: what the blocks are.
                Segmented {
                    visible: tab.viewMode && header.width > 760
                    model: [["groups", qsTr("Groups")], ["purpose", qsTr("Purpose")]]
                    current: tab.groupBy
                    pad: header.narrow ? 10 : 14
                    boxed: true
                    tip: qsTr("Sort your agents by group, or by what they do for the business: Marketing, Sales… (G). Open an agent to give it a purpose.")
                    onPicked: (value) => { tab.setGroupBy(value); tab.forceActiveFocus() }
                }
                // Plain | HUD: the tab's look.
                Segmented {
                    model: [["plain", qsTr("Plain")], ["hud", qsTr("HUD")]]
                    current: kit.agentsTheme
                    pad: header.narrow ? 10 : 14
                    boxed: true
                    tip: qsTr("The look of this tab: the window's own colours, or the dark HUD (H)")
                    onPicked: (value) => { tab.setTheme(value); tab.forceActiveFocus() }
                }
                BusyIndicator {
                    visible: kit.reviewRunning
                    running: visible
                    implicitWidth: 22
                    implicitHeight: 22
                }
                AgentButton {
                    visible: tab.viewMode
                    bold: tab.waitingItems.length > 0
                    text: tab.waitingItems.length > 0 ? qsTr("Suggestions · %1").arg(tab.waitingItems.length) : qsTr("Suggestions")
                    tip: qsTr("Improvements, notes between agents and questions for you")
                    onClicked: suggestions.opened ? suggestions.close() : suggestions.open()
                }
                AgentButton {
                    visible: tab.viewMode && header.width > 860
                    enabled: !kit.reviewRunning
                    tone: tab.accent
                    text: kit.reviewRunning ? qsTr("Reviewing your agents…") : isMac ? qsTr("Get Suggestions (S)") : qsTr("Get suggestions (S)")
                    tip: qsTr("Review every agent now and suggest small improvements (a Claude call; it takes a few minutes)")
                    onClicked: kit.agentsReview("")
                }
                Rectangle {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    radius: 4
                    color: refreshHover.hovered ? tab.tint(tab.accent, 0.14) : "transparent"
                    IconGlyph { anchors.centerIn: parent; name: "refresh"; size: 16; color: tab.ink }
                    HoverHandler { id: refreshHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: tab.refresh() }
                    ToolTip.visible: refreshHover.hovered
                    ToolTip.delay: 500
                    ToolTip.text: qsTr("Refresh (R)")
                }
                Text {
                    visible: tab.viewMode && header.width > 1000
                    text: qsTr("? for keys")
                    font.family: tab.font
                    font.pixelSize: 12
                    color: tab.ink
                    opacity: 0.4
                }
            }
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: tab.hud ? tab.tint(tab.accent, 0.12) : tab.line
            }
        }

        // A refresh that failed while agents are on screen: say the states may be old.
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 26
            visible: tab.viewMode && kit.agentsViewError.length > 0 && tab.agents.length > 0
            color: tab.tint(tab.bad, 0.12)
            Text {
                anchors.fill: parent
                anchors.leftMargin: 20
                anchors.rightMargin: 12
                verticalAlignment: Text.AlignVCenter
                text: qsTr("Couldn't refresh: %1").arg(kit.agentsViewError)
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.family: tab.font
                font.pixelSize: 12
                color: tab.bad
            }
        }

        // What runs now, with a measured estimate of how long each has left (jarvis-progress).
        AgentsProgress {
            Layout.fillWidth: true
            Layout.preferredHeight: implicitHeight
            visible: !tab.macPlain && kit.hasProgress && (kit.progress.count || 0) > 0
        }

        // ------------------------------------------------------ body
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: !tab.macPlain

            // Before the first answer, after a failure, or with no agents.
            Column {
                anchors.centerIn: parent
                width: Math.min(parent.width - 48, 520)
                spacing: 12
                visible: tab.viewMode && tab.agents.length === 0
                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: !kit.agentsViewLoaded ? qsTr("Reading your agents…")
                          : kit.agentsViewError.length > 0 ? qsTr("Couldn't read your agents: %1").arg(kit.agentsViewError)
                          : qsTr("No scheduled agents yet. Once Jarvis runs agents on a schedule, each shows here with when it ran, what it did and when it runs next.")
                    textFormat: Text.PlainText
                    font.family: tab.font
                    font.pixelSize: 13
                    color: kit.agentsViewError.length > 0 ? tab.bad : tab.ink
                    opacity: kit.agentsViewError.length > 0 ? 1 : 0.6
                    wrapMode: Text.Wrap
                }
                AgentButton {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: kit.agentsViewLoaded
                    text: isMac ? qsTr("Show the List") : qsTr("Show the list")
                    tone: tab.accent
                    onClicked: tab.mode = "list"
                }
            }

            AgentsMap {
                id: map
                anchors.fill: parent
                anchors.margins: 12
                visible: tab.mode === "map" && tab.agents.length > 0
            }

            GridView {
                id: grid
                anchors.fill: parent
                anchors.margins: 12
                visible: tab.mode === "cards" && tab.agents.length > 0
                clip: true
                model: tab.ordered
                interactive: contentHeight > height
                boundsBehavior: Flickable.StopAtBounds
                readonly property int columns: Math.max(1, Math.floor(width / 250))
                cellWidth: Math.floor(width / columns)
                cellHeight: 108
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                delegate: AgentCard {
                    width: grid.cellWidth
                    height: grid.cellHeight
                    selected: tab.currentId === modelData.id
                    onActivated: tab.openPanel(modelData.id)
                }
            }

            Loader {
                anchors.fill: parent
                active: kit.hasAgentsView && tab.mode === "list" && !tab.macPlain
                sourceComponent: AgentsList {
                    showHeader: false
                    onReadRequested: (title, markdown, path) => tab.readRequested(title, markdown, path)
                }
            }
        }

        // The Mac page: the head, the map or the cards (or the list), and the inspector.
        Loader {
            id: macLoader
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: tab.macPlain
            active: tab.macPlain && kit.hasAgentsView
            source: "pages/MacAgents.qml"
        }
    }

    AgentPanel { id: panel; objectName: "agentPanel" }
    AgentSuggestions { id: suggestions }
    AgentTemplates { id: templatePicker }

    // The Mac toolbar's items (Plain look): Map | Cards | List, Suggestions,
    // New Agent, ⋯ and the inspector toggle (SPEC 4.5; pages/MacAgentsToolbar.qml).
    Component { id: macAgentsToolbar; MacAgentsToolbar {} }

    // ------------------------------------------------------- the keys
    // A popup, so it opens above the agent's panel or the suggestions.
    Popup {
        id: keys
        anchors.centerIn: parent
        z: 10
        // As wide as the keys need, but never wider than the tab.
        width: Math.min(implicitWidth, tab.width - 32)
        // And no taller than the tab: in a short window the keys scroll.
        height: Math.min(implicitHeight, tab.height - 24)
        modal: true
        padding: 24
        closePolicy: Popup.CloseOnPressOutside
        Material.theme: tab.dark ? Material.Dark : Material.Light
        Overlay.modal: Rectangle { color: tab.scrim }
        background: Rectangle { color: tab.plate; radius: tab.radius; border.color: tab.line }
        onClosed: tab.forceActiveFocus()
        contentItem: Flickable {
            id: keysView
            implicitWidth: keysGrid.implicitWidth
            implicitHeight: keysGrid.implicitHeight
            contentWidth: width
            contentHeight: keysGrid.implicitHeight
            clip: true
            interactive: contentHeight > height + 1
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar {
                policy: ScrollBar.AlwaysOn
                visible: keysView.interactive
                // A thin bar, like the window's own; no track.
                padding: 2
                background: Item {}
                contentItem: Rectangle { implicitWidth: 5; radius: 3; color: tab.tint(tab.ink, 0.45) }
            }
        GridLayout {
            id: keysGrid
            width: keysView.width - (keysView.interactive ? 14 : 0)
            columns: 2
            columnSpacing: 24
            rowSpacing: 8
            // Like the window's own shortcuts: a title, and each key on a keycap (the HUD keeps its bright letters).
            Text {
                Layout.columnSpan: 2
                Layout.bottomMargin: 6
                text: qsTr("Keyboard shortcuts")
                color: tab.hud ? tab.accent : tab.strong
                font.family: tab.font
                font.pixelSize: tab.hud ? 14 : 18
                font.weight: tab.hud ? Font.Bold : Font.DemiBold
                font.letterSpacing: tab.hud ? 2 : 0
                font.capitalization: tab.hud ? Font.AllUppercase : Font.MixedCase
            }
            Repeater {
                model: [
                    ["← ↑ → ↓", qsTr("Pick an agent")],
                    [qsTr("Space / Enter"), qsTr("Open the agent: what it did last, in full")],
                    ["U", qsTr("Ask or tell the agent something")],
                    ["T", qsTr("Talk to the agent in a chat and change how it works")],
                    ["L", qsTr("Resume the session that did its last run")],
                    ["O", qsTr("Open the full report")],
                    ["S", qsTr("Get suggestions (for the open agent, or all)")],
                    ["↑ ↓", qsTr("In a panel or the suggestions: pick a suggestion")],
                    ["A", qsTr("Approve the picked suggestion (a question takes one of its answers)")],
                    ["X", qsTr("Skip the picked suggestion")],
                    ["M", qsTr("Map or cards")],
                    ["G", qsTr("Sort by group or by purpose (Marketing, Sales…)")],
                    ["H", qsTr("Plain or HUD look")],
                    ["R", qsTr("Refresh now")],
                    ["Esc", qsTr("Close")],
                    ["?", qsTr("These keys")]
                ]
                delegate: RowLayout {
                    required property var modelData
                    Layout.columnSpan: 2
                    spacing: 24
                    Item {
                        Layout.preferredWidth: 120
                        Layout.preferredHeight: keyCap.height
                        Layout.alignment: Qt.AlignTop
                        Rectangle {
                            id: keyCap
                            width: keyText.implicitWidth + (tab.hud ? 0 : 16)
                            height: tab.hud ? keyText.implicitHeight : 24
                            radius: Math.min(4, tab.radius)
                            color: tab.hud ? "transparent" : appTheme.background
                            border.width: tab.hud ? 0 : 1
                            border.color: tab.line
                            Text {
                                id: keyText
                                anchors.centerIn: parent
                                text: modelData[0]
                                color: tab.hud ? tab.accent : tab.strong
                                font.family: tab.hud ? tab.font : monoFont
                                font.pixelSize: tab.hud ? 13 : 12
                                font.bold: tab.hud
                            }
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignTop
                        Layout.topMargin: tab.hud ? 0 : 4   // level with the keycap's letters
                        text: modelData[1]
                        wrapMode: Text.Wrap
                        color: tab.ink
                        font.family: tab.font
                        font.pixelSize: 13
                    }
                }
            }
        }
        }
    }

    // A row of choices, one picked: underlined (Map | Cards | List), or in a
    // small box (Plain | HUD).
    component Segmented: Rectangle {
        id: seg
        property var model: []
        property string current
        property real pad: 20
        property bool boxed: false
        property string tip
        signal picked(string value)
        implicitWidth: segRow.implicitWidth + (boxed ? 4 : 0)
        implicitHeight: boxed ? 26 : 28
        radius: boxed ? Math.min(tab.radius + 2, 6) : 0
        color: "transparent"
        border.width: boxed ? 1 : 0
        border.color: tab.line
        HoverHandler { id: segHover }
        ToolTip.visible: segHover.hovered && tip.length > 0
        ToolTip.delay: 700
        ToolTip.text: tip
        Row {
            id: segRow
            anchors.centerIn: parent
            Repeater {
                model: seg.model
                delegate: Rectangle {
                    id: choice
                    required property var modelData
                    readonly property bool chosen: seg.current === modelData[0]
                    implicitWidth: choiceText.implicitWidth + seg.pad
                    implicitHeight: seg.boxed ? 22 : 28
                    radius: seg.boxed ? Math.max(0, seg.radius - 2) : 3
                    color: seg.boxed && chosen ? tab.tint(tab.accent, tab.hud ? 0.22 : 0.16)
                         : choiceHover.hovered ? tab.tint(tab.accent, 0.10) : "transparent"
                    Text {
                        id: choiceText
                        anchors.centerIn: parent
                        text: choice.modelData[1]
                        font.family: tab.font
                        font.pixelSize: seg.boxed ? 11 : 12
                        font.bold: choice.chosen
                        color: choice.chosen ? (seg.boxed && !tab.hud ? tab.strong : tab.accent) : tab.ink
                        opacity: choice.chosen ? 1 : 0.6
                    }
                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: choiceText.implicitWidth
                        height: 2
                        visible: choice.chosen && !seg.boxed
                        color: tab.accent
                    }
                    HoverHandler { id: choiceHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: seg.picked(choice.modelData[0]) }
                }
            }
        }
    }
}
