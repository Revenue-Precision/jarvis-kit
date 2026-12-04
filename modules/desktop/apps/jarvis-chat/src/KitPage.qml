import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// One of the Jarvis views beside the chat: the shared ViewHeader (icon,
// title, refresh), then a centred column that scrolls, starting with a line
// saying what the view is.
//
// On a Mac a page can give `macContent` (SPEC 4.4 to 4.9): then the title and
// its line sit in the content as the page head (22 pt), the page starts 32 pt
// from the sidebar (24 in a narrow window) and grows to `macWidth` on the
// trailing side, and its toolbar items come from `macToolbar`. Without
// macContent (and always on Linux) it is the page below, as before.
FocusScope {
    id: page
    property string title
    property string subtitle
    property string icon
    property bool loading: false
    property bool canRefresh: false
    // (Its texts take theme.font when the Agents tab's HUD look sets one.)
    // Off when the page sits under a header of its own (the Agents tab's List).
    property bool showHeader: true
    signal refreshRequested()
    default property alias content: column.data
    // Arrow keys and Page Up/Down scroll the page when nothing inside takes them.
    focus: true
    Keys.onPressed: (event) => {
        if (page.macLayout) return
        const step = event.key === Qt.Key_Down ? 60 : event.key === Qt.Key_Up ? -60
                   : event.key === Qt.Key_PageDown ? flick.height * 0.9 : event.key === Qt.Key_PageUp ? -flick.height * 0.9
                   : event.key === Qt.Key_Home ? -1e9 : event.key === Qt.Key_End ? 1e9 : 0
        if (step === 0) return
        flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, flick.contentY + step))
        event.accepted = true
    }

    // ---- the Mac page (read by Main.qml's toolbar: macTitle, macToolbar, macBackground, macScrolled) ----
    property Component macContent: null
    property Component macToolbar: null
    property int macWidth: 1040
    // The line under the page title on a Mac (the date on Today); the subtitle unless the page says.
    property string macSubtitle: subtitle
    // A dashboard (Today, Usage) sits on the canvas; a list page (Work, Night) on the background.
    property bool macDashboard: true
    readonly property bool macLayout: typeof isMac !== "undefined" && isMac && macContent !== null
    readonly property var macBackground: macLayout ? (macDashboard ? theme.canvas : theme.background) : undefined
    readonly property real macContentY: macLoader.item ? macLoader.item.contentY : 0
    readonly property bool macScrolled: macLayout && macContentY > 1
    // The page title moves into the toolbar once it has scrolled under it.
    readonly property string macTitle: macLayout && macContentY > 34 ? title : ""
    // The page's own content (the item macContent made), and a way to scroll to a part of it.
    readonly property var macItem: macLoader.item ? macLoader.item.body : null
    function macScrollTo(y) { if (macLoader.item) macLoader.item.scrollTo(y) }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0
        visible: !page.macLayout

        ViewHeader {
            visible: page.showHeader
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
                    font.family: theme.font || Qt.application.font.family; font.pixelSize: theme.textMd
                    lineHeight: 1.15
                    wrapMode: Text.Wrap
                }
            }
        }
    }

    Loader {
        id: macLoader
        anchors.fill: parent
        active: page.macLayout
        source: "pages/MacPage.qml"
    }
}
