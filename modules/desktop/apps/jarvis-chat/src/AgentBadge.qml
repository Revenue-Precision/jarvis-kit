import QtQuick
import QtQuick.Controls

// How many questions an agent has waiting for you.
Rectangle {
    id: badge
    property int count: 0
    visible: count > 0
    radius: height / 2
    implicitHeight: 15
    implicitWidth: Math.max(15, number.implicitWidth + 8)
    color: tab.accent
    Text {
        id: number
        anchors.centerIn: parent
        text: badge.count
        font.family: tab.font
        font.pixelSize: 10
        font.bold: true
        color: tab.onAccent
    }
    HoverHandler { id: hover }
    ToolTip.visible: hover.hovered
    ToolTip.text: qsTr("Questions waiting for you: %1").arg(badge.count)
    ToolTip.delay: 300
}
