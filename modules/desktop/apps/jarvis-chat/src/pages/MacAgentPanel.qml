import QtQuick
import QtQuick.Controls
import ".."
import "../mac"

// One agent in the Mac inspector (SPEC 4.7), in place of the pop-up: the dot,
// the name and when it ran and runs next; Run Now, Talk to Agent and ⋯ (Resume
// Last Run, Full Report, Suggest, Switch Off or On); its questions and notes;
// Last Report | Conversation; the details; and at the bottom a field to ask or
// tell it something (U). What agents and models write is plain text.
Item {
    id: insp
    readonly property var agent: tab.current
    readonly property var chat: agent ? (kit.agentChats[agent.id] || []) : []
    readonly property bool asking: !!agent && kit.agentAsking.indexOf(agent.id) >= 0
    readonly property string reportText: agent ? kit.agentReport(agent.id) : ""
    readonly property var suggestions: agent ? tab.suggestionsFor(agent.id) : []
    readonly property bool isOff: !!agent && agent.state === "off"
    // With an ask or a note waiting, its first answer is the pane's one primary, so Run Now steps back.
    readonly property bool pending: suggestions.some(function (s) { return (s.kind === "question" || s.kind === "note") && !tab.busyWith(s) })
    readonly property string firstQuestion: {
        for (const s of suggestions) if (s.kind === "question") return s.id
        return ""
    }
    // "report" or "chat"; the conversation once there is one.
    property string showing: "report"
    readonly property string reportBody: {
        const text = reportText.length > 0 ? reportText : agent && agent.detail ? agent.detail : agent && agent.summary ? agent.summary : ""
        // The report's own first line repeats the agent's name: drop it.
        const lines = text.split("\n")
        if (agent && lines.length && lines[0].replace(/^#+\s*/, "").trim() === agent.name) lines.shift()
        return lines.join("\n").trim()
    }
    readonly property bool showChat: (showing === "chat" && chat.length > 0) || reportBody.length === 0

    readonly property bool askFocused: field.input.activeFocus
    function focusAsk() { field.forceActiveFocus() }
    function leaveAsk() { field.text = ""; field.input.focus = false; tab.forceActiveFocus() }
    function send() {
        if (agent && !asking && field.text.trim().length > 0 && kit.agentAsk(agent.id, field.text)) {
            field.text = ""
            showing = "chat"
        }
    }

    readonly property string agentId: agent ? agent.id : ""
    onAgentIdChanged: { showing = chat.length > 0 && reportBody.length === 0 ? "chat" : "report"; if (agent) kit.loadAgentChat(agent.id) }

    // ------------------------------------------------------------ header
    Column {
        id: header
        x: 16
        y: 14
        width: parent.width - 32
        Row {
            width: parent.width
            spacing: 8
            MacStatusDot { anchors.verticalCenter: parent.verticalCenter; status: insp.agent ? macAgents.dotStatus(insp.agent) : "idle" }
            MacText { width: parent.width - 16; role: "title3"; text: insp.agent ? insp.agent.name : ""; elide: Text.ElideRight }
        }
        MacText {
            x: 16
            width: parent.width - 16
            topPadding: 4
            role: "callout"
            secondary: true
            tabular: true
            text: insp.agent ? macAgents.runLine(insp.agent) : ""
            elide: Text.ElideRight
        }
        // Its purpose (Marketing, Sales…): pick one, or name your own.
        MacPopUpButton {
            id: purposePick
            objectName: "agentPurpose"
            x: 10
            plain: true
            model: tab.purposeChoices(insp.agent)
            currentIndex: Math.max(0, model.findIndex(function (c) { return c.checked }))
            displayText: tab.purposeTitle(insp.agent).length > 0 ? qsTr("Purpose: %1").arg(tab.purposeTitle(insp.agent)) : qsTr("No Purpose")
            menuWidth: 180
            onActivated: (index) => {
                const choice = model[index]
                if (!insp.agent || !choice) return
                if (choice.own) { purposeName.text = ""; newPurpose.open() }
                else tab.setPurpose(insp.agent.id, choice.name)
            }
        }
        Item { width: 1; height: 8 }
        Row {
            spacing: 8
            MacButton {
                visible: insp.isOff
                kind: "primary"
                text: qsTr("Switch On…")
                onClicked: switchOn.open()
            }
            MacButton {
                visible: !insp.isOff
                kind: insp.pending ? "secondary" : "primary"
                enabled: !!insp.agent && insp.agent.state !== "running"
                icon: "play"
                text: qsTr("Run Now")
                toolTip: qsTr("Run this agent now instead of waiting for its next turn")
                onClicked: kit.agentRun(insp.agent.id)
            }
            MacButton {
                icon: "compose"
                text: qsTr("Talk to Agent")
                toolTip: qsTr("A chat with a new Claude session that knows this agent's schedule, script, brief and last report, to ask about it or change how it works")
                shortcut: "T"
                onClicked: tab.talk(insp.agent.id)
            }
            MacIconButton {
                id: moreButton
                anchors.verticalCenter: parent.verticalCenter
                icon: "dots"
                toolTip: qsTr("More")
                onClicked: more.popupBelow(moreButton)
            }
        }
    }
    MacMenu {
        id: more
        minimumWidth: 200
        model: [
            { text: qsTr("Resume Last Run"), shortcut: "L", enabled: !!(insp.agent && insp.agent.sessionId) },
            { text: qsTr("Full Report"), shortcut: "O", enabled: !!(insp.agent && insp.agent.report) },
            { text: kit.reviewRunning ? qsTr("Reviewing…") : qsTr("Suggest"), shortcut: "S", enabled: !kit.reviewRunning },
            { text: qsTr("Ask or Tell…"), shortcut: "U" },
            { separator: true },
            insp.isOff ? { text: qsTr("Switch On…") } : { text: qsTr("Switch Off") }
        ]
        onTriggered: (index) => {
            const id = insp.agent.id
            if (index === 0) tab.resume(id)
            else if (index === 1) tab.openReport(id)
            else if (index === 2) kit.agentsReview(id)
            else if (index === 3) insp.focusAsk()
            else if (index === 5) { if (insp.isOff) switchOn.open(); else kit.agentDisable(id) }
        }
    }
    // A purpose of your own.
    MacSheet {
        id: newPurpose
        width: 320
        function add() {
            if (!insp.agent || purposeName.text.trim().length === 0) return
            tab.setPurpose(insp.agent.id, purposeName.text.trim())
            close()
        }
        onOpened: purposeName.forceActiveFocus()
        Column {
            width: 280
            spacing: 12
            MacText { width: parent.width; role: "headline"; wrapMode: Text.Wrap; text: qsTr("New purpose for “%1”").arg(insp.agent ? insp.agent.name : "") }
            MacText {
                width: parent.width
                role: "callout"
                secondary: true
                wrapMode: Text.Wrap
                text: qsTr("What this agent does for the business, in a word or two. Sort by Purpose shows your agents under these names.")
            }
            MacTextField {
                id: purposeName
                width: parent.width
                placeholderText: qsTr("Marketing, Sales, Finance…")
                input.maximumLength: 40
                onAccepted: newPurpose.add()
                onEscapePressed: newPurpose.close()
            }
            Row {
                anchors.right: parent.right
                spacing: 8
                MacButton { text: qsTr("Cancel"); onClicked: newPurpose.close() }
                MacButton { kind: "primary"; enabled: purposeName.text.trim().length > 0; text: qsTr("Add"); onClicked: newPurpose.add() }
            }
        }
    }
    // Switching it on here may mean it runs on two computers: say so first.
    MacSheet {
        id: switchOn
        width: 320
        Column {
            width: 280
            spacing: 12
            MacText { width: parent.width; role: "headline"; wrapMode: Text.Wrap; text: (Mac.windows ? Mac.pc(qsTr("Switch on “%1” on this Mac?")) : (Qt.platform.os === "osx") ? qsTr("Switch on “%1” on this Mac?") : qsTr("Switch on “%1” on this computer?")).arg(insp.agent ? insp.agent.name : "") }
            MacText {
                width: parent.width
                role: "callout"
                secondary: true
                wrapMode: Text.Wrap
                text: qsTr("This runs it on this computer. If it also runs on another computer, switch it off there first: anything that sends must run on one machine.")
            }
            Row {
                anchors.right: parent.right
                spacing: 8
                MacButton { text: qsTr("Cancel"); onClicked: switchOn.close() }
                MacButton { kind: "primary"; text: qsTr("Switch On"); onClicked: { kit.agentEnable(insp.agent.id); switchOn.close() } }
            }
        }
    }
    Rectangle { id: headRule; y: header.y + header.height + 14; width: parent.width; height: 1; color: theme.separator }

    // ------------------------------------------------------------ body
    Flickable {
        id: flick
        anchors.top: headRule.bottom
        anchors.bottom: askBar.top
        width: parent.width
        contentWidth: width
        contentHeight: body.implicitHeight + 32
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        // The suggestion picked with the arrows: in view.
        Connections {
            target: tab
            function onSelectedSuggestionChanged() {
                const i = insp.suggestions.findIndex(function (s) { return s.id === tab.selectedSuggestion })
                const item = i >= 0 ? blocks.itemAt(i) : null
                if (!item) return
                const top = body.y + blockColumn.y + item.y, bottom = top + item.height
                if (top < flick.contentY) flick.contentY = Math.max(0, top - 12)
                else if (bottom > flick.contentY + flick.height) flick.contentY = bottom - flick.height + 12
            }
        }

        Column {
            id: body
            x: 16
            y: 16
            width: flick.width - 32
            spacing: 14

            // Its questions and notes, then its improvements.
            Column {
                id: blockColumn
                visible: insp.suggestions.length > 0
                width: parent.width
                spacing: 10
                Repeater {
                    id: blocks
                    model: insp.suggestions
                    delegate: MacSuggestionBlock {
                        width: blockColumn.width
                        primaryAnswer: modelData.id === insp.firstQuestion
                    }
                }
            }

            // Last Report | Conversation, and Open Full Report.
            Item {
                visible: insp.chat.length > 0 || (insp.agent && insp.agent.report)
                width: parent.width
                height: Mac.size.segmented
                MacSegmentedControl {
                    visible: insp.chat.length > 0 && insp.reportBody.length > 0
                    model: [qsTr("Last Report"), qsTr("Conversation")]
                    currentIndex: insp.showChat ? 1 : 0
                    onActivated: (index) => insp.showing = index === 1 ? "chat" : "report"
                }
                // Only one of the two to show: its name, where the control would be. With no
                // chat it is the report's place, even when the report is empty (its empty state).
                MacText {
                    visible: !(insp.chat.length > 0 && insp.reportBody.length > 0)
                    anchors.verticalCenter: parent.verticalCenter
                    role: "sectionLabel"
                    text: insp.chat.length > 0 || insp.asking ? qsTr("Conversation") : qsTr("Last report")
                }
                MacButton {
                    visible: !!(insp.agent && insp.agent.report)
                    anchors.right: parent.right
                    anchors.rightMargin: -8
                    anchors.verticalCenter: parent.verticalCenter
                    kind: "link"
                    text: qsTr("Open Full Report")
                    onClicked: tab.openReport(insp.agent.id)
                }
            }

            // The report, as text with its bullets.
            Column {
                visible: !insp.showChat
                width: parent.width
                spacing: 2
                Repeater {
                    model: insp.reportBody.split("\n").filter(function (l) { return l.trim().length > 0 })
                    delegate: Item {
                        required property var modelData
                        readonly property bool bullet: /^\s*[-*•]\s+/.test(modelData)
                        width: parent.width
                        height: line.implicitHeight + (bullet ? 2 : 4)
                        Rectangle { visible: parent.bullet; x: 6; y: 8; width: 4; height: 4; radius: 2; color: theme.text3 }
                        MacText {
                            id: line
                            x: parent.bullet ? 18 : 0
                            width: parent.width - x
                            lineHeight: 19
                            wrapMode: Text.Wrap
                            text: parent.modelData.replace(/^\s*[-*•]\s+/, "").replace(/^#+\s*/, "").replace(/\*\*/g, "")
                        }
                    }
                }
            }
            // Or the conversation.
            Column {
                visible: insp.showChat && (insp.chat.length > 0 || insp.asking)
                width: parent.width
                spacing: 8
                Repeater {
                    model: insp.showChat ? insp.chat : []
                    delegate: Column {
                        required property var modelData
                        width: parent.width
                        MacText {
                            role: "calloutMedium"
                            secondary: true
                            text: modelData.who === "you" ? (tab.you || qsTr("You")) : (insp.agent ? insp.agent.name : "")
                        }
                        MacText {
                            width: parent.width
                            lineHeight: 19
                            wrapMode: Text.Wrap
                            color: modelData.failed ? theme.dangerText : theme.text
                            text: modelData.text
                        }
                    }
                }
                Row {
                    visible: insp.asking
                    spacing: 6
                    MacSpinner { anchors.verticalCenter: parent.verticalCenter; size: 12 }
                    MacText { role: "callout"; secondary: true; text: qsTr("%1 is thinking…").arg(insp.agent ? insp.agent.name : "") }
                }
            }
            // Nothing to read yet.
            Item {
                visible: insp.showChat && insp.chat.length === 0 && !insp.asking
                width: parent.width
                height: 200
                Column {
                    anchors.centerIn: parent
                    spacing: 14
                    MacEmptyState {
                        anchors.horizontalCenter: parent.horizontalCenter
                        icon: "doc"
                        title: insp.agent && insp.agent.lastMs > 0 ? qsTr("No report from the last run") : qsTr("No report yet")
                        text: !insp.agent ? ""
                            : insp.agent.state === "failed" ? qsTr("The last run failed.")
                            : insp.agent.lastMs > 0 ? tab.summaryOf(insp.agent, true)
                            : insp.agent.nextMs > 0 ? qsTr("%1 first runs %2.").arg(insp.agent.name).arg(macAgents.nextWords(insp.agent.nextMs))
                            : qsTr("It hasn't run yet.")
                    }
                    MacButton {
                        visible: !!insp.agent && insp.agent.lastMs <= 0 && !insp.isOff
                        anchors.horizontalCenter: parent.horizontalCenter
                        icon: "play"
                        text: qsTr("Run Now")
                        onClicked: kit.agentRun(insp.agent.id)
                    }
                }
            }

            // Works with: each service the agent's job may use, its mark and its name, and
            // under the name whether its last run used it, or that it isn't connected (a
            // click on that one opens Settings › Connections).
            Column {
                objectName: "worksWith"
                visible: !!insp.agent && (insp.agent.tools || []).length > 0
                width: parent.width
                spacing: 8
                MacText { role: "sectionLabel"; text: qsTr("Works with") }
                Flow {
                    width: parent.width
                    spacing: 8
                    Repeater {
                        model: insp.agent ? (insp.agent.tools || []) : []
                        delegate: Rectangle {
                            id: chip
                            required property var modelData
                            readonly property bool off: macAgents.toolState(modelData.id) === "off"
                            objectName: "worksWith-" + modelData.id
                            width: Math.min(chipRow.implicitWidth + 20, parent.width)
                            height: 40
                            radius: Mac.radius.button
                            color: chipHover.hovered && chip.off ? theme.fillHover : theme.fillSubtle
                            Row {
                                id: chipRow
                                x: 8
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 8
                                BrandTile {
                                    anchors.verticalCenter: parent.verticalCenter
                                    size: 24
                                    brand: chip.modelData.id
                                    label: chip.modelData.name
                                    dimmed: chip.off
                                }
                                Column {
                                    anchors.verticalCenter: parent.verticalCenter
                                    MacText {
                                        width: Math.min(implicitWidth, chip.parent.width - 60)
                                        role: "calloutMedium"
                                        text: chip.modelData.name
                                        elide: Text.ElideMiddle
                                    }
                                    MacText {
                                        role: "caption"
                                        color: chip.off ? theme.warning : theme.text3
                                        text: chip.off ? qsTr("Not connected") : chip.modelData.used ? qsTr("Used in the last run") : qsTr("May use it")
                                    }
                                }
                            }
                            HoverHandler { id: chipHover }
                            TapHandler { enabled: chip.off; onTapped: macAgents.openConnections() }
                            Accessible.role: chip.off ? Accessible.Button : Accessible.StaticText
                            Accessible.name: chip.modelData.name + ", " + (chip.off ? qsTr("Not connected") : chip.modelData.used ? qsTr("Used in the last run") : qsTr("May use it"))
                            Accessible.onPressAction: if (chip.off) macAgents.openConnections()
                        }
                    }
                }
            }

            // Details: the schedule in words, the script, where it runs.
            Column {
                width: parent.width
                spacing: 8
                MacText { role: "sectionLabel"; text: qsTr("Details") }
                Repeater {
                    model: insp.agent ? [
                        [qsTr("Schedule"), macAgents.scheduleWords(insp.agent.schedule), false],
                        [qsTr("Script"), macAgents.shortPath(insp.agent.script), true],
                        [qsTr("Runs on"), Mac.windows ? Mac.pc(insp.isOff ? qsTr("Off on this Mac") : qsTr("This Mac")) : insp.isOff ? ((Qt.platform.os === "osx") ? qsTr("Off on this Mac") : qsTr("Off on this computer")) : ((Qt.platform.os === "osx") ? qsTr("This Mac") : qsTr("This computer")), false]
                    ].filter(function (r) { return r[1].length > 0 }) : []
                    delegate: Item {
                        required property var modelData
                        width: parent.width
                        height: 18
                        MacText { width: 76; role: "callout"; secondary: true; text: modelData[0] }
                        Text {
                            x: 88
                            width: parent.width - 88
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData[1]
                            color: theme.text
                            font: modelData[2] ? Mac.font.codeSmall : Mac.font.callout
                            elide: modelData[2] ? Text.ElideMiddle : Text.ElideRight
                        }
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------ ask
    Rectangle {
        id: askBar
        anchors.bottom: parent.bottom
        width: parent.width
        height: 56
        color: "transparent"
        Rectangle { width: parent.width; height: 1; color: theme.separator }
        MacTextField {
            id: field
            x: 16
            y: 13
            width: parent.width - 32
            height: 30
            readOnly: insp.asking
            placeholderText: insp.asking ? qsTr("%1 is thinking…").arg(insp.agent ? insp.agent.name : "")
                                         : qsTr("Ask or tell %1…").arg(insp.agent ? insp.agent.name : "")
            onAccepted: insp.send()
            onEscapePressed: insp.leaveAsk()
        }
        MacIconButton {
            anchors.right: field.right
            anchors.rightMargin: 3
            anchors.verticalCenter: field.verticalCenter
            small: true
            icon: "up"
            enabled: !insp.asking && field.text.trim().length > 0
            toolTip: qsTr("Send")
            onClicked: insp.send()
        }
    }
}
