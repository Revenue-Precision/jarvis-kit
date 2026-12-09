import QtQuick
import "../mac"

// Settings › Island: the island at the top of the screen and the rings behind
// the windows (the Jarvis menu's "Rings Behind the Windows"), and animation,
// which follows the Mac's own Reduce Motion.
Column {
    id: pane
    spacing: 18
    width: parent ? parent.width : Mac.size.settingsForm
    readonly property var s: kit.status
    Component.onCompleted: if (kit.available) kit.refresh()

    KitMissing { visible: !kit.available && !isWindows; what: qsTr("The island and the rings") }

    SettingsGroup {
        visible: kit.available && !isWindows   // the island is the Mac's; Windows keeps Animation below
        title: qsTr("Island and rings")
        footnote: qsTr("The island grows out of the top of the screen while Jarvis listens, works or answers, and hides when nothing needs you.")
        SettingsSwitchRow {
            title: qsTr("Rings behind the windows")
            description: qsTr("The Jarvis rings on the desktop, behind your windows. Off: only the island.")
            value: !!pane.s.theme
            onToggled: (on) => kit.setSwitch("theme", on)
        }
    }

    SettingsGroup {
        title: qsTr("Animation")
        SettingsRow {
            title: qsTr("Reduce motion")
            description: isWindows ? qsTr("Jarvis follows Windows: Settings › Accessibility › Visual effects › Animation effects.")
                                   : qsTr("Jarvis follows your Mac: System Settings › Accessibility › Display › Reduce Motion.")
            SettingsStatus {
                anchors.verticalCenter: parent.verticalCenter
                status: ""
                text: theme.reduceMotion ? qsTr("On") : qsTr("Off")
            }
            MacButton {
                anchors.verticalCenter: parent.verticalCenter
                size: "small"
                text: qsTr("Open Accessibility…")
                onClicked: Qt.openUrlExternally(isWindows ? "ms-settings:easeofaccess-visualeffects"
                                                          : "x-apple.systempreferences:com.apple.preference.universalaccess?Seeing_Display")
            }
        }
    }
}
