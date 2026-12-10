import QtQuick
import QtQuick.Controls
import "chat"

// The open conversation. Follows new text to the bottom unless the person
// has scrolled up to read something.
// On a Mac (SPEC 4.2) it is a 680 pt column that scrolls under the floating
// composer, with a hairline under the toolbar once it scrolls; a turn's tool
// steps fold into "N steps" (chat/MacMessageRow.qml). Its rows come from
// backend.foldedEntries, which leaves a folded run's steps out: a run of 150
// steps is one row, not 150 empty ones the list would have to make.
ListView {
    id: list
    property bool followEnd: true
    // A message's Edit: put its text back in the message box.
    signal editRequested(string text)

    readonly property bool macScrolled: isMac && !atYBeginning && count > 0
    // Opens or folds the run of steps that entry `row` (a row of
    // backend.entries) is part of.
    function setStepsOpen(row, open) { if (isMac) backend.foldedEntries.setRunOpen(row, open) }
    // positionViewAtEnd/AtBeginning leave out the margins; on a Mac the bottom
    // one is the room under the floating composer, so go all the way.
    function toEnd() {
        positionViewAtEnd()
        if (isMac) contentY = Math.max(originY - topMargin, originY + contentHeight - height + bottomMargin)
    }
    function toBeginning() {
        positionViewAtBeginning()
        if (isMac) contentY = originY - topMargin
    }

    model: isMac ? backend.foldedEntries : backend.entries
    clip: true
    spacing: 0
    boundsBehavior: Flickable.StopAtBounds
    topMargin: 20
    bottomMargin: isMac ? ChatLayout.composerHeight + 32 : 12
    reuseItems: false
    // On a Mac every row is made, not only those near the screen (folded steps keep the rows
    // few). With a 2000 pt buffer some chats froze the window as they opened: a row at the
    // buffer's edge came in, its real height pushed it out, it went, and it came back in, forever.
    cacheBuffer: isMac ? 1000000 : 2000
    ScrollBar.vertical: QuietScrollBar {}

    delegate: MessageRow {}

    footer: Item {
        width: list.width
        height: backend.busy ? 44 : 8
        ThinkingDots {
            visible: backend.busy && !isMac
            anchors.verticalCenter: parent.verticalCenter
            x: (list.width - Math.min(760, list.width - 48)) / 2
        }
        Loader {
            active: isMac && backend.busy
            anchors.verticalCenter: parent.verticalCenter
            x: (list.width - Math.min(680, list.width)) / 2 + 24
            sourceComponent: MacThinking {}
        }
    }

    // Mac: the toolbar's hairline, once the conversation scrolls under it.
    Rectangle {
        parent: list
        visible: list.macScrolled
        width: list.width
        height: 1
        color: theme.separator
        z: 2
    }

    onMovementStarted: followEnd = false
    onAtYEndChanged: if (atYEnd) followEnd = true
    onContentHeightChanged: if (followEnd) Qt.callLater(toEnd)
    onCountChanged: if (followEnd) Qt.callLater(toEnd)
    Connections {
        target: backend
        function onBusyChanged() { if (backend.busy) { list.followEnd = true; Qt.callLater(list.toEnd) } }
        // Another chat came on screen: start at its end.
        function onCurrentChanged() { list.followEnd = true; Qt.callLater(list.toEnd) }
    }
}
