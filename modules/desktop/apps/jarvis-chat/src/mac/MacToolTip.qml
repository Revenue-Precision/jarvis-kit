import QtQuick
import QtQuick.Controls
import "."
import "Keys.js" as KeyNames

// A Mac tooltip: a second's delay, popover background, 12 pt text, and the
// shortcut in text2 after the name ("Look at This Window  ⌃⌥L").
//     MacToolTip { visible: hover.hovered; text: "New Agent"; shortcut: "⌘N" }
ToolTip {
    id: root
    property string shortcut: ""
    delay: Mac.tooltipDelay
    padding: 0
    topPadding: 4
    bottomPadding: 4
    leftPadding: 8
    rightPadding: 8
    y: parent ? parent.height + 6 : 0
    x: parent ? Math.round((parent.width - implicitWidth) / 2) : 0
    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Mac.motion.fast } }
    exit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: Mac.motion.fast } }

    contentItem: Row {
        spacing: 8
        Text {
            text: root.text
            color: theme.text
            font: Mac.font.callout
        }
        Text {
            visible: root.shortcut.length > 0
            text: Mac.windows ? Mac.keys(root.shortcut) : KeyNames.label(root.shortcut)
            color: theme.text2
            font: Mac.font.callout
        }
    }
    background: Item {
        MacShadow { anchors.fill: parent; radius: 6; shadow: Mac.shadow.popover }
        Rectangle {
            anchors.fill: parent
            radius: 6
            color: theme.popover
            border.width: 0.5
            border.color: Mac.shadow.hairline
        }
    }
}
