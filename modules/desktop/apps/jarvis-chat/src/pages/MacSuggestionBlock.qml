import QtQuick
import QtQuick.Controls
import ".."
import "../mac"

// One suggestion in the Mac inspector (SPEC 4.7): a question is a surface card
// with a 3 pt orange bar on its leading edge ("End-of-day wrap asks", the
// question, why it came up, the answers); a note is a bordered card with a
// purple dot, Approve and Skip; an improvement the same with the accent dot.
// Working on one says so; one that failed says why, with Try Again and Skip.
// Click it to pick it (A and X act on the picked one) and to see all of it.
// A model writes the title, the reasons and the answers: plain text, never formatting.
Item {
    id: block
    required property var modelData
    readonly property var s: modelData
    // The pane's one primary: the first answer of the first question (not when the pane has its own).
    property bool primaryAnswer: false
    readonly property bool question: s.kind === "question"
    readonly property bool working: tab.busyWith(s)
    readonly property bool failed: !working && s.status === "failed"
    readonly property bool picked: tab.selectedSuggestion === s.id
    property bool expanded: false
    readonly property color mark: s.kind === "note" ? theme.note : question ? theme.warning : theme.accent

    implicitHeight: body.implicitHeight + 24

    function answerText(a) {
        const t = a === "Yes, go ahead" ? qsTr("Yes, go ahead") : a === "No" ? qsTr("No") : a
        const words = String(t).split(" ")
        if (words.length > 6 || translator.language !== "en") return t
        const small = ["a", "an", "and", "as", "at", "but", "by", "for", "in", "of", "on", "or", "the", "to"]
        return words.map(function (w, i) { return i > 0 && small.indexOf(w) >= 0 ? w : w.charAt(0).toUpperCase() + w.slice(1) }).join(" ")
    }

    // the focus ring of the picked one
    Rectangle {
        visible: block.picked
        anchors.fill: parent
        anchors.margins: -3
        radius: Mac.radius.card + 3
        color: "transparent"
        border.width: 3
        border.color: theme.focusRing
    }
    Rectangle {
        id: frame
        anchors.fill: parent
        radius: Mac.radius.card
        color: block.question ? (theme.dark ? "#2A2A2C" : theme.surface) : "transparent"
        border.width: 1
        border.color: block.picked ? theme.accent : block.failed ? Qt.alpha(theme.danger, 0.6) : theme.border
        clip: true
        Rectangle {
            visible: block.question
            width: 3
            height: parent.height
            color: theme.warning
        }
    }
    TapHandler { onTapped: { tab.selectedSuggestion = block.s.id; block.expanded = !block.expanded } }
    Accessible.role: Accessible.Button
    Accessible.name: String(block.s.title || "")
    Accessible.description: String(block.s.why || "")
    Accessible.selected: block.picked
    Accessible.onPressAction: { tab.selectedSuggestion = block.s.id; block.expanded = !block.expanded }

    Column {
        id: body
        x: block.question ? 15 : 12
        y: 12
        width: block.width - x - 12
        spacing: 4

        // who asks, or whom a note is from
        Row {
            spacing: 6
            Rectangle {
                visible: !block.question
                anchors.verticalCenter: parent.verticalCenter
                width: 8; height: 8; radius: 4
                color: block.mark
            }
            MacText {
                role: block.question ? "callout" : "calloutMedium"
                font.weight: block.question ? Font.DemiBold : Font.Medium
                color: block.question ? theme.warningText : theme.text2
                text: block.question ? qsTr("%1 asks").arg(tab.nameOf(block.s.to || block.s.agent))
                    : block.s.kind === "note" ? (block.s.from ? qsTr("Note from %1").arg(tab.nameOf(block.s.from)) : qsTr("Note"))
                    : qsTr("Improvement for %1").arg(tab.nameOf(block.s.to || block.s.agent))
            }
        }
        MacText {
            width: parent.width
            text: block.s.title
            wrapMode: Text.Wrap
            maximumLineCount: block.expanded || block.question ? 8 : 2
            elide: Text.ElideRight
        }

        // Before a yes: what the person said in a quick chat, or why it came up.
        MacText {
            visible: !!block.s.confirm && !!block.s.said
            width: parent.width
            role: "callout"
            secondary: true
            wrapMode: Text.Wrap
            text: qsTr("You said in a quick chat with %1:").arg(tab.nameOf(block.s.from || block.s.agent)) + " " + qsTr("“%1”").arg(block.s.said || "")
            maximumLineCount: block.expanded ? 40 : 3
            elide: Text.ElideRight
        }
        MacText {
            visible: (!!block.s.confirm && !block.s.said && !!block.s.why) || (!block.s.confirm && !!block.s.why && block.expanded)
            width: parent.width
            role: "callout"
            secondary: true
            wrapMode: Text.Wrap
            text: qsTr("Why: %1").arg(block.s.why || "")
            maximumLineCount: block.expanded ? 40 : 3
            elide: Text.ElideRight
        }
        // What it would do: a question shows it; the rest when picked.
        MacText {
            visible: !block.s.confirm && (block.s.change || "").length > 0 && (block.expanded || block.question)
            width: parent.width
            role: "callout"
            secondary: true
            wrapMode: Text.Wrap
            text: block.s.change || ""
            maximumLineCount: block.expanded ? 40 : 3
            elide: Text.ElideRight
        }
        // A yes that starts a job or makes a change: all of what it does, before the answers.
        MacText {
            visible: !!block.s.confirm
            width: parent.width
            topPadding: 4
            role: "callout"
            font.weight: Font.DemiBold
            color: theme.warningText
            wrapMode: Text.Wrap
            text: block.s.startsJob ? qsTr("Saying yes starts a background job that does exactly this:")
                                    : qsTr("Saying yes makes exactly this change:")
        }
        Rectangle {
            visible: !!block.s.confirm
            width: parent.width
            height: Math.min(changeText.implicitHeight, 150) + 16
            radius: Mac.radius.code
            color: theme.codeBackground
            border.width: 1
            border.color: theme.codeBorder
            Flickable {
                anchors.fill: parent
                anchors.margins: 8
                clip: true
                contentHeight: changeText.implicitHeight
                interactive: contentHeight > height + 1
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                MacText {
                    id: changeText
                    width: parent.width
                    role: "callout"
                    wrapMode: Text.Wrap
                    text: block.s.change || block.s.detail || block.s.title
                }
            }
        }

        Item { width: 1; height: 6; visible: !block.working }
        // Answers (a question), or Approve and Skip.
        Flow {
            visible: !block.working && !block.failed
            width: parent.width
            spacing: 8
            Repeater {
                model: block.question ? block.s.answers || [] : []
                delegate: MacButton {
                    required property var modelData
                    required property int index
                    size: "small"
                    kind: block.primaryAnswer && index === 0 ? "primary" : "secondary"
                    text: block.answerText(modelData)
                    onClicked: kit.suggestionAnswer(block.s.id, modelData)
                }
            }
            MacButton {
                visible: !block.question
                size: "small"
                text: qsTr("Approve")
                toolTip: qsTr("A background Jarvis job makes the smallest change that does this, and reports back")
                onClicked: kit.suggestionApply(block.s.id)
            }
            MacButton {
                size: "small"
                kind: "quiet"
                text: qsTr("Skip")
                toolTip: qsTr("Not suggested again for 30 days")
                onClicked: kit.suggestionSkip(block.s.id)
            }
        }
        Row {
            visible: block.working
            spacing: 6
            MacSpinner { anchors.verticalCenter: parent.verticalCenter; size: 12 }
            MacText { role: "callout"; secondary: true; text: qsTr("Working on it…") }
        }
        // Approved, but making the change didn't work: why, and what now.
        MacText {
            visible: block.failed
            width: parent.width
            role: "callout"
            color: theme.dangerText
            wrapMode: Text.Wrap
            text: block.s.error ? qsTr("Didn't work: %1").arg(block.s.error) : qsTr("Didn't work. Try again, or skip it.")
        }
        Row {
            visible: block.failed
            spacing: 8
            MacButton { size: "small"; text: qsTr("Try Again"); onClicked: kit.suggestionApply(block.s.id) }
            MacButton { size: "small"; kind: "quiet"; text: qsTr("Skip"); onClicked: kit.suggestionSkip(block.s.id) }
        }
    }
}
