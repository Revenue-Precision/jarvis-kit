import QtQuick
import ".."
import "../mac"
import "../mac/Keys.js" as KeyNames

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
        KeyNames.onMac() || isWindows ? [backend.showPictures ? qsTr("Today, Work, Agents, Night, Usage, For You, Timeline, Pictures") : qsTr("Today, Work, Agents, Night, Usage, For You, Timeline"), backend.showPictures ? "⌘1 – ⌘8" : "⌘1 – ⌘7"]
                     : [qsTr("Today, Work, Agents, Night, Usage, For You, Timeline, Pictures, Commands, Controls"),
                        "Ctrl+1 – Ctrl+0"],
        [qsTr("Notifications"), "⌘J"],
        [qsTr("Show or Hide the Sidebar"), "⌃⌘S"],
        [qsTr("Refresh the View"), "⌘R"],
        [qsTr("Attach Files"), "⌘O"],
        [qsTr("Send · New Line"), "↩ · ⇧↩"],
        [qsTr("Stop Jarvis"), "esc"],
        [qsTr("Settings"), "⌘,"],
        [qsTr("Keyboard Shortcuts"), "⌘/"],
    ]
    // Linux: the kit's desktop keys (Hyprland), as the Guide says them.
    readonly property var linuxKeys: [
        [qsTr("Hold to talk"), "Super+Alt+V"],
        [qsTr("Type to Jarvis (the quick box)"), "Super+Alt+J"],
        [qsTr("Stop talking"), "Super+."],
        [qsTr("Keep it quiet"), "Super+Shift+H"],
        [qsTr("Camera and mic listening off or on"), "Super+Shift+P"],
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
            text: Mac.windows ? Mac.keys(krow.keys) : KeyNames.label(krow.keys)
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
        title: isWindows ? Mac.pc(qsTr("Anywhere on your Mac")) : KeyNames.onMac() ? qsTr("Anywhere on your Mac") : qsTr("Anywhere on the desktop")
        footnote: isWindows ? qsTr("The Jarvis keys, from the kit. To change one, set it in ~/.config/jarvis/kit.env (for example JARVIS_WIN_KEY_TALK); a key another program already holds is left alone, and a notification says so.")
                            : KeyNames.onMac() ? qsTr("The Jarvis keys, from the kit. To change them, set mod in ~/.config/jarvis/mac.lua; a key that's already taken is left alone and listed in the Jarvis menu.")
                               : qsTr("The Jarvis keys, from the kit's Hyprland bindings.")
        Repeater {
            model: KeyNames.onMac() || isWindows ? pane.macKeys : pane.linuxKeys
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
