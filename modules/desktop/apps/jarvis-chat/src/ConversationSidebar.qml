import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// Past conversations, newest first, with "New chat" and a search box.
Rectangle {
    id: root
    color: theme.sidebar

    signal chosen()
    signal newChatRequested()
    signal settingsRequested()

    readonly property bool searching: search.text.length > 0
    function focusSearch() { search.forceActiveFocus(); search.selectAll() }
    function clearSearch() { search.text = "" }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 4
            Layout.leftMargin: 4
            spacing: 10
            JarvisMark { size: 26 }
            Text {
                text: qsTr("Jarvis")
                color: theme.strong
                font.pixelSize: 17
                font.weight: Font.DemiBold
                Layout.fillWidth: true
            }
        }

        // New chat
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 40
            radius: theme.radius
            color: newHover.hovered ? Qt.alpha(theme.accent, 0.16) : Qt.alpha(theme.accent, 0.10)
            border.color: Qt.alpha(theme.accent, 0.45)
            opacity: backend.busy ? 0.5 : 1
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 8
                IconGlyph { name: "plus"; color: theme.accent; size: 16 }
                Text {
                    text: qsTr("New chat")
                    color: theme.strong
                    font.pixelSize: 14
                    font.weight: Font.Medium
                    Layout.fillWidth: true
                }
                Text { text: mod + "N"; color: theme.muted; font.pixelSize: 11 }
            }
            HoverHandler { id: newHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { enabled: !backend.busy; onTapped: root.newChatRequested() }
        }

        // Search
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 36
            radius: theme.radius
            color: theme.background
            border.color: search.activeFocus ? Qt.alpha(theme.accent, 0.6) : theme.selection
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 8
                IconGlyph { name: "search"; color: theme.muted; size: 15 }
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    TextInput {
                        id: search
                        anchors.fill: parent
                        verticalAlignment: TextInput.AlignVCenter
                        color: theme.strong
                        selectionColor: Qt.alpha(theme.accent, 0.4)
                        font.pixelSize: 13
                        clip: true
                        onTextChanged: backend.searchQuery = text
                        Keys.onDownPressed: list.forceActiveFocus()
                        Keys.onReturnPressed: if (list.count > 0) root.open(list.model[0].id)
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: search.text.length === 0
                        text: qsTr("Search chats")
                        color: theme.muted
                        font.pixelSize: 13
                    }
                }
                Text { text: mod + "K"; color: theme.muted; font.pixelSize: 11; visible: !search.activeFocus }
            }
        }

        Text {
            Layout.leftMargin: 6
            Layout.topMargin: 6
            text: root.searching ? qsTr("Results") : qsTr("Recent")
            color: theme.muted
            font.pixelSize: 11
            font.weight: Font.DemiBold
            font.capitalization: Font.AllUppercase
            font.letterSpacing: 0.6
            visible: list.count > 0
        }

        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 2
            model: backend.conversations
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            keyNavigationEnabled: true
            Keys.onReturnPressed: if (currentIndex >= 0) root.open(model[currentIndex].id)

            delegate: Rectangle {
                id: item
                required property var modelData
                required property int index
                readonly property bool current: modelData.id === backend.currentId
                width: ListView.view.width
                height: 38
                radius: theme.radius
                color: current ? theme.selection
                     : hover.hovered || (list.activeFocus && list.currentIndex === index) ? Qt.alpha(theme.selection, 0.6)
                     : "transparent"
                opacity: backend.busy && !current ? 0.55 : 1

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 6
                    spacing: 6
                    Text {
                        Layout.fillWidth: true
                        text: item.modelData.title || qsTr("Untitled chat")
                        color: item.current ? theme.strong : theme.foreground
                        font.pixelSize: 13
                        elide: Text.ElideRight
                    }
                    Rectangle {
                        Layout.preferredWidth: 26
                        Layout.preferredHeight: 26
                        radius: Math.min(4, theme.radius)
                        visible: hover.hovered && !(backend.busy && item.current)
                        color: trashHover.hovered ? Qt.alpha(theme.danger, 0.18) : "transparent"
                        IconGlyph {
                            anchors.centerIn: parent
                            name: "trash"; size: 14
                            color: trashHover.hovered ? theme.danger : theme.muted
                        }
                        HoverHandler { id: trashHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: confirmDelete.ask(item.modelData.id, item.modelData.title) }
                        ToolTip.visible: trashHover.hovered
                        ToolTip.text: qsTr("Delete chat")
                        ToolTip.delay: 500
                    }
                }
                HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: root.open(item.modelData.id) }
            }

            Text {
                anchors.top: parent.top
                anchors.topMargin: 8
                anchors.left: parent.left
                anchors.leftMargin: 6
                width: parent.width - 12
                visible: list.count === 0
                text: root.searching ? qsTr("No chats match “%1”.").arg(search.text)
                                     : qsTr("Your chats will appear here.")
                color: theme.muted
                font.pixelSize: 13
                wrapMode: Text.Wrap
            }
        }

        // Settings and working folder
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 44
            radius: theme.radius
            color: settingsHover.hovered ? theme.selection : "transparent"
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 10
                IconGlyph { name: "sliders"; color: theme.muted; size: 16 }
                Text {
                    text: qsTr("Settings")
                    color: theme.foreground
                    font.pixelSize: 13
                    Layout.fillWidth: true
                }
                Text { text: mod + ","; color: theme.muted; font.pixelSize: 11 }
            }
            HoverHandler { id: settingsHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: root.settingsRequested() }
        }
    }

    function open(id) {
        if (backend.busy) return
        backend.openConversation(id)
        root.chosen()
    }

    ConfirmDelete { id: confirmDelete }
}
