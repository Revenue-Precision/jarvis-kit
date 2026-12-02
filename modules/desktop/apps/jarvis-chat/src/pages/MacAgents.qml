import QtQuick
import QtQuick.Controls
import ".."
import "../mac"

// The Agents tab on a Mac, Plain look (SPEC 4.5 to 4.7): the head ("Agents"
// and one status line), the Map or the Cards (the List as before), and the
// inspector pane on the right with one agent's panel or the suggestions.
// Made by AgentsView.qml, whose `tab` holds the state and does the work.
Item {
    id: macAgents
    // Inside the Agents tab `theme` is the tab's look (Plain or HUD); the Mac page
    // and its Mac controls read the window's own theme, with the Mac tokens.
    readonly property var theme: tab.appTheme

    readonly property bool scrolled: flick.visible && flick.contentY > 1
    readonly property int cardColumns: body.item && body.item.columns ? body.item.columns : 3
    readonly property bool inspectorOpen: tab.macInspector === "suggestions" || (tab.macInspector === "agent" && tab.current !== null)
    readonly property int inset: pageArea.width < 600 ? Mac.space.xl : Mac.space.xxl
    // In a narrow window the inspector floats over the page instead of taking room from it.
    readonly property bool inspectorFloats: width - 368 < 420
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

    // ---- words (the Mac's: "Ran 8 h ago · Next today 18:00") ----
    function runLine(a) {
        if (a.state === "off") return qsTr("Off on this Mac")
        const ran = a.state === "running" ? qsTr("Running now")
                  : a.lastMs > 0 ? qsTr("Ran %1").arg(tab.ago(a.lastMs)) : qsTr("Hasn't run yet")
        return ran + " · " + (a.nextMs > 0 ? qsTr("Next %1").arg(nextWords(a.nextMs)) : qsTr("Not scheduled"))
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
    // The timer spec in words: "Mon..Fri 18:00" → "Weekdays at 18:00".
    function scheduleWords(spec) {
        void translator.language
        const s = String(spec || "").trim()
        if (!s) return ""
        if (s === "daily") return qsTr("Every day")
        if (s === "hourly") return qsTr("Every hour")
        let m = s.match(/^\*:0\/(\d+)$/) || s.match(/^\*-\*-\* \*:0\/(\d+)(?::00)?$/)
        if (m) return qsTr("Every %n minutes", "", parseInt(m[1]))
        m = s.match(/^\*-\*-\* (\d{1,2})\.\.(\d{1,2}):(\d{2})\/(\d+)$/)
        if (m) return qsTr("Every %n minutes", "", parseInt(m[4])) + ", " + qsTr("%1 to %2").arg(("0" + m[1]).slice(-2) + ":" + m[3]).arg(("0" + m[2]).slice(-2) + ":" + m[3])
        m = s.match(/^(?:\*-\*-\* )?(\d{1,2}:\d{2})(?::00)?$/)
        if (m) return qsTr("Every day at %1").arg(m[1])
        m = s.match(/^([A-Za-z.,]+) (?:\*-\*-\* )?(\d{1,2}:\d{2})(?::00)?$/)
        if (m) {
            const days = m[1]
            if (/^Mon\.\.Fri$/i.test(days)) return qsTr("Weekdays at %1").arg(m[2])
            if (/^Sat(\.\.|,)Sun$/i.test(days)) return qsTr("Weekends at %1").arg(m[2])
            const names = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
            const i = names.findIndex(function (n) { return n.toLowerCase() === days.toLowerCase() })
            if (i >= 0) return qsTr("Every %1 at %2").arg(Qt.locale(translator.language).dayName(i, Locale.LongFormat)).arg(m[2])
        }
        return s
    }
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
            MacText { role: "pageTitle"; text: qsTr("Agents") }
            Row {
                height: Mac.lineHeight.body
                width: parent.width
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

        // A refresh that failed while agents are on screen: say the states may be old.
        MacText {
            id: problem
            visible: kit.agentsViewError.length > 0 && tab.agents.length > 0
            anchors.top: head.bottom
            anchors.topMargin: 4
            x: macAgents.inset
            width: head.width
            role: "callout"
            color: theme.dangerText
            elide: Text.ElideRight
            text: qsTr("Couldn't refresh: %1").arg(kit.agentsViewError)
        }

        // The Map or the Cards.
        Flickable {
            id: flick
            visible: tab.mode !== "list" && tab.agents.length > 0
            anchors.top: problem.visible ? problem.bottom : head.bottom
            anchors.topMargin: Mac.space.l
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            contentWidth: width
            contentHeight: body.height + Mac.space.x40
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            Loader {
                id: body
                x: macAgents.inset
                width: Math.max(0, Math.min(Mac.size.dashboard, flick.width - 2 * macAgents.inset))
                source: tab.mode === "cards" ? "MacAgentCards.qml" : "MacAgentsMap.qml"
                onLoaded: item.width = Qt.binding(function () { return body.width })
            }
        }

        // The List: agent sessions and background jobs, as before.
        Loader {
            active: tab.mode === "list"
            anchors.top: head.bottom
            anchors.topMargin: Mac.space.s
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            sourceComponent: AgentsList {
                showHeader: false
                onReadRequested: (title, markdown) => tab.readRequested(title, markdown)
            }
        }

        // No agents yet (or not read yet): the shared empty state, about 35% of the way down.
        Column {
            visible: tab.mode !== "list" && tab.agents.length === 0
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
        visible: macAgents.inspectorOpen && macAgents.inspectorFloats
        anchors.fill: inspector
        radius: 0
        shadow: Mac.shadow.popover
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
