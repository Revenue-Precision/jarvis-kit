import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// Asks before a chat is deleted for good.
Popup {
    id: root
    property string conversationId
    property string conversationTitle

    function ask(id, title) {
        conversationId = id
        conversationTitle = title
        open()
    }

    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(420, parent.width - 48)
    modal: true
    focus: true
    padding: 22
    Material.roundedScale: theme.radius
    Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.55) }
    background: Rectangle {
        color: theme.surface
        radius: theme.radius
        border.color: theme.selection
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 14
        Text {
            text: qsTr("Delete this chat?")
            color: theme.strong
            font.pixelSize: 17
            font.weight: Font.DemiBold
        }
        Text {
            Layout.fillWidth: true
            text: qsTr("“%1” will be removed from this list. This can't be undone.").arg(root.conversationTitle)
            color: theme.foreground
            font.pixelSize: 13
            wrapMode: Text.Wrap
        }
        RowLayout {
            Layout.alignment: Qt.AlignRight
            spacing: 8
            Button {
                text: qsTr("Cancel")
                flat: true
                onClicked: root.close()
            }
            Button {
                id: confirm
                text: qsTr("Delete")
                highlighted: true
                Material.accent: theme.danger
                focus: true
                onClicked: { backend.deleteConversation(root.conversationId); root.close() }
                Keys.onReturnPressed: clicked()
            }
        }
    }
}
