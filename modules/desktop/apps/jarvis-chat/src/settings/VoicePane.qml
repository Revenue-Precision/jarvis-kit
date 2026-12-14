import QtQuick
import "../mac"

// Settings › Voice: the Controls page's listening switches (voice replies,
// the wake word) and task nudges. Each runs jarvis-ctl, as the menu bar does,
// so the two always agree.
Column {
    id: pane
    spacing: 18
    width: parent ? parent.width : Mac.size.settingsForm
    readonly property var s: kit.status
    readonly property bool onMac: Qt.platform.os === "osx" || Qt.platform.os === "macos"
    Component.onCompleted: if (kit.available) kit.refresh()
    Timer { interval: 3000; running: pane.visible && kit.available; repeat: true; onTriggered: kit.refresh() }

    KitMissing { visible: !kit.available; what: qsTr("Voice replies and the wake word") }

    SettingsGroup {
        visible: kit.available
        title: qsTr("Listening")
        SettingsSwitchRow {
            title: qsTr("Voice replies")
            description: isWindows ? Mac.keys(qsTr("Jarvis talks back. ⌃⌥. stops it.")) : pane.onMac ? qsTr("Jarvis talks back. ⌃⌥. stops it.") : qsTr("Jarvis talks back. SUPER+. stops it.")
            value: !!pane.s.voice
            onToggled: (on) => kit.setSwitch("voice", on)
        }
        SettingsSwitchRow {
            visible: !isWindows   // Windows has the talk key only
            title: qsTr("Wake word")
            description: pane.onMac ? qsTr("Listen for “Hey Jarvis” on the mic (experimental on a Mac).") : qsTr("Listen for “Hey Jarvis” on the mic.")
            value: !!pane.s.wake
            onToggled: (on) => kit.setSwitch("wake", on)
        }
        SettingsRow {
            visible: !!pane.s.speaking
            title: qsTr("Jarvis is talking")
            MacButton {
                anchors.verticalCenter: parent.verticalCenter
                size: "small"
                text: qsTr("Stop Talking")
                onClicked: kit.stopSpeaking()
            }
        }
    }

    SettingsGroup {
        visible: kit.available && !isWindows   // nudges follow the window in front: not on Windows yet
        title: qsTr("Work")
        SettingsSwitchRow {
            title: qsTr("Task nudges")
            description: qsTr("Reminders when you drift onto other windows.")
            value: !!pane.s.nudges
            onToggled: (on) => kit.setSwitch("nudges", on)
        }
    }
}
