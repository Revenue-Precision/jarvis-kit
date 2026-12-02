import QtQuick
import QtQuick.Layouts
import "mac"
import "chat"

// Says what went wrong (or, with good, that something worked), at the bottom
// of the window, for a few seconds. On a Mac (SPEC 4.12): bottom centre, 36
// tall, radius 12, a popover with its shadow, a symbol in the state colour and
// an optional quiet action: show(message, ok, actionText, action) keeps it 6 s
// instead of 4. On a Mac it is centred on the content (right of the sidebar,
// left of the Agents inspector, docked or floating), and in the chat it sits
// 16 above the composer card (the conversation makes room for it, Main.qml).
Item {
    id: root
    // Mac: where the content starts (the sidebar's width while it shows).
    property real contentLeft: 0
    // Mac: the room a pane takes on the content's right (the Agents inspector):
    // the toast is centred on what is left.
    property real contentRight: 0
    // Mac: the chat is on screen, its composer at the bottom.
    property bool overComposer: false
    // Mac, outside the chat: this much at the bottom stays clear (the sidebar's
    // footer, when the toast reaches over the sidebar); the toast sits 16 above it.
    property real bottomClear: 0
    property bool good: false
    property string actionText: ""
    property var action: null
    function show(message, ok, actionText, action) {
        good = !!ok
        label.text = message
        root.actionText = actionText || ""
        root.action = action || null
        opacity = 1
        timer.interval = isMac ? (root.actionText.length > 0 ? 6000 : 4000) : 6000
        timer.restart()
    }

    anchors.horizontalCenter: parent.horizontalCenter
    anchors.horizontalCenterOffset: isMac ? (contentLeft - contentRight) / 2 : 0
    // Mac, the empty chat: the composer sits under the hello and the Try rows reach the
    // window's bottom, so the toast sits 16 under the toolbar, above the hello.
    readonly property bool underToolbar: isMac && overComposer && ChatLayout.welcomeShown
    anchors.bottom: parent.bottom
    // Mac: the composer card floats 16 above the window's bottom; the toast 16 above it.
    anchors.bottomMargin: !isMac ? 120
                        : underToolbar ? parent.height - Mac.size.toolbar - 16 - height
                        : overComposer && !ChatLayout.welcomeShown ? ChatLayout.composerHeight + 32
                        : bottomClear > 0 ? bottomClear + 16 : 32
    width: isMac ? Math.min((macLook.item ? macLook.item.rowWidth : 0) + 28, parent.width - contentLeft - contentRight - 48)
                 : Math.min(row.implicitWidth + 32, parent.width - 48)
    height: isMac ? Math.max(36, (macLook.item ? macLook.item.rowHeight : 0) + 16) : row.implicitHeight + 20
    opacity: 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: isMac ? Mac.motion.base : 180 } }

    Rectangle {
        visible: !isMac
        anchors.fill: parent
        radius: theme.radius
        color: theme.surface
        border.color: Qt.alpha(root.good ? theme.accent : theme.danger, 0.6)

        RowLayout {
            id: row
            anchors.centerIn: parent
            width: parent.width - 32
            spacing: 10
            IconGlyph { name: root.good ? "check" : "alert"; color: root.good ? theme.accent : theme.danger; size: 16 }
            Text {
                id: label
                Layout.fillWidth: true
                color: theme.strong
                font.pixelSize: 13
                wrapMode: Text.Wrap
            }
        }
    }

    // The Mac look, made only on a Mac (Linux keeps the box above, and its
    // accessibility tree, as they were). VoiceOver reads it out as it appears.
    Loader {
        id: macLook
        active: isMac
        anchors.fill: parent
        sourceComponent: Item {
            readonly property real rowWidth: macRow.implicitWidth
            readonly property real rowHeight: macRow.implicitHeight
            Accessible.role: Accessible.AlertMessage
            Accessible.name: label.text
            MacShadow { anchors.fill: parent; radius: Mac.radius.popover; shadow: Mac.shadow.popover }
            Rectangle {
                anchors.fill: parent
                radius: Mac.radius.popover
                color: theme.popover
                border.width: 0.5
                border.color: Mac.shadow.hairline
            }
            RowLayout {
                id: macRow
                anchors.centerIn: parent
                width: parent.width - 28
                spacing: 8
                IconGlyph {
                    name: root.good ? "checkcircle" : "alert"
                    color: root.good ? theme.success : theme.danger
                    size: 16
                }
                Text {
                    Layout.fillWidth: true
                    Layout.maximumWidth: 520
                    text: label.text
                    color: theme.text
                    font: Mac.font.body
                    wrapMode: Text.Wrap
                }
                MacButton {
                    visible: root.actionText.length > 0
                    kind: "link"
                    size: "small"
                    text: root.actionText
                    onClicked: { if (root.action) root.action(); root.opacity = 0 }
                }
            }
        }
    }

    Timer { id: timer; interval: 6000; onTriggered: root.opacity = 0 }
    TapHandler { onTapped: root.opacity = 0 }
}
