import QtQuick
import QtQuick.Controls

// A button in the Agents tab: flat text that lights up under the pointer, or
// filled with the accent for the one thing to do next. In the HUD look it
// keeps the HUD's cyan and monospace.
Rectangle {
    id: button
    property string text
    property string icon
    property string tip
    property bool primary: false
    property bool small: false
    property bool bold: false
    property color tone: tab.hud ? tab.ink : tab.strong
    signal clicked()

    implicitWidth: row.implicitWidth + (small ? 14 : 24)
    implicitHeight: small ? 26 : 34
    radius: tab.hud ? 3 : Math.min(8, Math.max(tab.radius, 4))
    opacity: enabled ? 1 : 0.45
    color: primary ? (hover.hovered && enabled ? Qt.lighter(tab.accent, 1.1) : tab.accent)
                   : (hover.hovered && enabled ? (tab.hud ? tab.tint(tab.accent, 0.12) : tab.line) : "transparent")

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6
        IconGlyph {
            anchors.verticalCenter: parent.verticalCenter
            visible: button.icon.length > 0
            name: button.icon
            size: button.small ? 12 : 14
            color: label.color
        }
        Text {
            id: label
            anchors.verticalCenter: parent.verticalCenter
            text: button.text
            // Answers to a question are written by a model: never formatting.
            textFormat: Text.PlainText
            color: button.primary ? tab.onAccent : button.tone
            font.family: tab.font
            font.pixelSize: button.small ? (tab.hud ? 11 : 12) : (tab.hud ? 12 : 13)
            font.weight: tab.hud ? (button.primary || button.bold ? Font.Bold : Font.Normal)
                                 : (button.primary || button.bold ? Font.DemiBold : Font.Medium)
        }
    }
    HoverHandler { id: hover; cursorShape: button.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor }
    // Takes the click for itself, so a row or card around it doesn't also act on it.
    TapHandler { enabled: button.enabled; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: button.clicked() }
    ToolTip.visible: hover.hovered && button.tip.length > 0
    ToolTip.text: tab.flat(button.tip)
    ToolTip.delay: 500
}
