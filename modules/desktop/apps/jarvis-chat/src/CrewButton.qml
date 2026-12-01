import QtQuick
import QtQuick.Controls

// A button in the agents view's look (Crew's): flat text that lights up under
// the pointer, or filled with the cyan accent for the one thing to do next.
Rectangle {
    id: button
    property string text
    property string icon
    property string tip
    property bool primary: false
    property bool small: false
    property bool bold: false
    property color tone: crew.text
    signal clicked()

    implicitWidth: row.implicitWidth + (small ? 14 : 24)
    implicitHeight: small ? 26 : 34
    radius: 3
    opacity: enabled ? 1 : 0.45
    color: primary ? (hover.hovered && enabled ? Qt.lighter(crew.cyan, 1.1) : crew.cyan)
                   : (hover.hovered && enabled ? crew.tint(crew.cyan, 0.12) : "transparent")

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
            color: button.primary ? crew.inkOnCyan : button.tone
            font.family: crew.font
            font.pixelSize: button.small ? 11 : 12
            font.bold: button.primary || button.bold
        }
    }
    HoverHandler { id: hover; cursorShape: button.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor }
    TapHandler { enabled: button.enabled; onTapped: button.clicked() }
    ToolTip.visible: hover.hovered && button.tip.length > 0
    ToolTip.text: button.tip
    ToolTip.delay: 500
}
