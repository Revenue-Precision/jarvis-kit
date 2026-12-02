import QtQuick
import QtQuick.Controls
import "../mac"

// A kit page on a Mac (SPEC 4.4 to 4.9), made by KitPage.qml when the page
// gives macContent: the page head (the 22 pt title and one line under it),
// then the page's own content, scrolling as one. The page starts 32 pt from
// the sidebar (24 when the window is narrow) and grows to the page's maximum
// width on the trailing side only, so the title never moves between pages.
Flickable {
    id: flick
    readonly property alias body: content.item
    readonly property int inset: width < 660 ? Mac.space.xl : Mac.space.xxl
    readonly property real columnWidth: Math.max(0, Math.min(page.macWidth, width - 2 * inset))

    function scrollTo(y) {
        contentY = Math.max(0, Math.min(contentHeight - height, y + content.y - 12))
    }

    contentWidth: width
    contentHeight: content.y + content.height + Mac.space.x40
    boundsBehavior: Flickable.StopAtBounds
    clip: true
    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

    Column {
        id: head
        x: flick.inset
        y: Mac.space.xs
        width: flick.columnWidth
        MacText {
            role: "pageTitle"
            width: parent.width
            text: page.title
            elide: Text.ElideRight
        }
        MacText {
            visible: text.length > 0
            width: parent.width
            secondary: true
            text: page.macSubtitle
            wrapMode: Text.Wrap
        }
    }

    Loader {
        id: content
        x: flick.inset
        y: head.y + head.height + (page.macDashboard ? Mac.space.xl : Mac.space.l20)
        width: flick.columnWidth
        sourceComponent: page.macContent
        onLoaded: item.width = Qt.binding(function () { return content.width })
    }
}
