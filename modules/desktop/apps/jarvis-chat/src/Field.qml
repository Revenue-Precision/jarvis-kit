import QtQuick
import QtQuick.Controls.Basic

// A text field in the app's own style: a quiet raised box with a hairline
// that turns to the accent while typing.
TextField {
    id: field
    implicitHeight: theme.controlHeight
    leftPadding: theme.sp(8)
    rightPadding: theme.sp(8)
    font.pixelSize: theme.textMd
    color: theme.strong
    placeholderTextColor: theme.subtle
    selectionColor: Qt.alpha(theme.accent, 0.35)
    selectedTextColor: theme.strong
    verticalAlignment: TextInput.AlignVCenter
    background: Rectangle {
        radius: theme.radius
        color: field.activeFocus ? theme.surface2 : theme.surface
        border.color: field.activeFocus ? theme.accentBorder : field.hovered ? theme.borderStrong : theme.border
        Behavior on border.color { ColorAnimation { duration: 100 } }
    }
}
