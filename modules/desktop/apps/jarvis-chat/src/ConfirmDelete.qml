import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import "mac"

// Asks before a chat is deleted for good. On a Mac it is a 300 wide alert
// sheet under the toolbar: "Delete “Chat title”?", "You can't undo this.",
// Cancel and a red Delete.
Popup {
    id: root
    property string conversationId
    property string conversationTitle

    function ask(id, title) {
        conversationId = id
        conversationTitle = title
        open()
    }
    function confirm() {
        backend.deleteConversation(root.conversationId)
        root.close()
    }

    parent: Overlay.overlay
    anchors.centerIn: isMac ? undefined : parent
    x: isMac && parent ? Math.round((parent.width - width) / 2) : 0
    y: isMac ? Mac.size.toolbar : 0
    width: isMac ? 300 : Math.min(420, parent.width - 48)
    modal: true
    focus: true
    padding: isMac ? 20 : 22
    // Material's corner scale (Qt 6.5+); a Qt without it just skips the binding.
    Binding { target: root.Material; property: "roundedScale"; value: theme.radius }
    Overlay.modal: Rectangle { color: isMac ? Qt.rgba(0, 0, 0, theme.dark ? 0.30 : 0.12) : Qt.rgba(0, 0, 0, 0.55) }
    background: Item {
        MacShadow { visible: isMac; anchors.fill: parent; radius: Mac.radius.sheet; shadow: Mac.shadow.modal }
        Rectangle {
            anchors.fill: parent
            color: isMac ? theme.surfaceRaised : theme.surface
            radius: isMac ? Mac.radius.sheet : theme.radius
            border.width: isMac ? 0.5 : 1
            border.color: isMac ? Mac.shadow.hairline : theme.selection
        }
    }

    // A Loader is a focus scope: with focus here the body's default button
    // (Linux) or the body itself (Mac) takes the keys, so Return deletes.
    Loader {
        id: body
        anchors.fill: parent
        focus: true
        sourceComponent: isMac ? macBody : linuxBody
    }

    Component {
        id: linuxBody
        ColumnLayout {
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
                    onClicked: root.confirm()
                    Keys.onReturnPressed: clicked()
                }
            }
        }
    }

    Component {
        id: macBody
        ColumnLayout {
            spacing: 0
            Text {
                Layout.fillWidth: true
                text: qsTr("Delete “%1”?").arg(root.conversationTitle || qsTr("Untitled chat"))
                color: theme.text
                font: Mac.font.headline
                wrapMode: Text.Wrap
                maximumLineCount: 3
                elide: Text.ElideRight
            }
            Text {
                Layout.fillWidth: true
                Layout.topMargin: 6
                text: qsTr("You can't undo this.")
                color: theme.text2
                font: Mac.font.callout
                wrapMode: Text.Wrap
            }
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 18
                spacing: 8
                MacButton {
                    Layout.fillWidth: true
                    text: qsTr("Cancel")
                    onClicked: root.close()
                }
                MacButton {
                    Layout.fillWidth: true
                    kind: "destructive"
                    text: qsTr("Delete")
                    focus: true
                    onClicked: root.confirm()
                }
            }
            Keys.onReturnPressed: root.confirm()
            Keys.onEnterPressed: root.confirm()
            Component.onCompleted: forceActiveFocus()
            Accessible.role: Accessible.AlertMessage
            Accessible.name: qsTr("Delete “%1”?").arg(root.conversationTitle || qsTr("Untitled chat"))
        }
    }
}
