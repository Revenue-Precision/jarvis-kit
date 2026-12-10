import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// "Since you were last here": the tally of what the agents and Jarvis did
// while you were away (done, failed, merged, needs a look), what's running
// now, and the few entries worth opening, failures first. "Got it" starts
// the recap over. One row per project ("The Hub · 2 done · 1 failed") with
// its loudest entry under it: a single entry opens in the inspector, a
// project with several opens the timeline searched for that project.
Rectangle {
    id: root
    signal entryChosen(var entry)
    signal allRequested()
    signal projectChosen(string project)
    signal forYouRequested()

    readonly property var recap: activity.recap
    readonly property var running: recap.running || []
    readonly property var items: recap.items || []
    readonly property var rows: recap.rows || []
    readonly property bool hasNews: (recap.total || 0) > 0 || running.length > 0 || (kit.hasHuman && kit.humanOpen > 0)

    function ago(ms) {
        const minutes = Math.round((Date.now() - ms) / 60000)
        if (minutes < 60) return qsTr("%1 min ago").arg(Math.max(1, minutes))
        if (minutes < 24 * 60) return qsTr("%1 h ago").arg(Math.round(minutes / 60))
        return new Date(ms).toLocaleString(Qt.locale(translator.language), "ddd HH:mm")
    }
    // "2 done · 1 failed · 1 running" for a project's row.
    function tally(r) {
        const parts = []
        if (r.running) parts.push(qsTr("%1 running").arg(r.running))
        if (r.failed) parts.push(qsTr("%1 failed").arg(r.failed))
        if (r.attention) parts.push(qsTr("%1 need a look").arg(r.attention))
        if (r.done) parts.push(qsTr("%1 done").arg(r.done))
        if (r.merged) parts.push(qsTr("%1 merged").arg(r.merged))
        return parts.join(" · ")
    }
    function choose(r) {
        if (r.count > 1 && r.project.length > 0) root.projectChosen(r.project)
        else root.entryChosen(r.entry)
    }
    function toneFor(status) {
        return status === "running" ? theme.accent : status === "good" ? theme.good : status === "bad" ? theme.danger
             : status === "warn" ? theme.warn : theme.subtle
    }

    Layout.fillWidth: true
    implicitHeight: column.implicitHeight + theme.sp(24)
    radius: theme.radiusLg
    color: theme.surface
    border.color: theme.border

    ColumnLayout {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: theme.sp(12)
        anchors.leftMargin: theme.sp(16)
        anchors.rightMargin: theme.sp(12)
        spacing: theme.sp(8)

        RowLayout {
            Layout.fillWidth: true
            spacing: theme.sp(8)
            Text {
                text: qsTr("Since you were last here")
                color: theme.strong
                font.pixelSize: theme.textBase
                font.weight: Font.DemiBold
            }
            Text {
                Layout.fillWidth: true
                text: root.recap.since ? root.ago(root.recap.since) : ""
                color: theme.subtle
                font.pixelSize: theme.textSm
                elide: Text.ElideRight
            }
            ActionButton { small: true; primary: false; text: qsTr("Timeline"); onClicked: root.allRequested() }
            ActionButton { small: true; primary: false; text: qsTr("Got it"); onClicked: activity.dismissRecap() }
        }

        // The tally, as quiet stats.
        Flow {
            Layout.fillWidth: true
            spacing: theme.sp(16)
            Stat { value: root.running.length; label: qsTr("running"); tone: theme.accent }
            Stat { value: root.recap.done || 0; label: qsTr("done"); tone: theme.good }
            Stat { value: root.recap.failed || 0; label: qsTr("failed"); tone: theme.danger }
            Stat { value: root.recap.merged || 0; label: qsTr("merged"); tone: theme.good }
            Stat { value: root.recap.attention || 0; label: qsTr("need a look"); tone: theme.warn }
            // What's waiting on you (For you), whatever its age: a way straight there.
            Rectangle {
                visible: kit.hasHuman && kit.humanOpen > 0
                implicitWidth: forYouRow.implicitWidth + theme.sp(12)
                implicitHeight: forYouRow.implicitHeight + theme.sp(4)
                radius: theme.radiusSm + 2
                color: forYouHover.hovered ? theme.accentSoft : "transparent"
                border.color: theme.accentBorder
                Row {
                    id: forYouRow
                    anchors.centerIn: parent
                    spacing: 5
                    IconGlyph { anchors.verticalCenter: parent.verticalCenter; name: "inbox"; size: 12; color: theme.accent }
                    Text {
                        text: kit.humanOpen
                        color: theme.strong
                        font.pixelSize: theme.textMd
                        font.weight: Font.DemiBold
                        font.features: { "tnum": 1 }
                    }
                    Text { text: qsTr("for you"); color: theme.accent; font.pixelSize: theme.textMd }
                }
                HoverHandler { id: forYouHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: root.forYouRequested() }
                ToolTip.visible: forYouHover.hovered
                ToolTip.delay: 400
                ToolTip.text: qsTr("Steps only you can do. Click to see them.")
            }
        }

        Text {
            Layout.fillWidth: true
            visible: (root.recap.total || 0) === 0 && root.running.length === 0
            text: qsTr("All quiet. Nothing new from your agents.")
            color: theme.muted
            font.pixelSize: theme.textMd
        }

        // One row per project, the loudest first.
        Repeater {
            model: root.rows
            Rectangle {
                id: row
                required property var modelData
                readonly property bool grouped: modelData.project.length > 0
                readonly property var entry: modelData.entry || ({})
                Layout.fillWidth: true
                Layout.leftMargin: -theme.sp(8)
                Layout.rightMargin: -theme.sp(4)
                implicitHeight: lines.implicitHeight + theme.sp(12)
                radius: theme.radius
                color: rowHover.hovered ? theme.hover : "transparent"
                Behavior on color { ColorAnimation { duration: 90 } }
                activeFocusOnTab: true
                Keys.onReturnPressed: root.choose(modelData)
                Keys.onSpacePressed: root.choose(modelData)
                FocusRing {}
                ColumnLayout {
                    id: lines
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: theme.sp(8)
                    anchors.rightMargin: theme.sp(8)
                    spacing: theme.sp(2)
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: theme.sp(8)
                        Rectangle { width: 6; height: 6; radius: 3; color: root.toneFor(row.modelData.status) }
                        Text {
                            Layout.fillWidth: !row.grouped
                            Layout.maximumWidth: row.grouped ? theme.sp(200) : -1
                            text: row.grouped ? row.modelData.project : (row.entry.title || "")
                            color: rowHover.hovered ? theme.strong : theme.foreground
                            font.pixelSize: theme.textMd
                            font.weight: row.grouped ? Font.Medium : Font.Normal
                            elide: Text.ElideRight
                        }
                        Text {
                            visible: row.grouped
                            Layout.fillWidth: true
                            text: root.tally(row.modelData)
                            color: theme.muted
                            font.pixelSize: theme.textSm
                            font.features: { "tnum": 1 }
                            elide: Text.ElideRight
                        }
                        Text {
                            text: row.modelData.status === "running" && row.modelData.count === row.modelData.running
                                  ? qsTr("running") : root.ago(row.modelData.time)
                            color: row.modelData.status === "running" ? theme.accent : theme.subtle
                            font.pixelSize: theme.textSm
                            font.features: { "tnum": 1 }
                        }
                        IconGlyph {
                            visible: row.grouped && row.modelData.count > 1
                            name: "right"
                            size: 12
                            color: rowHover.hovered ? theme.muted : theme.subtle
                        }
                    }
                    // The entry that matters most, under its project.
                    Text {
                        visible: row.grouped
                        Layout.fillWidth: true
                        Layout.leftMargin: theme.sp(14)
                        text: row.entry.title || ""
                        color: theme.subtle
                        font.pixelSize: theme.textSm
                        elide: Text.ElideRight
                    }
                }
                HoverHandler { id: rowHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: root.choose(row.modelData) }
            }
        }
    }

    component Stat: Row {
        property int value
        property string label
        property color tone
        visible: value > 0
        spacing: 5
        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 6; height: 6; radius: 3; color: parent.tone }
        Text {
            text: parent.value
            color: theme.strong
            font.pixelSize: theme.textMd
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
        Text { text: parent.label; color: theme.muted; font.pixelSize: theme.textMd }
    }
}
