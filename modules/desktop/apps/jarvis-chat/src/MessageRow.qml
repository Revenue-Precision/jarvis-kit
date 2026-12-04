import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "chat"

// One line of the conversation: something the person sent, part of Jarvis's
// reply, a step Jarvis took, an error, or a notice.
// On a Mac the line is chat/MacMessageRow.qml (SPEC 4.2: no avatar or name,
// a quiet bubble, replies as a document, steps folded); Linux keeps the
// layout below.
Item {
    id: row
    required property int index
    required property string kind
    required property string text
    required property string label
    required property string detail
    required property string result
    required property bool running
    required property bool failed
    required property var attachments
    required property bool startsReply
    required property string toolName     // a step's tool (Read, Grep, …), for its symbol on a Mac
    required property var stepObject      // what the step worked on (undefined for older chats)
    // The row itself, for the roles only the Mac list's model has (a step's
    // run, the neighbours' kinds: FoldedEntries).
    required property var model

    property bool expanded: false
    readonly property real columnWidth: Math.min(760, width - 48)
    // Copy (and, for what the person sent, Edit) float in on hover, so
    // they never push the conversation around.
    readonly property bool hasActions: (kind === "user" || kind === "text") && text.length > 0
    // The newest reply (or error) can be asked again.
    readonly property bool canRetry: (kind === "text" || kind === "error") && !backend.busy
                                     && ListView.view !== null && index === ListView.view.count - 1
    HoverHandler { id: rowHover }

    width: ListView.view ? ListView.view.width : 600
    height: isMac ? (macRow.item ? macRow.item.height : 0) : body.implicitHeight + body.anchors.topMargin

    Loader {
        id: macRow
        active: isMac
        width: row.width
        sourceComponent: MacMessageRow {
            view: row.ListView.view
            index: row.index
            sourceRow: row.model.sourceRow !== undefined ? row.model.sourceRow : row.index
            runLength: row.model.runLength || 1
            runHeader: !!row.model.runHeader
            runFolds: !!row.model.runFolds
            runOpen: !!row.model.runOpen
            prevKind: row.model.prevKind || ""
            nextKind: row.model.nextKind || ""
            kind: row.kind
            text: row.text
            label: row.label
            detail: row.detail
            result: row.result
            running: row.running
            failed: row.failed
            attachments: row.attachments
            startsReply: row.startsReply
            toolName: row.toolName
            stepObject: row.stepObject
        }
    }

    ColumnLayout {
        id: body
        visible: !isMac
        width: row.columnWidth
        x: (row.width - width) / 2
        anchors.top: parent.top
        anchors.topMargin: row.kind === "user" ? 22 : row.startsReply ? 16 : row.kind === "tool" ? 3 : 10
        spacing: theme.sp(6)

        // Jarvis's name above each reply.
        RowLayout {
            visible: row.startsReply
            spacing: theme.sp(6)
            JarvisMark { size: 22 }
            Text {
                text: qsTr("Jarvis")
                color: theme.strong
                font.pixelSize: theme.textMd
                font.weight: Font.DemiBold
            }
        }

        Loader {
            Layout.fillWidth: true
            active: !isMac
            sourceComponent: row.kind === "user" ? userBubble
                           : row.kind === "text" ? replyText
                           : row.kind === "tool" ? toolStep
                           : row.kind === "error" ? errorBox
                           : row.kind === "permission" ? permissionBox
                           : noticeLine
        }
    }

    Rectangle {
        id: actions
        visible: row.hasActions
        opacity: rowHover.hovered || copyButton.flash ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 120 } }
        anchors.top: body.top
        anchors.topMargin: row.kind === "user" ? 0 : row.startsReply ? -2 : -theme.sp(14)
        x: body.x + (row.kind === "user" ? 0 : body.width - width)
        width: actionRow.implicitWidth + 4
        height: actionRow.implicitHeight + 4
        radius: theme.radius
        color: theme.elevated
        border.color: theme.border
        Row {
            id: actionRow
            anchors.centerIn: parent
            IconButton {
                id: copyButton
                icon: "copy"
                tip: qsTr("Copy")
                onClicked: { backend.copyText(row.text); confirm() }
            }
            IconButton {
                visible: row.kind === "text" && row.canRetry
                icon: "refresh"
                tip: qsTr("Ask again")
                onClicked: backend.retry()
            }
            IconButton {
                visible: row.kind === "user"
                icon: "edit"
                tip: qsTr("Edit in the message box")
                onClicked: if (row.ListView.view) row.ListView.view.editRequested(row.text)
            }
        }
    }

    Component {
        id: userBubble
        Item {
            implicitHeight: bubble.height
            Rectangle {
                id: bubble
                anchors.right: parent.right
                width: Math.min(parent.width * 0.82, Math.max(measure.implicitWidth, files.implicitWidth) + 34)
                height: content.implicitHeight + theme.sp(16)
                radius: theme.radiusLg + 2
                color: theme.surface2
                border.color: theme.border
                // The longest line, unwrapped, so short messages get a snug bubble.
                Text {
                    id: measure
                    visible: false
                    text: row.text
                    font.pixelSize: theme.textReading
                }
                ColumnLayout {
                    id: content
                    anchors.centerIn: parent
                    width: parent.width - 32
                    spacing: theme.sp(6)
                    TextEdit {
                        id: message
                        Layout.fillWidth: true
                        visible: text.length > 0
                        text: row.text
                        readOnly: true
                        selectByMouse: true
                        wrapMode: TextEdit.Wrap
                        color: theme.strong
                        selectionColor: Qt.alpha(theme.accent, 0.35)
                        font.pixelSize: theme.textReading
                        textFormat: TextEdit.PlainText
                    }
                    Flow {
                        id: files
                        Layout.fillWidth: true
                        visible: row.attachments.length > 0
                        spacing: theme.sp(4)
                        Repeater {
                            model: row.attachments
                            AttachmentChip { required property string modelData; path: modelData; sent: true }
                        }
                    }
                }
            }
        }
    }

    Component {
        id: replyText
        ReplyContent { markdown: row.text }
    }

    Component {
        id: toolStep
        ColumnLayout {
            spacing: theme.sp(4)
            RowLayout {
                spacing: theme.sp(6)
                Item {
                    Layout.preferredWidth: 14
                    Layout.preferredHeight: 14
                    Rectangle {
                        visible: row.running
                        anchors.centerIn: parent
                        width: 6; height: 6; radius: 3
                        color: theme.accent
                        SequentialAnimation on opacity {
                            running: row.running
                            loops: Animation.Infinite
                            NumberAnimation { to: 0.25; duration: 500 }
                            NumberAnimation { to: 1; duration: 500 }
                        }
                    }
                    IconGlyph {
                        visible: !row.running
                        anchors.centerIn: parent
                        name: row.failed ? "alert" : "check"
                        size: 13
                        color: row.failed ? theme.danger : theme.muted
                    }
                }
                Text {
                    Layout.maximumWidth: row.columnWidth - 60
                    text: row.label
                    color: stepHover.hovered ? theme.foreground : theme.muted
                    font.pixelSize: theme.textMd
                    elide: Text.ElideRight
                }
                IconGlyph {
                    name: row.expanded ? "down" : "right"
                    size: 12
                    color: theme.muted
                    opacity: stepHover.hovered || row.expanded ? 1 : 0.6
                }
                HoverHandler { id: stepHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: row.expanded = !row.expanded }
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.leftMargin: theme.sp(16)
                visible: row.expanded
                implicitHeight: details.implicitHeight + theme.sp(16)
                radius: theme.radius
                color: theme.surface
                border.color: theme.border
                ColumnLayout {
                    id: details
                    anchors.fill: parent
                    anchors.margins: theme.sp(8)
                    spacing: theme.sp(6)
                    Text {
                        visible: row.detail.length > 0
                        text: qsTr("Details")
                        color: theme.muted
                        font.pixelSize: theme.textXs
                        font.weight: Font.DemiBold
                    }
                    TextEdit {
                        Layout.fillWidth: true
                        visible: row.detail.length > 0
                        text: row.detail
                        readOnly: true
                        selectByMouse: true
                        wrapMode: TextEdit.WrapAnywhere
                        color: theme.foreground
                        selectionColor: Qt.alpha(theme.accent, 0.35)
                        font.family: monoFont
                        font.pixelSize: theme.textSm
                    }
                    Text {
                        visible: row.result.length > 0
                        text: row.failed ? qsTr("It didn't work") : qsTr("Result")
                        color: row.failed ? theme.danger : theme.muted
                        font.pixelSize: theme.textXs
                        font.weight: Font.DemiBold
                    }
                    TextEdit {
                        Layout.fillWidth: true
                        visible: row.result.length > 0
                        text: row.result
                        readOnly: true
                        selectByMouse: true
                        wrapMode: TextEdit.WrapAnywhere
                        color: theme.foreground
                        selectionColor: Qt.alpha(theme.accent, 0.35)
                        font.family: monoFont
                        font.pixelSize: theme.textSm
                    }
                    Text {
                        visible: row.running && row.result.length === 0
                        text: qsTr("Still working…")
                        color: theme.muted
                        font.pixelSize: theme.textSm
                    }
                }
            }
        }
    }

    Component {
        id: errorBox
        Rectangle {
            implicitHeight: errorRow.implicitHeight + theme.sp(20)
            radius: theme.radius
            color: Qt.alpha(theme.danger, 0.07)
            border.color: Qt.alpha(theme.danger, 0.3)
            RowLayout {
                id: errorRow
                anchors.fill: parent
                anchors.margins: theme.sp(8)
                spacing: theme.sp(8)
                IconGlyph { Layout.alignment: Qt.AlignTop; name: "alert"; color: theme.danger; size: 16 }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: theme.sp(8)
                    TextEdit {
                        Layout.fillWidth: true
                        text: row.text
                        readOnly: true
                        selectByMouse: true
                        wrapMode: TextEdit.Wrap
                        color: theme.strong
                        selectionColor: Qt.alpha(theme.accent, 0.35)
                        font.pixelSize: theme.textMd
                    }
                    // The fix right where the problem shows, while it still applies.
                    ActionButton {
                        visible: row.canRetry && !(backend.claudeFound && backend.authState === "signedOut")
                        small: true
                        primary: false
                        icon: "refresh"
                        text: qsTr("Try again")
                        onClicked: backend.retry()
                    }
                    ActionButton {
                        visible: backend.claudeFound && backend.authState === "signedOut"
                        text: backend.signingIn ? qsTr("Waiting for the browser…") : qsTr("Sign in")
                        enabled: !backend.signingIn
                        onClicked: backend.signIn()
                    }
                }
            }
        }
    }

    // A step Claude wanted to take but needed the person's OK for: the chat
    // can't ask, the terminal can.
    Component {
        id: permissionBox
        Rectangle {
            implicitHeight: permissionRow.implicitHeight + theme.sp(20)
            radius: theme.radiusLg
            color: theme.surface
            border.color: theme.borderStrong
            RowLayout {
                id: permissionRow
                anchors.fill: parent
                anchors.margins: theme.sp(12)
                spacing: theme.sp(8)
                IconGlyph { Layout.alignment: Qt.AlignTop; name: "terminal"; color: theme.muted; size: 16 }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: theme.sp(8)
                    Text {
                        Layout.fillWidth: true
                        text: row.text
                        wrapMode: Text.Wrap
                        color: theme.strong
                        font.pixelSize: theme.textMd
                    }
                    ActionButton {
                        visible: backend.canOpenTerminal
                        enabled: !backend.busy
                        icon: "terminal"
                        text: qsTr("Continue in the terminal")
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
            color: theme.subtle
            font.pixelSize: theme.textSm
            wrapMode: Text.Wrap
        }
    }
}
