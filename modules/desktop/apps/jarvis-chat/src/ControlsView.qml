import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "settings"

// The bar panel's switches. Each one runs jarvis-ctl, exactly as the panel
// does, so the two always agree. On a Mac these live in Settings › Voice,
// Island and Advanced; reached here (--view controls) the page shows those panes.
KitPage {
    icon: "toggle"
    id: page
    // On a Mac these live in Settings (its panes below); the Mac look on Linux keeps this page's own content.
    readonly property bool macPanes: isMac && (Qt.platform.os === "osx" || Qt.platform.os === "macos")
    title: qsTr("Controls")
    canRefresh: true
    onRefreshRequested: kit.refresh()
    Component.onCompleted: kit.refresh()

    readonly property var s: kit.status

    SectionTitle { visible: !page.macPanes; text: qsTr("Listening") }
    SwitchRow {
        visible: !page.macPanes
        title: qsTr("Voice replies")
        description: page.macPanes ? qsTr("Jarvis talks back (⌃⌥. stops it)") : isWindows ? qsTr("Jarvis talks back (Win+Alt+. stops it)")
                    : qsTr("Jarvis talks back (SUPER+. stops it)")
        value: !!page.s.voice
        onToggled: (checked) => kit.setSwitch("voice", checked)
    }
    SwitchRow {
        visible: !page.macPanes && !isWindows
        title: qsTr("Wake word")
        description: page.macPanes ? qsTr("Listen for “Hey Jarvis” on the mic (experimental on a Mac)") : qsTr("Listen for “Hey Jarvis” on the mic")
        value: !!page.s.wake
        onToggled: (checked) => kit.setSwitch("wake", checked)
    }
    SwitchRow {
        visible: !page.macPanes && !isWindows
        title: qsTr("Hand gestures")
        description: page.s.saverHolding ? qsTr("Paused by battery saver until you plug in")
                   : page.macPanes ? qsTr("The camera watches for swipes, palm and thumbs (experimental on a Mac)")
                           : qsTr("The camera watches for swipes, palm and thumbs")
        value: !!page.s.gestures
        onToggled: (checked) => kit.setSwitch("gestures", checked)
    }
    SwitchRow {
        visible: !page.macPanes && !isWindows
        title: qsTr("Battery saver")
        description: page.s.onBattery ? qsTr("Pause gestures while unplugged (on battery now)")
                                      : qsTr("Pause gestures while unplugged")
        value: !!page.s.saver
        onToggled: (checked) => kit.setSwitch("saver", checked)
    }

    // On a Mac the same switch is the Jarvis menu's "Rings Behind the Windows"; off is the island only.
    SectionTitle { visible: !page.macPanes && !isWindows; text: page.macPanes ? qsTr("Island and rings") : qsTr("HUD") }
    SwitchRow {
        visible: !page.macPanes && !isWindows
        title: page.macPanes ? qsTr("Rings behind the windows") : qsTr("Theme mode")
        description: page.macPanes ? qsTr("The Jarvis rings on the desktop, behind your windows. Off: only the island at the top of the screen")
                           : qsTr("Jarvis behind see-through windows")
        value: !!page.s.theme
        onToggled: (checked) => kit.setSwitch("theme", checked)
    }
    RowLayout {
        visible: !page.macPanes && !isWindows
        Layout.fillWidth: true
        spacing: theme.sp(8)
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3
            Text { text: qsTr("Animation"); color: theme.strong; font.pixelSize: theme.textBase; font.weight: Font.Medium }
            Text {
                Layout.fillWidth: true
                text: page.s.motion === "off" ? qsTr("Never animates (lowest power)")
                    : page.s.motion === "on" ? qsTr("Always animated (uses about 10 W more)")
                    : qsTr("Still while idle, moves when Jarvis is active")
                color: theme.muted
                font.pixelSize: theme.textSm
                wrapMode: Text.Wrap
            }
        }
        Segmented {
            options: [{ value: "auto", label: qsTr("Auto") }, { value: "off", label: qsTr("Still") }, { value: "on", label: qsTr("Always") }]
            current: page.s.motion || "auto"
            onPicked: (value) => kit.setMotion(value)
        }
    }

    SectionTitle { visible: !page.macPanes && !isWindows; text: qsTr("Work") }
    SwitchRow {
        visible: !page.macPanes && !isWindows
        title: qsTr("Task nudges")
        description: qsTr("Reminders when you drift onto other windows")
        value: !!page.s.nudges
        onToggled: (checked) => kit.setSwitch("nudges", checked)
    }

    // Mac: the Settings panes
    Loader {
        active: page.macPanes
        visible: page.macPanes
        Layout.fillWidth: true
        Layout.maximumWidth: 560
        sourceComponent: Column {
            spacing: 18
            VoicePane { width: parent.width }
            IslandPane { width: parent.width }
            AdvancedPane { width: parent.width; showHelp: false }
        }
    }

    Timer { interval: 3000; running: page.visible; repeat: true; onTriggered: kit.refresh() }
}
