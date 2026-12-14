import QtQuick
import ".."
import "../mac"

// Settings › Shortcuts: the keys in Jarvis Chat, the Jarvis keys anywhere on
// the Mac (Hammerspoon, the kit) or in Windows (jarvis-talkkey), then the
// one-click commands and things to ask (CommandsPane). Keys are glyph strings,
// as in menus; Windows shows them written out (Mac.keys).
Column {
    id: pane
    spacing: 18
    width: parent ? parent.width : Mac.size.settingsForm
    signal promptChosen(string text)
    signal shortcutsRequested()

    readonly property var appKeys: [
        [qsTr("New Chat"), "⌘N"],
        [qsTr("Search or Run a Command"), "⌘K"],
        [qsTr("Find a Chat"), "⌘F"],
        [qsTr("Today, Work, Agents, Night, Usage"), "⌘1 – ⌘5"],
        [qsTr("Show or Hide the Sidebar"), "⌃⌘S"],
        [qsTr("Refresh the View"), "⌘R"],
        [qsTr("Attach Files"), "⌘O"],
        [qsTr("Send · New Line"), "↩ · ⇧↩"],
        [qsTr("Stop Jarvis"), "esc"],
        [qsTr("Settings"), "⌘,"],
        [qsTr("Keyboard Shortcuts"), "⌘/"],
    ]
    readonly property var macKeys: isWindows ? [
        [qsTr("Hold to talk"), "Win+Alt+V"],
        [qsTr("Stop talking"), "Win+Alt+."],
        [qsTr("Mute or unmute"), "Win+Alt+H"],
        [qsTr("Microphone off or on"), "Win+Alt+P"],
    ] : [
        [qsTr("Hold to talk"), "⌃⌥V"],
        [qsTr("Type to Jarvis"), "⌃⌥H"],
        [qsTr("Look at this window"), "⌃⌥L"],
        [qsTr("Needs you"), "⌃⌥N"],
        [qsTr("Stop talking"), "⌃⌥."],
        [qsTr("Mute or unmute"), "⌃⌥⇧M"],
        [qsTr("Camera and mic listening off or on"), "⌃⌥⇧P"],
    ]

    component KeyRow: SettingsRow {
        id: krow
        property string keys
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: Mac.keys(krow.keys)
            color: theme.text2
            font.pixelSize: 13
            font.letterSpacing: 0.5
        }
    }

    SettingsGroup {
        objectName: "appKeysGroup"
        title: qsTr("In Jarvis Chat")
        Repeater {
            model: pane.appKeys
            delegate: KeyRow { required property var modelData; title: modelData[0]; keys: modelData[1] }
        }
        KeyRow { visible: backend.canDictate; title: qsTr("Dictate"); keys: "⌘D" }
    }

    SettingsGroup {
        visible: kit.available
        title: Mac.pc(qsTr("Anywhere on your Mac"))
        footnote: isWindows ? qsTr("The Jarvis keys, from the kit. To change one, set it in ~/.config/jarvis/kit.env (for example JARVIS_WIN_KEY_TALK); a key another program already holds is left alone, and a notification says so.")
                            : qsTr("The Jarvis keys, from the kit. To change them, set mod in ~/.config/jarvis/mac.lua; a key that's already taken is left alone and listed in the Jarvis menu.")
        Repeater {
            model: pane.macKeys
            delegate: KeyRow { required property var modelData; title: modelData[0]; keys: modelData[1] }
        }
    }

    Item {
        width: parent.width
        height: sheetButton.height
        MacButton {
            id: sheetButton
            anchors.right: parent.right
            icon: "keyboard"
            text: qsTr("Show the Shortcut Sheet")
            onClicked: pane.shortcutsRequested()
        }
    }

    CommandsPane { onPromptChosen: (text) => pane.promptChosen(text) }
}
