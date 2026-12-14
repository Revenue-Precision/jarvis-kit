import QtQuick
import "../mac"

// Settings › Advanced: the camera switches (experimental on a Mac), help
// (the Jarvis Guide, the shortcut sheet, a setup check) and where things live.
Column {
    id: pane
    spacing: 18
    width: parent ? parent.width : Mac.size.settingsForm
    signal promptChosen(string text)
    signal viewRequested(string view)
    signal shortcutsRequested()
    readonly property var s: kit.status
    // Help and Privacy (off where nothing listens for their buttons)
    property bool showHelp: true
    Component.onCompleted: if (kit.available) kit.refresh()

    SettingsGroup {
        visible: kit.available && !isWindows   // no hand gestures on Windows
        title: qsTr("Camera")
        SettingsSwitchRow {
            title: qsTr("Hand gestures")
            description: pane.s.saverHolding ? qsTr("Paused by battery saver until you plug in.")
                                             : Qt.platform.os === "osx" ? qsTr("The camera watches for swipes, palm and thumbs (experimental on a Mac).")
                                                                         : qsTr("The camera watches for swipes, palm and thumbs.")
            value: !!pane.s.gestures
            onToggled: (on) => kit.setSwitch("gestures", on)
        }
        SettingsSwitchRow {
            title: qsTr("Battery saver")
            description: pane.s.onBattery ? qsTr("Pause gestures while unplugged (on battery now).")
                                          : qsTr("Pause gestures while unplugged.")
            value: !!pane.s.saver
            onToggled: (on) => kit.setSwitch("saver", on)
        }
    }

    // What a team install switches on (the default), each with its own switch: jarvis-ctl set <key> on|off.
    SettingsGroup {
        visible: kit.available && pane.s.work !== undefined
        title: qsTr("Team")
        SettingsSwitchRow {
            title: qsTr("Work module")
            description: qsTr("The Gmail and Calendar morning brief, the meeting reminder, the backlog and the night shift.")
            value: !!pane.s.work
            onToggled: (on) => kit.setSwitch("work", on)
        }
        SettingsSwitchRow {
            title: qsTr("Automatic updates")
            description: qsTr("Fetch and install the newest Jarvis twice a day.")
            value: !!pane.s.updates
            onToggled: (on) => kit.setSwitch("updates", on)
        }
        SettingsSwitchRow {
            title: qsTr("Trust my work folder")
            description: qsTr("Claude Code never asks whether to trust a folder under your work folder.")
            value: !!pane.s.trust
            onToggled: (on) => kit.setSwitch("trust", on)
        }
        SettingsSwitchRow {
            title: qsTr("Background jobs may send email")
            description: qsTr("Off, a job writes a draft and tells you. On, it may send, reply and change the calendar when you ask.")
            value: !!pane.s.send
            onToggled: (on) => kit.setSwitch("send", on)
        }
        SettingsSwitchRow {
            title: qsTr("Push Jarvis changes to the kit")
            description: qsTr("Claude commits and pushes what it changes in Jarvis, for people who work on the kit.")
            value: !!pane.s.pushrule
            onToggled: (on) => kit.setSwitch("pushrule", on)
        }
    }

    SettingsGroup {
        visible: pane.showHelp
        title: qsTr("Help")
        SettingsRow {
            icon: "book"
            title: qsTr("Jarvis Guide")
            description: qsTr("How to use Jarvis, in plain words, with things to ask.")
            MacButton {
                anchors.verticalCenter: parent.verticalCenter
                size: "small"
                text: qsTr("Open Guide")
                onClicked: pane.viewRequested("guide")
            }
        }
        SettingsRow {
            icon: "keyboard"
            title: qsTr("Keyboard shortcuts")
            description: qsTr("Every key, on one sheet.")
            MacButton {
                anchors.verticalCenter: parent.verticalCenter
                size: "small"
                text: qsTr("Show")
                onClicked: pane.shortcutsRequested()
            }
        }
        SettingsRow {
            icon: "help"
            title: qsTr("Something off?")
            description: isWindows ? qsTr("Ask Jarvis to check your setup, or run jarvis-kit doctor in Git Bash.")
                                   : Qt.platform.os === "osx" ? qsTr("Ask Jarvis to check your setup, or choose Jarvis menu › Help › Check Jarvis.") : qsTr("Ask Jarvis to check your setup, or run jarvis doctor in a terminal.")
            MacButton {
                anchors.verticalCenter: parent.verticalCenter
                size: "small"
                text: qsTr("Ask Jarvis")
                onClicked: pane.promptChosen(qsTr("What's wrong with my setup?"))
            }
        }
    }

    SettingsGroup {
        visible: pane.showHelp
        title: qsTr("Privacy")
        SettingsRow {
            icon: "shield"
            title: qsTr("Sending and listening")
            description: isWindows ? qsTr("Jarvis sends emails or messages only when you say “send”. Win+Alt+P turns Jarvis's microphone off; in Git Bash, jarvis-ctl pause stops every Claude call until jarvis-ctl resume.")
                                   : Qt.platform.os === "osx" ? qsTr("Jarvis sends emails or messages only when you say “send”. ⌃⌥⇧P turns camera and mic listening off; Pause Jarvis in the Jarvis menu stops every Claude call until you resume.")
                                                 : qsTr("Jarvis sends emails or messages only when you say “send”. SUPER+SHIFT+P turns camera and mic listening off; jarvis-ctl pause in a terminal stops every Claude call until jarvis-ctl resume.")
        }
    }
}
