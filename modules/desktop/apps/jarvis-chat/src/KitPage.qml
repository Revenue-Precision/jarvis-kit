import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// One of the Jarvis views beside the chat: a title, a line saying what it is,
// and its content in a centred column that scrolls.
//
// On a Mac a page can give `macContent` (SPEC 4.4 to 4.9): then the title and
// its line sit in the content as the page head (22 pt), the page starts 32 pt
// from the sidebar (24 in a narrow window) and grows to `macWidth` on the
// trailing side, and its toolbar items come from `macToolbar`. Without
// macContent (and always on Linux) it is the page below, as before.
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

    Loader {
        id: macLoader
        anchors.fill: parent
        active: page.macLayout
        source: "pages/MacPage.qml"
    }
}
