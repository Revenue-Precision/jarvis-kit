import QtQuick
import ".."
import "."

// A source-list row (SPEC 4.1): 28 tall, radius 6, padding 10, a 16 symbol in
// the accent, 13 text (Medium when selected), and on the right a grey count,
// an orange pill or a shortcut (shown on hover and when selected).
//     MacSidebarRow { icon: "sun"; text: "Today"; selected: win.view === "today"; onClicked: ... }
//     MacSidebarRow { icon: "agents"; text: "Agents"; badge: 2 }
//     MacSidebarRow { text: chat.title; onContextMenu: (x, y) => menu.popupAt(this, x, y) }   // a chat row
//     MacSidebarRow { text: chat.title; running: true }    // a chat still answering: a small spinner
//     MacSidebarRow { text: chat.title; unread: true }     // answered while you were elsewhere: a dot
Item {
    id: root
    property string icon: ""
    property string text
    property bool selected: false
    property int count: 0            // a grey count (0 hides it)
    property int badge: 0            // an orange needs-you pill (0 hides it)
    property string shortcut: ""     // "⌘N", on hover or when selected
    property string toolTip: ""
    property bool dimmed: false
    property bool running: false     // a spinner on the right
    property bool unread: false      // an accent dot on the right
    // A window in the background draws its sidebar symbols grey.
    property bool windowActive: true
    readonly property bool hovered: hover.hovered
    signal clicked()
    signal contextMenu(real x, real y)

    implicitHeight: Mac.size.sidebarRow
    implicitWidth: 200
    Accessible.role: Accessible.Button
    Accessible.ignored: typeof isMac !== "undefined" && !isMac   // Linux: not in the accessibility tree
    Accessible.name: text
    Accessible.description: running ? qsTr("Still answering") : unread ? qsTr("New reply")
                          : badge > 0 ? qsTr("%1 need you").arg(badge) : count > 0 ? String(count) : shortcut
    Accessible.selected: selected
    Accessible.onPressAction: clicked()

    Rectangle {
        anchors.fill: parent
        radius: Mac.radius.row
        color: root.selected ? theme.fillSelected : hover.hovered && root.windowActive ? theme.fillHover : "transparent"
    }
    Row {
        id: lead
        anchors.left: parent.left
        anchors.leftMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
        visible: root.icon.length > 0
        IconGlyph {
            anchors.verticalCenter: parent.verticalCenter
            name: root.icon
            size: 16
            color: root.windowActive ? theme.accent : theme.text3
        }
    }
    Text {
        id: label
        anchors.left: lead.visible ? lead.right : parent.left
        anchors.leftMargin: lead.visible ? 8 : 10
        anchors.right: trailing.left
        anchors.rightMargin: trailing.width > 0 ? 6 : 0
        anchors.verticalCenter: parent.verticalCenter
        text: root.text
        color: theme.text
        opacity: root.dimmed ? 0.55 : 1
        font: root.selected ? Mac.font.bodyMedium : Mac.font.body
        elide: Text.ElideRight
    }
    Item {
        id: trailing
        anchors.right: parent.right
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        width: activity.visible ? activity.width : shortcutText.visible ? shortcutText.implicitWidth
             : pill.visible ? pill.width : countText.visible ? countText.implicitWidth : 0
        height: parent.height
        Item {
            id: activity
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: root.running || root.unread
            width: 12
            height: 12
            MacSpinner { visible: root.running; anchors.centerIn: parent; size: 12; color: theme.text3 }
            Rectangle {
                visible: !root.running && root.unread
                anchors.centerIn: parent
                width: 8
                height: 8
                radius: 4
                color: root.windowActive ? theme.accent : theme.text3
            }
        }
        Text {
            id: shortcutText
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: !activity.visible && root.shortcut.length > 0 && (hover.hovered || root.selected)
            text: root.shortcut
            color: theme.text2
            font: Mac.font.callout
        }
        MacBadge {
            id: pill
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: !shortcutText.visible && root.badge > 0
            count: root.badge
            kind: "warning"
        }
        Text {
            id: countText
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: !shortcutText.visible && !pill.visible && root.count > 0
            text: String(root.count)
            color: theme.text2
            font: Mac.font.callout
        }
    }
    HoverHandler { id: hover }
    TapHandler { onTapped: root.clicked() }
    TapHandler {
        acceptedButtons: Qt.RightButton
        onTapped: (point) => root.contextMenu(point.position.x, point.position.y)
    }
    // The tooltip (a pop-up of its own) is made only while the pointer rests on a row whose
    // title is cut short, not once for every row of a long list.
    Loader {
        anchors.fill: parent
        active: root.toolTip.length > 0 && hover.hovered && label.truncated
        sourceComponent: MacToolTip { visible: true; text: root.toolTip }
    }
}
