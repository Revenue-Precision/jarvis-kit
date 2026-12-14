import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import "mac"

// Everything that was announced in the last two days and since: unread ones
// marked, newest first. Closing it marks them read. ↑/↓ and Enter work.
Popup {
    id: root
    objectName: "notifications"
    signal entryOpened(var action)

    parent: Overlay.overlay
    x: parent.width - width - 12
    // under the HUD, or under the toolbar in the Mac look (its bell, Ctrl+J)
    readonly property int top: typeof isMac !== "undefined" && isMac ? Mac.size.toolbar : theme.barHeight
    y: top + 4
    width: Math.min(360, parent.width - 24)
    height: Math.min(560, parent.height - 64)
    padding: 0
    focus: true
    closePolicy: Popup.CloseOnPressOutside
    Material.roundedScale: theme.radius
    onOpened: { list.currentIndex = activity.notifications.length > 0 ? 0 : -1; list.forceActiveFocus() }
    onClosed: activity.markAllRead()

    enter: Transition {
        ParallelAnimation {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 100 }
            NumberAnimation { property: "y"; from: root.top - 8; to: root.top + 4; duration: 120; easing.type: Easing.OutCubic }
        }
    }
    exit: Transition { NumberAnimation { property: "opacity"; to: 0; duration: 80 } }

    background: Rectangle {
        color: theme.elevated
        radius: theme.radiusLg
        border.color: theme.borderStrong
        Shadow { radius: parent.radius }
    }

    function ago(ms) {
        const minutes = Math.round((Date.now() - ms) / 60000)
        if (minutes < 1) return qsTr("now")
        if (minutes < 60) return qsTr("%1m").arg(minutes)
        if (minutes < 24 * 60) return qsTr("%1h").arg(Math.round(minutes / 60))
        return new Date(ms).toLocaleString(Qt.locale(translator.language), "ddd HH:mm")
    }
    function toneColor(tone) {
        return tone === "good" ? theme.good : tone === "bad" ? theme.danger : tone === "warn" ? theme.warn
             : tone === "accent" ? theme.accent : theme.info
    }
    function open_(n) {
        if (n && n.action && n.action.type !== "none") {
            root.entryOpened(n.action)
            root.close()
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            Layout.margins: theme.sp(12)
            Layout.topMargin: theme.sp(12)
            Layout.bottomMargin: theme.sp(8)
            spacing: theme.sp(6)
            Text {
                text: qsTr("Notifications")
                color: theme.strong
                font.pixelSize: theme.textBase
                font.weight: Font.DemiBold
            }
            Rectangle {
                visible: activity.unread > 0
                Layout.preferredHeight: 16
                Layout.preferredWidth: newText.implicitWidth + theme.sp(8)
                radius: 9
                color: theme.accentSoft
                Text {
                    id: newText
                    anchors.centerIn: parent
                    text: qsTr("%1 new").arg(activity.unread)
                    color: theme.accent
                    font.pixelSize: theme.textXs
                    font.weight: Font.Medium
                }
            }
            Item { Layout.fillWidth: true }
            ActionButton {
                visible: activity.unread > 0
                small: true
                primary: false
                text: qsTr("Mark all read")
                onClicked: activity.markAllRead()
            }
        }
        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: theme.border }

        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: activity.notifications
            boundsBehavior: Flickable.StopAtBounds
            keyNavigationEnabled: true
            highlightMoveDuration: 0
            ScrollBar.vertical: QuietScrollBar {}
            Keys.onReturnPressed: if (currentIndex >= 0) root.open_(activity.notifications[currentIndex])
            Keys.onSpacePressed: if (currentIndex >= 0) root.open_(activity.notifications[currentIndex])

            delegate: Rectangle {
                id: item
                required property var modelData
                required property int index
                readonly property color tone: root.toneColor(modelData.tone)
                width: ListView.view.width
                height: column.implicitHeight + theme.sp(20)
                color: "transparent"
                Rectangle {
                    anchors.fill: parent
                    anchors.leftMargin: theme.sp(4)
                    anchors.rightMargin: theme.sp(4)
                    anchors.topMargin: 1
                    anchors.bottomMargin: 1
                    radius: theme.radius
                    color: item.ListView.isCurrentItem && list.activeFocus ? theme.selection
                         : hover.hovered ? theme.hover : "transparent"
                }

                // Status, as a small dot: filled while unread.
                Rectangle {
                    x: 16
                    y: 14
                    width: 6
                    height: 6
                    radius: 3
                    color: item.modelData.unread ? item.tone : "transparent"
                    border.color: item.modelData.unread ? "transparent" : theme.borderStrong
                }
                ColumnLayout {
                    id: column
                    x: 34
                    y: 9
                    width: parent.width - 50
                    spacing: 2
                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            text: item.modelData.kicker
                            color: theme.muted
                            font.pixelSize: theme.textXs
                            font.weight: Font.DemiBold
                        }
                        Text {
                            text: root.ago(item.modelData.time)
                            color: theme.subtle
                            font.pixelSize: theme.textXs
                            font.features: { "tnum": 1 }
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: item.modelData.title
                        color: item.modelData.unread ? theme.strong : theme.foreground
                        font.pixelSize: theme.textMd
                        font.weight: item.modelData.unread ? Font.Medium : Font.Normal
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }
                    Text {
                        Layout.fillWidth: true
                        visible: (item.modelData.detail || "").length > 0
                        text: item.modelData.detail || ""
                        color: theme.muted
                        font.pixelSize: theme.textSm
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }
                }
                HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: root.open_(item.modelData) }
            }

            Text {
                anchors.centerIn: parent
                visible: list.count === 0
                text: qsTr("Nothing yet. Finished agent runs, merges and alerts show up here.")
                color: theme.muted
                font.pixelSize: theme.textMd
                width: parent.width - 48
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
            }
        }
    }
}
