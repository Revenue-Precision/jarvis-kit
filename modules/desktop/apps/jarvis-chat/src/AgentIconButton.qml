import QtQuick
import QtQuick.Controls

// The small square buttons on an agent's card: chat (its panel, ready to ask)
// and terminal (Talk to agent: a Claude session that already knows it).
Rectangle {
    id: button
    property string icon
    property string tip
    signal clicked()

    implicitWidth: 22
    implicitHeight: 18
    radius: 3
    color: hover.hovered ? tab.iconHover : "transparent"
    border.color: hover.hovered ? tab.accent : tab.iconLine

    IconGlyph {
        anchors.centerIn: parent
        name: button.icon
        size: 12
        lineWidth: 2.2
        color: hover.hovered ? tab.accent : tab.iconInk
    }
    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    // Takes the click for itself: the card under it doesn't open as well.
    TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: button.clicked() }
    ToolTip.visible: hover.hovered && button.tip.length > 0
    ToolTip.text: tab.flat(button.tip)
    ToolTip.delay: 300
}
