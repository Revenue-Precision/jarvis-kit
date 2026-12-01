import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// One agent in the Cards view (from Crew): status, name, when it ran and runs
// next, two lines of what it did, how many questions wait, and the chat and
// terminal buttons. Click it for the agent's panel.
Item {
    id: card
    required property var modelData
    required property int index
    readonly property var agent: modelData
    property bool selected: false
    readonly property var last: crew.lastMessage(agent.id)
    readonly property bool busy: kit.crewAsking.indexOf(agent.id) >= 0
    signal activated()

    Rectangle {
        anchors.fill: parent
        anchors.margins: 4
        radius: 4
        color: hover.hovered ? "#0e1d30" : crew.plate
        border.width: card.selected ? 2 : 1
        border.color: card.selected ? crew.cyan : crew.line

        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: card.activated() }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 3

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                CrewDot { status: card.agent.state }
                Text {
                    Layout.fillWidth: true
                    text: card.agent.name
                    font.family: crew.font
                    font.pixelSize: 13
                    font.bold: true
                    color: crew.text
                    elide: Text.ElideRight
                }
                CrewBadge { count: card.agent.questions }
                CrewIconButton {
                    icon: "chat"
                    tip: qsTr("Ask or tell %1").arg(card.agent.name)
                    onClicked: crew.openPanel(card.agent.id, true)
                }
                CrewIconButton {
                    icon: "terminal"
                    tip: qsTr("Talk to %1 in a terminal: a Claude session that knows it").arg(card.agent.name)
                    onClicked: crew.talk(card.agent.id)
                }
            }

            Text {
                Layout.fillWidth: true
                text: crew.runLine(card.agent)
                font.family: crew.font
                font.pixelSize: 11
                color: crew.cyan
                opacity: 0.6
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                Layout.fillHeight: true
                text: crew.summaryOf(card.agent)
                wrapMode: Text.Wrap
                elide: Text.ElideRight
                maximumLineCount: 2
                font.family: crew.font
                font.pixelSize: 12
                color: crew.text
                opacity: card.agent.summary ? 0.85 : 0.4
                verticalAlignment: Text.AlignTop
            }

            // Its latest reply in the quick chat.
            Text {
                Layout.fillWidth: true
                visible: card.busy || (!!card.last && card.last.who === "agent")
                text: card.busy ? "↳ " + qsTr("thinking…") : card.last ? "↳ " + card.last.text.replace(/\s+/g, " ") : ""
                color: card.busy ? crew.updateColor : card.last && card.last.failed ? crew.bad : "#7cf7d4"
                font.family: crew.font
                font.pixelSize: 11
                elide: Text.ElideRight
                opacity: card.busy ? 0.6 : 0.9
            }
        }
    }
}
