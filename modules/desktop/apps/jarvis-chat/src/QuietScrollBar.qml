import QtQuick
import QtQuick.Controls.Basic

// A thin overlay scrollbar: a hairline-weight thumb that only shows while
// scrolling or under the pointer, and widens a little when grabbed.
ScrollBar {
    id: bar
    policy: ScrollBar.AsNeeded
    padding: 2
    implicitWidth: 10
    implicitHeight: 10
    background: Item {}
    contentItem: Rectangle {
        implicitWidth: bar.hovered || bar.pressed ? 6 : 4
        implicitHeight: bar.hovered || bar.pressed ? 6 : 4
        radius: 3
        color: bar.pressed ? theme.muted : bar.hovered ? theme.subtle : theme.borderStrong
        opacity: bar.policy === ScrollBar.AlwaysOn || (bar.active && bar.size < 1.0) ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 160 } }
        Behavior on implicitWidth { NumberAnimation { duration: 90 } }
    }
}
