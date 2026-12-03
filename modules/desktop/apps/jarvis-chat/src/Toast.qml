import QtQuick
import QtQuick.Layouts
import "mac"
import "chat"

// Says what went wrong (or, with good, that something worked), at the bottom
// of the window, for a few seconds. On a Mac (SPEC 4.12): bottom centre, 36
// tall, radius 12, a popover with its shadow, a symbol in the state colour and
// an optional quiet action: show(message, ok, actionText, action) keeps it 6 s
// instead of 4. On a Mac it is centred on the content (right of the sidebar,
// left of the Agents inspector, docked or floating), and in a conversation it
// sits 16 above the composer card (the conversation makes room for it, Main.qml).
// Its text wraps to at most five lines and ends in an ellipsis after that.
// The empty chat (MacWelcome, in every step) has the composer under the hello and
// controls further down, so there the toast takes the first of these that fits:
//   1. the bottom place (32 above the window's bottom) when it, and 8 more, covers
//      none of the welcome (the Try rows, the hint, the sign-in group, the steps);
//   2. 16 under the toolbar when it ends 8 above the welcome's first visible part;
//   3. 16 under the toolbar when it covers only the mark, the title and the hello
//      sentence and ends 16 above the first control (the composer card, or the
//      Sign In / Install button);
//   4. else the bottom place.
// When its place changes while it shows (the first message sent, the welcome
// scrolled, the window resized past a fit), it fades out (Mac.motion.fast, the exit
// easing), moves while out of sight, and fades back in (Mac.motion.base, the base
// easing) at the new place rather than jumping; with Reduce Motion it simply moves.
Item {
    id: root
    // Mac: where the content starts (the sidebar's width while it shows).
    property real contentLeft: 0
    // Mac: the room a pane takes on the content's right (the Agents inspector):
    // the toast is centred on what is left.
    property real contentRight: 0
    // Mac: the chat is on screen, its composer at the bottom.
    property bool overComposer: false
    // Mac, outside the chat: this much at the bottom stays clear (the sidebar's
    // footer, when the toast reaches over the sidebar); the toast sits 16 above it.
    property real bottomClear: 0
    property bool good: false
    property string actionText: ""
    property var action: null
    function show(message, ok, actionText, action) {
        good = !!ok
        label.text = message
        root.actionText = actionText || ""
        root.action = action || null
        opacity = 1
        timer.interval = isMac ? (root.actionText.length > 0 ? 6000 : 4000) : 6000
        timer.restart()
    }

    anchors.horizontalCenter: parent.horizontalCenter
    anchors.horizontalCenterOffset: isMac ? (contentLeft - contentRight) / 2 : 0
    // Linux: 120 above the window's bottom. A Mac places it itself (y, below).
    anchors.bottom: isMac ? undefined : parent.bottom
    anchors.bottomMargin: !isMac ? 120 : 0

    // Mac: where it goes now (see the top of this file), worked out in one go so a
    // change never passes through a half-updated place. key names the place;
    // welcome says which of the empty chat's four it took ("bottom", "top",
    // "topOverText", "bottomFallback"; "" outside the empty chat).
    readonly property var place: isMac ? root.findPlace() : null
    // Mac, the empty chat: the toast is 16 under the toolbar (places 2 and 3).
    readonly property bool underToolbar: !!place && place.key === "top"
    readonly property string welcomePlace: place ? place.welcome : ""
    function findPlace() {
        const h = root.height
        const H = parent ? parent.height : 0
        const top = Mac.size.toolbar + 16
        if (overComposer && ChatLayout.welcomeVisible) {
            const bottom = Math.max(top, H - 32 - h)
            const welcome = bottom - 8 >= ChatLayout.welcomeContentBottom ? "bottom"
                          : top + h + 8 <= ChatLayout.welcomeContentTop ? "top"
                          : top + h + 16 <= ChatLayout.welcomeActionTop ? "topOverText"
                          : "bottomFallback"
            const up = welcome === "top" || welcome === "topOverText"
            return { key: up ? "top" : "welcome", welcome: welcome, y: up ? top : bottom }
        }
        // the composer card floats 16 above the window's bottom; the toast 16 above it
        const margin = overComposer ? ChatLayout.composerHeight + 32 : bottomClear > 0 ? bottomClear + 16 : 32
        return { key: overComposer ? "chat" : "page", welcome: "", y: H - margin - h }
    }
    // Mac: a move between places while it shows fades it out, moves it, and fades it back
    // in (placeFade dims the drawn toast); a change within a place (a window resize, the
    // composer growing) it simply follows.
    property real placeFade: 1
    property bool placeHeld: false
    property real heldY: 0
    property string lastKey: ""
    property real lastY: 0
    onPlaceChanged: {
        if (!place)
            return
        const moving = lastKey !== "" && place.key !== lastKey && Math.abs(place.y - lastY) > 1
                       && root.visible && Mac.motion.move > 0
        if (moving && !placeHeld) {
            heldY = lastY
            placeHeld = true
            placeMove.restart()
        }
        lastKey = place.key
        lastY = place.y
    }
    onVisibleChanged: if (isMac && !visible) { placeMove.stop(); placeHeld = false; placeFade = 1 }
    Binding {
        target: root
        property: "y"
        when: isMac && !!root.place
        // (evaluated even while `when` is false, as on Linux, where place is null)
        value: root.place ? (root.placeHeld ? root.heldY : root.place.y) : 0
    }
    SequentialAnimation {
        id: placeMove
        NumberAnimation { target: root; property: "placeFade"; to: 0; duration: isMac ? Mac.motion.fast : 0; easing.type: isMac ? Mac.motion.exitEasing : Easing.Linear }
        // two frames out of sight on each side of the move, so it is never drawn half-faded at
        // one place and then at the other (the exit easing drops fastest at its end, the base
        // easing rises fastest at its start)
        PauseAnimation { duration: isMac ? 32 : 0 }
        ScriptAction { script: root.placeHeld = false }
        PauseAnimation { duration: isMac ? 32 : 0 }
        NumberAnimation { target: root; property: "placeFade"; to: 1; duration: isMac ? Mac.motion.base : 0; easing.type: isMac ? Mac.motion.baseEasing : Easing.Linear }
    }

    width: isMac ? Math.min((macLook.item ? macLook.item.rowWidth : 0) + 28, parent.width - contentLeft - contentRight - 48)
                 : Math.min(row.implicitWidth + 32, parent.width - 48)
    height: isMac ? Math.max(36, (macLook.item ? macLook.item.rowHeight : 0) + 16) : row.implicitHeight + 20
    opacity: 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: isMac ? Mac.motion.base : 180 } }

    Rectangle {
        visible: !isMac
        anchors.fill: parent
        radius: theme.radius
        color: theme.surface
        border.color: Qt.alpha(root.good ? theme.accent : theme.danger, 0.6)

        RowLayout {
            id: row
            anchors.centerIn: parent
            width: parent.width - 32
            spacing: 10
            IconGlyph { name: root.good ? "check" : "alert"; color: root.good ? theme.accent : theme.danger; size: 16 }
            Text {
                id: label
                Layout.fillWidth: true
                color: theme.strong
                font.pixelSize: 13
                wrapMode: Text.Wrap
            }
        }
    }

    // The Mac look, made only on a Mac (Linux keeps the box above, and its
    // accessibility tree, as they were). VoiceOver reads it out as it appears.
    Loader {
        id: macLook
        active: isMac
        anchors.fill: parent
        opacity: root.placeFade
        sourceComponent: Item {
            readonly property real rowWidth: macRow.implicitWidth
            readonly property real rowHeight: macRow.implicitHeight
            Accessible.role: Accessible.AlertMessage
            Accessible.name: label.text
            MacShadow { anchors.fill: parent; radius: Mac.radius.popover; shadow: Mac.shadow.popover }
            Rectangle {
                anchors.fill: parent
                radius: Mac.radius.popover
                color: theme.popover
                border.width: 0.5
                border.color: Mac.shadow.hairline
            }
            RowLayout {
                id: macRow
                anchors.centerIn: parent
                width: parent.width - 28
                spacing: 8
                IconGlyph {
                    name: root.good ? "checkcircle" : "alert"
                    color: root.good ? theme.success : theme.danger
                    size: 16
                }
                Text {
                    Layout.fillWidth: true
                    Layout.maximumWidth: 520
                    text: label.text
                    color: theme.text
                    font: Mac.font.body
                    wrapMode: Text.Wrap
                    // at most five lines, so that even in the smallest window it fits beside the
                    // empty chat's composer card; VoiceOver still reads the whole message (above)
                    maximumLineCount: 5
                    elide: Text.ElideRight
                }
                MacButton {
                    visible: root.actionText.length > 0
                    kind: "link"
                    size: "small"
                    text: root.actionText
                    onClicked: { if (root.action) root.action(); root.opacity = 0 }
                }
            }
        }
    }

    Timer { id: timer; interval: 6000; onTriggered: root.opacity = 0 }
    TapHandler { onTapped: root.opacity = 0 }
}
