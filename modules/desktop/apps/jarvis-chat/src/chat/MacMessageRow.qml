import QtQuick
import QtQuick.Controls
import ".."
import "../mac"
import "."
import "ChatText.js" as ChatText

// One line of the conversation on a Mac (SPEC 4.2). The column is 680 wide
// with 24 pt gutters; no avatar and no name: alignment says who spoke.
//   user        a right-aligned bubble (fillSubtle, radius 16), at most 80%
//   text        the reply as a document (MacReply), a pull request card when
//               it names one, and Copy / Retry / the time under a turn's end
//   tool        26 pt steps; once the turn is over a run of them folds into
//               "N steps" with a disclosure chevron, opened steps indent 18
//   error, permission, notice
// Under the last reply: Copy, Ask Again, Read Aloud and the time.
// The list's model (backend.foldedEntries) says what a row needs to know about
// the others: its place in backend.entries (sourceRow), its run of steps
// (runLength, runHeader, runFolds, runOpen) and the kinds on either side. A
// folded run's steps aren't rows at all until it is opened.
Item {
    id: row
    property var view: null
    property int index: 0
    property string kind
    property string text
    property string label
    property string detail
    property string result
    property bool running: false
    property bool failed: false
    property var attachments: []
    property bool startsReply: false
    property string toolName              // a step's tool: its symbol
    property var stepObject               // the label's object, in any language
    property int sourceRow: index         // the row in backend.entries
    property int runLength: 1             // steps in this step's run
    property bool runHeader: false        // the run's first step: carries "N steps"
    property bool runFolds: false         // a finished run of two or more
    property bool runOpen: false          // the person opened it
    property string prevKind              // "" at the start of the chat
    property string nextKind              // "" at its end

    readonly property real columnWidth: Math.min(Mac.size.chatColumn, width)
    readonly property real textX: (width - columnWidth) / 2 + Mac.space.xl
    readonly property real textWidth: columnWidth - 2 * Mac.space.xl

    // ---- a run of tool steps ----
    // (the steps of the turn still under way stay open, one per line: the
    // model only folds a run once its turn is over)
    readonly property bool folds: kind === "tool" && runFolds
    readonly property bool showHeader: folds && runHeader
    readonly property bool showStep: kind === "tool" && (!folds || runOpen)
    property bool expanded: false

    // ---- the end of a turn: the last line before the person speaks again ----
    readonly property bool turnEnd: kind === "text" && (nextKind === "" || nextKind === "user")
    readonly property bool lastTurn: turnEnd && nextKind === ""

    readonly property int topGap: index === 0 ? 0
                                : kind === "user" || startsReply ? Mac.space.xl
                                : kind === "tool" && prevKind === "tool" ? 0
                                : Mac.space.m

    height: kind === "tool" && !showHeader && !showStep ? 0 : content.y + content.height
    clip: kind === "tool"

    HoverHandler { id: rowHover }

    Item {
        id: content
        x: row.textX
        y: row.topGap
        width: row.textWidth
        height: loader.item ? loader.item.implicitHeight : 0
        Loader {
            id: loader
            width: parent.width
            sourceComponent: row.kind === "user" ? userBubble
                           : row.kind === "text" ? reply
                           : row.kind === "tool" ? toolStep
                           : row.kind === "error" ? errorCard
                           : row.kind === "permission" ? permissionCard
                           : noticeLine
        }
    }

    // ---------------------------------------------------------------- user
    Component {
        id: userBubble
        Item {
            implicitHeight: bubble.height
            // On hover, left of the bubble: Copy, and Edit (the words back in the message box).
            Row {
                anchors.right: bubble.left
                anchors.rightMargin: 4
                anchors.bottom: bubble.bottom
                spacing: 2
                visible: row.text.length > 0
                opacity: rowHover.hovered ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Mac.motion.fast } }
                MacIconButton {
                    id: userCopy
                    property bool copied: false
                    small: true
                    icon: copied ? "check" : "copy"
                    iconColor: hovered ? theme.text : theme.text3
                    toolTip: copied ? qsTr("Copied") : qsTr("Copy")
                    onClicked: { backend.copyText(row.text); copied = true; userCopied.restart() }
                    Timer { id: userCopied; interval: 1500; onTriggered: userCopy.copied = false }
                }
                MacIconButton {
                    objectName: "editMessage"
                    small: true
                    icon: "pencil"
                    iconColor: hovered ? theme.text : theme.text3
                    toolTip: qsTr("Edit in the Message Box")
                    onClicked: if (row.view && row.view.editRequested) row.view.editRequested(row.text)
                }
            }
            Rectangle {
                id: bubble
                anchors.right: parent.right
                width: Math.min(parent.width * 0.8, Math.max(measure.implicitWidth, files.implicitWidth) + 28 + 1)
                height: bubbleColumn.implicitHeight + 18
                radius: Mac.radius.bubble
                color: theme.fillSubtle
                Text {
                    id: measure
                    visible: false
                    text: row.text
                    font: Mac.font.message
                }
                Column {
                    id: bubbleColumn
                    x: 14
                    y: 9
                    width: parent.width - 28
                    spacing: 8
                    // rich text only for the 21 pt line height; the words stay as typed
                    TextEdit {
                        width: parent.width
                        visible: row.text.length > 0
                        text: "<p style='margin:0; line-height:21px; white-space:pre-wrap'>" + ChatText.escape(row.text) + "</p>"
                        readOnly: true
                        selectByMouse: true
                        wrapMode: TextEdit.Wrap
                        color: theme.text
                        selectionColor: Qt.alpha(theme.accent, 0.3)
                        selectedTextColor: theme.text
                        font: Mac.font.message
                        textFormat: TextEdit.RichText
                    }
                    Flow {
                        id: files
                        width: parent.width
                        visible: row.attachments.length > 0
                        spacing: 6
                        Repeater {
                            model: row.attachments
                            AttachmentChip { required property string modelData; path: modelData; sent: true }
                        }
                    }
                }
            }
        }
    }

    // ---------------------------------------------------------------- reply
    Component {
        id: reply
        Column {
            spacing: 0
            MacReply { width: parent.width; markdown: row.text }

            // a pull request the reply names (one the kit's Work list knows)
            Loader {
                id: prLoader
                readonly property var pr: {
                    if (!row.turnEnd || typeof kit === "undefined" || !kit.prs) return null
                    for (const p of kit.prs)
                        if ((p.url && row.text.indexOf(p.url) >= 0)
                                || (row.text.indexOf("#" + p.number) >= 0 && row.text.indexOf(p.repo) >= 0))
                            return p
                    return null
                }
                active: pr !== null
                width: parent.width
                height: active ? (item ? item.implicitHeight + Mac.space.m : 0) : 0
                sourceComponent: Item {
                    implicitHeight: card.implicitHeight
                    MacPrCard { id: card; y: Mac.space.m; width: parent.width; pr: prLoader.pr }
                }
            }

            // Copy, Retry and the time under the last reply; under older ones on hover
            Item {
                visible: row.turnEnd && !(row.lastTurn && backend.busy)
                width: parent.width
                // under older replies they show on hover, over the space between turns
                height: visible && row.lastTurn ? 32 : 0
                Row {
                    x: -6
                    y: row.lastTurn ? 8 : 0
                    spacing: 2
                    opacity: row.lastTurn || rowHover.hovered ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Mac.motion.fast } }
                    MacIconButton {
                        id: copyButton
                        property bool copied: false
                        small: true
                        icon: copied ? "check" : "copy"
                        iconColor: hovered ? theme.text : theme.text3
                        toolTip: copied ? qsTr("Copied") : qsTr("Copy")
                        onClicked: {
                            backend.copyText(row.turnText())
                            copied = true
                            copiedTimer.restart()
                        }
                        Timer { id: copiedTimer; interval: 1500; onTriggered: copyButton.copied = false }
                    }
                    MacIconButton {
                        visible: row.lastTurn
                        enabled: !backend.busy && backend.ready
                        small: true
                        icon: "retry"
                        iconColor: hovered ? theme.text : theme.text3
                        toolTip: qsTr("Ask Again")
                        onClicked: row.retry()
                    }
                    MacIconButton {
                        visible: row.lastTurn && backend.canReadAloud
                        small: true
                        icon: "speaker"
                        iconColor: hovered ? theme.text : theme.text3
                        toolTip: qsTr("Read Aloud")
                        onClicked: backend.speak(row.turnText())
                    }
                    Text {
                        visible: row.lastTurn && row.time.length > 0
                        anchors.verticalCenter: parent.verticalCenter
                        leftPadding: 6
                        text: row.time
                        color: theme.text2
                        font: Mac.font.callout
                    }
                }
            }
        }
    }
    // the turn's reply text, for Copy
    function turnText() { return backend.entries.turnText(sourceRow) }
    // Retry: ask the last question again
    function retry() {
        const question = backend.entries.questionBefore(sourceRow)
        if (question.length > 0) backend.send(question)
    }
    // when the chat was last written to (the last reply's time)
    readonly property string time: lastTurn && backend.currentUpdated > 0
                                   ? Qt.formatTime(new Date(backend.currentUpdated), "HH:mm") : ""

    // ---------------------------------------------------------------- tool
    Component {
        id: toolStep
        Column {
            spacing: 0
            // "2 steps" and its chevron, level with the text column
            Item {
                visible: row.showHeader
                width: parent.width
                height: visible ? 26 : 0
                Row {
                    x: -2
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8
                    IconGlyph {
                        anchors.verticalCenter: parent.verticalCenter
                        name: row.runOpen ? "chevD" : "chevR"
                        size: 12
                        lineWidth: 2.2
                        color: headerHover.hovered ? theme.text2 : theme.text3
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.runLength === 1 ? qsTr("1 step") : qsTr("%1 steps").arg(row.runLength)
                        color: headerHover.hovered ? theme.text : theme.text2
                        font: Mac.font.callout
                    }
                }
                HoverHandler { id: headerHover }
                TapHandler { onTapped: backend.foldedEntries.setRunOpen(row.sourceRow, !row.runOpen) }
                Accessible.role: Accessible.Button
                Accessible.name: (row.runLength === 1 ? qsTr("1 step") : qsTr("%1 steps").arg(row.runLength))
                Accessible.description: row.runOpen ? qsTr("Hide the Steps") : qsTr("Show the Steps")
                Accessible.onPressAction: backend.foldedEntries.setRunOpen(row.sourceRow, !row.runOpen)
            }
            // the step itself
            Item {
                visible: row.showStep
                x: row.folds ? 18 : 0
                width: parent.width - x
                height: visible ? 26 : 0
                Row {
                    x: -2
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8
                    Item {
                        width: 14
                        height: 14
                        anchors.verticalCenter: parent.verticalCenter
                        MacSpinner { visible: row.running; anchors.centerIn: parent; size: 12; color: theme.text3 }
                        IconGlyph {
                            visible: !row.running
                            anchors.centerIn: parent
                            name: row.failed ? "alert" : ChatText.stepIcon(row.label, row.toolName)
                            size: 14
                            color: row.failed ? theme.dangerText : theme.text3
                        }
                    }
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4
                        readonly property var parts: ChatText.splitStep(row.label, row.stepObject)
                        Text {
                            id: verb
                            text: parent.parts[0]
                            color: stepHover.hovered ? theme.text : theme.text2
                            font: Mac.font.callout
                        }
                        Text {
                            visible: text.length > 0
                            width: Math.min(implicitWidth, row.textWidth - 60 - verb.implicitWidth)
                            text: parent.parts[1]
                            color: stepHover.hovered ? theme.text : theme.text2
                            font: Mac.font.calloutMedium
                            elide: Text.ElideMiddle
                        }
                    }
                }
                HoverHandler { id: stepHover }
                TapHandler { onTapped: row.expanded = !row.expanded }
                Accessible.role: Accessible.Button
                Accessible.name: row.label
                Accessible.description: row.failed ? qsTr("It didn't work") : row.running ? qsTr("Still working…")
                                      : row.expanded ? qsTr("Hide the Details") : qsTr("Show the Details")
                Accessible.onPressAction: row.expanded = !row.expanded
            }
            // what it did, on click
            Item {
                visible: row.showStep && row.expanded
                width: parent.width
                height: visible ? details.implicitHeight + 8 : 0
                Rectangle {
                    x: (row.folds ? 18 : 0) + 22
                    y: 2
                    width: parent.width - x
                    height: details.implicitHeight
                    radius: Mac.radius.code
                    color: theme.codeBackground
                    border.color: theme.codeBorder
                    Column {
                        id: details
                        x: 12
                        width: parent.width - 24
                        topPadding: 10
                        bottomPadding: 10
                        spacing: 6
                        MacText {
                            visible: row.detail.length > 0
                            role: "sectionLabel"
                            text: qsTr("Details")
                        }
                        TextEdit {
                            width: parent.width
                            visible: row.detail.length > 0
                            text: row.detail
                            readOnly: true
                            selectByMouse: true
                            wrapMode: TextEdit.WrapAnywhere
                            color: theme.text
                            selectionColor: Qt.alpha(theme.accent, 0.3)
                            selectedTextColor: theme.text
                            font: Mac.font.codeSmall
                        }
                        MacText {
                            visible: row.result.length > 0
                            role: "sectionLabel"
                            text: row.failed ? qsTr("It didn't work") : qsTr("Result")
                            color: row.failed ? theme.dangerText : theme.text2
                        }
                        TextEdit {
                            width: parent.width
                            visible: row.result.length > 0
                            text: row.result
                            readOnly: true
                            selectByMouse: true
                            wrapMode: TextEdit.WrapAnywhere
                            color: theme.text
                            selectionColor: Qt.alpha(theme.accent, 0.3)
                            selectedTextColor: theme.text
                            font: Mac.font.codeSmall
                        }
                        MacText {
                            visible: row.running && row.result.length === 0
                            role: "callout"
                            secondary: true
                            text: qsTr("Still working…")
                        }
                    }
                }
            }
        }
    }

    // ---------------------------------------------------------------- problems and notices
    Component {
        id: errorCard
        Rectangle {
            implicitHeight: errorRow.implicitHeight + 24
            radius: Mac.radius.card
            color: theme.surface
            border.color: theme.border
            Row {
                id: errorRow
                x: 12
                y: 12
                width: parent.width - 24
                spacing: 10
                IconGlyph { name: "alert"; size: 16; color: theme.dangerText }
                Column {
                    width: parent.width - 26
                    spacing: 10
                    TextEdit {
                        width: parent.width
                        text: row.text
                        readOnly: true
                        selectByMouse: true
                        wrapMode: TextEdit.Wrap
                        color: theme.text
                        selectionColor: Qt.alpha(theme.accent, 0.3)
                        selectedTextColor: theme.text
                        font: Mac.font.body
                    }
                    // the fix right where the problem shows, while it still applies
                    MacButton {
                        visible: backend.claudeFound && backend.authState === "signedOut"
                        kind: "primary"
                        text: backend.signingIn ? qsTr("Waiting for the Browser…") : qsTr("Sign In…")
                        enabled: !backend.signingIn
                        onClicked: backend.signIn()
                    }
                }
            }
        }
    }
    // a step Claude wanted to take but needed the person's OK for: the chat
    // can't ask, the terminal can
    Component {
        id: permissionCard
        Rectangle {
            implicitHeight: permissionRow.implicitHeight + 24
            radius: Mac.radius.card
            color: theme.surface
            border.color: theme.border
            Row {
                id: permissionRow
                x: 12
                y: 12
                width: parent.width - 24
                spacing: 10
                IconGlyph { name: "terminal"; size: 16; color: theme.text2 }
                Column {
                    width: parent.width - 26
                    spacing: 10
                    Text {
                        width: parent.width
                        text: row.text
                        wrapMode: Text.Wrap
                        color: theme.text
                        font: Mac.font.body
                    }
                    MacButton {
                        visible: backend.canOpenTerminal
                        enabled: !backend.busy
                        icon: "terminal"
                        text: qsTr("Continue in Terminal")
                        onClicked: backend.openInTerminal()
                    }
                }
            }
        }
    }
    Component {
        id: noticeLine
        Text {
            horizontalAlignment: Text.AlignHCenter
            text: row.text
            color: theme.text2
            font: Mac.font.callout
            wrapMode: Text.Wrap
        }
    }
}
