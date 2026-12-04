import QtQuick
import ".."
import "."

// A Mac push button (SPEC 2.3: 28 tall, small 24, large 34; radius 7).
//   kind:  "primary"   white text on the system accent (one per pane)
//          "secondary" the bordered default
//          "quiet"     borderless, a fill on hover (Skip, Dismiss)
//          "link"      borderless in accentText (Add Task…, Show All)
//          "danger"    secondary with red text (Deny, Reject)
//          "destructive" red fill, white text (the Delete in a confirm sheet)
//   size:  "small" | "regular" | "large"
//     MacButton { kind: "primary"; text: "Run Now"; onClicked: kit.agentRun(id) }
//     MacButton { size: "small"; icon: "plus"; text: "Add Server…" }
Item {
    id: root
    property string text
    property string icon: ""
    property string kind: "secondary"
    property string size: "regular"
    property string toolTip: ""
    property string shortcut: ""        // shown in the tooltip ("⌘R")
    readonly property bool hovered: hover.hovered
    readonly property bool pressed: tap.pressed
    signal clicked()

    readonly property bool filled: kind === "primary" || kind === "destructive"
    readonly property bool borderless: kind === "quiet" || kind === "link"
    readonly property int pad: borderless ? 8 : size === "small" ? 10 : size === "large" ? 16 : 12

    implicitHeight: size === "small" ? Mac.size.buttonSmall : size === "large" ? Mac.size.buttonLarge : Mac.size.button
    implicitWidth: Math.max(implicitHeight, row.implicitWidth + 2 * pad)
    activeFocusOnTab: enabled
    opacity: enabled ? 1 : 0.4
    Accessible.role: Accessible.Button
    Accessible.ignored: typeof isMac !== "undefined" && !isMac   // Linux: not in the accessibility tree
    Accessible.name: text.length > 0 ? text : toolTip
    Accessible.description: text.length > 0 && toolTip !== text ? toolTip : ""
    Accessible.focusable: true
    Accessible.onPressAction: if (enabled) clicked()

    Keys.onSpacePressed: root.clicked()
    Keys.onReturnPressed: root.clicked()
    Keys.onEnterPressed: root.clicked()

    // focus ring: 3 pt outside the button, in the accent at 45%
    Rectangle {
        anchors.fill: parent
        anchors.margins: -3
        radius: bg.radius + 3
        color: "transparent"
        border.width: 3
        border.color: theme.focusRing
        visible: root.activeFocus
    }
    // the control shadow (light mode, bordered and filled buttons)
    Rectangle {
        visible: !theme.dark && !root.borderless
        anchors.fill: bg
        anchors.topMargin: 0.5
        anchors.bottomMargin: -0.5
        radius: bg.radius
        color: Mac.shadow.control.color
    }
    Rectangle {
        id: bg
        anchors.fill: parent
        radius: root.size === "small" ? Mac.radius.row : Mac.radius.button
        color: root.kind === "primary" ? theme.accent
             : root.kind === "destructive" ? theme.danger
             : root.borderless ? (root.hovered && root.enabled ? theme.fillHover : "transparent")
             : theme.dark ? Qt.rgba(1, 1, 1, 0.10) : theme.surface
        border.width: !theme.dark && !root.filled && !root.borderless ? 1 : 0
        border.color: theme.borderStrong
        Behavior on color { ColorAnimation { duration: Mac.motion.fast } }
    }
    // hover and press
    Rectangle {
        anchors.fill: bg
        radius: bg.radius
        visible: root.enabled && (root.pressed || (root.hovered && !root.borderless))
        color: root.filled ? Qt.rgba(0, 0, 0, root.pressed ? 0.18 : 0.08)
             : root.pressed ? theme.fillPressed : theme.fillHover
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: root.size === "small" ? 5 : 6
        IconGlyph {
            visible: root.icon.length > 0
            anchors.verticalCenter: parent.verticalCenter
            name: root.icon
            size: 14
            color: label.color
        }
        Text {
            id: label
            anchors.verticalCenter: parent.verticalCenter
            visible: text.length > 0
            text: root.text
            color: root.kind === "primary" ? theme.onAccent
                 : root.kind === "destructive" ? "#FFFFFF"
                 : root.kind === "danger" ? theme.dangerText
                 : root.kind === "link" ? theme.accentText
                 : theme.text
            font.pixelSize: root.size === "small" ? 12 : root.size === "large" ? 14 : 13
            font.weight: root.filled ? Font.Medium : Font.Normal
        }
    }

    HoverHandler { id: hover; enabled: root.enabled }
    TapHandler { id: tap; enabled: root.enabled; onTapped: root.clicked() }

    MacToolTip {
        visible: root.toolTip.length > 0 && root.hovered
        text: root.toolTip
        shortcut: root.shortcut
    }
}
