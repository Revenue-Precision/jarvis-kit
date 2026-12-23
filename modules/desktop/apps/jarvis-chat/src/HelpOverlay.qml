import QtQuick
import QtQuick.Layouts
import "mac"

// Every shortcut, shown with ? (when not typing), F1, or Ctrl+/ (⌘/ on a Mac).
// On a Mac it is a sheet grouped as Chat, Navigation, Agents, Voice and
// Window, with the Mac key glyphs (⌘ ⌥ ⇧ ⌃ ↩).
Item {
    id: root
    signal dismissed()
    readonly property bool hasProgress: (kit.better.projects || []).length > 0

    Loader {
        anchors.fill: parent
        sourceComponent: isMac ? macHelp : linuxHelp
    }

    Component {
        id: linuxHelp
        Rectangle {
            id: linuxRoot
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
            ]).concat(root.hasProgress ? [["P", qsTr("Progress: pin a project to the top")]] : []).concat([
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
                        model: linuxRoot.shortcuts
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
    }

    Component {
        id: macHelp
        Rectangle {
            id: macRoot
            color: Qt.rgba(0, 0, 0, theme.dark ? 0.30 : 0.12)
            // The Mac look on Linux: the keycaps say Ctrl, Super, Alt (MacKeycap); the views
            // have Ctrl+1–0 and the desktop keys are the kit's Hyprland ones.
            readonly property bool onMac: Qt.platform.os === "osx" || Qt.platform.os === "macos"
            // [group, [[keys, what], ...]]: keys are glyphs, one keycap each.
            readonly property var leftGroups: [
                [qsTr("Chat"), [
                    [["↩"], qsTr("Send the message")],
                    [["⇧", "↩"], qsTr("New line in the message")],
                    [["esc"], qsTr("Stop Jarvis")],
                    [["⌘", "N"], qsTr("New Chat")],
                    [["⌘", "O"], qsTr("Attach files")],
                    [["⌘", "V"], qsTr("Paste text, an image, or files")],
                ].concat(backend.canDictate ? [[["⌘", "D"], qsTr("Dictate with Superwhisper")]] : [])],
                [qsTr("Window"), [
                    [["⌃", "⌘", "S"], qsTr("Show or hide the sidebar")],
                    [["⌘", ","], qsTr("Settings")],
                    [["⌘", "/"], qsTr("Keyboard Shortcuts")],
                    [["⌘", "P"], qsTr("Command palette")],
                    [["⌘", "Q"], qsTr("Quit")],
                ]],
            ]
            readonly property var rightGroups: [
                [qsTr("Navigation"), [
                    [["⌘", "K"], qsTr("Search or type a command")],
                    [["⌘", "F"], qsTr("Find a chat")],
                    [["⌘", "J"], qsTr("Notifications")],
                ].concat(kit.available ? (macRoot.onMac || isWindows ? [[["⌘", backend.showPictures ? "1–8" : "1–7"], backend.showPictures ? qsTr("Today, Work, Agents, Night, Usage, For You, Timeline, Pictures") : qsTr("Today, Work, Agents, Night, Usage, For You, Timeline")]]
                                                        : [[["⌘", "1–0"], qsTr("Today, Work, Agents, Night, Usage, For You, Timeline, Pictures, Commands, Controls (the digit alone when not typing)")]])
                                       : (backend.showPictures ? [[["⌘", "8"], qsTr("Pictures")]] : []))
                 .concat(root.hasProgress ? [[["P"], qsTr("Progress: pin a project to the top")]] : [])
                 .concat([[["esc"], qsTr("Back to the chat")]])],
            ].concat(kit.available ? [
                [qsTr("Agents"), [
                    [["?"], qsTr("The Agents page's own keys")],
                    [["⌘", "R"], qsTr("Refresh")],
                ]],
                // The Jarvis keys: the talk key's on Windows (no key looks at a window there), Hammerspoon's on a Mac, Hyprland's on Linux.
                [qsTr("Voice"), isWindows ? [
                    [["Win", "Alt", "V"], qsTr("Hold to talk to Jarvis")],
                    [["Win", "Alt", "."], qsTr("Stop Talking")],
                    [["Win", "Alt", "H"], qsTr("Mute or unmute")],
                ] : macRoot.onMac ? [
                    [["⌃", "⌥", "V"], qsTr("Hold to talk to Jarvis")],
                    [["⌃", "⌥", "L"], qsTr("Look at This Window")],
                    [["⌃", "⌥", "."], qsTr("Stop Talking")],
                ] : [
                    [["Super", "Alt", "V"], qsTr("Hold to talk to Jarvis")],
                    [["Super", "Alt", "J"], qsTr("Type to Jarvis")],
                    [["Super", "."], qsTr("Stop Talking")],
                ]],
            ] : [])

            TapHandler { onTapped: root.dismissed() }

            Item {
                width: 1; height: 1
                MacShadow { x: sheet.x; y: sheet.y; width: sheet.width; height: sheet.height; radius: Mac.radius.sheet; shadow: Mac.shadow.modal }
            }
            Rectangle {
                id: sheet
                x: Math.round((parent.width - width) / 2)
                y: Math.min(Mac.size.toolbar, Math.max(12, (parent.height - height) / 2))
                width: Math.min(560, parent.width - 48)
                height: content.implicitHeight + 48
                radius: Mac.radius.sheet
                color: theme.surfaceRaised
                border.width: 0.5
                border.color: Mac.shadow.hairline
                TapHandler {}

                Column {
                    id: content
                    x: 24
                    y: 24
                    width: parent.width - 48
                    spacing: 16
                    Text {
                        text: qsTr("Keyboard Shortcuts")
                        color: theme.text
                        font: Mac.font.title3
                    }
                    Row {
                        width: parent.width
                        spacing: 24
                        Repeater {
                            model: [macRoot.leftGroups, macRoot.rightGroups]
                            Column {
                                required property var modelData
                                width: (content.width - 24) / 2
                                spacing: 14
                                Repeater {
                                    model: parent.modelData
                                    Column {
                                        required property var modelData
                                        width: parent.width
                                        spacing: 2
                                        Text {
                                            text: modelData[0]
                                            color: theme.text2
                                            font: Mac.font.sectionLabel
                                            height: 20
                                            verticalAlignment: Text.AlignVCenter
                                        }
                                        Repeater {
                                            model: parent.modelData[1]
                                            Item {
                                                required property var modelData
                                                width: parent.width
                                                height: 26
                                                Text {
                                                    anchors.left: parent.left
                                                    anchors.right: keys.left
                                                    anchors.rightMargin: 8
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: modelData[1]
                                                    color: theme.text
                                                    font: Mac.font.body
                                                    elide: Text.ElideRight
                                                }
                                                Row {
                                                    id: keys
                                                    anchors.right: parent.right
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    spacing: 3
                                                    Repeater {
                                                        model: Mac.keycaps(parent.parent.modelData[0])
                                                        MacKeycap { required property var modelData; text: modelData }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    Row {
                        spacing: 4
                        Text { text: qsTr("Press"); color: theme.text2; font: Mac.font.callout; anchors.verticalCenter: parent.verticalCenter }
                        MacKeycap { text: "esc"; small: true }
                        Text { text: qsTr("to close."); color: theme.text2; font: Mac.font.callout; anchors.verticalCenter: parent.verticalCenter }
                    }
                }
            }
        }
    }
}
