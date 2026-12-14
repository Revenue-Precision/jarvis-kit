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
//     MacSidebarRow { icon: "agents"; text: "Agents"; expandable: true; expanded: open; onToggled: open = !open }
//                                                          // rows of its own under it: a chevron at the end
//     MacSidebarRow { text: chat.title; indent: 24 }       // one of those rows, its title under the parent's
Item {
    id: root
    property string icon: ""
    property string text
    property bool selected: false
    property int count: 0            // a grey count (0 hides it)
    property string note: ""         // a short grey word in its place ("$4.20 · agy 12%"); a count wins
    property int badge: 0            // an orange needs-you pill (0 hides it)
    property string shortcut: ""     // "⌘N", on hover or when selected
    property string toolTip: ""
    property bool dimmed: false
    property bool running: false     // a spinner on the right
    property bool unread: false      // an accent dot on the right
    property bool expandable: false  // it has rows of its own under it: a chevron at the end, which toggles them
    property bool expanded: false
    property int indent: 0           // a row under another: its content starts this much further in
    // A window in the background draws its sidebar symbols grey.
    property bool windowActive: true
    readonly property bool hovered: hover.hovered
    signal clicked()
    signal toggled()
    signal contextMenu(real x, real y)

    implicitHeight: Mac.size.sidebarRow
    implicitWidth: 200
    Accessible.role: Accessible.Button
    Accessible.ignored: typeof isMac !== "undefined" && !isMac   // Linux: not in the accessibility tree
    Accessible.name: text
    Accessible.description: (expandable ? (expanded ? qsTr("Expanded") : qsTr("Collapsed")) + ". " : "")
                          + (running ? qsTr("Still answering") : unread ? qsTr("New reply")
                             : badge > 0 ? qsTr("%1 need you").arg(badge) : count > 0 ? String(count) : Mac.keys(shortcut))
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
        anchors.leftMargin: 10 + root.indent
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
        anchors.leftMargin: lead.visible ? 8 : 10 + root.indent
        anchors.right: trailing.left
        anchors.rightMargin: trailing.width > 0 ? 6 : 0
        anchors.verticalCenter: parent.verticalCenter
        text: root.text
        color: theme.text
        opacity: root.dimmed ? 0.55 : 1
        font: root.selected ? Mac.font.bodyMedium : Mac.font.body
        elide: Text.ElideRight
    }
    // On the right, side by side: a spinner or a dot, then the shortcut, the pill or the count, then the chevron.
    Row {
        id: trailing
        anchors.right: parent.right
        anchors.rightMargin: root.expandable ? 6 : 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6
        Item {
            id: activity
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
            anchors.verticalCenter: parent.verticalCenter
            visible: !activity.visible && root.shortcut.length > 0 && (hover.hovered || root.selected)
            text: Mac.keys(root.shortcut)
            color: theme.text2
            font: Mac.font.callout
        }
        MacBadge {
            id: pill
            anchors.verticalCenter: parent.verticalCenter
            visible: !shortcutText.visible && root.badge > 0
            count: root.badge
            kind: "warning"
        }
        Text {
            id: countText
            anchors.verticalCenter: parent.verticalCenter
            visible: !shortcutText.visible && !pill.visible && root.count > 0
            text: String(root.count)
            color: theme.text2
            font: Mac.font.callout
        }
        Text {
            id: noteText
            anchors.verticalCenter: parent.verticalCenter
            visible: !shortcutText.visible && !pill.visible && !countText.visible && root.note.length > 0
            text: root.note
            color: theme.text3
            font: Mac.font.callout
        }
        // the chevron: a click on it opens or closes the rows under this one (the row's own click is the rest of it)
        Item {
            id: chevron
            objectName: "sidebarRowChevron"
            anchors.verticalCenter: parent.verticalCenter
            visible: root.expandable
            width: 20
            height: 20
            Rectangle {
                anchors.fill: parent
                radius: 5
                visible: chevronHover.hovered
                color: theme.fillHover
            }
            IconGlyph {
                anchors.centerIn: parent
                name: root.expanded ? "chevD" : "chevR"
                size: 11
                color: theme.text2
            }
            HoverHandler { id: chevronHover }
        }
    }
    HoverHandler { id: hover }
    TapHandler {
        onTapped: (point) => {
            if (root.expandable && point.position.x >= root.width - trailing.anchors.rightMargin - chevron.width - 2) root.toggled()
            else root.clicked()
        }
    }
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
