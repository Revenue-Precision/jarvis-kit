import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// One suggestion: what it is, who it's from and for, and the decision.
// Approve starts a background Jarvis job that makes the smallest change; Skip
// means it isn't suggested again for 30 days; a question has its answers as
// buttons. While one is being applied it says so; if that failed it says why,
// with Try again and Skip. Click it to pick it (A and X act on the picked one)
// and to see exactly what it would change. A question that starts a job, or
// asks a plain yes to a change, shows all of what saying yes does, above its
// answers, without a click. A model writes the title, the detail and the
// answers: plain text, never formatting.
Rectangle {
    id: row
    required property var modelData
    readonly property var s: modelData
    readonly property bool working: tab.busyWith(s)
    readonly property bool failed: !working && s.status === "failed"
    property bool expanded: false
    readonly property bool picked: tab.selectedSuggestion === s.id

    implicitHeight: body.implicitHeight + 16
    radius: tab.hud ? 4 : Math.max(4, tab.radius)
    color: tab.rowColor
    border.color: picked ? tab.accent : failed ? tab.tint(tab.bad, 0.6) : tab.rowLine
    border.width: picked ? 2 : 1

    readonly property color kindColor: s.kind === "note" ? tab.noteColor : s.kind === "question" ? tab.askColor : tab.improveColor

    TapHandler { onTapped: { tab.selectedSuggestion = row.s.id; row.expanded = !row.expanded } }

    ColumnLayout {
        id: body
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 8
        anchors.leftMargin: 10
        spacing: 4

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                Layout.alignment: Qt.AlignTop
                radius: 3
                color: "transparent"
                border.color: row.kindColor
                implicitWidth: kind.implicitWidth + 10
                implicitHeight: kind.implicitHeight + 4
                Text {
                    id: kind
                    anchors.centerIn: parent
                    text: row.s.kind === "note" ? qsTr("Note") : row.s.kind === "question" ? qsTr("Asks you") : qsTr("Improve")
                    font.family: tab.font
                    font.pixelSize: 10
                    font.bold: true
                    color: row.kindColor
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Text {
                    Layout.fillWidth: true
                    text: row.s.title
                    textFormat: Text.PlainText
                    font.family: tab.font
                    font.pixelSize: 13
                    font.bold: true
                    color: tab.strong
                    elide: row.expanded ? Text.ElideNone : Text.ElideRight
                    wrapMode: row.expanded ? Text.Wrap : Text.NoWrap
                }
                Text {
                    Layout.fillWidth: true
                    text: row.s.kind === "note" && row.s.from && row.s.to
                          ? qsTr("%1 → %2").arg(tab.nameOf(row.s.from)).arg(tab.nameOf(row.s.to))
                          : tab.nameOf(row.s.agent)
                    textFormat: Text.PlainText
                    font.family: tab.font
                    font.pixelSize: 11
                    color: tab.ink
                    opacity: 0.6
                    elide: Text.ElideRight
                }
            }

            // Improvements and notes: approve or skip. Questions get their answers below.
            RowLayout {
                Layout.alignment: Qt.AlignTop
                visible: !row.working && !row.failed && row.s.kind !== "question"
                spacing: 2
                AgentButton {
                    small: true
                    bold: true
                    text: qsTr("Approve")
                    tone: tab.accent
                    tip: qsTr("A background Jarvis job makes the smallest change that does this, and reports back")
                    onClicked: kit.suggestionApply(row.s.id)
                }
                AgentButton {
                    small: true
                    text: qsTr("Skip")
                    tone: tab.dim
                    tip: qsTr("Not suggested again for 30 days")
                    onClicked: kit.suggestionSkip(row.s.id)
                }
            }
            RowLayout {
                Layout.alignment: Qt.AlignTop
                visible: row.working
                spacing: 6
                BusyIndicator { running: parent.visible; implicitWidth: 18; implicitHeight: 18 }
                Text { text: qsTr("Working on it…"); font.family: tab.font; font.pixelSize: 11; color: tab.ink; opacity: 0.7 }
            }
        }

        // It was approved, but making the change didn't work: why, and what now.
        Text {
            Layout.fillWidth: true
            visible: row.failed
            text: row.s.error ? qsTr("Didn't work: %1").arg(row.s.error) : qsTr("Didn't work. Try again, or skip it.")
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            font.family: tab.font
            font.pixelSize: 11
            color: tab.bad
        }
        Flow {
            Layout.fillWidth: true
            visible: row.failed
            spacing: 4
            AgentButton {
                small: true
                bold: true
                text: isMac ? qsTr("Try Again") : qsTr("Try again")
                tone: tab.accent
                tip: qsTr("Make the change again")
                onClicked: kit.suggestionApply(row.s.id)
            }
            AgentButton {
                small: true
                text: qsTr("Skip")
                tone: tab.dim
                tip: qsTr("Not suggested again for 30 days")
                onClicked: kit.suggestionSkip(row.s.id)
            }
        }

        // Before a yes, first why it came up. For a job a quick chat proposed,
        // that's what the person said there (jarvis-agents marks such a job;
        // a why that only reads like a chat is shown as a reason, never as
        // their words); otherwise the reason the review or the agent gave.
        Text {
            Layout.fillWidth: true
            Layout.topMargin: 2
            visible: !!row.s.confirm && !!row.s.said
            text: qsTr("You said in a quick chat with %1:").arg(tab.nameOf(row.s.from || row.s.agent))
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            font.family: tab.font
            font.pixelSize: 11
            color: tab.ink
            opacity: 0.75
        }
        Text {
            Layout.fillWidth: true
            visible: !!row.s.confirm && !!row.s.said
            text: qsTr("“%1”").arg(row.s.said || "")
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            maximumLineCount: row.expanded ? 40 : 3
            elide: Text.ElideRight
            font.family: tab.font
            font.pixelSize: 12
            font.italic: !tab.hud
            color: tab.ink
        }
        Text {
            Layout.fillWidth: true
            Layout.topMargin: 2
            visible: !!row.s.confirm && !row.s.said && !!row.s.why
            text: qsTr("Why: %1").arg(row.s.why || "")
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            maximumLineCount: row.expanded ? 40 : 3
            elide: Text.ElideRight
            font.family: tab.font
            font.pixelSize: 11
            color: tab.ink
            opacity: 0.75
        }

        // What saying yes does, all of it (it scrolls when long), before the answers.
        Text {
            Layout.fillWidth: true
            Layout.topMargin: 4
            visible: !!row.s.confirm
            text: row.s.startsJob ? qsTr("Saying yes starts a background job that does exactly this:")
                                  : qsTr("Saying yes makes exactly this change:")
            wrapMode: Text.Wrap
            font.family: tab.font
            font.pixelSize: 11
            font.bold: true
            color: tab.askColor
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(changeText.implicitHeight, 150) + 12
            visible: !!row.s.confirm
            radius: tab.hud ? 3 : Math.max(4, tab.radius)
            color: tab.field
            border.color: tab.rowLine
            Flickable {
                id: changeView
                anchors.fill: parent
                anchors.margins: 6
                clip: true
                contentHeight: changeText.implicitHeight
                interactive: contentHeight > height + 1
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: changeView.interactive ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff }
                Text {
                    id: changeText
                    width: changeView.width - 12
                    text: row.s.change || row.s.detail || row.s.title
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    font.family: tab.font
                    font.pixelSize: 12
                    lineHeight: 1.15
                    color: tab.ink
                }
            }
        }
        Flow {
            Layout.fillWidth: true
            Layout.topMargin: row.s.confirm ? 2 : 0
            visible: !row.working && !row.failed && row.s.kind === "question"
            spacing: 4
            Repeater {
                model: row.s.kind === "question" ? row.s.answers : []
                delegate: AgentButton {
                    required property var modelData
                    small: true
                    // The kit's own yes and no read in your language; what is sent is the answer as given.
                    text: modelData === "Yes, go ahead" ? qsTr("Yes, go ahead") : modelData === "No" ? qsTr("No") : modelData
                    tone: tab.askColor
                    onClicked: kit.suggestionAnswer(row.s.id, modelData)
                }
            }
            AgentButton {
                small: true
                text: qsTr("Skip")
                tone: tab.dim
                onClicked: kit.suggestionSkip(row.s.id)
            }
        }
        // Anything else: what it would do (a question's own text shows; the
        // rest when picked), then why it came up, when picked.
        Text {
            Layout.fillWidth: true
            visible: !row.s.confirm && (row.s.change || "").length > 0 && (row.expanded || row.s.kind === "question")
            text: row.s.change || ""
            wrapMode: Text.Wrap
            maximumLineCount: row.expanded ? 40 : 2
            elide: Text.ElideRight
            font.family: tab.font
            font.pixelSize: 11
            color: tab.ink
            opacity: 0.8
            textFormat: Text.PlainText
        }
        Text {
            Layout.fillWidth: true
            visible: !row.s.confirm && (row.s.why || "").length > 0 && row.expanded
            text: qsTr("Why: %1").arg(row.s.why || "")
            wrapMode: Text.Wrap
            maximumLineCount: 40
            font.family: tab.font
            font.pixelSize: 11
            color: tab.ink
            opacity: 0.65
            textFormat: Text.PlainText
        }
    }
}
