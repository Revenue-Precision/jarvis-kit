import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// The bar panel's switches. Each one runs jarvis-ctl, exactly as the panel
// does, so the two always agree.
KitPage {
    icon: "toggle"
    id: page
    title: qsTr("Controls")
    canRefresh: true
    onRefreshRequested: kit.refresh()
    Component.onCompleted: kit.refresh()

    readonly property var s: kit.status

    SectionTitle { text: qsTr("Listening") }
    SwitchRow {
        title: qsTr("Voice replies")
        description: qsTr("Jarvis talks back (SUPER+. stops it)")
        value: !!page.s.voice
        onToggled: (checked) => kit.setSwitch("voice", checked)
    }
    SwitchRow {
        title: qsTr("Wake word")
        description: qsTr("Listen for “Hey Jarvis” on the mic")
        value: !!page.s.wake
        onToggled: (checked) => kit.setSwitch("wake", checked)
    }
    SwitchRow {
        title: qsTr("Hand gestures")
        description: page.s.saverHolding ? qsTr("Paused by battery saver until you plug in")
                                         : qsTr("The camera watches for swipes, palm and thumbs")
        value: !!page.s.gestures
        onToggled: (checked) => kit.setSwitch("gestures", checked)
    }
    SwitchRow {
        title: qsTr("Battery saver")
        description: page.s.onBattery ? qsTr("Pause gestures while unplugged (on battery now)")
                                      : qsTr("Pause gestures while unplugged")
        value: !!page.s.saver
        onToggled: (checked) => kit.setSwitch("saver", checked)
    }

    SectionTitle { text: qsTr("HUD") }
    SwitchRow {
        title: qsTr("Theme mode")
        description: qsTr("Jarvis behind see-through windows")
        value: !!page.s.theme
        onToggled: (checked) => kit.setSwitch("theme", checked)
    }
    RowLayout {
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

    SectionTitle { text: qsTr("Work") }
    SwitchRow {
        title: qsTr("Task nudges")
        description: qsTr("Reminders when you drift onto other windows")
        value: !!page.s.nudges
        onToggled: (checked) => kit.setSwitch("nudges", checked)
    }

    Timer { interval: 3000; running: page.visible; repeat: true; onTriggered: kit.refresh() }
}
