import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// The one header every view uses (the chat's too): a 44px bar with the
// view's icon and title, an optional short line beside it, and the view's
// own actions on the right (search, refresh, toggles). A hairline appears
// only once content scrolls under it. Same height, padding and type
// everywhere, so moving between views never shifts the frame.
Rectangle {
    id: root
    property string icon
    property string title
    property string subtitle
    property bool scrolled: false
    property bool loading: false
    // The icon can be a button (the chat's: show or hide the chat list).
    property string iconTip
    signal iconClicked()
    default property alias actions: actionRow.data

    Layout.fillWidth: true
    implicitHeight: theme.barHeight + theme.sp(8)
    color: theme.background

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: theme.sp(12)
        anchors.rightMargin: theme.sp(8)
        spacing: theme.sp(8)

        Rectangle {
            visible: root.icon.length > 0
            Layout.preferredWidth: theme.controlHeight
            Layout.preferredHeight: theme.controlHeight
            radius: theme.radius
            color: root.iconTip.length > 0 && iconHover.hovered ? theme.hover : "transparent"
            IconGlyph {
                anchors.centerIn: parent
                name: root.icon
                size: 15
                color: root.iconTip.length > 0 && iconHover.hovered ? theme.strong : theme.muted
            }
            HoverHandler { id: iconHover; enabled: root.iconTip.length > 0; cursorShape: Qt.PointingHandCursor }
            TapHandler { enabled: root.iconTip.length > 0; onTapped: root.iconClicked() }
            ToolTip.visible: iconHover.hovered && root.iconTip.length > 0
            ToolTip.delay: 500
            ToolTip.text: root.iconTip
        }
        Text {
            Layout.maximumWidth: root.width * 0.5
            text: root.title
            color: theme.strong
            font.pixelSize: theme.textMd
            font.weight: Font.DemiBold
            font.letterSpacing: -0.1
            elide: Text.ElideRight
        }
        Text {
            Layout.fillWidth: true
            text: root.subtitle
            visible: root.subtitle.length > 0 && root.width > theme.sp(560)
            color: theme.subtle
            font.pixelSize: theme.textSm
            elide: Text.ElideRight
        }
        Item { Layout.fillWidth: true; visible: !(root.subtitle.length > 0 && root.width > theme.sp(560)) }
        // A thin indeterminate bar would jump; a quiet word is enough.
        Text {
            visible: root.loading
            text: qsTr("Loading…")
            color: theme.subtle
            font.pixelSize: theme.textSm
        }
        RowLayout {
            id: actionRow
            spacing: theme.sp(6)
        }
    }
    Rectangle {
        anchors.bottom: parent.bottom
        width: parent.width
        height: 1
        color: theme.border
        opacity: root.scrolled ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 120 } }
    }
}
