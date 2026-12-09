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
        spacing: 8

        // Jarvis's name above each reply.
        RowLayout {
            visible: row.startsReply
            spacing: 8
            JarvisMark { size: 22 }
            Text {
                text: qsTr("Jarvis")
                color: theme.strong
                font.pixelSize: 13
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

    Component {
        id: userBubble
        Item {
            implicitHeight: bubble.height
            Rectangle {
                id: bubble
                anchors.right: parent.right
                width: Math.min(parent.width * 0.82, Math.max(measure.implicitWidth, files.implicitWidth) + 34)
                height: content.implicitHeight + 22
                radius: Math.max(theme.radius, 0)
                color: Qt.alpha(theme.accent, 0.14)
                border.color: Qt.alpha(theme.accent, 0.28)
                // The longest line, unwrapped, so short messages get a snug bubble.
                Text {
                    id: measure
                    visible: false
                    text: row.text
                    font.pixelSize: 14
                }
                ColumnLayout {
                    id: content
                    anchors.centerIn: parent
                    width: parent.width - 32
                    spacing: 8
                    TextEdit {
                        id: message
                        Layout.fillWidth: true
                        visible: text.length > 0
                        text: row.text
                        readOnly: true
                        selectByMouse: true
                        wrapMode: TextEdit.Wrap
                        color: theme.strong
                        selectionColor: Qt.alpha(theme.accent, 0.4)
                        font.pixelSize: 14
                        textFormat: TextEdit.PlainText
                    }
                    Flow {
                        id: files
                        Layout.fillWidth: true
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

    Component {
        id: replyText
        ReplyContent { markdown: row.text }
    }

    Component {
        id: toolStep
        ColumnLayout {
            spacing: 6
            RowLayout {
                spacing: 8
                Item {
                    Layout.preferredWidth: 14
                    Layout.preferredHeight: 14
                    Rectangle {
                        visible: row.running
                        anchors.centerIn: parent
                        width: 8; height: 8; radius: 4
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
                    font.pixelSize: 13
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
                Layout.leftMargin: 22
                visible: row.expanded
                implicitHeight: details.implicitHeight + 20
                radius: Math.min(6, theme.radius)
                color: theme.sidebar
                border.color: theme.selection
                ColumnLayout {
                    id: details
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 8
                    Text {
                        visible: row.detail.length > 0
                        text: qsTr("Details")
                        color: theme.muted
                        font.pixelSize: 11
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
                        selectionColor: Qt.alpha(theme.accent, 0.4)
                        font.family: monoFont
                        font.pixelSize: 12
                    }
                    Text {
                        visible: row.result.length > 0
                        text: row.failed ? qsTr("It didn't work") : qsTr("Result")
                        color: row.failed ? theme.danger : theme.muted
                        font.pixelSize: 11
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
                        selectionColor: Qt.alpha(theme.accent, 0.4)
                        font.family: monoFont
                        font.pixelSize: 12
                    }
                    Text {
                        visible: row.running && row.result.length === 0
                        text: qsTr("Still working…")
                        color: theme.muted
                        font.pixelSize: 12
                    }
                }
            }
        }
    }

    Component {
        id: errorBox
        Rectangle {
            implicitHeight: errorRow.implicitHeight + 24
            radius: theme.radius
            color: Qt.alpha(theme.danger, 0.10)
            border.color: Qt.alpha(theme.danger, 0.5)
            RowLayout {
                id: errorRow
                anchors.fill: parent
                anchors.margins: 12
                spacing: 10
                IconGlyph { Layout.alignment: Qt.AlignTop; name: "alert"; color: theme.danger; size: 16 }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    TextEdit {
                        Layout.fillWidth: true
                        text: row.text
                        readOnly: true
                        selectByMouse: true
                        wrapMode: TextEdit.Wrap
                        color: theme.strong
                        selectionColor: Qt.alpha(theme.accent, 0.4)
                        font.pixelSize: 13
                    }
                    // The fix right where the problem shows, while it still applies.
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
            implicitHeight: permissionRow.implicitHeight + 24
            radius: theme.radius
            color: Qt.alpha(theme.accent, 0.08)
            border.color: Qt.alpha(theme.accent, 0.45)
            RowLayout {
                id: permissionRow
                anchors.fill: parent
                anchors.margins: 12
                spacing: 10
                IconGlyph { Layout.alignment: Qt.AlignTop; name: "terminal"; color: theme.accent; size: 16 }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    Text {
                        Layout.fillWidth: true
                        text: row.text
                        wrapMode: Text.Wrap
                        color: theme.strong
                        font.pixelSize: 13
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
            color: theme.muted
            font.pixelSize: 12
            font.italic: true
            wrapMode: Text.Wrap
        }
    }
}
