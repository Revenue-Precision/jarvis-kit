import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// The chat's header (the shared ViewHeader): the chat list toggle, the
// chat's title, the folder Jarvis works in, the terminal and read-aloud.
ViewHeader {
    id: root
    signal settingsRequested()
    signal sidebarToggled()
    property bool scrolledContent: false

    icon: "chat"
    iconTip: qsTr("Show or hide chats (%1)").arg(mod + "B")
    onIconClicked: root.sidebarToggled()
    title: backend.currentTitle.length > 0 ? backend.currentTitle : qsTr("New chat")
    scrolled: scrolledContent

        // The working folder, which opens Settings to change it.
        Rectangle {
            Layout.preferredHeight: theme.controlHeightSm
            Layout.preferredWidth: Math.min(folderRow.implicitWidth + theme.sp(16), root.width * 0.3)
            radius: theme.radius
            color: folderHover.hovered ? theme.hover : "transparent"
            border.color: theme.border
            RowLayout {
                id: folderRow
                anchors.fill: parent
                anchors.leftMargin: theme.sp(8)
                anchors.rightMargin: theme.sp(8)
                spacing: theme.sp(4)
                IconGlyph { name: "folder"; color: theme.subtle; size: 13 }
                Text {
                    Layout.fillWidth: true
                    text: backend.displayFolder
                    color: folderHover.hovered ? theme.strong : theme.muted
                    font.pixelSize: theme.textSm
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

    component HeaderButton: Rectangle {
        id: button
        property string icon
        property string tip
        property bool active: false
        signal clicked()
        Layout.preferredWidth: theme.controlHeight
        Layout.preferredHeight: theme.controlHeight
        radius: theme.radius
        color: active ? theme.selection : hover.hovered ? theme.hover : "transparent"
        IconGlyph {
            anchors.centerIn: parent
            name: button.icon
            size: 15
            color: button.active ? theme.accent : hover.hovered ? theme.strong : theme.muted
        }
        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: button.clicked() }
        ToolTip.visible: hover.hovered
        ToolTip.delay: 500
        ToolTip.text: tip
    }
}
