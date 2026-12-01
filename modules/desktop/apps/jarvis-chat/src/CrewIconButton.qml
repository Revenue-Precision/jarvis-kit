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
    color: hover.hovered ? "#12304a" : "transparent"
    border.color: hover.hovered ? crew.cyan : "#1b3d5c"

    IconGlyph {
        anchors.centerIn: parent
        name: button.icon
        size: 12
        lineWidth: 2.2
        color: hover.hovered ? crew.cyan : "#8fc6dc"
    }
    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    TapHandler { onTapped: button.clicked() }
    ToolTip.visible: hover.hovered && button.tip.length > 0
    ToolTip.text: button.tip
    ToolTip.delay: 300
}
