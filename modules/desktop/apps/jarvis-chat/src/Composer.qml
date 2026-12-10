import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import "chat"

// Where the person writes. Enter sends, Shift+Enter starts a new line, and
// pasted images or files are attached.
// On a Mac the composer is chat/MacComposer.qml: a card that floats over the
// conversation (so this item takes no height there) or sits under the empty
// chat's heading. Linux keeps the box below.
Item {
    id: root
    implicitHeight: isMac ? 0 : box.height + 28

    function focusInput() { if (isMac) macComposer.item.focusInput(); else input.forceActiveFocus() }
    function clear() { if (isMac) macComposer.item.clear(); else input.text = "" }
    function setText(text) {
        if (isMac) { macComposer.item.setText(text); return }
        input.text = text; input.cursorPosition = text.length; input.forceActiveFocus()
    }
    function submit() {
        if (isMac) { macComposer.item.submit(); return }
        // while Jarvis is answering, the message waits in the queue
        if (backend.send(input.text)) input.text = ""
    }
    function editQueued(index) {
        const text = backend.takeQueued(index)
        setText(input.text.length > 0 ? text + "\n" + input.text : text)
    }
    // Superwhisper types where the cursor is, so the message box gets focus first.
    function dictate() {
        if (isMac) { macComposer.item.dictate(); return }
        input.forceActiveFocus()
        backend.dictate()
    }

    Loader {
        id: macComposer
        active: isMac
        width: root.width
        sourceComponent: MacComposer { listHeight: root.y }
    }

    Rectangle {
        id: box
        visible: !isMac
        width: Math.min(760, root.width - 32)
        x: (root.width - width) / 2
        anchors.top: parent.top
        anchors.topMargin: theme.sp(4)
        height: column.implicitHeight + theme.sp(12)
        radius: theme.radiusLg + 2
        color: theme.surface
        border.color: input.activeFocus ? theme.borderStrong : theme.border
        Behavior on border.color { ColorAnimation { duration: 120 } }
        Shadow { radius: box.radius; spread: 10; offset: 4; strength: input.activeFocus ? 0.7 : 0.4 }

        ColumnLayout {
            id: column
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: theme.sp(6)
            spacing: theme.sp(4)

            // messages waiting for the reply to finish
            Repeater {
                model: backend.queued
                RowLayout {
                    id: queuedRow
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    Layout.leftMargin: 8
                    spacing: 4
                    Text {
                        Layout.fillWidth: true
                        text: qsTr("Queued:") + " " + (queuedRow.modelData.text || "").replace(/\s+/g, " ")
                              + ((queuedRow.modelData.files || []).length > 0 ? "  📎" + queuedRow.modelData.files.length : "")
                        color: theme.muted
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }
                    RoundButtonIcon {
                        Layout.preferredWidth: 26
                        Layout.preferredHeight: 26
                        icon: "edit"
                        tip: qsTr("Edit queued message")
                        onClicked: root.editQueued(queuedRow.index)
                    }
                    RoundButtonIcon {
                        Layout.preferredWidth: 26
                        Layout.preferredHeight: 26
                        icon: "close"
                        tip: qsTr("Remove from queue")
                        onClicked: backend.removeQueued(queuedRow.index)
                    }
                }
            }

            Flow {
                Layout.fillWidth: true
                Layout.leftMargin: theme.sp(4)
                Layout.topMargin: theme.sp(4)
                visible: backend.attachments.length > 0
                spacing: theme.sp(4)
                Repeater {
                    model: backend.attachments
                    AttachmentChip {
                        required property string modelData
                        required property int index
                        path: modelData
                        removable: true
                        onRemoved: backend.removeAttachment(index)
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: theme.sp(4)

                RoundButtonIcon {
                    Layout.alignment: Qt.AlignBottom
                    icon: "clip"
                    tip: qsTr("Attach files (%1), or paste or drop them here").arg(mod + "O")
                    onClicked: backend.pickAttachments()
                }

                ScrollView {
                    id: scroll
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(Math.max(input.implicitHeight, 40), 200)
                    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                    ScrollBar.vertical: QuietScrollBar {
                        parent: scroll
                        x: scroll.width - width
                        y: scroll.topPadding
                        height: scroll.availableHeight
                    }

                    TextArea {
                        id: input
                        background: Item {}
                        wrapMode: TextEdit.Wrap
                        color: theme.strong
                        selectionColor: Qt.alpha(theme.accent, 0.35)
                        selectedTextColor: theme.strong
                        font.pixelSize: theme.textReading
                        leftPadding: theme.sp(4)
                        rightPadding: theme.sp(4)
                        topPadding: theme.sp(8)
                        bottomPadding: theme.sp(8)
                        // Material's filled field (Qt 6.5+); a Qt without it just skips the binding.
                        Binding { target: input.Material; property: "containerStyle"; value: Material.Filled }

                        Text {
                            x: input.leftPadding
                            y: input.topPadding
                            visible: input.text.length === 0 && !input.preeditText
                            text: !backend.claudeFound ? qsTr("Claude Code isn't installed")
                                : backend.authState === "signedOut" ? qsTr("Sign in to Claude first")
                                : backend.busy ? qsTr("Queue a message for when Jarvis is done…")
                                : qsTr("Message Jarvis…")
                            color: theme.subtle
                            font: input.font
                        }

                        Keys.onPressed: (event) => {
                            if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
                                if (event.modifiers & Qt.ShiftModifier) {
                                    input.insert(input.cursorPosition, "\n")
                                } else {
                                    root.submit()
                                }
                                event.accepted = true
                            } else if (event.matches(StandardKey.Paste)) {
                                if (backend.pasteAttachment()) event.accepted = true
                            }
                        }
                    }
                }

                ModelSwitcher {
                    Layout.alignment: Qt.AlignBottom
                    Layout.bottomMargin: theme.sp(4)
                }

                RoundButtonIcon {
                    Layout.alignment: Qt.AlignBottom
                    visible: backend.canDictate
                    icon: "mic"
                    active: backend.dictating
                    tip: backend.dictating ? qsTr("Listening… click to finish (%1)").arg(mod + "D") : qsTr("Dictate with Superwhisper (%1)").arg(mod + "D")
                    onClicked: root.dictate()
                }

                // Send, or Stop while Jarvis is working.
                Rectangle {
                    id: sendButton
                    Layout.alignment: Qt.AlignBottom
                    Layout.preferredWidth: theme.controlHeight
                    Layout.preferredHeight: theme.controlHeight
                    Layout.bottomMargin: 3
                    Layout.rightMargin: 1
                    readonly property bool canSend: input.text.trim().length > 0 || backend.attachments.length > 0
                    // Stop only while there is nothing to queue
                    readonly property bool stopShown: backend.busy && !canSend
                    radius: stopShown || theme.radius > 0 ? Math.min(19, Math.max(theme.radius, 6)) : 0
                    color: stopShown ? (sendHover.hovered ? Qt.lighter(theme.selection, 1.05) : theme.selection)
                         : canSend ? (sendHover.hovered ? Qt.lighter(theme.accent, theme.dark ? 1.08 : 1.1) : theme.accent) : theme.surface3
                    Behavior on color { ColorAnimation { duration: 120 } }
                    IconGlyph {
                        anchors.centerIn: parent
                        name: sendButton.stopShown ? "stop" : "send"
                        size: sendButton.stopShown ? 13 : 16
                        color: sendButton.stopShown ? theme.strong : sendButton.canSend ? theme.accentForeground : theme.subtle
                    }
                    HoverHandler { id: sendHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: sendButton.stopShown ? backend.stop() : root.submit() }
                    ToolTip.visible: sendHover.hovered
                    ToolTip.delay: 500
                    ToolTip.text: sendButton.stopShown ? qsTr("Stop (Esc)")
                                : backend.busy ? qsTr("Queue (Enter)") : qsTr("Send (Enter)")
                }
            }
        }
    }

    Text {
        visible: !isMac
        anchors.top: box.bottom
        anchors.topMargin: theme.sp(4)
        anchors.horizontalCenter: parent.horizontalCenter
        text: qsTr("Enter to send · Shift+Enter for a new line")
        color: theme.subtle
        font.pixelSize: theme.textXs
        opacity: input.activeFocus ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 150 } }
    }

    component RoundButtonIcon: Rectangle {
        id: button
        property string icon
        property string tip
        property bool active: false
        signal clicked()
        Layout.preferredWidth: theme.controlHeight
        Layout.preferredHeight: theme.controlHeight
        Layout.bottomMargin: 3
        radius: theme.radius + 1
        color: active ? Qt.alpha(theme.danger, 0.14) : hover.hovered ? theme.hover : "transparent"
        IconGlyph {
            anchors.centerIn: parent
            name: button.icon
            size: 15
            color: button.active ? theme.danger : hover.hovered ? theme.strong : theme.muted
        }
        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: button.clicked() }
        ToolTip.visible: hover.hovered
        ToolTip.delay: 500
        ToolTip.text: tip
    }
}
