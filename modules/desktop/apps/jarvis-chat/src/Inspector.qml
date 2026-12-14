import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// The context panel on the right: the details of whatever was opened from
// the timeline, a notification, a toast, the start screen or a view (an
// agent run's report, a brief, a night report), next to the list it came
// from, so ↑/↓ in the timeline can walk through them. Esc closes it.
Rectangle {
    id: root
    objectName: "inspector"
    property bool opened: false
    property var entry: ({})
    property string title
    property string markdown
    property string filePath       // a file to open or attach, when there is one
    property string url            // a page to open, when there is one
    property string jobId          // an agent run's id, for Restart
    property string prUrl          // the pull request a run opened, when its report names one
    property bool floating: false  // over the content (narrow windows) rather than beside it
    readonly property real fullWidth: floating ? Math.min(theme.sp(440), parent ? parent.width - theme.sp(40) : 440)
                                               : Math.min(theme.sp(440), parent ? parent.width * 0.55 : 440)
    signal askRequested(string title, string filePath)

    // A run that ended badly (failed or stopped) can start again.
    readonly property bool canRestart: jobId.length > 0 && kit.available
                                       && ["bad", "info"].indexOf((entry || {}).status) >= 0
    readonly property bool restarted: jobId.length > 0 && kit.retried.indexOf(jobId) >= 0
    readonly property bool canReview: !!(entry || {}).id && (entry || {}).kind !== "chat"
    readonly property bool reviewed: canReview && activity.reviewed.indexOf(entry.id) >= 0
    function restart() { if (canRestart && !restarted) kit.retryJob(jobId) }
    function toggleReviewed() { if (canReview) activity.setReviewed(entry.id, !reviewed) }

    readonly property string kicker: {
        const e = root.entry || {}
        switch (e.kind) {
        case "run": return e.status === "running" ? qsTr("Running") : e.status === "bad" ? qsTr("Run failed")
                         : e.status === "good" ? qsTr("Run complete") : qsTr("Run stopped")
        case "merged": return qsTr("PR merged")
        case "review": return qsTr("Review")
        case "conflict": return qsTr("Conflict")
        case "alert": return qsTr("Alert")
        case "brief": return qsTr("Brief")
        case "night": return qsTr("Night report")
        }
        return ""
    }
    readonly property color tone: {
        const s = (root.entry || {}).status
        return s === "running" ? theme.accent : s === "good" ? theme.good : s === "bad" ? theme.danger
             : s === "warn" ? theme.warn : theme.subtle
    }

    // An entry from the timeline (or anything shaped like one).
    function show(e) {
        const action = e.action || {}
        entry = e
        url = action.type === "url" ? action.target : ""
        filePath = ""
        jobId = action.type === "job" ? action.target : ""
        prUrl = jobId.length > 0 && kit.available ? kit.jobPrUrl(jobId) : ""
        if (action.type === "job") {
            const report = activity.jobReport(action.target)
            filePath = activity.jobReportPath(action.target)
            title = e.title || qsTr("Agent run")
            markdown = report.length > 0 ? report
                     : (e.task ? "**" + qsTr("Task") + "**\n\n" + e.task + "\n\n" : "")
                       + (e.detail ? "**" + qsTr("Outcome") + "**\n\n" + e.detail : qsTr("No report for this run."))
        } else if (action.type === "file") {
            filePath = action.target
            title = e.title || action.target.split("/").pop().replace(/\.md$/, "")
            markdown = kit.readFile(action.target) || qsTr("Nothing in this file yet.")
        } else {
            title = e.title || ""
            markdown = e.detail || ""
        }
        opened = true
        flick.contentY = 0
    }
    // Plain text with a title (a view's "read" button).
    function showText(t, text, path) {
        entry = ({})
        url = ""
        filePath = path || ""
        jobId = ""
        prUrl = ""
        title = t
        markdown = text.length > 0 ? text : qsTr("Nothing in this file yet.")
        opened = true
        flick.contentY = 0
    }
    function close() { opened = false }

    width: opened ? fullWidth : 0
    z: floating ? 5 : 0
    visible: width > 0
    clip: true
    color: theme.background
    Behavior on width { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

    Rectangle { width: 1; height: parent.height; color: theme.border }

    ColumnLayout {
        x: 1
        width: Math.max(0, root.fullWidth - 1)
        height: parent.height
        spacing: 0

        // Header: what it is, its title, and what you can do with it.
        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: theme.sp(16)
            Layout.bottomMargin: theme.sp(12)
            spacing: theme.sp(6)
            RowLayout {
                Layout.fillWidth: true
                spacing: theme.sp(6)
                Rectangle { visible: root.kicker.length > 0; width: 6; height: 6; radius: 3; color: root.tone }
                Text {
                    Layout.fillWidth: true
                    text: root.kicker.length > 0 ? root.kicker + ((root.entry || {}).meta ? " · " + root.entry.meta : "")
                                                 : qsTr("Details")
                    color: theme.muted
                    font.pixelSize: theme.textXs
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Text {
                    visible: !!(root.entry || {}).time
                    text: (root.entry || {}).time ? new Date(root.entry.time).toLocaleString(Qt.locale(translator.language), "ddd d MMM, HH:mm") : ""
                    color: theme.subtle
                    font.pixelSize: theme.textXs
                    font.features: { "tnum": 1 }
                }
                IconButton { icon: "x"; tip: qsTr("Close (Esc)"); onClicked: root.close() }
            }
            Text {
                Layout.fillWidth: true
                text: root.title
                color: theme.strong
                font.pixelSize: theme.textLg
                font.weight: Font.DemiBold
                wrapMode: Text.Wrap
                maximumLineCount: 3
                elide: Text.ElideRight
            }
            Flow {
                Layout.fillWidth: true
                Layout.topMargin: theme.sp(4)
                spacing: theme.sp(6)
                // The likeliest next step is the filled button: restart a
                // failed run, else open the PR it made, else ask about it.
                ActionButton {
                    visible: root.canRestart
                    small: true
                    primary: !root.restarted
                    enabled: !root.restarted
                    icon: root.restarted ? "check" : "refresh"
                    text: root.restarted ? qsTr("Restarted") : qsTr("Restart run")
                    onClicked: root.restart()
                }
                ActionButton {
                    visible: root.prUrl.length > 0
                    small: true
                    primary: !root.canRestart
                    icon: "git"
                    text: qsTr("Open PR")
                    onClicked: Qt.openUrlExternally(root.prUrl)
                }
                ActionButton {
                    small: true
                    primary: !root.canRestart && root.prUrl.length === 0
                    icon: "chat"
                    text: qsTr("Ask Jarvis about this")
                    onClicked: root.askRequested(root.title, root.filePath)
                }
                ActionButton {
                    visible: root.canReview
                    small: true; primary: false
                    icon: "check"
                    text: root.reviewed ? qsTr("Reviewed") : qsTr("Mark reviewed")
                    onClicked: root.toggleReviewed()
                }
                ActionButton {
                    visible: root.url.length > 0
                    small: true; primary: false; icon: "right"
                    text: qsTr("Open in browser")
                    onClicked: Qt.openUrlExternally(root.url)
                }
                ActionButton {
                    visible: root.filePath.length > 0
                    small: true; primary: false; icon: "file"
                    text: qsTr("Open file")
                    onClicked: Qt.openUrlExternally("file://" + root.filePath)
                }
                ActionButton {
                    small: true; primary: false; icon: "copy"
                    text: qsTr("Copy")
                    onClicked: backend.copyText(root.markdown)
                }
            }
        }
        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: theme.border }

        Flickable {
            id: flick
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentHeight: body.implicitHeight + theme.sp(32)
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            ScrollBar.vertical: QuietScrollBar {}
            ReplyContent {
                id: body
                x: theme.sp(16)
                y: theme.sp(12)
                width: flick.width - theme.sp(32)
                markdown: root.markdown
            }
        }
    }
}
