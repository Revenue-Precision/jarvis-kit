import QtQuick
import QtQuick.Controls
import ".."
import "../mac"
import "."

// The Mac composer (SPEC 4.2, 4.3): a card the chat column's width that
// floats 16 above the bottom; the conversation scrolls under it, behind a
// 24 pt fade that ends at the card's top edge. While the chat is empty it
// sits under the welcome's heading instead, taller. No accent ring for a
// click: the caret is the cue; the ring shows only for keyboard focus.
//
// Composer.qml hosts it in a zero-height item at the bottom of the chat, so
// the card draws above its own origin. `listHeight` is how far the host is
// from the top of the chat's content (where the welcome's slot is measured).
Item {
    id: root
    property real listHeight: 0

    readonly property bool shown: backend.ready && !backend.installing && !backend.signingIn
    readonly property bool centered: ChatLayout.welcomeShown && backend.entries.count === 0
    readonly property real columnWidth: Math.min(Mac.size.chatColumn, width)
    readonly property real cardWidth: columnWidth - 2 * Mac.space.xl
    readonly property bool canSend: input.text.trim().length > 0 || backend.attachments.length > 0
    // A hint for a moment under the field ("To dictate, press fn twice.").
    property string hint: ""

    function focusInput() { input.forceActiveFocus() }
    function clear() { input.text = "" }
    function setText(text) { input.text = text; input.cursorPosition = text.length; input.forceActiveFocus() }
    // While Jarvis is answering, the message waits in the queue (shown above
    // the field) and goes out when the reply is in.
    function submit() {
        if (backend.send(input.text)) input.text = ""
    }
    function editQueued(index) {
        const text = backend.takeQueued(index)
        setText(input.text.length > 0 ? text + "\n" + input.text : text)
    }
    // Stop only while there is nothing to queue.
    readonly property bool stopShown: backend.busy && !canSend
    // Superwhisper types where the cursor is, so the message box gets focus
    // first; on a Mac without it, macOS Dictation (fn twice) does the same.
    function dictate() {
        input.forceActiveFocus()
        if (backend.canDictate) backend.dictate()
        else { root.hint = qsTr("To dictate, press fn twice (or your Dictation shortcut)."); hintTimer.restart() }
    }

    visible: shown
    Binding { target: ChatLayout; property: "composerHeight"; value: card.height; when: root.shown }
    // the caret's line, from the card's top, clipped to the message field (a toast keeps it
    // clear when it cannot keep clear of the whole card, Toast.qml)
    readonly property real caretTop: scroll.y + input.y + input.cursorRectangle.y
                                     - (scroll.contentItem && scroll.contentItem.contentY !== undefined ? scroll.contentItem.contentY : 0)
    Binding { target: ChatLayout; property: "composerCaretTop"; when: root.shown
              value: Math.max(scroll.y, Math.min(scroll.y + scroll.height, root.caretTop)) }
    Binding { target: ChatLayout; property: "composerCaretBottom"; when: root.shown
              value: Math.max(scroll.y, Math.min(scroll.y + scroll.height, root.caretTop + input.cursorRectangle.height)) }

    // The fade above the card and the solid band under it, so the
    // conversation passes behind the composer, not through it.
    Column {
        visible: !root.centered
        y: card.y - Mac.space.xl
        width: root.width
        Rectangle {
            width: parent.width
            height: Mac.space.xl
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.rgba(Qt.color(theme.background).r, Qt.color(theme.background).g, Qt.color(theme.background).b, 0) }
                GradientStop { position: 1; color: theme.background }
            }
        }
        Rectangle {
            width: parent.width
            height: card.height + Mac.space.l
            color: theme.background
        }
    }

    MacShadow {
        x: card.x
        y: card.y
        width: card.width
        height: card.height
        radius: Mac.radius.composer
        shadow: Mac.shadow.composer
    }
    // keyboard focus: 1 pt accent plus the 3 pt ring
    Rectangle {
        readonly property bool keyboard: input.activeFocus && (input.focusReason === Qt.TabFocusReason || input.focusReason === Qt.BacktabFocusReason)
        visible: keyboard
        x: card.x - 4
        y: card.y - 4
        width: card.width + 8
        height: card.height + 8
        radius: Mac.radius.composer + 4
        color: "transparent"
        border.width: 3
        border.color: theme.focusRing
    }
    Rectangle {
        id: card
        x: (root.width - width) / 2
        // in the slot; in a short window it stays in view while the welcome scrolls
        y: root.centered ? Math.max(Mac.space.s, ChatLayout.welcomeSlotY) - root.listHeight : -height - Mac.space.l
        width: root.cardWidth
        height: content.implicitHeight
        radius: Mac.radius.composer
        color: theme.composerSurface
        border.width: 1
        border.color: input.activeFocus && (input.focusReason === Qt.TabFocusReason || input.focusReason === Qt.BacktabFocusReason)
                      ? theme.accent : theme.borderStrong

        Column {
            id: content
            width: parent.width

            // messages waiting for the reply to finish
            Column {
                visible: backend.queued.length > 0
                width: parent.width
                topPadding: 8
                Repeater {
                    model: backend.queued
                    Item {
                        id: queuedRow
                        required property var modelData
                        required property int index
                        width: content.width
                        height: 28
                        IconGlyph {
                            x: 14
                            anchors.verticalCenter: parent.verticalCenter
                            name: "clock"
                            size: 12
                            color: theme.text3
                        }
                        Text {
                            x: 32
                            width: parent.width - x - queuedActions.width - 12
                            anchors.verticalCenter: parent.verticalCenter
                            text: (queuedRow.modelData.text || "").replace(/\s+/g, " ")
                                  + ((queuedRow.modelData.files || []).length > 0
                                     ? "  📎" + queuedRow.modelData.files.length : "")
                            color: theme.text2
                            font: Mac.font.callout
                            elide: Text.ElideRight
                        }
                        Row {
                            id: queuedActions
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            MacIconButton {
                                small: true
                                icon: "edit"
                                toolTip: qsTr("Edit Queued Message")
                                onClicked: root.editQueued(queuedRow.index)
                            }
                            MacIconButton {
                                small: true
                                icon: "close"
                                toolTip: qsTr("Remove from Queue")
                                onClicked: backend.removeQueued(queuedRow.index)
                            }
                        }
                    }
                }
            }

            // files going with the message
            Item {
                visible: backend.attachments.length > 0
                width: parent.width
                height: visible ? files.implicitHeight + 12 : 0
                Flow {
                    id: files
                    x: 12
                    y: 12
                    width: parent.width - 24
                    spacing: 6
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
            }

            ScrollView {
                id: scroll
                width: parent.width
                height: Math.min(Math.max(input.implicitHeight, root.centered ? Mac.d(52, 42) : Mac.d(35, 30)), 220)
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

                TextArea {
                    id: input
                    background: Item {}
                    wrapMode: TextEdit.Wrap
                    color: theme.text
                    selectionColor: Qt.alpha(theme.accent, 0.3)
                    selectedTextColor: theme.text
                    font: Mac.font.message
                    leftPadding: Mac.d(14, 12)
                    rightPadding: Mac.d(14, 12)
                    topPadding: Mac.d(12, 9)
                    bottomPadding: 2
                    placeholderText: ""

                    Text {
                        x: input.leftPadding
                        y: input.topPadding
                        visible: input.text.length === 0 && !input.preeditText
                        text: backend.busy ? qsTr("Queue a message for when Jarvis is done") : qsTr("Message Jarvis")
                        color: theme.text3
                        font: input.font
                    }

                    Keys.onPressed: (event) => {
                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            if (event.modifiers & Qt.ShiftModifier) input.insert(input.cursorPosition, "\n")
                            else root.submit()
                            event.accepted = true
                        } else if (event.matches(StandardKey.Paste)) {
                            if (backend.pasteAttachment()) event.accepted = true
                        }
                    }
                }
            }

            Text {
                visible: root.hint.length > 0
                x: 14
                width: parent.width - 28
                text: root.hint
                color: theme.text2
                font: Mac.font.callout
                wrapMode: Text.Wrap
                Timer { id: hintTimer; interval: 6000; onTriggered: root.hint = "" }
            }

            // attach, dictate, commands, the model; send on the right
            Item {
                width: parent.width
                height: Mac.d(40, 34)
                Row {
                    x: 8
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    MacIconButton {
                        small: true
                        icon: "clip"
                        toolTip: qsTr("Attach Files, or Paste or Drop Them Here")
                        shortcut: mod + "O"
                        onClicked: backend.pickAttachments()
                    }
                    MacIconButton {
                        small: true
                        icon: "mic"
                        active: backend.dictating
                        toolTip: backend.dictating ? qsTr("Listening… Click to Finish") : qsTr("Dictate")
                        shortcut: backend.canDictate ? mod + "D" : ""
                        onClicked: root.dictate()
                    }
                    MacIconButton {
                        id: slash
                        small: true
                        icon: "slash"
                        toolTip: qsTr("Commands and Skills")
                        onClicked: commandsMenu.show()
                    }
                    Item { width: 2; height: 1 }
                    MacModelSwitcher { anchors.verticalCenter: parent.verticalCenter }
                }

                // Send, or Stop while Jarvis is working (Esc stops too).
                Item {
                    id: send
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: Mac.d(28, 24)
                    height: Mac.d(28, 24)
                    readonly property bool lit: backend.busy || root.canSend
                    Accessible.role: Accessible.Button
                    Accessible.name: root.stopShown ? qsTr("Stop") : backend.busy ? qsTr("Queue") : qsTr("Send")
                    Accessible.onPressAction: root.stopShown ? backend.stop() : root.submit()
                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        color: send.lit ? theme.accent : theme.fillPressed
                    }
                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        visible: send.lit && (sendTap.pressed || sendHover.hovered)
                        color: Qt.rgba(0, 0, 0, sendTap.pressed ? 0.18 : 0.08)
                    }
                    Rectangle {
                        visible: root.stopShown
                        anchors.centerIn: parent
                        width: 10
                        height: 10
                        radius: 2
                        color: theme.onAccent
                    }
                    IconGlyph {
                        visible: !root.stopShown
                        anchors.centerIn: parent
                        name: "up"
                        size: 15
                        lineWidth: 2.2
                        color: send.lit ? theme.onAccent : theme.text3
                    }
                    HoverHandler { id: sendHover }
                    TapHandler { id: sendTap; onTapped: root.stopShown ? backend.stop() : root.submit() }
                    MacToolTip {
                        visible: sendHover.hovered
                        text: root.stopShown ? qsTr("Stop") : backend.busy ? qsTr("Queue") : qsTr("Send")
                        shortcut: root.stopShown ? "esc" : "↩"
                    }
                }
            }
        }
    }

    // The slash commands and skills Claude Code has here; picking one puts it
    // in the message box. "All Commands…" opens the Commands page.
    MacMenu {
        id: commandsMenu
        minimumWidth: 260
        function show() {
            refresh()
            popupAt(slash, 0, -implicitHeight - 6)
        }
        function refresh() {
            const list = []
            for (const c of kit.slashCommands(backend.currentFolder))
                list.push({ text: "/" + c.name, name: c.name })
            if (list.length === 0) list.push({ text: qsTr("No Commands or Skills Yet"), enabled: false })
            list.push({ separator: true })
            list.push({ text: qsTr("All Commands…"), all: true })
            model = list
        }
        onTriggered: (index, item) => {
            if (item.all) { if (typeof win !== "undefined") win.showView("commands") }
            else root.setText("/" + item.name + " ")
        }
    }
}
