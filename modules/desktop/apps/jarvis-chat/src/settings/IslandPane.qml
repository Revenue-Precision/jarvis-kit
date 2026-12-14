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
    // Linux (the Mac look there): no island; the HUD and its live background, and the kit's
    // own animation setting in place of the Mac's Reduce Motion.
    readonly property bool onMac: Qt.platform.os === "osx" || Qt.platform.os === "macos"
    readonly property var motions: ["auto", "off", "on"]
    Component.onCompleted: if (kit.available) kit.refresh()

    KitMissing { visible: !kit.available && !isWindows; what: pane.onMac ? qsTr("The island and the rings") : qsTr("The HUD and the live background") }

    SettingsGroup {
        visible: kit.available && !isWindows   // the island is the Mac's; Windows keeps Animation below
        title: pane.onMac ? qsTr("Island and rings") : qsTr("HUD")
        footnote: pane.onMac ? qsTr("The island grows out of the top of the screen while Jarvis listens, works or answers, and hides when nothing needs you.") : ""
        SettingsSwitchRow {
            title: pane.onMac ? qsTr("Rings behind the windows") : qsTr("Theme mode")
            description: pane.onMac ? qsTr("The Jarvis rings on the desktop, behind your windows. Off: only the island.")
                                    : qsTr("Jarvis behind see-through windows (the live background)")
            value: !!pane.s.theme
            onToggled: (on) => kit.setSwitch("theme", on)
        }
    }

    SettingsGroup {
        title: qsTr("Animation")
        SettingsRow {
            visible: !pane.onMac && !isWindows && kit.available
            title: qsTr("Animation")
            description: pane.s.motion === "off" ? qsTr("Never animates (lowest power)")
                       : pane.s.motion === "on" ? qsTr("Always animated (uses about 10 W more)")
                       : qsTr("Still while idle, moves when Jarvis is active")
            MacSegmentedControl {
                objectName: "motionControl"
                anchors.verticalCenter: parent.verticalCenter
                Accessible.name: qsTr("Animation")
                model: [qsTr("Auto"), qsTr("Still"), qsTr("Always")]
                currentIndex: Math.max(0, pane.motions.indexOf(pane.s.motion || "auto"))
                onActivated: (i) => {
                    kit.setMotion(pane.motions[i])
                    currentIndex = Qt.binding(() => Math.max(0, pane.motions.indexOf(pane.s.motion || "auto")))
                }
            }
        }
        SettingsRow {
            visible: pane.onMac || isWindows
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
