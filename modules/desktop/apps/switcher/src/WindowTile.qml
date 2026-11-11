import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material

// One window: its live preview (or its app icon until the preview lands),
// its title, and the workspace it's on. Pointing at it selects it; a click
// switches to it.
Item {
    id: tile

    property var info
    property int tileWidth: 300
    property int thumbHeight: 180
    property int labelHeight: 34

    readonly property bool selected: backend.selected === info.address
    readonly property bool hasPreview: backend.captured.indexOf(info.address) >= 0
    readonly property string workspaceLabel: info.workspace.startsWith("special:") ? info.workspace.slice(8)
                                                                                    : info.workspace
    readonly property string iconSource: "image://icon/" + encodeURIComponent(info.appClass)

    width: tileWidth
    height: thumbHeight + labelHeight + 16

    Rectangle {
        anchors.fill: parent
        radius: theme.radius
        color: tile.selected ? "#1fffffff" : mouse.containsMouse ? "#0dffffff" : "transparent"
        border.color: theme.accent
        border.width: tile.selected ? 3 : 0
    }

    Item {
        id: preview
        x: 8
        y: 8
        width: parent.width - 16
        height: tile.thumbHeight

        Image {
            id: thumbnail
            anchors.fill: parent
            fillMode: Image.PreserveAspectFit
            source: tile.hasPreview ? "image://thumb/" + tile.info.address + "/" + backend.generation : ""
            cache: false
            smooth: true
            mipmap: true
        }

        Rectangle {
            anchors.fill: parent
            visible: !tile.hasPreview
            radius: Math.min(4, theme.radius)
            color: "#16161a"

            Image {
                anchors.centerIn: parent
                width: 56
                height: 56
                sourceSize: Qt.size(112, 112)
                source: tile.iconSource
            }
        }

        Rectangle {
            visible: tile.workspaceLabel !== ""
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: 6
            width: Math.max(height, workspaceText.implicitWidth + 12)
            height: 20
            radius: Math.min(4, theme.radius)
            color: tile.selected ? theme.accent : "#cc0e0e10"

            Label {
                id: workspaceText
                anchors.centerIn: parent
                text: tile.workspaceLabel
                font.pixelSize: 12
                font.bold: true
                color: tile.selected ? theme.accentForeground : "#e6e6ea"
            }
        }
    }

    Row {
        anchors.top: preview.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 10
        anchors.topMargin: 8
        spacing: 8

        Image {
            width: 18
            height: 18
            anchors.verticalCenter: parent.verticalCenter
            sourceSize: Qt.size(36, 36)
            source: tile.iconSource
        }

        Label {
            width: parent.width - 26
            anchors.verticalCenter: parent.verticalCenter
            text: tile.info.title !== "" ? tile.info.title : tile.info.appClass
            elide: Text.ElideRight
            font.pixelSize: 14
            font.bold: tile.selected
            color: tile.selected ? "white" : "#b8b8c0"
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        // Only a moving pointer selects, so an overlay that opens under a
        // resting mouse doesn't steal the selection from the keyboard.
        onPositionChanged: backend.select(tile.info.address)
        onClicked: {
            backend.select(tile.info.address)
            backend.commit()
        }
    }
}
