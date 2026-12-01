import QtQuick
import QtQuick.Layouts

// Every shortcut, shown with ? (when not typing), F1, or Ctrl+/ (⌘/ on a Mac).
Rectangle {
    id: root
    signal dismissed()
    color: Qt.rgba(0, 0, 0, 0.55)

    // Ctrl is Command on a Mac (mod says which); dictation only where there is one.
    readonly property var shortcuts: [
        [isMac ? "Return" : "Enter", qsTr("Send the message")],
        [isMac ? "Shift+Return" : "Shift+Enter", qsTr("New line in the message")],
        ["Esc", qsTr("Stop Jarvis / close this")],
        [mod + "N", qsTr("New chat")],
        [mod + "K", qsTr("Search chats")],
        [mod + "O", qsTr("Attach files")],
        [mod + "V", qsTr("Paste text, an image, or files")],
    ].concat(backend.canDictate ? [[mod + "D", qsTr("Dictate with Superwhisper")]] : []).concat([
        [mod + "B", qsTr("Show or hide the chat list")],
        [mod + ",", qsTr("Settings")],
        ["? / F1", qsTr("Show these shortcuts")],
        [mod + "Q", qsTr("Quit")],
    ])

    TapHandler { onTapped: root.dismissed() }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(460, parent.width - 48)
        height: column.implicitHeight + 44
        radius: theme.radius
        color: theme.surface
        border.color: theme.selection
        TapHandler {}

        ColumnLayout {
            id: column
            anchors.fill: parent
            anchors.margins: 22
            spacing: 10
            Text {
                text: qsTr("Keyboard shortcuts")
                color: theme.strong
                font.pixelSize: 18
                font.weight: Font.DemiBold
                Layout.bottomMargin: 6
            }
            Repeater {
                model: root.shortcuts
                RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 12
                    Text {
                        Layout.fillWidth: true
                        text: modelData[1]
                        color: theme.foreground
                        font.pixelSize: 13
                    }
                    Rectangle {
                        Layout.preferredHeight: 24
                        Layout.preferredWidth: keyText.implicitWidth + 16
                        radius: Math.min(4, theme.radius)
                        color: theme.background
                        border.color: theme.selection
                        Text {
                            id: keyText
                            anchors.centerIn: parent
                            text: modelData[0]
                            color: theme.strong
                            font.pixelSize: 12
                            font.family: monoFont
                        }
                    }
                }
            }
        }
    }
}
