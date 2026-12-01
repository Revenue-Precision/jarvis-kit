import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// One of the Jarvis views beside the chat: a title, a line saying what it is,
// and its content in a centred column that scrolls.
Item {
    id: page
    property string title
    property string subtitle
    property bool loading: false
    property bool canRefresh: false
    // (Its texts take theme.font when the Agents tab's HUD look sets one.)
    // Off when the page sits under a header of its own (the Agents tab's List).
    property bool showHeader: true
    signal refreshRequested()
    default property alias content: column.data

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 56
            visible: page.showHeader
            color: theme.background
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 20
                anchors.rightMargin: 12
                spacing: 10
                Text {
                    Layout.fillWidth: true
                    text: page.title
                    color: theme.strong
                    font.family: theme.font || Qt.application.font.family; font.pixelSize: 15
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Text {
                    visible: page.loading
                    text: qsTr("Loading…")
                    color: theme.muted
                    font.family: theme.font || Qt.application.font.family; font.pixelSize: 12
                }
                Rectangle {
                    visible: page.canRefresh
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    radius: Math.min(6, theme.radius)
                    color: refreshHover.hovered ? theme.selection : "transparent"
                    IconGlyph { anchors.centerIn: parent; name: "refresh"; size: 16; color: theme.foreground }
                    HoverHandler { id: refreshHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: page.refreshRequested() }
                    ToolTip.visible: refreshHover.hovered
                    ToolTip.delay: 500
                    ToolTip.text: qsTr("Refresh")
                }
            }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: theme.selection }
        }

        Flickable {
            id: flick
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentHeight: column.implicitHeight + 48
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            ColumnLayout {
                id: column
                width: Math.min(760, flick.width - 48)
                x: (flick.width - width) / 2
                y: 20
                spacing: 12

                Text {
                    Layout.fillWidth: true
                    visible: page.subtitle.length > 0
                    text: page.subtitle
                    color: theme.muted
                    font.family: theme.font || Qt.application.font.family; font.pixelSize: 13
                    wrapMode: Text.Wrap
                }
            }
        }
    }
}
