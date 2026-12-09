import QtQuick
import ".."
import "../mac"

// Agents › List on a Mac, Plain look: the agent sessions (each opens as a chat,
// Jarvis itself in its terminal) and the background jobs (jarvis-jobs), as
// list rows like Work's (SPEC 4.8). Sessions are 36 pt rows with a quiet Open
// on hover; jobs are two-line rows with a status dot, when it ran and what it
// found, and Read Report on hover. Made by MacAgents.qml; `tab` is the
// Agents tab. Tab reaches every button; a hidden one shows when it has focus.
Item {
    id: list
    implicitHeight: content.implicitHeight

    Component.onCompleted: { kit.loadAgents(); kit.refresh() }
    Timer { interval: 10000; running: list.visible; repeat: true; onTriggered: kit.loadAgents() }

    // "Done Wed 2 Dec, 07:10"
    function jobWhen(job) {
        void translator.language
        const at = new Date(job.finished || job.started).toLocaleString(Qt.locale(translator.language), "ddd d MMM, HH:mm")
        return (job.status === "running" ? qsTr("Running since %1") : job.status === "done" ? qsTr("Done %1") : qsTr("Stopped %1")).arg(at)
    }
    function readJob(job) { if (job.hasReport) tab.readRequested(job.task, kit.jobReport(job.id), kit.jobReportPath(job.id)) }

    Column {
        id: content
        width: parent.width
        spacing: 0

        // ------------------------------------------------------ Sessions
        ListSection {
            width: parent.width
            title: qsTr("Sessions")
            count: kit.agents.length + 1
            hint: qsTr("Each one opens as a chat.")

            SessionRow {
                id: jarvisRow
                width: parent.width
                first: true
                title: qsTr("Jarvis")
                meta: qsTr("The main session")
                jarvis: true
                onOpen: kit.openJarvisTerminal()
            }
            Repeater {
                id: sessions
                model: kit.agents
                delegate: SessionRow {
                    required property var modelData
                    required property int index
                    width: parent.width
                    previousHovered: index === 0 ? jarvisRow.hovered : sessions.itemAt(index - 1) !== null && sessions.itemAt(index - 1).hovered
                    title: modelData.title
                    meta: modelData.seeded ? macAgents.shortPath(modelData.repo) : qsTr("%1 · no session yet").arg(macAgents.shortPath(modelData.repo))
                    onOpen: kit.agentChat("session", modelData.name)
                }
            }
        }

        Item { width: 1; height: 32 }

        // ------------------------------------------------------ Jobs
        ListSection {
            width: parent.width
            title: qsTr("Jobs")
            count: kit.jobs.length
            hint: qsTr("Work Jarvis does in the background, newest first.")

            MacText {
                visible: kit.jobs.length === 0
                width: parent.width
                height: Mac.size.row
                verticalAlignment: Text.AlignVCenter
                secondary: true
                text: qsTr("No jobs yet.")
            }
            Repeater {
                id: jobs
                model: kit.jobs
                delegate: ListRow {
                    id: job
                    required property var modelData
                    required property int index
                    width: parent.width
                    first: index === 0
                    previousHovered: index > 0 && jobs.itemAt(index - 1) !== null && jobs.itemAt(index - 1).hovered
                    clickable: modelData.hasReport
                    onClicked: list.readJob(modelData)
                    title: modelData.task
                    meta: [list.jobWhen(modelData), modelData.spoken].filter(function (x) { return !!x }).join(" · ")
                    Accessible.role: modelData.hasReport ? Accessible.Button : Accessible.ListItem
                    Accessible.name: modelData.task + ", " + meta
                    Accessible.description: modelData.hasReport ? qsTr("Read Report") : ""
                    Accessible.onPressAction: list.readJob(modelData)
                    lead: [ MacStatusDot {
                        anchors.centerIn: parent
                        status: job.modelData.status === "running" ? "working" : job.modelData.status === "done" ? "done" : "failed"
                    } ]
                    trailing: [
                        MacButton {
                            visible: job.modelData.hasReport
                            opacity: job.hovered || activeFocus ? 1 : 0
                            anchors.verticalCenter: parent.verticalCenter
                            kind: "quiet"
                            size: "small"
                            icon: "doc"
                            text: qsTr("Read Report")
                            onClicked: list.readJob(job.modelData)
                        }
                    ]
                }
            }
        }
    }

    // A one-line session row (36 pt): the mark, the name and its folder in
    // text2, and Open (quiet) on hover.
    component SessionRow: Item {
        id: row
        property string title
        property string meta
        property bool jarvis: false
        property bool first: false
        property bool previousHovered: false
        readonly property bool hovered: hover.hovered
        signal open()

        height: Mac.size.row
        Accessible.role: Accessible.Button
        Accessible.name: row.title + ", " + row.meta
        Accessible.description: qsTr("Open")
        Accessible.onPressAction: row.open()

        Rectangle {
            anchors.fill: parent
            anchors.leftMargin: -12
            anchors.rightMargin: -12
            radius: Mac.radius.row
            color: theme.fillHover
            visible: row.hovered
        }
        Rectangle {
            visible: !row.first && !row.hovered && !row.previousHovered
            x: 34
            width: parent.width - 34
            height: 1
            color: theme.separator
        }
        Item {
            width: 24
            height: 24
            anchors.verticalCenter: parent.verticalCenter
            JarvisMark { visible: row.jarvis; anchors.centerIn: parent; size: 18 }
            IconGlyph { visible: !row.jarvis; anchors.centerIn: parent; name: "bot"; size: 16; color: theme.text2 }
        }
        Row {
            x: 34
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 34 - openButton.width - 16
            spacing: 8
            MacText {
                id: name
                anchors.baseline: path.baseline
                width: Math.min(implicitWidth, parent.width * 0.6)
                text: row.title
                elide: Text.ElideRight
            }
            MacText {
                id: path
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - name.width - parent.spacing
                role: "callout"
                secondary: true
                text: row.meta
                elide: Text.ElideMiddle
            }
        }
        MacButton {
            id: openButton
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            opacity: row.hovered || activeFocus ? 1 : 0
            kind: "quiet"
            size: "small"
            icon: row.jarvis ? "terminal" : "compose"
            text: qsTr("Open")
            onClicked: row.open()
        }
        HoverHandler { id: hover }
    }
}
