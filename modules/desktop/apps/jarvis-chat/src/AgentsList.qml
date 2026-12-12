import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Agent sessions and background jobs. Agents are Claude Code sessions of
// their own (jarvis-agent open): each opens as a chat here, or comes forward
// in its terminal when it is open in one. Jobs are the folders jarvis-jobs lists.
// It is the Agents tab's List, and the whole tab without the kit's jarvis-agents.
KitPage {
    id: page
    // A line above the list (why the map isn't there), or nothing.
    property string note: ""
    title: qsTr("Agents and jobs")
    subtitle: qsTr("Each agent is a Claude Code session of its own. Open one to talk to it here in a chat; Jarvis itself opens in its terminal.")
    canRefresh: true
    onRefreshRequested: { kit.loadAgents(); kit.refresh() }
    Component.onCompleted: { kit.loadAgents(); kit.refresh() }

    signal readRequested(string title, string markdown, string path)

    Text {
        Layout.fillWidth: true
        visible: page.note.length > 0
        text: page.note
        color: theme.foreground
        font.family: theme.font || Qt.application.font.family; font.pixelSize: 12
        wrapMode: Text.Wrap
    }

    SectionTitle { text: qsTr("Sessions") }
    GridLayout {
        Layout.fillWidth: true
        columns: page.width > 760 ? 2 : 1
        rowSpacing: 8
        columnSpacing: 8
        Card {
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                JarvisMark { size: 22 }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text { text: qsTr("Jarvis"); color: theme.strong; font.family: theme.font || Qt.application.font.family; font.pixelSize: 13; font.weight: Font.DemiBold }
                    Text {
                        Layout.fillWidth: true
                        text: qsTr("The main session")
                        color: theme.muted
                        font.family: theme.font || Qt.application.font.family; font.pixelSize: 11
                        wrapMode: Text.Wrap
                    }
                }
                ActionButton { primary: false; small: true; icon: "terminal"; text: qsTr("Open"); onClicked: kit.openJarvisTerminal() }
            }
        }
        Repeater {
            model: kit.agents
            delegate: Card {
                id: agent
                required property var modelData
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    IconGlyph { name: "bot"; size: 18; color: theme.muted }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Text {
                            Layout.fillWidth: true
                            text: agent.modelData.title
                            color: theme.strong
                            font.family: theme.font || Qt.application.font.family; font.pixelSize: 13
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            text: agent.modelData.seeded ? agent.modelData.repo : qsTr("%1 · no session yet").arg(agent.modelData.repo)
                            color: theme.muted
                            font.family: theme.font || Qt.application.font.family; font.pixelSize: 11
                            elide: Text.ElideMiddle
                        }
                    }
                    ActionButton {
                        primary: false; small: true; icon: "chat"; text: qsTr("Open")
                        onClicked: kit.agentChat("session", agent.modelData.name)
                    }
                }
            }
        }

    }

    SectionTitle { text: qsTr("Jobs") }
    Text {
        Layout.fillWidth: true
        text: qsTr("Work Jarvis does in the background (“go and look into…”), newest first.")
        color: theme.muted
        font.family: theme.font || Qt.application.font.family; font.pixelSize: 12
        wrapMode: Text.Wrap
    }
    Text {
        visible: kit.jobs.length === 0
        text: qsTr("No jobs yet.")
        color: theme.muted
        font.family: theme.font || Qt.application.font.family; font.pixelSize: 13
    }
    Repeater {
        model: kit.jobs
        delegate: Card {
            id: job
            required property var modelData
            readonly property bool running: modelData.status === "running"
            clickable: modelData.hasReport
            onClicked: page.readRequested(modelData.task, kit.jobReport(modelData.id), kit.jobReportPath(modelData.id))
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                IconGlyph {
                    Layout.alignment: Qt.AlignTop
                    name: job.running ? "clock" : job.modelData.status === "done" ? "check" : "alert"
                    color: job.running ? theme.accent : job.modelData.status === "done" ? theme.muted : theme.danger
                    size: 16
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3
                    Text {
                        Layout.fillWidth: true
                        text: job.modelData.task
                        color: theme.strong
                        font.family: theme.font || Qt.application.font.family; font.pixelSize: 13
                        wrapMode: Text.Wrap
                        maximumLineCount: 3
                        elide: Text.ElideRight
                    }
                    Text {
                        Layout.fillWidth: true
                        visible: job.modelData.spoken.length > 0
                        text: job.modelData.spoken
                        color: theme.foreground
                        font.family: theme.font || Qt.application.font.family; font.pixelSize: 12
                        wrapMode: Text.Wrap
                    }
                    Text {
                        Layout.fillWidth: true
                        text: (job.running ? qsTr("Running since %1") : job.modelData.status === "done" ? qsTr("Done %1") : qsTr("Stopped %1"))
                              .arg(new Date(job.modelData.finished || job.modelData.started).toLocaleString(Qt.locale(translator.language), "ddd d MMM, HH:mm"))
                              + (job.modelData.hasReport ? "  ·  " + qsTr("Click to read the report") : "")
                        color: theme.muted
                        font.family: theme.font || Qt.application.font.family; font.pixelSize: 11
                    }
                }
            }
        }
    }

    Timer { interval: 10000; running: page.visible; repeat: true; onTriggered: kit.loadAgents() }
}
