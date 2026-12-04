import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "mac"

// A setting with a line of explanation and an on/off switch. The switch shows
// `value` and asks for a change through toggled(); it never keeps its own state.
// On a Mac (theme.mac): body and callout type, and the small Mac switch.
RowLayout {
    id: root
    readonly property bool mac: theme.mac === true
    property string title
    property string description
    property bool value: false
    signal toggled(bool checked)

    Layout.fillWidth: true
    spacing: theme.sp(8)
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 3
        Text { text: root.title; color: root.mac ? theme.text : theme.strong; font.pixelSize: root.mac ? 13 : theme.textBase; font.weight: root.mac ? Font.Normal : Font.Medium }
        Text {
            Layout.fillWidth: true
            visible: root.description.length > 0
            text: root.description
            color: root.mac ? theme.text2 : theme.muted
            font.pixelSize: root.mac ? 12 : theme.textSm
            wrapMode: Text.Wrap
        }
    }
    Toggle {
        id: control
        visible: !root.mac
        checked: root.value
        onToggled: {
            root.toggled(checked)
            checked = Qt.binding(() => root.value)
        }
    }
    MacSwitch {
        visible: root.mac
        checked: root.value
        onToggled: (on) => {
            root.toggled(on)
            checked = Qt.binding(() => root.value)
        }
    }
}
