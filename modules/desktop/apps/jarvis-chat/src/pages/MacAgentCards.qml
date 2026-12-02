import QtQuick
import ".."
import "../mac"

// Agents › Cards on a Mac, Plain look (SPEC 4.6): grouped by Your day,
// Reports and System (title3 with a grey count), three columns of equal cards.
// A card: the status dot and name, the question badge, when it ran and runs
// next, and two lines of what it did. On hover: chat, terminal and ⋯.
// Selected (open in the inspector, or picked with the keys): the accent
// border and the focus ring.
Item {
    id: cards
    implicitHeight: list.height

    readonly property int columns: width >= 700 ? 3 : width >= 420 ? 2 : 1
    readonly property real cardWidth: (width - (columns - 1) * 12) / columns
    readonly property int cardHeight: 106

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
            if (k >= 0) return { y: sec.y + 30 + Math.floor(k / columns) * (cardHeight + 12), h: cardHeight,
                                 x: (k % columns) * (cardWidth + 12), w: cardWidth }
        }
        return null
    }

    Column {
        id: list
        width: parent.width
        spacing: 20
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
                    spacing: 12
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
            border.color: card.selected ? theme.accent : hover.hovered ? theme.borderStrong : theme.border
        }
        MacStatusDot { x: 14; y: 17; status: macAgents.dotStatus(card.agent) }
        Item {
            x: 30
            y: 12
            width: parent.width - 30 - 14
            height: Mac.lineHeight.headline
            MacText {
                width: parent.width - badge.width - (hover.hovered ? tools.width + 8 : 0) - 8
                role: "headline"
                color: card.off ? theme.text2 : theme.text
                text: card.agent.name
                elide: Text.ElideRight
            }
            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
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
                        width: 22; height: 20; small: true; icon: "terminal"
                        toolTip: qsTr("Talk to %1 in a terminal: a Claude session that knows it").arg(card.agent.name)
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
            x: 30
            y: 33
            width: parent.width - 44
            role: "callout"
            secondary: true
            tabular: true
            text: macAgents.runLine(card.agent)
            elide: Text.ElideRight
        }
        Row {
            visible: card.failedPlain && !card.busy && !(card.last && card.last.who === "agent")
            x: 30
            y: 57
            spacing: 6
            IconGlyph { anchors.verticalCenter: parent.verticalCenter; name: "alert"; size: 14; color: theme.dangerText }
            MacText { width: card.width - 64; color: theme.dangerText; text: qsTr("The last run failed."); elide: Text.ElideRight }
        }
        MacText {
            visible: !(card.failedPlain && !card.busy && !(card.last && card.last.who === "agent"))
            x: 30
            y: 57
            width: parent.width - 44
            color: card.off || (!card.agent.summary && !card.busy && !card.last) ? theme.text2 : theme.text
            wrapMode: Text.Wrap
            maximumLineCount: 2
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
