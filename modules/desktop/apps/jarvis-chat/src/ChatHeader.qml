import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// The chat's title, the folder Jarvis works in, and the read-aloud toggle.
Rectangle {
    id: root
    signal settingsRequested()
    signal sidebarToggled()

    implicitHeight: 56
    color: theme.background

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 12
        spacing: 10

        HeaderButton {
            icon: "chat"
            tip: qsTr("Show or hide chats (%1)").arg(mod + "B")
            onClicked: root.sidebarToggled()
        }

        Text {
            Layout.fillWidth: true
            text: backend.currentTitle.length > 0 ? backend.currentTitle : qsTr("New chat")
            color: theme.strong
            font.pixelSize: 15
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }

        // The working folder, which opens Settings to change it.
        Rectangle {
            Layout.preferredHeight: 30
            Layout.preferredWidth: Math.min(folderRow.implicitWidth + 20, root.width * 0.4)
            radius: Math.min(15, Math.max(theme.radius, 4))
            color: folderHover.hovered ? theme.selection : Qt.alpha(theme.selection, 0.55)
            RowLayout {
                id: folderRow
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 6
                IconGlyph { name: "folder"; color: theme.muted; size: 14 }
                Text {
                    Layout.fillWidth: true
                    text: backend.displayFolder
                    color: theme.foreground
                    font.pixelSize: 12
                    elide: Text.ElideMiddle
                }
            }
            HoverHandler { id: folderHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: root.settingsRequested() }
            ToolTip.visible: folderHover.hovered
            ToolTip.delay: 500
            ToolTip.text: qsTr("Jarvis works in %1. Click to change.").arg(backend.currentFolder)
        }

        HeaderButton {
            visible: backend.canOpenTerminal && backend.currentId.length > 0
            enabled: !backend.busy
            opacity: enabled ? 1 : 0.5
            icon: "terminal"
            tip: qsTr("Continue this chat in the terminal (to approve a step, use /commands, or keep a long job going)")
            onClicked: backend.openInTerminal()
        }

        HeaderButton {
            visible: backend.canReadAloud
            icon: backend.readAloud ? "volume" : "mute"
            active: backend.readAloud
            tip: backend.readAloud ? qsTr("Reading replies aloud. Click to stop.") : qsTr("Read replies aloud")
            onClicked: backend.readAloud = !backend.readAloud
        }
    }

    Rectangle {
        anchors.bottom: parent.bottom
        width: parent.width
        height: 1
        color: theme.selection
    }

    component HeaderButton: Rectangle {
        id: button
        property string icon
        property string tip
        property bool active: false
        signal clicked()
        Layout.preferredWidth: 32
        Layout.preferredHeight: 32
        radius: Math.min(6, theme.radius)
        color: active ? Qt.alpha(theme.accent, 0.16) : hover.hovered ? theme.selection : "transparent"
        IconGlyph {
            anchors.centerIn: parent
            name: button.icon
            size: 17
            color: button.active ? theme.accent : theme.foreground
        }
        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: button.clicked() }
        ToolTip.visible: hover.hovered
        ToolTip.delay: 500
        ToolTip.text: tip
    }
}
