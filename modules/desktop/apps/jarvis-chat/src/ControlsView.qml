import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "settings"

// The bar panel's switches. Each one runs jarvis-ctl, exactly as the panel
// does, so the two always agree. On a Mac these live in Settings › Voice,
// Island and Advanced; reached here (--view controls) the page shows those panes.
KitPage {
    id: page
    title: qsTr("Controls")
    canRefresh: true
    onRefreshRequested: kit.refresh()
    Component.onCompleted: kit.refresh()

    readonly property var s: kit.status

    SectionTitle { visible: !isMac; text: qsTr("Listening") }
    SwitchRow {
        visible: !isMac
        title: qsTr("Voice replies")
        description: isMac ? qsTr("Jarvis talks back (⌃⌥. stops it)") : isWindows ? qsTr("Jarvis talks back (Win+Alt+. stops it)")
                    : qsTr("Jarvis talks back (SUPER+. stops it)")
        value: !!page.s.voice
        onToggled: (checked) => kit.setSwitch("voice", checked)
    }
    SwitchRow {
        visible: !isMac && !isWindows
        title: qsTr("Wake word")
        description: isMac ? qsTr("Listen for “Hey Jarvis” on the mic (experimental on a Mac)") : qsTr("Listen for “Hey Jarvis” on the mic")
        value: !!page.s.wake
        onToggled: (checked) => kit.setSwitch("wake", checked)
    }
    SwitchRow {
        visible: !isMac && !isWindows
        title: qsTr("Hand gestures")
        description: page.s.saverHolding ? qsTr("Paused by battery saver until you plug in")
                   : isMac ? qsTr("The camera watches for swipes, palm and thumbs (experimental on a Mac)")
                           : qsTr("The camera watches for swipes, palm and thumbs")
        value: !!page.s.gestures
        onToggled: (checked) => kit.setSwitch("gestures", checked)
    }
    SwitchRow {
        visible: !isMac && !isWindows
        title: qsTr("Battery saver")
        description: page.s.onBattery ? qsTr("Pause gestures while unplugged (on battery now)")
                                      : qsTr("Pause gestures while unplugged")
        value: !!page.s.saver
        onToggled: (checked) => kit.setSwitch("saver", checked)
    }

    // On a Mac the same switch is the Jarvis menu's "Rings Behind the Windows"; off is the island only.
    SectionTitle { visible: !isMac && !isWindows; text: isMac ? qsTr("Island and rings") : qsTr("HUD") }
    SwitchRow {
        visible: !isMac && !isWindows
        title: isMac ? qsTr("Rings behind the windows") : qsTr("Theme mode")
        description: isMac ? qsTr("The Jarvis rings on the desktop, behind your windows. Off: only the island at the top of the screen")
                           : qsTr("Jarvis behind see-through windows")
        value: !!page.s.theme
        onToggled: (checked) => kit.setSwitch("theme", checked)
    }
    RowLayout {
        visible: !isMac && !isWindows
        Layout.fillWidth: true
        spacing: 12
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3
            Text { text: qsTr("Animation"); color: theme.strong; font.pixelSize: 14; font.weight: Font.Medium }
            Text {
                Layout.fillWidth: true
                text: page.s.motion === "off" ? qsTr("Never animates (lowest power)")
                    : page.s.motion === "on" ? qsTr("Always animated (uses about 10 W more)")
                    : qsTr("Still while idle, moves when Jarvis is active")
                color: theme.muted
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }
        }
        Row {
            spacing: 6
            Repeater {
                model: [{ value: "auto", label: qsTr("Auto") }, { value: "off", label: qsTr("Still") }, { value: "on", label: qsTr("Always") }]
                delegate: ActionButton {
                    required property var modelData
                    small: true
                    primary: (page.s.motion || "auto") === modelData.value
                    text: modelData.label
                    onClicked: kit.setMotion(modelData.value)
                }
            }
        }
    }

    SectionTitle { visible: !isMac && !isWindows; text: qsTr("Work") }
    SwitchRow {
        visible: !isMac && !isWindows
        title: qsTr("Task nudges")
        description: qsTr("Reminders when you drift onto other windows")
        value: !!page.s.nudges
        onToggled: (checked) => kit.setSwitch("nudges", checked)
    }

    // Mac: the Settings panes
    Loader {
        active: isMac
        visible: isMac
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
