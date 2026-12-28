import QtQuick
import QtQuick.Controls
import ".."
import "../mac"
import "AgentText.js" as AgentText

// The Agents tab on a Mac, Plain look (SPEC 4.5 to 4.7): the head ("Agents"
// and one status line, and at its right the marks of the services the agents work
// with), the Map, the Cards or the List (MacAgentsList.qml), and the
// inspector pane on the right with one agent's panel or the suggestions.
// Under the Map, when the page has room left under every agent, sits the overview
// (MacAgentsOverview.qml): what needs you, what runs next, and the services by name.
// Made by AgentsView.qml, whose `tab` holds the state and does the work.
Item {
    id: macAgents
    // Inside the Agents tab `theme` is the tab's look (Plain or HUD); the Mac page
    // and its Mac controls read the window's own theme, with the Mac tokens.
    readonly property var theme: tab.appTheme

    readonly property bool scrolled: (flick.visible && flick.contentY > 1) || (listFlick.visible && listFlick.contentY > 1)
                                     || (templates.visible && !!templates.item && templates.item.scrolled === true)
    readonly property bool templatesShown: tab.mode === "templates"
    // The overview under the Map: only where it fits under every agent without the page
    // scrolling (its cards take three rows of what is left there, or two), in a page wide
    // enough for its three cards, and never under the floating inspector. The Map is laid
    // out as if it weren't there.
    readonly property bool overviewShown: overview.fits && flick.visible && !(inspectorOpen && inspectorFloats)
    readonly property int cardColumns: body.item && body.item.columns ? body.item.columns : 3
    // The Map's agents in the order it has laid them out (the arrow keys walk them so).
    readonly property var mapOrder: tab.mode === "map" && body.item && body.item.order ? body.item.order : null
    readonly property bool inspectorOpen: tab.macInspector === "suggestions" || (tab.macInspector === "agent" && tab.current !== null)
    readonly property int inset: pageArea.width < 600 ? Mac.space.xl : Mac.space.xxl
    // In a narrow window the inspector floats over the page instead of taking room from it.
    readonly property bool inspectorFloats: width - 368 < 420
    // The inspector's width (Main.qml keeps the toast clear of it).
    readonly property real inspectorWidth: inspector.width
    // Cards under the floating inspector lay out in the room left of it, when that room
    // holds a card at its narrowest (one column of 240 pt); the selected card is then
    // whole and in view. Where it doesn't (720 pt with the sidebar open), they keep the
    // page's width and the selected card's leading edge and title stay in view.
    readonly property int narrowestCard: 240
    readonly property int titleRoom: 140   // a card's status dot and the start of its name
    readonly property bool cardsBeside: inspectorOpen && inspectorFloats && tab.mode === "cards"
                                        && width - inspector.width - 2 * inset >= narrowestCard
    readonly property bool askFocused: inspectorLoader.item && inspectorLoader.item.askFocused === true
    function focusAsk() { if (inspectorLoader.item && inspectorLoader.item.focusAsk) inspectorLoader.item.focusAsk() }
    function leaveAsk() { if (inspectorLoader.item && inspectorLoader.item.leaveAsk) inspectorLoader.item.leaveAsk() }
    // Keeps an agent in view (the arrow keys move past the fold).
    function ensureVisible(id) {
        if (!body.item || !body.item.rowTop) return
        const r = body.item.rowTop(id)
        if (!r) return
        const top = body.y + r.y, bottom = top + r.h
        if (top < flick.contentY) flick.contentY = Math.max(0, top - 12)
        else if (bottom > flick.contentY + flick.height) flick.contentY = Math.min(flick.contentHeight - flick.height, bottom - flick.height + 12)
    }

    // The floating inspector (a narrow window) covers the right of the page: when it
    // opens on an agent whose card is under it, the page scrolls sideways (and up or
    // down) so the card sits to its left; it scrolls back when the inspector closes.
    // (With cardsBeside the cards are already left of it: it only scrolls up or down.)
    function keepBesideInspector() {
        let shift = 0
        if (inspectorOpen && inspectorFloats && tab.macInspector === "agent" && body.item && body.item.rowTop) {
            ensureVisible(tab.currentId)
            const r = body.item.rowTop(tab.currentId)
            if (r && r.x !== undefined) {
                const left = body.x + r.x, right = left + r.w + Mac.space.m
                if (right > inspector.x) {
                    // The Map: the agent's column moves to the page's inset (a short page puts
                    // the groups in two columns even here), the column before it out of sight.
                    if (tab.mode !== "cards") shift = Math.max(0, left - macAgents.inset)
                    // The whole card beside it, when it then fits (its leading edge stays on screen);
                    // else at least its leading edge and title, at the page's inset, the rest under
                    // the inspector's shade (720 pt with the sidebar open has no room for a card).
                    else if (right - inspector.x <= left - Mac.space.l) shift = right - inspector.x
                    else if (left + macAgents.titleRoom > inspector.x) shift = Math.max(0, left - macAgents.inset)
                }
            }
        }
        flick.sideways = shift
        flick.contentX = shift
    }
    // Once things have settled (the inspector laid out, the cards loaded); a timer, so
    // nothing runs after the page has gone.
    Timer { id: besideLater; interval: 30; onTriggered: macAgents.keepBesideInspector() }
    onInspectorOpenChanged: besideLater.restart()
    onInspectorFloatsChanged: besideLater.restart()
    // and again when the window or the cards change under the floating inspector
    onWidthChanged: if (inspectorOpen && inspectorFloats) besideLater.start()
    Connections {
        target: tab
        function onCurrentIdChanged() { besideLater.restart() }
        function onModeChanged() { besideLater.restart() }
    }

    // ---- what the agents work with ----
    // jarvis-agents gives each agent its tools ([{id, name, used}]): Gmail, Slack, GitHub, the
    // web, a folder. Their marks sit on the agent's row, and all of them together in the head.
    // Whether a tool's connection works, by the tool's id: "ok", "off" (not connected, signed
    // out, not installed), or nothing when nobody knows (the web, a folder, a service that
    // Settings › Connections doesn't list).
    readonly property var connectionStates: {
        const out = {}
        if (typeof connections === "undefined" || !connections) return out
        function put(id, ok) { if (ok) out[id] = "ok"; else if (out[id] !== "ok") out[id] = "off" }
        const services = connections.services
        for (let i = 0; i < services.length; ++i)
            if (services[i].state !== "checking")
                put(services[i].id === "vercel-mcp" ? "vercel" : services[i].id, services[i].state === "ok")
        const servers = connections.servers   // the person's own MCP servers, by their names
        for (let i = 0; i < servers.length; ++i)
            put(String(servers[i].name).toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, ""), servers[i].status === "ok")
        return out
    }
    function toolState(id) { return connectionStates[id] || "" }
    // Every service the agents work with, the one most agents use first (a folder is one agent's own).
    readonly property var toolsInUse: {
        const seen = {}, out = []
        const list = tab.agents
        for (let i = 0; i < list.length; ++i) {
            const tools = list[i].tools || []
            for (let j = 0; j < tools.length; ++j) {
                if (tools[j].id === "folder") continue
                let row = seen[tools[j].id]
                if (!row) { row = seen[tools[j].id] = { id: tools[j].id, name: tools[j].name, agents: 0, used: false }; out.push(row) }
                row.agents += 1
                row.used = row.used || tools[j].used === true
            }
        }
        out.sort(function (a, b) { return b.agents - a.agents || (a.name < b.name ? -1 : a.name > b.name ? 1 : 0) })
        return out
    }
    // The tool the pointer is on in the head: the agents that work with it light up.
    property string pickedTool: ""
    function worksWith(agent, tool) {
        const tools = agent && agent.tools ? agent.tools : []
        for (let i = 0; i < tools.length; ++i) if (tools[i].id === tool) return true
        return false
    }
    function openConnections() { if (typeof win !== "undefined" && win.openSettings) win.openSettings("connections") }
    // Ask once which connections work (Settings › Connections asks again whenever it opens).
    Component.onCompleted: {
        if (typeof connections === "undefined" || !connections || connections.checking) return
        if (!connections.services.some(function (s) { return s.kind === "connector" && s.state !== "checking" })) connections.refresh()
    }

    // ---- words (the Mac's: "Ran 8 h ago · Next today 18:00") ----
    function runLine(a) {
        if (a.state === "off") return Mac.windows ? Mac.pc(qsTr("Off on this Mac")) : (Qt.platform.os === "osx") ? qsTr("Off on this Mac") : qsTr("Off on this computer")
        const ran = a.state === "running" ? qsTr("Running now")
                  : a.lastMs > 0 ? qsTr("Ran %1").arg(tab.ago(a.lastMs)) : qsTr("Hasn't run yet")
        return ran + " · " + (a.nextMs > 0 ? qsTr("Next %1").arg(nextWords(a.nextMs)) : qsTr("Not scheduled"))
    }
    // The short of it, for a row of one line: when it runs next, else when it last ran.
    function shortLine(a) {
        if (a.state === "off") return qsTr("Off")
        if (a.state === "running") return qsTr("Running now")
        return a.nextMs > 0 ? qsTr("Next %1").arg(nextWords(a.nextMs))
             : a.lastMs > 0 ? qsTr("Ran %1").arg(tab.ago(a.lastMs)) : qsTr("Not scheduled")
    }
    function nextWords(ms) {
        void translator.language
        const m = Math.ceil((ms - tab.now) / 60000)
        const at = new Date(ms)
        const clock = at.toLocaleTimeString(Qt.locale(translator.language), "HH:mm")
        if (m <= 0) return qsTr("any moment")
        if (m < 60) return qsTr("in %n min", "", m)
        if (at.toDateString() === new Date(tab.now).toDateString()) return qsTr("today %1").arg(clock)
        if (m < 24 * 60) return clock
        return at.toLocaleString(Qt.locale(translator.language), "ddd HH:mm")
    }
    // A time: the clock today, else the day and the clock.
    function clockWords(ms) {
        void translator.language
        const at = new Date(ms)
        return at.toDateString() === new Date(tab.now).toDateString()
             ? at.toLocaleTimeString(Qt.locale(translator.language), "HH:mm")
             : at.toLocaleString(Qt.locale(translator.language), "ddd HH:mm")
    }
    function dotStatus(a) {
        return a.state === "running" ? "working" : a.state === "failed" ? "failed" : a.state === "ok" ? "done"
             : a.state === "off" ? "off" : "idle"
    }
    // The timer spec in words: "Mon..Fri 18:00" → "Weekdays at 18:00" (AgentText.js, shared with Settings › Agents).
    function scheduleWords(spec) { return AgentText.scheduleWords(spec, translator.language) }
    // A path with the home folder as ~.
    function shortPath(p) { return String(p || "").replace(/^\/(?:Users|home)\/[^\/]+/, "~") }

    // ------------------------------------------------------------ the page
    Item {
        id: pageArea
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: macAgents.inspectorOpen && !macAgents.inspectorFloats ? inspector.left : parent.right
        TapHandler { onTapped: tab.forceActiveFocus() }

        Column {
            id: head
            x: macAgents.inset
            y: Mac.space.xs
            width: pageArea.width - 2 * macAgents.inset
            MacText { role: "pageTitle"; text: macAgents.templatesShown ? qsTr("Agent Templates") : qsTr("Agents") }
            MacText {
                visible: macAgents.templatesShown
                width: parent.width
                secondary: true
                elide: Text.ElideRight
                text: qsTr("Ready-made agents. Switch one on as it is, or make it yours first.")
            }
            Row {
                visible: !macAgents.templatesShown
                height: Mac.lineHeight.body
                width: parent.width - (rail.visible ? rail.width + Mac.space.l : 0)
                clip: true
                spacing: 6
                readonly property int running: tab.agents.filter(function (a) { return a.state === "running" }).length
                MacText {
                    visible: kit.agentsViewLoaded && tab.agents.length === 0
                    secondary: true
                    text: kit.agentsViewError.length > 0 ? qsTr("Couldn't read your agents") : qsTr("None yet")
                }
                MacStatusDot { visible: parent.running > 0; anchors.verticalCenter: parent.verticalCenter; status: "working" }
                MacText {
                    visible: tab.agents.length > 0
                    secondary: true
                    tabular: true
                    text: parent.running > 0 ? qsTr("%n running", "", parent.running) : qsTr("%n scheduled", "", tab.agents.length)
                }
                MacText { visible: tab.questionsWaiting.length > 0; color: theme.text4; text: "·" }
                MacStatusDot { visible: tab.questionsWaiting.length > 0; anchors.verticalCenter: parent.verticalCenter; status: "needs" }
                MacText {
                    visible: tab.questionsWaiting.length > 0
                    secondary: true
                    tabular: true
                    text: qsTr("%n need you", "", tab.questionsWaiting.length)
                }
                MacText { visible: tab.agents.length > 0 && (kit.reviewRunning || tab.nextReviewMs > 0); color: theme.text4; text: "·" }
                MacText {
                    visible: tab.agents.length > 0 && (kit.reviewRunning || tab.nextReviewMs > 0)
                    secondary: true
                    tabular: true
                    text: kit.reviewRunning ? qsTr("Reviewing your agents…") : qsTr("Next review %1").arg(macAgents.clockWords(tab.nextReviewMs))
                }
            }
        }

        // What the agents work with, all of it: the services' marks at the right of the head.
        // Pointing at one lights up the agents that work with it; a click opens Settings ›
        // Connections. One that isn't connected is faded. As many as the head has room for.
        // (While the overview shows under the Map, its "Works with" card stands in for it.)
        Row {
            id: rail
            objectName: "toolsRail"
            readonly property int room: Math.floor((head.width - 300) / (22 + spacing))
            readonly property int shown: macAgents.toolsInUse.length > room ? Math.max(0, room - 1) : macAgents.toolsInUse.length
            visible: tab.mode !== "list" && tab.mode !== "templates" && tab.agents.length > 0 && shown > 0
                     && !macAgents.overviewShown   // (its last card has them all, by name)
            anchors.right: head.right
            anchors.bottom: head.bottom
            anchors.bottomMargin: 1
            spacing: 5
            MacText {
                anchors.verticalCenter: parent.verticalCenter
                rightPadding: 3
                role: "callout"
                secondary: true
                text: qsTr("Works with")
            }
            Repeater {
                model: rail.visible ? macAgents.toolsInUse.slice(0, rail.shown) : []
                delegate: BrandTile {
                    required property var modelData
                    objectName: "railTool-" + modelData.id
                    anchors.verticalCenter: parent.verticalCenter
                    size: 22
                    brand: modelData.id
                    label: modelData.name
                    dimmed: macAgents.toolState(modelData.id) === "off"
                    ring: macAgents.pickedTool === modelData.id
                    toolTip: (macAgents.toolState(modelData.id) === "off" ? qsTr("%1 · not connected").arg(modelData.name) : modelData.name)
                             + " · " + (modelData.agents === 1 ? qsTr("1 agent") : qsTr("%1 agents").arg(modelData.agents))
                    onHoveredChanged: {
                        if (hovered) macAgents.pickedTool = modelData.id
                        else if (macAgents.pickedTool === modelData.id) macAgents.pickedTool = ""
                    }
                    TapHandler { onTapped: macAgents.openConnections() }
                }
            }
            MacText {
                visible: macAgents.toolsInUse.length > rail.shown
                anchors.verticalCenter: parent.verticalCenter
                role: "callout"
                secondary: true
                tabular: true
                text: "+" + (macAgents.toolsInUse.length - rail.shown)
            }
        }

        // A refresh that failed while agents are on screen: say the states may be old.
        MacText {
            id: problem
            visible: kit.agentsViewError.length > 0 && tab.agents.length > 0 && !macAgents.templatesShown
            anchors.top: head.bottom
            anchors.topMargin: 4
            x: macAgents.inset
            width: head.width
            role: "callout"
            color: theme.dangerText
            elide: Text.ElideRight
            text: qsTr("Couldn't refresh: %1").arg(kit.agentsViewError)
        }

        // What runs now, with a measured estimate of how long each has left (jarvis-progress).
        AgentsProgress {
            id: runningNow
            framed: false
            visible: kit.hasProgress && (kit.progress.count || 0) > 0 && !macAgents.templatesShown
            anchors.top: problem.visible ? problem.bottom : head.bottom
            anchors.topMargin: Mac.space.l
            x: macAgents.inset
            width: head.width
            height: implicitHeight
        }

        // The Map or the Cards.
        Flickable {
            id: flick
            visible: tab.mode !== "list" && !macAgents.templatesShown && tab.agents.length > 0
            anchors.top: runningNow.visible ? runningNow.bottom : problem.visible ? problem.bottom : head.bottom
            anchors.topMargin: Mac.space.l
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            // How far the page has moved left to keep an agent beside the floating inspector.
            property real sideways: 0
            contentWidth: width + sideways
            // The Map and the Cards arrange themselves to fit the page in view (fitHeight),
            // leaving at least `least` under them. 40 sits under them when there is room for
            // it, and when they can't fit and the page scrolls.
            readonly property int least: Mac.space.l
            readonly property real overviewRoom: macAgents.overviewShown ? overview.gap + overview.tall : 0
            readonly property real under: height - body.height - overviewRoom
            contentHeight: body.height + overviewRoom + (under >= least ? Math.min(Mac.space.x40, under) : Mac.space.x40)
            // a layout that fits again takes the page back to its top
            onContentHeightChanged: if (contentY > 0 && contentHeight <= height) contentY = 0
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            Loader {
                id: body
                x: macAgents.inset
                // The page's whole width: the Map and the Cards keep to a dashboard's width
                // themselves, and go wider only for a column that makes everything fit.
                width: Math.max(0, (macAgents.cardsBeside ? macAgents.width - inspector.width : flick.width) - 2 * macAgents.inset)
                // the cards laid out again: keep the selected one in view
                onWidthChanged: if (macAgents.inspectorOpen && macAgents.inspectorFloats) besideLater.start()
                source: tab.mode === "cards" ? "MacAgentCards.qml" : "MacAgentsMap.qml"
                onLoaded: {
                    item.width = Qt.binding(function () { return body.width })
                    item.fitHeight = Qt.binding(function () { return Math.max(0, flick.height - flick.least) })
                }
            }
            // The overview: three cards under the Map, as wide as a dashboard (see overviewShown).
            Loader {
                id: overview
                readonly property int gap: Mac.space.xl
                readonly property int narrowest: 640
                readonly property bool fits: status === Loader.Ready && !!item && item.fits === true
                readonly property real tall: fits ? item.height : 0
                x: macAgents.inset
                y: body.y + body.height + gap
                width: Math.min(Mac.size.dashboard, body.width)
                active: tab.mode === "map" && tab.agents.length > 0 && width >= narrowest
                visible: macAgents.overviewShown
                source: "MacAgentsOverview.qml"
                onLoaded: {
                    item.width = Qt.binding(function () { return overview.width })
                    item.room = Qt.binding(function () { return flick.height - body.height - overview.gap - flick.least })
                }
            }
            // While the Cards are moved sideways (720 pt with the sidebar open), the cut-off
            // column to the left of the selected card is hidden, and each group's title stays
            // at the page's inset, over its cards as before (a copy: VoiceOver reads the real one).
            // The Map moved sideways hides the end of the column before the selected one the
            // same way (its groups' titles are inside their cards, and move with them).
            Item {
                id: sidewaysCover
                visible: flick.sideways > 0 && !!body.item && !!body.item.blocks
                x: flick.sideways
                width: inspector.x
                height: flick.contentHeight
                Rectangle {
                    width: macAgents.inset - Mac.space.s   // stops short of the selected card's ring
                    height: parent.height
                    color: theme.canvas   // the page's own (a dashboard page)
                    // the hidden card under the strip takes no clicks or hovers through it
                    MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons }
                }
                Repeater {
                    model: sidewaysCover.visible && tab.mode === "cards" ? body.item.blocks : []
                    delegate: Rectangle {
                        required property var modelData
                        readonly property var first: body.item.rowTop(modelData.agents[0].id)
                        visible: !!first
                        y: body.y + (first ? first.y - 30 : 0)
                        width: sidewaysCover.width
                        height: 20
                        color: theme.canvas   // the page's own (a dashboard page)
                        Row {
                            x: macAgents.inset
                            height: parent.height
                            spacing: 8
                            MacText { anchors.verticalCenter: parent.verticalCenter; role: "title3"; text: modelData.title; Accessible.ignored: true }
                            MacText { anchors.verticalCenter: parent.verticalCenter; secondary: true; tabular: true; text: String(modelData.agents.length); Accessible.ignored: true }
                        }
                    }
                }
            }
        }

        // The List: agent sessions and background jobs, as list rows (a list page:
        // max 880, from the page inset like the head).
        Flickable {
            id: listFlick
            visible: tab.mode === "list"
            anchors.top: runningNow.visible ? runningNow.bottom : problem.visible ? problem.bottom : head.bottom
            anchors.topMargin: Mac.space.l20
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            contentWidth: width
            contentHeight: listBody.height + Mac.space.x40
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            Loader {
                id: listBody
                x: macAgents.inset
                width: Math.max(0, Math.min(Mac.size.listPage, listFlick.width - 2 * macAgents.inset))
                active: tab.mode === "list"
                source: "MacAgentsList.qml"
                onLoaded: item.width = Qt.binding(function () { return listBody.width })
            }
        }

        // The Templates: the kit's ready-made agents, as a page of cards (MacAgentTemplates.qml).
        Loader {
            id: templates
            visible: macAgents.templatesShown
            active: macAgents.templatesShown
            anchors.top: head.bottom
            anchors.topMargin: Mac.space.l
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            source: "MacAgentTemplates.qml"
        }

        // No agents yet (or not read yet): the shared empty state, about 35% of the way down.
        Column {
            visible: tab.mode !== "list" && !macAgents.templatesShown && tab.agents.length === 0
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.max(head.y + head.height + 40, pageArea.height * 0.35 - height / 2)
            spacing: 14
            MacEmptyState {
                anchors.horizontalCenter: parent.horizontalCenter
                icon: "agents"
                maximumWidth: 360
                title: !kit.agentsViewLoaded ? qsTr("Reading your agents…")
                     : kit.agentsViewError.length > 0 ? qsTr("Couldn't read your agents") : qsTr("No agents yet")
                text: !kit.agentsViewLoaded ? ""
                    : kit.agentsViewError.length > 0 ? kit.agentsViewError
                    : qsTr("An agent does one job on a schedule, like a morning brief or watching your repos, and asks you when it needs to.")
            }
            MacButton {
                visible: kit.agentsViewLoaded && kit.agentsViewError.length === 0
                anchors.horizontalCenter: parent.horizontalCenter
                kind: "primary"
                text: qsTr("New Agent…")
                onClicked: tab.newAgent()
            }
            MacButton {
                visible: kit.agentsViewLoaded && kit.agentsViewError.length === 0 && kit.hasAgentTemplates
                anchors.horizontalCenter: parent.horizontalCenter
                kind: "link"
                text: qsTr("Browse the Templates")
                onClicked: tab.mode = "templates"
            }
            MacButton {
                visible: kit.agentsViewLoaded && kit.agentsViewError.length > 0
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Show the List")
                onClicked: tab.mode = "list"
            }
        }
    }

    // ------------------------------------------------------------ the inspector
    // 368 pt on the right (Asana's task pane): one agent, or the suggestions.
    // The toolbar's inspector button and Esc close it; it has no × of its own.
    MacShadow {
        id: inspectorShadow
        visible: macAgents.inspectorOpen && macAgents.inspectorFloats
        anchors.fill: inspector
        radius: 0
        shadow: Mac.shadow.popover
    }
    // Where the blur can't be drawn (no RectangularShadow, or the software renderer)
    // the stand-in is faint at the sides: a soft shade on the leading edge instead.
    Rectangle {
        visible: macAgents.inspectorOpen && macAgents.inspectorFloats && !inspectorShadow.effect
        anchors.right: inspector.left
        anchors.top: inspector.top
        anchors.bottom: inspector.bottom
        width: 14
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 1; color: Qt.rgba(0, 0, 0, theme.dark ? 0.34 : 0.09) }
        }
    }
    Rectangle {
        id: inspector
        visible: macAgents.inspectorOpen
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: Math.min(368, Math.max(300, macAgents.width * 0.45))
        color: theme.dark ? "#222224" : theme.background
        Rectangle { width: 1; height: parent.height; color: theme.separator }
        Loader {
            id: inspectorLoader
            anchors.fill: parent
            anchors.leftMargin: 1
            source: tab.macInspector === "suggestions" ? "MacSuggestionsPane.qml"
                  : tab.macInspector === "agent" ? "MacAgentPanel.qml" : ""
        }
    }
}
