import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// One of the Jarvis views beside the chat: the shared ViewHeader (icon,
// title, refresh), then a centred column that scrolls, starting with a line
// saying what the view is.
FocusScope {
    id: page
    property string title
    property string subtitle
    property string icon
    property bool loading: false
    property bool canRefresh: false
    signal refreshRequested()
    default property alias content: column.data
    // Arrow keys and Page Up/Down scroll the page when nothing inside takes them.
    focus: true
    Keys.onPressed: (event) => {
        const step = event.key === Qt.Key_Down ? 60 : event.key === Qt.Key_Up ? -60
                   : event.key === Qt.Key_PageDown ? flick.height * 0.9 : event.key === Qt.Key_PageUp ? -flick.height * 0.9
                   : event.key === Qt.Key_Home ? -1e9 : event.key === Qt.Key_End ? 1e9 : 0
        if (step === 0) return
        flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, flick.contentY + step))
        event.accepted = true
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        ViewHeader {
            icon: page.icon
            title: page.title
            loading: page.loading
            scrolled: flick.contentY > 2
            IconButton {
                visible: page.canRefresh
                implicitWidth: theme.controlHeight
                implicitHeight: theme.controlHeight
                icon: "refresh"
                tip: qsTr("Refresh")
                activeFocusOnTab: true
                Keys.onReturnPressed: page.refreshRequested()
                Keys.onSpacePressed: page.refreshRequested()
                onClicked: page.refreshRequested()
                FocusRing {}
            }
        }

        Flickable {
            id: flick
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentHeight: column.implicitHeight + theme.sp(40)
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            ScrollBar.vertical: QuietScrollBar {}

            ColumnLayout {
                id: column
                width: Math.min(720, flick.width - 48)
                x: (flick.width - width) / 2
                y: theme.sp(16)
                spacing: theme.sp(8)
                Text {
                    Layout.fillWidth: true
                    Layout.bottomMargin: theme.sp(8)
                    visible: page.subtitle.length > 0
                    text: page.subtitle
                    color: theme.muted
                    font.pixelSize: theme.textMd
                    lineHeight: 1.15
                    wrapMode: Text.Wrap
                }
            }
        }
    }
}
