import QtQuick
import QtQuick.Controls
import "chat"

// The open conversation. Follows new text to the bottom unless the person
// has scrolled up to read something.
// On a Mac (SPEC 4.2) it is a 680 pt column that scrolls under the floating
// composer, with a hairline under the toolbar once it scrolls; a turn's tool
// steps fold into "N steps" (chat/MacMessageRow.qml).
ListView {
    id: list
    property bool followEnd: true

    // ---- Mac: what a row needs to know about its neighbours ----
    // Bumped whenever the entries change, so rows re-read their neighbours.
    property int revision: 0
    // Runs of tool steps the person opened, by the run's first row.
    property var openSteps: ({})
    readonly property bool macScrolled: isMac && !atYBeginning && count > 0
    function setStepsOpen(row, open) {
        if (!isMac) return
        const map = Object.assign({}, openSteps)
        map[row] = open
        openSteps = map
    }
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
    // An entry's field by row (roles: EntryModel's order, from Qt.UserRole + 1).
    readonly property var roles: ({ kind: 257, text: 258, label: 259, running: 262, failed: 263 })
    function entry(row, field) {
        void list.revision
        if (row < 0 || row >= backend.entries.count) return undefined
        return backend.entries.data(backend.entries.index(row, 0), roles[field])
    }

    model: backend.entries
    clip: true
    spacing: 0
    boundsBehavior: Flickable.StopAtBounds
    topMargin: 20
    bottomMargin: isMac ? ChatLayout.composerHeight + 32 : 12
    reuseItems: false
    cacheBuffer: 2000
    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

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
        function onCurrentChanged() { if (isMac) list.openSteps = ({}) }
    }
    Connections {
        target: isMac ? backend.entries : null
        function onRowsInserted() { list.revision++ }
        function onRowsRemoved() { list.revision++ }
        function onDataChanged() { list.revision++ }
        function onModelReset() { list.revision++ }
    }
}
