import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// A setting with a line of explanation and an on/off switch. The switch shows
// `value` and asks for a change through toggled(); it never keeps its own state.
RowLayout {
    id: root
    property string title
    property string description
    property bool value: false
    signal toggled(bool checked)

    Layout.fillWidth: true
    spacing: theme.sp(8)
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 3
        Text { text: root.title; color: theme.strong; font.pixelSize: theme.textBase; font.weight: Font.Medium }
        Text {
            Layout.fillWidth: true
            visible: root.description.length > 0
            text: root.description
            color: theme.muted
            font.pixelSize: theme.textSm
            wrapMode: Text.Wrap
        }
    }
    Toggle {
        id: control
        checked: root.value
        onToggled: {
            root.toggled(checked)
            checked = Qt.binding(() => root.value)
        }
    }
}
