import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// The daily get-to-know-you question (jarvis-personal interview), at the top
// of For you: answer it by typing, Skip it, or Not now for today. With voice
// muted this is where it gets answered. When nothing has been asked today it
// shrinks to a quiet "Ask today's question now".
Rectangle {
    id: card
    readonly property var q: kit.question
    readonly property bool waiting: !!q.waiting
    // Shown once the last answer of the day lands, until the view closes.
    property bool thanked: false
    readonly property string intent: kit.answerIntent(answer.text)

    visible: kit.hasInterview && (waiting || thanked || !q.asked)
    Layout.fillWidth: true
    implicitHeight: body.implicitHeight + theme.sp(waiting ? 24 : 14)
    radius: theme.radiusLg
    color: waiting ? theme.accentSoft : "transparent"
    border.color: waiting ? theme.accentBorder : theme.border

    function send() {
        if (kit.answerQuestion(answer.text)) answer.text = ""
    }
    function focusAnswer() { answer.forceActiveFocus() }

    Connections {
        target: kit
        function onQuestionAnswered(reply) {
            if (!kit.question.waiting) card.thanked = true
            else Qt.callLater(card.focusAnswer)
        }
    }
    onWaitingChanged: if (waiting) thanked = false

    ColumnLayout {
        id: body
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: theme.sp(14)
        anchors.rightMargin: theme.sp(14)
        spacing: theme.sp(8)

        // ---- a question is waiting ----
        RowLayout {
            visible: card.waiting
            Layout.fillWidth: true
            spacing: theme.sp(6)
            IconGlyph { name: "chat"; size: 12; color: theme.accent }
            Text {
                Layout.fillWidth: true
                text: {
                    const parts = [qsTr("Today's question")]
                    if ((card.q.topic || "").length > 0) parts.push(card.q.topic)
                    if ((card.q.count || 0) > 1) parts.push(qsTr("%1 of %2").arg(card.q.number).arg(card.q.count))
                    return parts.join(" · ")
                }
                color: theme.accent
                font.pixelSize: theme.textXs
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
                elide: Text.ElideRight
            }
        }
        Text {
            visible: card.waiting
            Layout.fillWidth: true
            text: card.q.text || ""
            color: theme.strong
            font.pixelSize: theme.textLg
            font.weight: Font.Medium
            wrapMode: Text.Wrap
            lineHeight: 1.15
        }
        RowLayout {
            visible: card.waiting
            Layout.fillWidth: true
            spacing: theme.sp(6)
            Field {
                id: answer
                objectName: "questionAnswer"
                Layout.fillWidth: true
                enabled: !kit.questionBusy
                placeholderText: qsTr("Type your answer…")
                onAccepted: card.send()
                Keys.onEscapePressed: (event) => { if (text.length > 0) { text = ""; event.accepted = true } else event.accepted = false }
            }
            ActionButton {
                text: qsTr("Answer")
                icon: "send"
                enabled: !kit.questionBusy && answer.text.trim().length > 0 && card.intent.length === 0
                onClicked: card.send()
            }
            ActionButton {
                text: qsTr("Skip")
                primary: false
                enabled: !kit.questionBusy
                onClicked: kit.skipQuestion()
            }
            ActionButton {
                text: qsTr("Not now")
                primary: false
                enabled: !kit.questionBusy
                onClicked: kit.notNowQuestion()
            }
        }
        // jarvis-personal reads answers starting "skip", "later", "stop"… as a
        // pass, so say so rather than lose the answer.
        Text {
            visible: card.waiting && card.intent.length > 0
            Layout.fillWidth: true
            text: card.intent === "stop"
                  ? qsTr("Jarvis would take an answer starting like this as “Not now”. Start it another way, or press Not now.")
                  : qsTr("Jarvis would take an answer starting like this as “Skip”. Start it another way, or press Skip.")
            color: theme.warn
            font.pixelSize: theme.textXs
            wrapMode: Text.Wrap
        }
        Text {
            visible: card.waiting
            Layout.fillWidth: true
            text: qsTr("Your answer goes into your profile, so Jarvis gets to know you a little better each day.")
            color: theme.subtle
            font.pixelSize: theme.textXs
            wrapMode: Text.Wrap
        }

        // ---- done for today ----
        RowLayout {
            visible: !card.waiting && card.thanked
            Layout.fillWidth: true
            spacing: theme.sp(8)
            IconGlyph { name: "check"; size: 12; color: theme.good }
            Text {
                Layout.fillWidth: true
                text: qsTr("That's all for today. Thanks, it's in your profile.")
                color: theme.muted
                font.pixelSize: theme.textSm
                elide: Text.ElideRight
            }
            IconButton { icon: "close"; tip: qsTr("Hide"); onClicked: card.thanked = false }
        }

        // ---- nothing asked yet today ----
        RowLayout {
            visible: !card.waiting && !card.thanked && !card.q.asked
            Layout.fillWidth: true
            spacing: theme.sp(8)
            IconGlyph { name: "chat"; size: 12; color: theme.subtle }
            Text {
                Layout.fillWidth: true
                text: kit.questionBusy ? qsTr("Thinking of today's question…")
                                       : qsTr("Jarvis asks you a question or two each evening.")
                color: theme.muted
                font.pixelSize: theme.textSm
                elide: Text.ElideRight
            }
            ActionButton {
                text: qsTr("Ask now")
                primary: false
                small: true
                enabled: !kit.questionBusy
                onClicked: kit.askQuestionNow()
            }
        }
    }
}
