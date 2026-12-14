import QtQuick
import QtQuick.Controls.Basic

// An on/off switch: a small track that fills with the accent when on.
Switch {
    id: toggle
    padding: 0
    spacing: 0
    implicitWidth: 34
    implicitHeight: 20
    contentItem: Item {}
    indicator: Rectangle {
        implicitWidth: 34
        implicitHeight: 20
        x: toggle.leftPadding
        y: (toggle.height - height) / 2
        radius: 10
        color: toggle.checked ? theme.accent : theme.surface3
        border.color: toggle.checked ? "transparent" : theme.borderStrong
        opacity: toggle.enabled ? 1 : 0.45
        Behavior on color { ColorAnimation { duration: 120 } }
        Rectangle {
            x: toggle.checked ? parent.width - width - 3 : 3
            y: 3
            width: 14
            height: 14
            radius: 7
            color: toggle.checked ? theme.accentForeground : (theme.dark ? theme.foreground : "#ffffff")
            Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        }
        FocusRing { target: toggle; radius: 13; visible: toggle.visualFocus }
    }
}
