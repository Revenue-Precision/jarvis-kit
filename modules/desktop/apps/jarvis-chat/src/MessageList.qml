import QtQuick
import QtQuick.Controls

// The open conversation. Follows new text to the bottom unless the person
// has scrolled up to read something.
ListView {
    id: list
    property bool followEnd: true
    // A message's Edit: put its text back in the message box.
    signal editRequested(string text)

    model: backend.entries
    clip: true
    spacing: 0
    boundsBehavior: Flickable.StopAtBounds
    topMargin: 20
    bottomMargin: 12
    reuseItems: false
    cacheBuffer: 2000
    ScrollBar.vertical: QuietScrollBar {}

    delegate: MessageRow {}

    footer: Item {
        width: list.width
        height: backend.busy ? 44 : 8
        ThinkingDots {
            visible: backend.busy
            anchors.verticalCenter: parent.verticalCenter
            x: (list.width - Math.min(760, list.width - 48)) / 2
        }
    }

    onMovementStarted: followEnd = false
    onAtYEndChanged: if (atYEnd) followEnd = true
    onContentHeightChanged: if (followEnd) Qt.callLater(positionViewAtEnd)
    onCountChanged: if (followEnd) Qt.callLater(positionViewAtEnd)
    Connections {
        target: backend
        function onBusyChanged() { if (backend.busy) { list.followEnd = true; Qt.callLater(list.positionViewAtEnd) } }
    }
}
