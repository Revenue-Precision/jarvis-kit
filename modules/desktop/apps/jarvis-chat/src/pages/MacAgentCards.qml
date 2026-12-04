import QtQuick
import ".."
import "../mac"

// Agents › Cards on a Mac, Plain look (SPEC 4.6): grouped by Your day,
// Reports and System (title3 with a grey count), three columns of equal cards.
// A card: the status dot and name, the marks of the services it works with, the
// question badge, when it ran and runs next, and two lines of what it did. On
// hover: ask, talk and ⋯.
// Selected (open in the inspector, or picked with the keys): the accent
// border and the focus ring.
//
// Those are the cards while they fit the page. With more agents than the page
// is tall they arrange themselves so that every card stays in view without
// scrolling (see `layout`): more columns where the width holds them, then
// shorter cards. Only when the shortest cards still don't fit does the page scroll.
Item {
    id: cards
    implicitHeight: list.height

    // The height of the page in view (MacAgents.qml sets it); 0 while it isn't known,
    // and then nothing is made smaller to fit.
    property real fitHeight: 0
    // MacAgents.qml gives the Cards the page's whole width. They keep to a dashboard's
    // width (Mac.size.dashboard), and go wider only for a column that makes everything fit.
    readonly property real baseWidth: Math.min(Mac.size.dashboard, width)

    // A card: with two lines of what the agent did, with one, with none (the name, and
    // when it ran and runs next), or one line (the name, and when it runs next).
    readonly property var cardHeights: [106, 88, 62, 42]
    readonly property int narrowestCard: 224
    readonly property int titleRoom: 20 + 10   // a group's title and the gap under it
    readonly property int groupGap: 20
    readonly property int gap: 12

    // What `layout` chose.
    readonly property int density: layout.density
    readonly property bool densest: density === cardHeights.length - 1
    readonly property int columns: layout.columns
    readonly property real cardWidth: (layout.width - (columns - 1) * gap) / columns
    readonly property int cardHeight: cardHeights[density]

    function heightWith(d, k) {
        let h = Math.max(0, blocks.length - 1) * groupGap
        for (const b of blocks) {
            const rows = Math.ceil(b.agents.length / k)
            h += titleRoom + rows * cardHeights[d] + (rows - 1) * gap
        }
        return h
    }
    // The roomiest cards that show every agent in fitHeight. The cards of SPEC 4.6 first
    // (three columns in a page of 700 or more, two from 420, else one), then more columns
    // while a card keeps its narrowest width: within a dashboard's width first, then across
    // the whole page. Then the same with the next shorter card. When nothing fits, the page
    // scrolls what is shortest: the shortest cards, in the columns that make it so.
    readonly property var layout: {
        const room = fitHeight > 0 ? fitHeight : Infinity
        function columnsIn(w) { return Math.max(1, Math.floor((w + gap) / (narrowestCard + gap))) }
        const usual = baseWidth >= 700 ? 3 : baseWidth >= 420 ? 2 : 1
        const mostInBase = Math.max(usual, columnsIn(baseWidth)), most = Math.max(mostInBase, columnsIn(width))
        let shortest = null
        for (let d = 0; d < cardHeights.length; ++d)
            for (let k = usual; k <= most; ++k) {
                const c = { density: d, columns: k, width: k <= mostInBase ? baseWidth : width, height: heightWith(d, k) }
                if (c.height <= room) return c
                if (d === cardHeights.length - 1 && (!shortest || c.height < shortest.height)) shortest = c
            }
        return shortest
    }

    function blockTitle(g) {
        void translator.language
        const own = { day: ["Your day", qsTr("Your day")], reports: ["Reports", qsTr("Reports")],
                      system: ["System", qsTr("System")], other: ["Other", qsTr("Other")] }[g.key]
        if (own && (!g.title || g.title === own[0])) return own[1]
        return g.title || g.key
    }
    // Left groups first, then the right, as on the map.
    readonly property var blocks: {
        const out = []
        for (let side = 0; side < 2; ++side)
            for (const g of tab.groups) {
                if ((g.side === 1 ? 1 : 0) !== side) continue
                const agents = tab.agentsIn(g.key)
                if (agents.length) out.push({ key: g.key, title: blockTitle(g), agents: agents })
            }
        return out
    }
    function rowTop(id) {
        for (let i = 0; i < sections.count; ++i) {
            const sec = sections.itemAt(i)
            const k = sec ? sec.agentIds.indexOf(id) : -1
            if (k >= 0) return { y: sec.y + titleRoom + Math.floor(k / columns) * (cardHeight + gap), h: cardHeight,
                                 x: (k % columns) * (cardWidth + gap), w: cardWidth }
        }
        return null
    }

    Column {
        id: list
        width: parent.width
        spacing: cards.groupGap
        Repeater {
            id: sections
            model: cards.blocks
            delegate: Column {
                id: section
                required property var modelData
                readonly property var agentIds: modelData.agents.map(function (a) { return a.id })
                width: cards.width
                spacing: 10
                Row {
                    height: 20
                    spacing: 8
                    MacText { anchors.verticalCenter: parent.verticalCenter; role: "title3"; text: section.modelData.title }
                    MacText { anchors.verticalCenter: parent.verticalCenter; secondary: true; tabular: true; text: String(section.modelData.agents.length) }
                }
                Grid {
                    columns: cards.columns
                    spacing: cards.gap
                    Repeater {
                        model: section.modelData.agents
                        delegate: AgentCardMac {
                            required property var modelData
                            agent: modelData
                            width: cards.cardWidth
                            height: cards.cardHeight
                        }
                    }
                }
            }
        }
    }

    component AgentCardMac: Item {
        id: card
        property var agent
        readonly property bool selected: tab.currentId === agent.id && (tab.panelShown || tab.activeFocus)
        readonly property bool off: agent.state === "off"
        readonly property bool failedPlain: agent.state === "failed" && !agent.summary
        readonly property var last: tab.lastMessage(agent.id)
        readonly property bool busy: kit.agentAsking.indexOf(agent.id) >= 0
        // the pointer is on a service's mark in the head, and this agent works with it
        readonly property bool pointedAt: macAgents.pickedTool !== "" && macAgents.worksWith(agent, macAgents.pickedTool)

        // the focus ring, then the card
        Rectangle {
            visible: card.selected
            anchors.fill: parent
            anchors.margins: -3
            radius: Mac.radius.card + 3
            color: "transparent"
            border.width: 3
            border.color: theme.focusRing
        }
        Rectangle {
            anchors.fill: parent
            radius: Mac.radius.card
            color: card.off ? "transparent" : theme.surface
            border.width: 1
            border.color: card.selected || card.pointedAt ? theme.accent : hover.hovered ? theme.borderStrong : theme.border
        }
        // A shorter card (cards.density) leaves out lines from the bottom up: the second
        // line of what the agent did, then all of it, then when it ran (when it runs next
        // then sits at the right of the name, and makes way for the hover buttons). The
        // dot, the question badge and the selected ring are on every card.
        MacStatusDot { x: 14; y: 17; status: macAgents.dotStatus(card.agent) }
        Item {
            x: 30
            y: 12
            width: parent.width - 30 - 14
            height: Mac.lineHeight.headline
            MacText {
                width: parent.width - trailing.width - (trailing.width > 0 ? 8 : 0)
                role: "headline"
                color: card.off ? theme.text2 : theme.text
                text: card.agent.name
                elide: Text.ElideRight
            }
            Row {
                id: trailing
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                MacText {
                    visible: cards.densest && !hover.hovered
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, Math.round(card.width * 0.42))
                    role: "callout"
                    secondary: true
                    tabular: true
                    text: card.busy ? qsTr("Thinking…") : macAgents.shortLine(card.agent)
                    elide: Text.ElideRight
                    Accessible.ignored: true   // the card's own name says when it ran and runs next
                }
                // what it works with: the services' marks (they make way for the hover buttons)
                BrandStack {
                    id: marks
                    objectName: "tools-" + card.agent.id
                    visible: !hover.hovered && marks.tools.length > 0
                    anchors.verticalCenter: parent.verticalCenter
                    tools: card.agent.tools || []
                    max: cards.densest ? 2 : card.width >= 280 ? 4 : 3
                    size: 18
                    stateOf: macAgents.toolState
                    picked: macAgents.pickedTool
                }
                MacBadge { id: badge; anchors.verticalCenter: parent.verticalCenter; count: tab.questionsFor(card.agent.id) }
                Row {
                    id: tools
                    visible: hover.hovered
                    anchors.verticalCenter: parent.verticalCenter
                    MacIconButton {
                        width: 22; height: 20; small: true; icon: "bubble"
                        toolTip: qsTr("Ask or tell %1").arg(card.agent.name)
                        onClicked: tab.openPanel(card.agent.id, true)
                    }
                    MacIconButton {
                        width: 22; height: 20; small: true; icon: "compose"
                        toolTip: qsTr("Talk to %1 in a chat: a Claude session that knows it").arg(card.agent.name)
                        onClicked: tab.talk(card.agent.id)
                    }
                    MacIconButton {
                        id: moreButton
                        width: 22; height: 20; small: true; icon: "dots"
                        toolTip: qsTr("More")
                        onClicked: more.popupBelow(moreButton)
                    }
                }
            }
        }
        MacText {
            visible: cards.density <= 2
            x: 30
            y: 33
            width: parent.width - 44
            role: "callout"
            secondary: true
            tabular: true
            text: card.busy && cards.density === 2 ? qsTr("Thinking…") : macAgents.runLine(card.agent)
            elide: Text.ElideRight
        }
        Row {
            visible: cards.density <= 1 && card.failedPlain && !card.busy && !(card.last && card.last.who === "agent")
            x: 30
            y: 57
            spacing: 6
            IconGlyph { anchors.verticalCenter: parent.verticalCenter; name: "alert"; size: 14; color: theme.dangerText }
            MacText { width: card.width - 64; color: theme.dangerText; text: qsTr("The last run failed."); elide: Text.ElideRight }
        }
        MacText {
            visible: cards.density <= 1 && !(card.failedPlain && !card.busy && !(card.last && card.last.who === "agent"))
            x: 30
            y: 57
            width: parent.width - 44
            color: card.off || (!card.agent.summary && !card.busy && !card.last) ? theme.text2 : theme.text
            wrapMode: Text.Wrap
            maximumLineCount: cards.density === 0 ? 2 : 1
            elide: Text.ElideRight
            verticalAlignment: Text.AlignTop
            text: card.busy ? qsTr("Thinking…")
                : card.last && card.last.who === "agent" ? "↳ " + card.last.text.replace(/\s+/g, " ")
                : tab.summaryOf(card.agent)
        }
        HoverHandler { id: hover }
        TapHandler { onTapped: { tab.forceActiveFocus(); tab.openPanel(card.agent.id) } }
        Accessible.role: Accessible.Button
        Accessible.name: [card.agent.name, macAgents.runLine(card.agent), tab.summaryOf(card.agent)].filter(function (x) { return !!x }).join(", ")
        Accessible.selected: card.selected
        Accessible.onPressAction: { tab.forceActiveFocus(); tab.openPanel(card.agent.id) }
        MacMenu {
            id: more
            model: [
                { text: qsTr("Open"), shortcut: "↩" },
                { text: qsTr("Run Now"), enabled: card.agent.state !== "running" && !card.off },
                { text: qsTr("Talk to Agent"), shortcut: "T" },
                { text: qsTr("Resume Last Run"), shortcut: "L", enabled: !!card.agent.sessionId },
                { text: qsTr("Full Report"), shortcut: "O", enabled: !!card.agent.report },
                { text: qsTr("Suggest"), shortcut: "S", enabled: !kit.reviewRunning }
            ]
            onTriggered: (index) => {
                const id = card.agent.id
                if (index === 0) tab.openPanel(id)
                else if (index === 1) kit.agentRun(id)
                else if (index === 2) tab.talk(id)
                else if (index === 3) tab.resume(id)
                else if (index === 4) tab.openReport(id)
                else if (index === 5) kit.agentsReview(id)
            }
        }
    }
}
