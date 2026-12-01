import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// The Agents tab. With the kit's jarvis-crew it opens on your scheduled agents
// at a glance (the view from Crew): a Map of blocks around the Jarvis core, or
// Cards, each agent with its status, when it ran and runs next, what it did
// and the questions it has for you; click one for its panel. List is the tab
// as it was: agent sessions and background jobs. Without jarvis-crew (no kit,
// or an older one) the tab is that list, with a line saying why.
//
// The Map and Cards keep Crew's look (a dark HUD panel, cyan accent, bracketed
// blocks, the core) in a light window too: it's a panel of its own inside the
// tab, so it reads the same against either.
FocusScope {
    id: crew
    signal readRequested(string title, string markdown)

    // ---- Crew's colours ----
    readonly property color bg: "#050a12"
    readonly property color plate: "#0a1523"
    readonly property color line: "#163452"
    readonly property color cyan: "#5fd8ff"
    readonly property color inkOnCyan: "#03141c"
    readonly property color text: "#e6faff"
    readonly property color dim: "#7aa3b8"
    readonly property color ok: "#3ddc84"
    readonly property color bad: "#ff5f57"
    readonly property color idle: "#4f7286"
    readonly property color noteColor: "#b79cff"
    readonly property color askColor: "#ffb020"
    readonly property color thinkColor: "#ffb547"
    readonly property color updateColor: "#e8e8ea"
    // Jarvis's typeface where it's installed (Omarchy), else the system's monospace.
    readonly property string font: Qt.fontFamilies().indexOf("JetBrainsMono Nerd Font") >= 0 ? "JetBrainsMono Nerd Font" : monoFont
    function tint(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }
    function stateColor(s) {
        return s === "running" ? cyan : s === "failed" ? bad : s === "ok" ? ok : idle
    }

    // ---- state ----
    property string mode: "map"          // map, cards or list
    property bool animate: true
    property bool keysVisible: false
    property string currentId: ""
    property real now: Date.now()
    readonly property bool crewMode: kit.hasCrew && mode !== "list"
    readonly property var agents: kit.crew.agents || []
    readonly property var groups: kit.crew.groups || []
    readonly property real nextReviewMs: kit.crew.nextReviewMs || 0
    readonly property string you: kit.crew.you || ""
    // The agents in the order they're drawn: the left blocks, then the right.
    readonly property var ordered: {
        const out = []
        for (let side = 0; side < 2; ++side)
            for (const g of groups)
                if (g.side === side)
                    for (const a of agents) if (a.group === g.key) out.push(a)
        return out
    }
    readonly property var current: {
        for (const a of agents) if (a.id === currentId) return a
        return null
    }

    Material.theme: crewMode || theme.dark ? Material.Dark : Material.Light
    Material.accent: crewMode ? cyan : theme.accent
    Material.foreground: crewMode ? text : theme.foreground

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
        return (a.state === "running" ? qsTr("running now")
                : a.lastMs > 0 ? qsTr("ran %1").arg(ago(a.lastMs))
                : a.state === "off" ? qsTr("switched off") : qsTr("not run yet"))
               + "  ·  " + (a.nextMs > 0 ? qsTr("next %1").arg(aheadShort(a.nextMs)) : qsTr("not scheduled"))
    }
    function panelTimes(a) {
        return (a.lastMs > 0 ? qsTr("Last ran %1").arg(ago(a.lastMs)) : qsTr("Hasn't run yet"))
               + "   ·   " + (a.nextMs > 0 ? qsTr("Next %1").arg(ahead(a.nextMs)) : qsTr("Not scheduled"))
    }
    function summaryOf(a) {
        return a.summary || (a.state === "failed" ? qsTr("The last run failed. Open it to see why.")
                             : a.state === "off" ? qsTr("Its timer is switched off.")
                             : a.lastMs > 0 ? qsTr("No report from the last run.") : qsTr("It hasn't run yet."))
    }
    function nameOf(id) {
        for (const a of agents) if (a.id === id) return a.name
        return id
    }
    function lastMessage(id) {
        const chat = kit.crewChats[id] || []
        return chat.length ? chat[chat.length - 1] : null
    }
    // Questions first, then the rest the council has about this agent.
    function suggestionsFor(id) {
        const mine = kit.crewSuggestions.filter(function (s) { return s.agent === id || s.to === id || s.from === id })
        return mine.filter(function (s) { return s.kind === "question" })
                   .concat(mine.filter(function (s) { return s.kind !== "question" }))
    }

    // ---- doing ----
    function refresh() {
        now = Date.now()
        kit.loadCrew()
        if (mode === "list" || !kit.hasCrew) { kit.loadAgents(); kit.refresh() }
    }
    function openPanel(id, focusAsk) {
        currentId = id
        panel.open()
        if (focusAsk) panel.focusAsk()
    }
    function openSuggestions() { suggestions.open() }
    function talk(id) { if (id) kit.crewTalk(id) }
    function resume(id) {
        const a = agents.find(function (x) { return x.id === id })
        if (a && a.sessionId) kit.crewResume(id)
    }
    function openReport(id) {
        const a = agents.find(function (x) { return x.id === id })
        if (a && a.report) kit.crewOpen(id)
    }
    function approveFirst() {
        for (const s of kit.crewSuggestions)
            if (s.kind !== "question" && kit.crewPending.indexOf(s.id) < 0) { kit.crewApply(s.id); return }
    }
    function skipFirst() {
        for (const s of kit.crewSuggestions)
            if (kit.crewPending.indexOf(s.id) < 0) { kit.crewSkip(s.id); return }
    }
    function move(step) {
        const list = ordered
        if (!list.length) return
        let i = list.findIndex(function (a) { return a.id === currentId })
        i = i < 0 ? 0 : Math.max(0, Math.min(list.length - 1, i + step))
        currentId = list[i].id
        if (mode === "cards") grid.positionViewAtIndex(i, GridView.Contain)
    }
    // Esc, from the window: the innermost thing open closes; false when nothing was.
    function closeTop() {
        if (keysVisible) { keysVisible = false; return true }
        if (panel.opened && panel.askFocused) { panel.leaveAsk(); return true }
        if (panel.opened) { panel.close(); return true }
        if (suggestions.opened) { suggestions.close(); return true }
        return false
    }
    // "?", from the window: these keys, in the Map and Cards.
    function toggleKeys() {
        if (!crewMode) return false
        keysVisible = !keysVisible
        return true
    }
    // The letter keys stand down while a text box has the keyboard.
    function typing() {
        const item = Window.activeFocusItem
        return !!item && item.cursorPosition !== undefined
    }
    function handleKey(event) {
        if (!kit.hasCrew || typing() || (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)))
            return
        const key = event.key
        let handled = true
        if (key === Qt.Key_R) refresh()
        else if (mode === "list") handled = false
        else if (key === Qt.Key_Left) move(-1)
        else if (key === Qt.Key_Right) move(1)
        else if (key === Qt.Key_Up) move(mode === "cards" ? -grid.columns : -1)
        else if (key === Qt.Key_Down) move(mode === "cards" ? grid.columns : 1)
        else if (key === Qt.Key_Space || key === Qt.Key_Return || key === Qt.Key_Enter) {
            if (panel.opened) panel.close()
            else { if (!current && ordered.length) currentId = ordered[0].id; if (current) openPanel(currentId) }
        }
        else if (key === Qt.Key_T) talk(currentId)
        else if (key === Qt.Key_L) resume(currentId)
        else if (key === Qt.Key_O) openReport(currentId)
        else if (key === Qt.Key_U) { if (current) openPanel(currentId, true) }
        else if (key === Qt.Key_S) kit.crewCouncil(panel.opened && current ? currentId : "")
        else if (key === Qt.Key_A) approveFirst()
        else if (key === Qt.Key_X) skipFirst()
        else if (key === Qt.Key_M) mode = mode === "map" ? "cards" : "map"
        else handled = false
        event.accepted = handled
    }
    Keys.onPressed: (event) => handleKey(event)

    Component.onCompleted: { refresh(); forceActiveFocus() }
    Timer {
        interval: 30000
        running: crew.visible
        repeat: true
        onTriggered: crew.refresh()
    }

    Rectangle {
        anchors.fill: parent
        color: crew.crewMode ? crew.bg : theme.background
        TapHandler { onTapped: crew.forceActiveFocus() }
    }

    // ---- without jarvis-crew: the list, as before ----
    Loader {
        anchors.fill: parent
        active: !kit.hasCrew
        sourceComponent: AgentsList {
            note: qsTr("The agents view (your scheduled agents on a map, with their reports and questions) needs the kit's jarvis-crew. Update the kit to get it.")
            onReadRequested: (title, markdown) => crew.readRequested(title, markdown)
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0
        visible: kit.hasCrew

        // ------------------------------------------------------ header
        Rectangle {
            id: header
            Layout.fillWidth: true
            Layout.preferredHeight: 56
            color: crew.crewMode ? crew.bg : theme.background
            readonly property color ink: crew.crewMode ? crew.text : theme.foreground
            readonly property color accent: crew.crewMode ? crew.cyan : theme.accent

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 20
                anchors.rightMargin: 12
                spacing: 10
                Text {
                    text: qsTr("Agents")
                    font.family: crew.crewMode ? crew.font : Qt.application.font.family
                    font.pixelSize: crew.crewMode ? 18 : 15
                    font.bold: true
                    font.letterSpacing: crew.crewMode ? 4 : 0
                    font.capitalization: crew.crewMode ? Font.AllUppercase : Font.MixedCase
                    color: crew.crewMode ? crew.cyan : theme.strong
                }
                Text {
                    visible: kit.crewLoaded && crew.agents.length > 0
                    text: (kit.crew.running > 0 ? qsTr("%n running", "", kit.crew.running) : qsTr("%n scheduled", "", crew.agents.length))
                          + (kit.crew.waiting > 0 ? "  ·  " + qsTr("%n waiting", "", kit.crew.waiting) : "")
                    font.family: crew.crewMode ? crew.font : Qt.application.font.family
                    font.pixelSize: 13
                    color: kit.crew.waiting > 0 ? (crew.crewMode ? crew.askColor : theme.accent) : header.ink
                    opacity: kit.crew.waiting > 0 ? 0.9 : 0.55
                }
                // Map | Cards | List
                Row {
                    Layout.leftMargin: 6
                    spacing: 0
                    Repeater {
                        model: [["map", qsTr("Map")], ["cards", qsTr("Cards")], ["list", qsTr("List")]]
                        delegate: Rectangle {
                            id: choice
                            required property var modelData
                            readonly property bool chosen: crew.mode === modelData[0]
                            implicitWidth: choiceText.implicitWidth + 20
                            implicitHeight: 28
                            radius: 3
                            color: choiceHover.hovered ? crew.tint(header.accent, 0.12) : "transparent"
                            Text {
                                id: choiceText
                                anchors.centerIn: parent
                                text: choice.modelData[1]
                                font.family: crew.crewMode ? crew.font : Qt.application.font.family
                                font.pixelSize: 12
                                font.bold: choice.chosen
                                color: choice.chosen ? header.accent : header.ink
                                opacity: choice.chosen ? 1 : 0.55
                            }
                            Rectangle {
                                anchors.bottom: parent.bottom
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: choiceText.implicitWidth
                                height: 2
                                visible: choice.chosen
                                color: header.accent
                            }
                            HoverHandler { id: choiceHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: { crew.mode = choice.modelData[0]; crew.refresh(); crew.forceActiveFocus() } }
                        }
                    }
                }
                Item { Layout.fillWidth: true }
                BusyIndicator {
                    visible: kit.councilRunning
                    running: visible
                    implicitWidth: 22
                    implicitHeight: 22
                }
                CrewButton {
                    visible: crew.crewMode
                    bold: kit.crewSuggestions.length > 0
                    text: kit.crewSuggestions.length > 0 ? qsTr("Suggestions · %1").arg(kit.crewSuggestions.length) : qsTr("Suggestions")
                    tip: qsTr("Improvements, notes between agents and questions for you")
                    onClicked: suggestions.opened ? suggestions.close() : suggestions.open()
                }
                CrewButton {
                    visible: crew.crewMode && header.width > 760
                    enabled: !kit.councilRunning
                    tone: crew.cyan
                    text: kit.councilRunning ? qsTr("Reviewing…") : isMac ? qsTr("Get Suggestions (S)") : qsTr("Get suggestions (S)")
                    tip: qsTr("Have the council review every agent now (a Claude call; it takes a few minutes)")
                    onClicked: kit.crewCouncil("")
                }
                Rectangle {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    radius: 4
                    color: refreshHover.hovered ? crew.tint(header.accent, 0.14) : "transparent"
                    IconGlyph { anchors.centerIn: parent; name: "refresh"; size: 16; color: header.ink }
                    HoverHandler { id: refreshHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: crew.refresh() }
                    ToolTip.visible: refreshHover.hovered
                    ToolTip.delay: 500
                    ToolTip.text: qsTr("Refresh (R)")
                }
                Text {
                    visible: crew.crewMode && header.width > 900
                    text: qsTr("? for keys")
                    font.family: crew.font
                    font.pixelSize: 12
                    color: crew.text
                    opacity: 0.4
                }
            }
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: crew.crewMode ? crew.tint(crew.cyan, 0.12) : theme.selection
            }
        }

        // ------------------------------------------------------ body
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            // Before the first answer, after a failure, or with no agents.
            Column {
                anchors.centerIn: parent
                width: Math.min(parent.width - 48, 520)
                spacing: 12
                visible: crew.crewMode && crew.agents.length === 0
                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: !kit.crewLoaded ? qsTr("Reading your agents…")
                          : kit.crewError.length > 0 ? qsTr("Couldn't read your agents: %1").arg(kit.crewError)
                          : qsTr("No scheduled agents yet. Once Jarvis runs agents on a schedule, each shows here with when it ran, what it did and when it runs next.")
                    font.family: crew.font
                    font.pixelSize: 13
                    color: kit.crewError.length > 0 ? crew.bad : crew.text
                    opacity: kit.crewError.length > 0 ? 1 : 0.6
                    wrapMode: Text.Wrap
                }
                CrewButton {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: kit.crewLoaded
                    text: isMac ? qsTr("Show the List") : qsTr("Show the list")
                    tone: crew.cyan
                    onClicked: crew.mode = "list"
                }
            }

            CrewMap {
                anchors.fill: parent
                anchors.margins: 12
                visible: crew.mode === "map" && crew.agents.length > 0
            }

            GridView {
                id: grid
                anchors.fill: parent
                anchors.margins: 12
                visible: crew.mode === "cards" && crew.agents.length > 0
                clip: true
                model: crew.ordered
                interactive: contentHeight > height
                boundsBehavior: Flickable.StopAtBounds
                readonly property int columns: Math.max(1, Math.floor(width / 250))
                cellWidth: Math.floor(width / columns)
                cellHeight: 108
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                delegate: CrewCard {
                    width: grid.cellWidth
                    height: grid.cellHeight
                    selected: crew.currentId === modelData.id
                    onActivated: crew.openPanel(modelData.id)
                }
            }

            Loader {
                anchors.fill: parent
                active: kit.hasCrew && crew.mode === "list"
                sourceComponent: AgentsList {
                    showHeader: false
                    onReadRequested: (title, markdown) => crew.readRequested(title, markdown)
                }
            }
        }
    }

    CrewPanel { id: panel }
    CrewSuggestions { id: suggestions }

    // ------------------------------------------------------- the keys
    Rectangle {
        anchors.fill: parent
        visible: crew.keysVisible
        color: "#cc050a12"
        TapHandler { onTapped: crew.keysVisible = false }
        Rectangle {
            anchors.centerIn: parent
            width: keysGrid.implicitWidth + 48
            height: keysGrid.implicitHeight + 40
            radius: 4
            color: crew.plate
            border.color: crew.line
            GridLayout {
                id: keysGrid
                anchors.centerIn: parent
                columns: 2
                columnSpacing: 24
                rowSpacing: 8
                Repeater {
                    model: [
                        ["← ↑ → ↓", qsTr("Pick an agent")],
                        [qsTr("Space / Enter"), qsTr("Open the agent: what it did last, in full")],
                        ["U", qsTr("Ask or tell the agent something")],
                        ["T", qsTr("Talk to the agent in a terminal and change how it works")],
                        ["L", qsTr("Resume the session that did its last run")],
                        ["O", qsTr("Open the full report")],
                        ["S", qsTr("Get suggestions (for the open agent, or all)")],
                        ["A", qsTr("Approve the top suggestion")],
                        ["X", qsTr("Skip the top suggestion")],
                        ["M", qsTr("Map or cards")],
                        ["R", qsTr("Refresh now")],
                        ["Esc", qsTr("Close")],
                        ["?", qsTr("These keys")]
                    ]
                    delegate: RowLayout {
                        required property var modelData
                        Layout.columnSpan: 2
                        spacing: 24
                        Text {
                            text: modelData[0]
                            color: crew.cyan
                            font.family: crew.font
                            font.pixelSize: 13
                            font.bold: true
                            Layout.preferredWidth: 120
                        }
                        Text { text: modelData[1]; color: crew.text; font.family: crew.font; font.pixelSize: 13 }
                    }
                }
            }
        }
    }
}
