import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// One agent, open: when it last ran and runs next, a box to ask or tell it
// something (a quick chat: a short reply in seconds, small changes made on the
// spot), the conversation or its last report, its questions with their
// answers, its schedule, and the ways to work with it. What agents and models
// write is shown as plain text, never formatting. However small the window,
// the ways to work with it stay at the bottom, in view: the middle (the
// conversation, the suggestions, the schedule) scrolls when it has to.
Popup {
    id: panel
    readonly property var agent: tab.current
    readonly property var chat: agent ? (kit.agentChats[agent.id] || []) : []
    readonly property bool asking: !!agent && kit.agentAsking.indexOf(agent.id) >= 0
    readonly property string reportText: agent && opened ? kit.agentReport(agent.id) : ""
    readonly property var suggestions: agent ? tab.suggestionsFor(agent.id) : []
    readonly property bool isOff: !!agent && agent.state === "off"
    // "chat" or "report"; the conversation once there is one.
    property string showing: "chat"
    readonly property bool showChat: (showing === "chat" && chat.length > 0) || reportBody.length === 0
    // The report file, else the longer text from its last run, else its one line.
    readonly property string reportBody: reportText.length > 0 ? reportText
                                         : agent && agent.detail ? agent.detail
                                         : agent && agent.summary ? agent.summary : ""

    function focusAsk() { ask.forceActiveFocus() }
    // Esc in the box: empty it and give the keys back.
    function leaveAsk() { ask.text = ""; ask.focus = false; keyScope.forceActiveFocus() }
    readonly property bool askFocused: ask.activeFocus
    // The newest line of the conversation in view.
    function toEnd() { if (showChat) reading.contentY = Math.max(0, reading.contentHeight - reading.height) }

    anchors.centerIn: parent
    width: Math.min(parent.width - 40, 780)
    height: Math.min(parent.height - 40, 640)
    modal: true
    focus: true
    padding: 20
    // Esc is handled by the window (it closes this first), so only a click outside here.
    closePolicy: Popup.CloseOnPressOutside
    Material.theme: tab.dark ? Material.Dark : Material.Light
    Material.accent: tab.accent
    Material.foreground: tab.ink
    Overlay.modal: Rectangle { color: tab.scrim }
    background: Rectangle { color: tab.plate; radius: tab.hud ? 4 : Math.max(6, tab.radius); border.color: tab.line }
    onOpened: {
        showing = "chat"
        if (agent) kit.loadAgentChat(agent.id)
        Qt.callLater(toEnd)
    }
    // Arrow keys move to another agent while this is open: show its
    // conversation. (Only a different agent: a refresh brings the same one anew.)
    readonly property string agentId: agent ? agent.id : ""
    onAgentIdChanged: {
        tab.selectedSuggestion = ""
        if (!opened || !agent) return
        showing = "chat"
        kit.loadAgentChat(agent.id)
        Qt.callLater(toEnd)
    }
    onClosed: { ask.text = ""; tab.selectedSuggestion = ""; tab.forceActiveFocus() }
    // The suggestion picked with the arrows (A and X act on it): in view.
    Connections {
        target: tab
        function onSelectedSuggestionChanged() {
            if (!panel.opened) return
            const i = panel.suggestions.findIndex(function (s) { return s.id === tab.selectedSuggestion })
            if (i < 0) return
            suggestionList.positionViewAtIndex(i, ListView.Contain)
            const top = suggestionList.y, bottom = top + suggestionList.height
            if (bottom > middle.contentY + middle.height) middle.contentY = Math.max(0, bottom - middle.height)
            if (top < middle.contentY) middle.contentY = top
        }
    }

    contentItem: FocusScope {
        id: keyScope
        focus: true
        Keys.onPressed: (event) => tab.handleKey(event)

        ColumnLayout {
            anchors.fill: parent
            spacing: 8
            visible: panel.agent !== null

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                AgentDot { status: panel.agent ? panel.agent.state : "idle"; implicitWidth: 10; implicitHeight: 10; radius: 5 }
                Text {
                    Layout.fillWidth: true
                    text: panel.agent ? panel.agent.name : ""
                    textFormat: Text.PlainText
                    font.family: tab.font
                    font.pixelSize: 18
                    font.bold: true
                    color: tab.strong
                    elide: Text.ElideRight
                }
                IconGlyph {
                    name: "close"; size: 16
                    color: closeHover.hovered ? tab.ink : tab.dim
                    HoverHandler { id: closeHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: panel.close() }
                }
            }
            Text {
                Layout.fillWidth: true
                text: panel.agent ? tab.panelTimes(panel.agent) : ""
                font.family: tab.font
                font.pixelSize: 12
                color: tab.ink
                opacity: 0.6
                wrapMode: Text.Wrap
            }

            // The quick chat: Enter sends it to the agent. While it answers the
            // box stays (read-only) and keeps the keyboard, so Enter can't
            // reach the tab and close this.
            TextField {
                id: ask
                Layout.fillWidth: true
                implicitHeight: 34
                readOnly: panel.asking
                placeholderText: activeFocus || text !== "" ? ""
                                 : qsTr("Ask or tell %1… (U, then Enter)").arg(panel.agent ? panel.agent.name : "")
                placeholderTextColor: tab.tint(tab.ink, 0.45)
                color: tab.ink
                font.family: tab.font
                font.pixelSize: 13
                leftPadding: 10
                rightPadding: 10
                topPadding: 6
                bottomPadding: 6
                selectByMouse: true
                background: Rectangle {
                    radius: tab.hud ? 3 : Math.max(4, tab.radius)
                    color: tab.field
                    border.color: ask.activeFocus ? tab.accent : tab.line
                }
                onAccepted: {
                    if (panel.agent && !panel.asking && kit.agentAsk(panel.agent.id, text)) {
                        text = ""
                        panel.showing = "chat"
                        Qt.callLater(panel.toEnd)
                    }
                }
            }

            Flickable {
                id: middle
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: 60
                clip: true
                contentWidth: width
                contentHeight: middleColumn.height
                interactive: contentHeight > height + 1
                boundsBehavior: Flickable.StopAtBounds
                // Shown only while there's more than fits (at the smallest sizes), beside the content, not over it.
                ScrollBar.vertical: ScrollBar {
                    policy: ScrollBar.AlwaysOn
                    visible: middle.interactive
                    // A thin bar, like the window's own; no track.
                    padding: 2
                    background: Item {}
                    contentItem: Rectangle { implicitWidth: 5; radius: 3; color: tab.tint(tab.ink, 0.45) }
                }
                ColumnLayout {
                    id: middleColumn
                    width: middle.width - (middle.interactive ? 12 : 0)
                    height: Math.max(middle.height, implicitHeight)
                    spacing: 8

                    // The conversation, or the last report.
                    RowLayout {
                        Layout.fillWidth: true
                        visible: panel.chat.length > 0 && panel.reportBody.length > 0
                        spacing: 0
                        Repeater {
                            model: [["chat", qsTr("Conversation")], ["report", isMac ? qsTr("Last Report") : qsTr("Last report")]]
                            delegate: AgentButton {
                                required property var modelData
                                small: true
                                text: modelData[1]
                                bold: panel.showing === modelData[0]
                                opacity: panel.showing === modelData[0] ? 1 : 0.55
                                onClicked: { panel.showing = modelData[0]; Qt.callLater(panel.toEnd) }
                            }
                        }
                    }
                    Flickable {
                        id: reading
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.minimumHeight: 90
                        Layout.preferredHeight: 90
                        clip: true
                        contentHeight: readingColumn.implicitHeight
                        boundsBehavior: Flickable.StopAtBounds
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                        // A new line in the conversation (yours, the reply): follow it.
                        onContentHeightChanged: panel.toEnd()
                        Column {
                            id: readingColumn
                            width: reading.width - 12
                            spacing: 6
                            Repeater {
                                model: panel.showChat ? panel.chat : []
                                delegate: Text {
                                    required property var modelData
                                    width: readingColumn.width
                                    text: (modelData.who === "you" ? (tab.you || qsTr("You")) : (panel.agent ? panel.agent.name : "")) + ": " + modelData.text
                                    color: modelData.who === "you" ? tab.youColor : modelData.failed ? tab.bad : tab.agentColor
                                    opacity: modelData.who === "you" && !tab.hud ? 0.75 : 1
                                    font.family: tab.font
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
                                textFormat: Text.PlainText
                                color: tab.updateColor
                                opacity: 0.6
                                font.family: tab.font
                                font.pixelSize: 13
                            }
                            Text {
                                width: readingColumn.width
                                visible: !panel.showChat
                                text: panel.reportBody
                                color: tab.ink
                                font.family: tab.font
                                font.pixelSize: 13
                                lineHeight: 1.2
                                wrapMode: Text.Wrap
                                textFormat: Text.PlainText
                            }
                            Text {
                                width: readingColumn.width
                                visible: panel.showChat && panel.chat.length === 0 && !panel.asking
                                text: panel.agent ? tab.summaryOf(panel.agent, true) : ""
                                textFormat: Text.PlainText
                                color: panel.agent && panel.agent.state === "failed" && !panel.agent.summary ? tab.bad : tab.ink
                                opacity: panel.agent && panel.agent.state === "failed" ? 0.9 : 0.5
                                font.family: tab.font
                                font.pixelSize: 13
                                wrapMode: Text.Wrap
                            }
                        }
                    }

                    // Its questions and the suggestions about it.
                    ListView {
                        id: suggestionList
                        Layout.fillWidth: true
                        // A share of the panel, so the conversation keeps room too.
                        Layout.preferredHeight: Math.min(contentHeight, Math.max(110, panel.availableHeight * 0.32))
                        visible: count > 0
                        clip: true
                        spacing: 6
                        model: panel.suggestions
                        boundsBehavior: Flickable.StopAtBounds
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                        delegate: AgentSuggestion { width: suggestionList.width - 10 }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: panel.agent ? [panel.agent.schedule, panel.agent.script].filter(function (x) { return !!x }).join("   ·   ") : ""
                        textFormat: Text.PlainText
                        font.family: tab.font
                        font.pixelSize: 11
                        color: tab.ink
                        opacity: 0.45
                        elide: Text.ElideMiddle
                    }
                }
            }

            // Switched off here: switching it on may mean it runs on two
            // computers, and anything that sends must run on one.
            Text {
                Layout.fillWidth: true
                visible: panel.isOff
                text: qsTr("This runs it on this computer. If it also runs on another computer, switch it off there first: anything that sends must run on one machine.")
                textFormat: Text.PlainText
                font.family: tab.font
                font.pixelSize: 12
                color: tab.askColor
                wrapMode: Text.Wrap
            }

            Flow {
                Layout.fillWidth: true
                spacing: 6
                AgentButton {
                    visible: panel.isOff
                    primary: true
                    text: isMac ? qsTr("Switch On") : qsTr("Switch on")
                    tip: qsTr("Switch this agent's timer on here, so it runs on its schedule on this computer")
                    onClicked: kit.agentEnable(panel.agent.id)
                }
                AgentButton {
                    primary: !panel.isOff
                    text: isMac ? qsTr("Talk to Agent (T)") : qsTr("Talk to agent (T)")
                    tip: qsTr("A chat with a new Claude session that knows this agent's schedule, script, brief and last report, to ask about it or change how it works")
                    onClicked: tab.talk(panel.agent.id)
                }
                AgentButton {
                    text: qsTr("Chat (U)")
                    tip: qsTr("Ask or tell it something here: a short reply in seconds, small changes made on the spot")
                    onClicked: panel.focusAsk()
                }
                AgentButton {
                    visible: !!(panel.agent && panel.agent.sessionId)
                    text: isMac ? qsTr("Resume Last Run (L)") : qsTr("Resume last run (L)")
                    tip: qsTr("Reopen the Claude session that did the last run, to ask it why")
                    onClicked: tab.resume(panel.agent.id)
                }
                AgentButton {
                    text: kit.reviewRunning ? qsTr("Reviewing…") : qsTr("Suggest (S)")
                    enabled: !kit.reviewRunning
                    tip: qsTr("Get suggestions for just this agent now")
                    onClicked: kit.agentsReview(panel.agent.id)
                }
                AgentButton {
                    enabled: !!panel.agent && panel.agent.state !== "running"
                    text: isMac ? qsTr("Run Now") : qsTr("Run now")
                    tip: qsTr("Run this agent now instead of waiting for its next turn")
                    onClicked: kit.agentRun(panel.agent.id)
                }
                AgentButton {
                    visible: !!(panel.agent && panel.agent.report)
                    text: isMac ? qsTr("Full Report (O)") : qsTr("Full report (O)")
                    tip: qsTr("Open the whole report in the reading window")
                    onClicked: kit.agentOpen(panel.agent.id)
                }
                AgentButton {
                    id: purposeButton
                    text: tab.purposeTitle(panel.agent).length > 0 ? qsTr("Purpose: %1").arg(tab.purposeTitle(panel.agent)) : qsTr("Purpose…")
                    tip: qsTr("What this agent does for the business (Marketing, Sales…). Sort by purpose (G) shows your agents under these names.")
                    onClicked: purposePicker.opened ? purposePicker.close() : purposePicker.open()
                    AgentPurposePicker { id: purposePicker; agent: panel.agent; y: -height - 6 }
                }
                AgentButton {
                    visible: !!panel.agent && !panel.isOff
                    text: isMac ? qsTr("Switch Off") : qsTr("Switch off")
                    tone: tab.dim
                    tip: qsTr("Stop it running on its schedule on this computer, for example before it runs on another one instead. It stays here, switched off.")
                    onClicked: kit.agentDisable(panel.agent.id)
                }
            }
        }
    }
}
