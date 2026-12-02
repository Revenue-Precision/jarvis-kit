import QtQuick
import ".."
import "../mac"

// A small button the chat needs that MacButton doesn't draw: the code block's
// quiet "Copy" in text2, the model pop-up's "Default · High ⌄", a step
// disclosure, and "Open on GitHub ↗" (bordered, symbol after the label).
// 24 tall, radius 6, a fill on hover.
Item {
    id: root
    property string text
    property string icon: ""            // before the label
    property string trailingIcon: ""    // after it (a chevron, ↗)
    property bool bordered: false       // the secondary look (Open on GitHub)
    property color textColor: bordered ? theme.text : theme.text2
    property font font: bordered ? Mac.font.callout : Mac.font.calloutMedium
    property int iconSize: 14
    property int trailingSize: 12
    property int padLeft: bordered ? 10 : 8
    property int padRight: bordered ? 10 : (trailingIcon.length > 0 ? 6 : 8)
    property string toolTip: ""
    property string shortcut: ""
    property bool down: false           // drawn pressed (an open menu)
    readonly property bool hovered: hover.hovered
    signal clicked()

    implicitHeight: Mac.size.buttonSmall
    implicitWidth: row.implicitWidth + padLeft + padRight
    activeFocusOnTab: enabled
    opacity: enabled ? 1 : 0.4
    Keys.onSpacePressed: root.clicked()
    Keys.onReturnPressed: root.clicked()
    // VoiceOver: a button named by its words (or its tooltip when it has none)
    Accessible.role: Accessible.Button
    Accessible.name: root.text.length > 0 ? root.text : root.toolTip
    Accessible.description: root.text.length > 0 ? root.toolTip : ""
    Accessible.focusable: true
    Accessible.onPressAction: if (root.enabled) root.clicked()

    Rectangle {
        anchors.fill: parent
        anchors.margins: -3
        radius: Mac.radius.row + 3
        color: "transparent"
        border.width: 3
        border.color: theme.focusRing
        visible: root.activeFocus
    }
    Rectangle {
        visible: root.bordered && !theme.dark
        anchors.fill: parent
        anchors.topMargin: 0.5
        anchors.bottomMargin: -0.5
        radius: Mac.radius.row
        color: Mac.shadow.control.color
    }
    Rectangle {
        anchors.fill: parent
        radius: Mac.radius.row
        color: root.bordered ? (theme.dark ? Qt.rgba(1, 1, 1, 0.10) : theme.surface) : "transparent"
        border.width: root.bordered && !theme.dark ? 1 : 0
        border.color: theme.borderStrong
    }
    Rectangle {
        anchors.fill: parent
        radius: Mac.radius.row
        visible: root.enabled && (tap.pressed || root.down || hover.hovered)
        color: tap.pressed || root.down ? theme.fillPressed : theme.fillHover
    }
    Row {
        id: row
        x: root.padLeft
        anchors.verticalCenter: parent.verticalCenter
        spacing: 5
        IconGlyph {
            visible: root.icon.length > 0
            anchors.verticalCenter: parent.verticalCenter
            name: root.icon
            size: root.iconSize
            color: root.textColor
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: text.length > 0
            text: root.text
            color: root.textColor
            font: root.font
        }
        IconGlyph {
            visible: root.trailingIcon.length > 0
            anchors.verticalCenter: parent.verticalCenter
            name: root.trailingIcon
            size: root.trailingSize
            lineWidth: 2.2
            color: root.textColor
        }
    }
    HoverHandler { id: hover; enabled: root.enabled }
    TapHandler { id: tap; enabled: root.enabled; onTapped: root.clicked() }
    MacToolTip {
        visible: root.toolTip.length > 0 && hover.hovered
        text: root.toolTip
        shortcut: root.shortcut
    }
}
