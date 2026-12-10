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
        anchors.margins: theme.sp(8)
        spacing: theme.sp(8)

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: theme.sp(4)
            Layout.leftMargin: theme.sp(4)
            spacing: theme.sp(8)
            JarvisMark { size: 22 }
            Text {
                text: qsTr("Jarvis")
                color: theme.strong
                font.pixelSize: theme.textLg
                font.weight: Font.DemiBold
                Layout.fillWidth: true
            }
        }

        // New chat
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: theme.controlHeight + 2
            radius: theme.radius
            color: newHover.hovered ? theme.surface2 : theme.surface
            border.color: newHover.hovered ? theme.borderStrong : theme.border
            opacity: backend.busy ? 0.5 : 1
            Behavior on color { ColorAnimation { duration: 90 } }
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: theme.sp(8)
                anchors.rightMargin: theme.sp(8)
                spacing: theme.sp(6)
                IconGlyph { name: "plus"; color: theme.strong; size: 15 }
                Text {
                    text: qsTr("New chat")
                    color: theme.strong
                    font.pixelSize: theme.textMd
                    font.weight: Font.Medium
                    Layout.fillWidth: true
                }
                Keycap { text: mod + "N" }
            }
            HoverHandler { id: newHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { enabled: !backend.busy; onTapped: root.newChatRequested() }
        }

        // Search
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: theme.controlHeight
            radius: theme.radius
            color: search.activeFocus ? theme.surface : "transparent"
            border.color: search.activeFocus ? theme.accentBorder : "transparent"
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: theme.sp(8)
                anchors.rightMargin: theme.sp(8)
                spacing: theme.sp(6)
                IconGlyph { name: "search"; color: theme.subtle; size: 14 }
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    TextInput {
                        id: search
                        anchors.fill: parent
                        verticalAlignment: TextInput.AlignVCenter
                        color: theme.strong
                        selectionColor: Qt.alpha(theme.accent, 0.35)
                        font.pixelSize: theme.textMd
                        clip: true
                        onTextChanged: backend.searchQuery = text
                        Keys.onDownPressed: list.forceActiveFocus()
                        Keys.onReturnPressed: if (list.count > 0) root.open(list.model[0].id)
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: search.text.length === 0
                        text: qsTr("Search chats")
                        color: theme.subtle
                        font.pixelSize: theme.textMd
                    }
                }
                Keycap { text: mod + "K"; visible: !search.activeFocus }
            }
        }

        Text {
            Layout.leftMargin: theme.sp(4)
            Layout.topMargin: theme.sp(4)
            text: root.searching ? qsTr("Results") : qsTr("Recent")
            color: theme.subtle
            font.pixelSize: theme.textXs
            font.weight: Font.DemiBold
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
            ScrollBar.vertical: QuietScrollBar {}
            keyNavigationEnabled: true
            Keys.onReturnPressed: if (currentIndex >= 0) root.open(model[currentIndex].id)

            delegate: Rectangle {
                id: item
                required property var modelData
                required property int index
                readonly property bool current: modelData.id === backend.currentId
                width: ListView.view.width
                height: theme.rowHeight
                radius: theme.radius
                color: current ? theme.selection
                     : hover.hovered || (list.activeFocus && list.currentIndex === index) ? theme.hover
                     : "transparent"
                opacity: backend.busy && !current ? 0.55 : 1

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: theme.sp(8)
                    anchors.rightMargin: theme.sp(4)
                    spacing: theme.sp(4)
                    Text {
                        Layout.fillWidth: true
                        text: item.modelData.title || qsTr("Untitled chat")
                        color: item.current ? theme.strong : hover.hovered ? theme.foreground : theme.muted
                        font.pixelSize: theme.textMd
                        elide: Text.ElideRight
                    }
                    Rectangle {
                        Layout.preferredWidth: theme.controlHeightSm - 2
                        Layout.preferredHeight: theme.controlHeightSm - 2
                        radius: theme.radiusSm
                        visible: hover.hovered && !(backend.busy && item.current)
                        color: trashHover.hovered ? Qt.alpha(theme.danger, 0.12) : "transparent"
                        IconGlyph {
                            anchors.centerIn: parent
                            name: "trash"; size: 14
                            color: trashHover.hovered ? theme.danger : theme.subtle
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
                anchors.topMargin: theme.sp(6)
                anchors.left: parent.left
                anchors.leftMargin: theme.sp(4)
                width: parent.width - 12
                visible: list.count === 0
                text: root.searching ? qsTr("No chats match “%1”.").arg(search.text)
                                     : qsTr("Your chats will appear here.")
                color: theme.muted
                font.pixelSize: theme.textMd
                wrapMode: Text.Wrap
            }
        }

        // Settings and working folder
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: theme.rowHeight
            radius: theme.radius
            color: settingsHover.hovered ? theme.hover : "transparent"
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: theme.sp(8)
                anchors.rightMargin: theme.sp(8)
                spacing: theme.sp(8)
                IconGlyph { name: "sliders"; color: theme.subtle; size: 15 }
                Text {
                    text: qsTr("Settings")
                    color: settingsHover.hovered ? theme.strong : theme.muted
                    font.pixelSize: theme.textMd
                    Layout.fillWidth: true
                }
                Keycap { text: mod + ","; visible: settingsHover.hovered }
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
