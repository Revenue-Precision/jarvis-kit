import QtQuick
import QtQuick.Layouts

// What a list shows when it has nothing: a quiet card with an icon, a line
// that says why, and what fills it. While the list is loading it shows
// shimmering placeholder rows instead, so the layout doesn't jump.
Rectangle {
    id: root
    property string icon: "check"
    property string title
    property string body
    property bool loading: false
    property int skeletonRows: 2

    Layout.fillWidth: true
    implicitHeight: loading ? skeleton.implicitHeight : content.implicitHeight + theme.sp(28)
    radius: theme.radiusLg
    color: loading ? "transparent" : Qt.alpha(theme.surface, 0.5)
    border.color: loading ? "transparent" : theme.border

    RowLayout {
        id: content
        visible: !root.loading
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: theme.sp(16)
        anchors.rightMargin: theme.sp(16)
        spacing: theme.sp(12)
        Rectangle {
            Layout.alignment: Qt.AlignTop
            implicitWidth: theme.sp(28)
            implicitHeight: theme.sp(28)
            radius: width / 2
            color: theme.surface2
            IconGlyph { anchors.centerIn: parent; name: root.icon; size: 14; color: theme.muted }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: theme.sp(2)
            Text {
                Layout.fillWidth: true
                text: root.title
                color: theme.foreground
                font.pixelSize: theme.textMd
                font.weight: Font.Medium
                wrapMode: Text.Wrap
            }
            Text {
                Layout.fillWidth: true
                visible: root.body.length > 0
                text: root.body
                color: theme.muted
                font.pixelSize: theme.textSm
                wrapMode: Text.Wrap
            }
        }
    }

    Column {
        id: skeleton
        visible: root.loading
        width: parent.width
        spacing: theme.sp(8)
        Repeater {
            model: root.skeletonRows
            Rectangle {
                required property int index
                width: skeleton.width
                height: theme.sp(52)
                radius: theme.radiusLg
                color: theme.surface
                border.color: theme.border
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    x: theme.sp(14)
                    spacing: theme.sp(8)
                    Rectangle { width: parent.parent.width * (0.45 - index * 0.08); height: theme.sp(8); radius: 4; color: theme.surface3 }
                    Rectangle { width: parent.parent.width * 0.25; height: theme.sp(6); radius: 3; color: theme.surface2 }
                }
                SequentialAnimation on opacity {
                    running: root.loading
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.55; duration: 650; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1; duration: 650; easing.type: Easing.InOutSine }
                }
            }
        }
    }
}
