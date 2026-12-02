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
    padding: theme.sp(16)
    Material.roundedScale: theme.radius
    Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, theme.dark ? 0.5 : 0.2) }
    background: Rectangle {
        color: theme.elevated
        radius: theme.radiusLg
        border.color: theme.borderStrong
        Shadow { radius: parent.radius; spread: 24; offset: 12 }
    }
    enter: Transition {
        ParallelAnimation {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 100 }
            NumberAnimation { property: "scale"; from: 0.97; to: 1; duration: 120; easing.type: Easing.OutCubic }
        }
    }
    exit: Transition { NumberAnimation { property: "opacity"; to: 0; duration: 80 } }

    ColumnLayout {
        anchors.fill: parent
        spacing: theme.sp(12)
        Text {
            text: qsTr("Delete this chat?")
            color: theme.strong
            font.pixelSize: theme.textLg
            font.weight: Font.DemiBold
        }
        Text {
            Layout.fillWidth: true
            text: qsTr("“%1” will be removed from this list. This can't be undone.").arg(root.conversationTitle)
            color: theme.foreground
            font.pixelSize: theme.textMd
            wrapMode: Text.Wrap
        }
        RowLayout {
            Layout.alignment: Qt.AlignRight
            spacing: theme.sp(6)
            ActionButton {
                text: qsTr("Cancel")
                primary: false
                onClicked: root.close()
            }
            ActionButton {
                id: confirm
                text: qsTr("Delete")
                fill: theme.danger
                fillText: theme.dark ? "#16161a" : "white"
                focus: true
                onClicked: { backend.deleteConversation(root.conversationId); root.close() }
            }
        }
    }
}
