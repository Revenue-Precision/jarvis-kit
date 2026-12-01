import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// One agent in the Cards layout: status, name, when it ran and runs next, two
// lines of what it did, how many questions wait, and the chat and terminal
// buttons. Click it for the agent's panel. Agents and models write the name,
// the summary and the replies, so they're shown as plain text, never formatting.
Item {
    id: card
    required property var modelData
    required property int index
    readonly property var agent: modelData
    property bool selected: false
    readonly property var last: tab.lastMessage(agent.id)
    readonly property bool busy: kit.agentAsking.indexOf(agent.id) >= 0
    signal activated()

    Rectangle {
        anchors.fill: parent
        anchors.margins: 4
        radius: tab.hud ? 4 : Math.max(4, tab.radius)
        color: hover.hovered ? tab.plateHover : tab.plate
        border.width: card.selected ? 2 : 1
        border.color: card.selected ? tab.accent : tab.line

        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: card.activated() }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 3

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                AgentDot { status: card.agent.state }
                Text {
                    Layout.fillWidth: true
                    text: card.agent.name
                    textFormat: Text.PlainText
                    font.family: tab.font
                    font.pixelSize: 13
                    font.bold: true
                    color: tab.strong
                    elide: Text.ElideRight
                }
                AgentBadge { count: tab.questionsFor(card.agent.id) }
                AgentIconButton {
                    icon: "chat"
                    tip: qsTr("Ask or tell %1").arg(card.agent.name)
                    onClicked: tab.openPanel(card.agent.id, true)
                }
                AgentIconButton {
                    icon: "terminal"
                    tip: qsTr("Talk to %1 in a terminal: a Claude session that knows it").arg(card.agent.name)
                    onClicked: tab.talk(card.agent.id)
                }
            }

            Text {
                Layout.fillWidth: true
                text: tab.runLine(card.agent)
                font.family: tab.font
                font.pixelSize: 11
                color: tab.hud ? tab.accent : tab.dim
                opacity: tab.hud ? 0.6 : 1
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                Layout.fillHeight: true
                text: tab.summaryOf(card.agent)
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                elide: Text.ElideRight
                maximumLineCount: 2
                font.family: tab.font
                font.pixelSize: 12
                color: card.agent.state === "failed" && !card.agent.summary ? tab.bad : tab.ink
                opacity: card.agent.summary ? 0.85 : card.agent.state === "failed" ? 0.9 : 0.5
                verticalAlignment: Text.AlignTop
            }

            // Its latest reply in the quick chat.
            Text {
                Layout.fillWidth: true
                visible: card.busy || (!!card.last && card.last.who === "agent")
                text: card.busy ? "↳ " + qsTr("thinking…") : card.last ? "↳ " + card.last.text.replace(/\s+/g, " ") : ""
                textFormat: Text.PlainText
                color: card.busy ? tab.updateColor : card.last && card.last.failed ? tab.bad : tab.replyColor
                font.family: tab.font
                font.pixelSize: 11
                elide: Text.ElideRight
                opacity: card.busy ? 0.6 : 0.9
            }
        }
    }
}
