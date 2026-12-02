import QtQuick
import QtQuick.Layouts

// Every shortcut, shown with ? (when not typing), F1, or Ctrl+/ (⌘/ on a Mac).
Rectangle {
    id: root
    signal dismissed()
    color: Qt.rgba(0, 0, 0, theme.dark ? 0.5 : 0.2)

    // Ctrl is Command on a Mac (mod says which); dictation only where there is one.
    readonly property var shortcuts: [
        ["Enter", qsTr("Send the message")],
        ["Shift+Enter", qsTr("New line in the message")],
        ["Esc", qsTr("Back out: close, then back to the chat, then stop Jarvis")],
        [mod + "N", qsTr("New chat")],
        [mod + "K", qsTr("Search chats")],
        [mod + "O", qsTr("Attach files")],
        [mod + "V", qsTr("Paste text, an image, or files")],
    ].concat(backend.canDictate ? [[mod + "D", qsTr("Dictate with Superwhisper")]] : []).concat([
        [mod + "P", qsTr("Command palette: do anything")],
        [mod + "J", qsTr("Notifications")],
        [mod + "1…9, 0", qsTr("Switch views (1…9 alone when not typing)")],
        ["↑ ↓  ← →", qsTr("Timeline: move, change the filter; Enter opens")],
        ["Tab", qsTr("Move between buttons; Enter or Space presses")],
        [mod + "B", qsTr("Show or hide the chat list")],
        [mod + ",", qsTr("Settings")],
        ["? / F1", qsTr("Show these shortcuts")],
        [mod + "Q", qsTr("Quit")],
    ])

    TapHandler { onTapped: root.dismissed() }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(460, parent.width - 48)
        height: column.implicitHeight + theme.sp(40)
        radius: theme.radiusLg
        color: theme.elevated
        border.color: theme.borderStrong
        Shadow { radius: parent.radius; spread: 24; offset: 12 }
        TapHandler {}

        ColumnLayout {
            id: column
            anchors.fill: parent
            anchors.margins: theme.sp(20)
            spacing: theme.sp(6)
            Text {
                text: qsTr("Keyboard shortcuts")
                color: theme.strong
                font.pixelSize: theme.textLg
                font.weight: Font.DemiBold
                Layout.bottomMargin: theme.sp(6)
            }
            Repeater {
                model: root.shortcuts
                RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: theme.sp(8)
                    Text {
                        Layout.fillWidth: true
                        text: modelData[1]
                        color: theme.foreground
                        font.pixelSize: theme.textMd
                    }
                    Keycap { text: modelData[0] }
                }
            }
        }
    }
}
