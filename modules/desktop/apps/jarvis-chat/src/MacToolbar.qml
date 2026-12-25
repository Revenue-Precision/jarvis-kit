import QtQuick
import "mac"

// The Mac window's toolbar row (SPEC 4.1): 52 tall, level with the traffic
// lights, no background. Leading: the sidebar toggle, then the title (the
// chat's title; a kit page's own title only once it scrolls under). Trailing:
// the view's own items (its `macToolbar` component), a hairline, and the
// palette button. A hairline shows under it once the content scrolls.
Item {
    id: root
    property string title: ""
    property Component trailing: null
    property bool scrolled: false
    property bool sidebarOpen: true
    // Where the row starts: after the traffic lights when the sidebar is hidden.
    property int leadingInset: 12
    signal sidebarToggled()
    signal paletteRequested()
    signal notificationsRequested()
    // Linux (the Mac look there): the bell for the notification centre (Ctrl+J), with the
    // unread count; on a Mac they reach the desktop (Notification Centre and the island).
    property bool showBell: false
    property int unread: 0
    property bool notificationsOpen: false

    implicitHeight: Mac.size.toolbar
    Accessible.role: Accessible.ToolBar
    Accessible.name: qsTr("Toolbar")

    // the empty band moves the window (drag) and zooms it (double-click)
    MacWindowDrag {
        anchors.fill: parent
    }

    Row {
        id: lead
        anchors.left: parent.left
        anchors.leftMargin: root.leadingInset
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6
        MacIconButton {
            anchors.verticalCenter: parent.verticalCenter
            icon: "sidebar"
            toolTip: root.sidebarOpen ? qsTr("Hide Sidebar") : qsTr("Show Sidebar")
            shortcut: "⌃⌘S"
            onClicked: root.sidebarToggled()
        }
    }
    Text {
        id: titleText
        anchors.left: lead.right
        anchors.leftMargin: 10
        anchors.right: trail.left
        anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        text: root.title
        color: theme.text
        font: Mac.font.toolbarTitle
        elide: Text.ElideRight
    }
    Row {
        id: trail
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6
        Loader {
            id: viewItems
            anchors.verticalCenter: parent.verticalCenter
            sourceComponent: root.trailing
        }
        MacToolbarDivider {
            visible: viewItems.item !== null && viewItems.width > 0
            anchors.verticalCenter: parent.verticalCenter
        }
        MacIconButton {
            anchors.verticalCenter: parent.verticalCenter
            icon: "search"
            toolTip: qsTr("Search or Type a Command")
            shortcut: "⌘K"
            onClicked: root.paletteRequested()
        }
        Item {
            visible: root.showBell
            anchors.verticalCenter: parent.verticalCenter
            width: bell.width
            height: bell.height
            MacIconButton {
                id: bell
                objectName: "notificationsButton"
                icon: "bell"
                active: root.notificationsOpen
                toolTip: root.unread > 0 ? qsTr("Notifications (%1 unread)").arg(root.unread) : qsTr("Notifications")
                shortcut: "⌘J"
                onClicked: root.notificationsRequested()
            }
            MacBadge {
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.rightMargin: -4
                anchors.topMargin: -3
                count: root.unread
                text: root.unread > 99 ? "99+" : String(root.unread)
                kind: "accent"
            }
        }
    }
    Rectangle {
        visible: root.scrolled
        anchors.bottom: parent.bottom
        width: parent.width
        height: 1
        color: theme.separator
    }
}
