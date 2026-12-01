import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// One agent, open (from Crew): when it last ran and runs next, a box to ask
// or tell it something (a quick chat: a short reply in seconds, small changes
// made on the spot), the conversation or its last report, its questions with
// their answers, its schedule, and the ways to work with it.
Popup {
    id: panel
    readonly property var agent: crew.current
    readonly property var chat: agent ? (kit.crewChats[agent.id] || []) : []
    readonly property bool asking: !!agent && kit.crewAsking.indexOf(agent.id) >= 0
    readonly property string reportText: agent && opened ? kit.crewReport(agent.id) : ""
    readonly property var suggestions: agent ? crew.suggestionsFor(agent.id) : []
    // "chat" or "report"; the conversation once there is one.
    property string showing: "chat"
    readonly property bool showChat: (showing === "chat" && chat.length > 0) || reportBody.length === 0
    readonly property string reportBody: reportText.length > 0 ? reportText : agent && agent.summary ? agent.summary : ""

    function focusAsk() { ask.forceActiveFocus() }
    // Esc in the box: empty it and give the keys back.
    function leaveAsk() { ask.text = ""; ask.focus = false; keyScope.forceActiveFocus() }
    readonly property bool askFocused: ask.activeFocus

    anchors.centerIn: parent
    width: Math.min(parent.width - 40, 780)
    height: Math.min(parent.height - 40, 640)
    modal: true
    focus: true
    padding: 20
    // Esc is handled by the window (it closes this first), so only a click outside here.
    closePolicy: Popup.CloseOnPressOutside
    Material.theme: Material.Dark
    Material.accent: crew.cyan
    Material.foreground: crew.text
    Overlay.modal: Rectangle { color: "#b3050a12" }
    background: Rectangle { color: crew.plate; radius: 4; border.color: crew.line }
    onOpened: {
        showing = "chat"
        if (agent) kit.loadCrewChat(agent.id)
    }
    onClosed: { ask.text = ""; crew.forceActiveFocus() }

    contentItem: FocusScope {
        id: keyScope
        focus: true
        Keys.onPressed: (event) => crew.handleKey(event)

        ColumnLayout {
            anchors.fill: parent
            spacing: 8
            visible: panel.agent !== null

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                CrewDot { status: panel.agent ? panel.agent.state : "idle"; implicitWidth: 10; implicitHeight: 10; radius: 5 }
                Text {
                    Layout.fillWidth: true
                    text: panel.agent ? panel.agent.name : ""
                    font.family: crew.font
                    font.pixelSize: 18
                    font.bold: true
                    color: crew.text
                    elide: Text.ElideRight
                }
                IconGlyph {
                    name: "close"; size: 16
                    color: closeHover.hovered ? crew.text : crew.dim
                    HoverHandler { id: closeHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: panel.close() }
                }
            }
            Text {
                Layout.fillWidth: true
                text: panel.agent ? crew.panelTimes(panel.agent) : ""
                font.family: crew.font
                font.pixelSize: 12
                color: crew.text
                opacity: 0.6
                wrapMode: Text.Wrap
            }

            // The quick chat: Enter sends it to the agent.
            TextField {
                id: ask
                Layout.fillWidth: true
                implicitHeight: 34
                enabled: !panel.asking
                placeholderText: activeFocus || text !== "" ? ""
                                 : qsTr("Ask or tell %1… (U, then Enter)").arg(panel.agent ? panel.agent.name : "")
                placeholderTextColor: crew.tint(crew.text, 0.4)
                color: crew.text
                font.family: crew.font
                font.pixelSize: 13
                leftPadding: 10
                rightPadding: 10
                topPadding: 6
                bottomPadding: 6
                selectByMouse: true
                background: Rectangle {
                    radius: 3
                    color: "#050c15"
                    border.color: ask.activeFocus ? crew.cyan : crew.line
                }
                onAccepted: {
                    if (panel.agent && kit.crewAsk(panel.agent.id, text)) {
                        text = ""
                        panel.showing = "chat"
                    }
                }
            }

            // The conversation, or the last report.
            RowLayout {
                Layout.fillWidth: true
                visible: panel.chat.length > 0 && panel.reportBody.length > 0
                spacing: 0
                Repeater {
                    model: [["chat", qsTr("Conversation")], ["report", qsTr("Last report")]]
                    delegate: CrewButton {
                        required property var modelData
                        small: true
                        text: modelData[1]
                        bold: panel.showing === modelData[0]
                        opacity: panel.showing === modelData[0] ? 1 : 0.55
                        onClicked: panel.showing = modelData[0]
                    }
                }
            }
            Flickable {
                id: reading
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: 60
                clip: true
                contentHeight: readingColumn.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                Column {
                    id: readingColumn
                    width: reading.width - 12
                    spacing: 6
                    Repeater {
                        model: panel.showChat ? panel.chat : []
                        delegate: Text {
                            required property var modelData
                            width: readingColumn.width
                            text: (modelData.who === "you" ? qsTr("You") : (panel.agent ? panel.agent.name : "")) + ": " + modelData.text
                            color: modelData.who === "you" ? "#c8c8cc" : modelData.failed ? crew.bad : "#9ee6b8"
                            font.family: crew.font
                            font.pixelSize: 13
                            lineHeight: 1.15
                            wrapMode: Text.Wrap
                            textFormat: Text.PlainText
                        }
                    }
                    Text {
                        width: readingColumn.width
                        visible: panel.showChat && panel.asking
                        text: qsTr("%1 is thinking…").arg(panel.agent ? panel.agent.name : "")
                        color: crew.updateColor
                        opacity: 0.6
                        font.family: crew.font
                        font.pixelSize: 13
                    }
                    Text {
                        width: readingColumn.width
                        visible: !panel.showChat
                        text: panel.reportBody
                        color: crew.text
                        font.family: crew.font
                        font.pixelSize: 13
                        lineHeight: 1.2
                        wrapMode: Text.Wrap
                        textFormat: Text.PlainText
                    }
                    Text {
                        width: readingColumn.width
                        visible: panel.showChat && panel.chat.length === 0 && !panel.asking
                        text: panel.agent ? crew.summaryOf(panel.agent) : ""
                        color: crew.text
                        opacity: 0.45
                        font.family: crew.font
                        font.pixelSize: 13
                        wrapMode: Text.Wrap
                    }
                }
            }

            // Its questions and the council's suggestions about it.
            ListView {
                id: suggestionList
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(contentHeight, 200)
                visible: count > 0
                clip: true
                spacing: 6
                model: panel.suggestions
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                delegate: CrewSuggestion { width: suggestionList.width - 10 }
            }

            Text {
                Layout.fillWidth: true
                text: panel.agent ? [panel.agent.schedule, panel.agent.script].filter(function (x) { return !!x }).join("   ·   ") : ""
                font.family: crew.font
                font.pixelSize: 11
                color: crew.text
                opacity: 0.4
                elide: Text.ElideMiddle
            }

            Flow {
                Layout.fillWidth: true
                spacing: 6
                CrewButton {
                    primary: true
                    text: isMac ? qsTr("Talk to Agent (T)") : qsTr("Talk to agent (T)")
                    tip: qsTr("A terminal with a new Claude session that knows this agent's schedule, script, brief and last report, to ask about it or change how it works")
                    onClicked: crew.talk(panel.agent.id)
                }
                CrewButton {
                    text: qsTr("Chat (U)")
                    tip: qsTr("Ask or tell it something here: a short reply in seconds, small changes made on the spot")
                    onClicked: panel.focusAsk()
                }
                CrewButton {
                    visible: !!(panel.agent && panel.agent.sessionId)
                    text: isMac ? qsTr("Resume Last Run (L)") : qsTr("Resume last run (L)")
                    tip: qsTr("Reopen the Claude session that did the last run, to ask it why")
                    onClicked: crew.resume(panel.agent.id)
                }
                CrewButton {
                    text: kit.councilRunning ? qsTr("Reviewing…") : qsTr("Suggest (S)")
                    enabled: !kit.councilRunning
                    tip: qsTr("Have the council look at just this agent now")
                    onClicked: kit.crewCouncil(panel.agent.id)
                }
                CrewButton {
                    enabled: !!panel.agent && panel.agent.state !== "running"
                    text: isMac ? qsTr("Run Now") : qsTr("Run now")
                    tip: qsTr("Run this agent now instead of waiting for its next turn")
                    onClicked: kit.crewRun(panel.agent.id)
                }
                CrewButton {
                    visible: !!(panel.agent && panel.agent.report)
                    text: isMac ? qsTr("Full Report (O)") : qsTr("Full report (O)")
                    tip: qsTr("Open the whole report in the reading window")
                    onClicked: kit.crewOpen(panel.agent.id)
                }
            }
        }
    }
}
