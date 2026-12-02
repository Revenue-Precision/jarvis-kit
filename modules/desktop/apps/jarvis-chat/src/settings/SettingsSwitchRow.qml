import QtQuick
import "../mac"

// A setting that is on or off: the Mac switch on the right. The switch shows
// `value` and asks for a change through toggled(); it never keeps its own state.
//     SettingsSwitchRow { title: qsTr("Wake word"); value: !!kit.status.wake; onToggled: (on) => kit.setSwitch("wake", on) }
SettingsRow {
    id: root
    property bool value: false
    property bool switchEnabled: true
    signal toggled(bool checked)

    MacSwitch {
        id: control
        enabled: root.switchEnabled
        checked: root.value
        onToggled: (on) => {
            root.toggled(on)
            checked = Qt.binding(() => root.value)
        }
    }
}
