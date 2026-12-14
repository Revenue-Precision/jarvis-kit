import QtQuick
import "../mac"
import "../pages/AgentText.js" as AgentText

// Settings › Agents: how agents work together (notes and improvements go
// ahead or wait), the Agents tab's look, suggestions, and which agents run on
// this Mac. The same switches as the Agents tab's Suggestions drawer and panel.
Column {
    id: pane
    spacing: 18
    width: parent ? parent.width : Mac.size.settingsForm

    readonly property var agents: kit.agentsView && kit.agentsView.agents ? kit.agentsView.agents : []
    readonly property string you: kit.agentsView && kit.agentsView.you ? kit.agentsView.you : ""
    Component.onCompleted: if (kit.hasAgentsView && !kit.agentsViewLoaded) kit.loadAgentsView()

    function statusOf(agent) {
        return agent.state === "running" ? "working" : agent.state === "ok" ? "done"
             : agent.state === "failed" ? "failed" : agent.state === "off" ? "off" : agent.questions > 0 ? "needs" : "idle"
    }

    KitMissing { visible: !kit.hasAgentsView; what: qsTr("Agents") }

    SettingsGroup {
        visible: kit.hasAgentsView
        title: qsTr("Working together")
        footnote: pane.you.length > 0 ? qsTr("Questions always wait for %1.").arg(pane.you) : qsTr("Questions always wait for you.")
        SettingsSwitchRow {
            title: qsTr("Notes go ahead")
            description: qsTr("Agents pass notes to each other without asking you first.")
            value: !!kit.agentSettings.notesGoAhead
            onToggled: (on) => kit.agentsSetting("notes", on)
        }
        SettingsSwitchRow {
            title: qsTr("Improvements go ahead")
            description: qsTr("Suggested improvements are made without asking you first.")
            value: !!kit.agentSettings.improvementsGoAhead
            onToggled: (on) => kit.agentsSetting("improvements", on)
        }
    }

    SettingsGroup {
        visible: kit.hasAgentsView
        title: qsTr("Suggestions")
        SettingsRow {
            title: qsTr("Review every agent")
            description: qsTr("Reads every agent's script, brief and recent reports, changes nothing, and suggests up to 12 small improvements. A few minutes.")
            MacButton {
                anchors.verticalCenter: parent.verticalCenter
                size: "small"
                enabled: !kit.reviewRunning
                text: kit.reviewRunning ? qsTr("Reviewing…") : qsTr("Get Suggestions")
                onClicked: kit.agentsReview("")
            }
        }
        SettingsRow {
            title: qsTr("Look of the Agents tab")
            description: qsTr("The window's own colours, or the dark HUD.")
            MacSegmentedControl {
                anchors.verticalCenter: parent.verticalCenter
                model: [qsTr("Plain"), qsTr("HUD")]
                currentIndex: kit.agentsTheme === "hud" ? 1 : 0
                onActivated: (i) => { const name = i === 1 ? "hud" : "plain"; if (name !== kit.agentsTheme) kit.setAgentsTheme(name) }
            }
        }
    }

    SettingsGroup {
        visible: kit.hasAgentsView && (pane.agents.length > 0 || !kit.agentsViewLoaded)
        title: Mac.windows ? Mac.pc(qsTr("On this Mac")) : (Qt.platform.os === "osx") ? qsTr("On this Mac") : qsTr("On this computer")
        footnote: qsTr("Switching one on runs it here. If it also runs on another computer, switch it off there first: anything that sends must run on one machine.")
        SettingsRow {
            visible: !kit.agentsViewLoaded
            title: qsTr("Loading…")
            titleColor: theme.text2
        }
        Repeater {
            model: pane.agents
            delegate: SettingsSwitchRow {
                id: agentRow
                required property var modelData
                title: modelData.name
                description: AgentText.scheduleWords(modelData.schedule, translator.language)
                value: modelData.state !== "off"
                onToggled: (on) => on ? kit.agentEnable(modelData.id) : kit.agentDisable(modelData.id)
                status: pane.statusOf(modelData)
            }
        }
    }
}
