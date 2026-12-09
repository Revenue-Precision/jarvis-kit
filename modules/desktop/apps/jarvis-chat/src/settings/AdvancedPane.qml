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
                                             : qsTr("The camera watches for swipes, palm and thumbs (experimental on a Mac).")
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
                                   : qsTr("Ask Jarvis to check your setup, or choose Jarvis menu › Help › Check Jarvis.")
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
                                   : qsTr("Jarvis sends emails or messages only when you say “send”. ⌃⌥⇧P turns camera and mic listening off; Pause Jarvis in the Jarvis menu stops every Claude call until you resume.")
        }
    }
}
