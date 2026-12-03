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
//   4. else, in the sign-in and install steps (no composer card), the bottom place.
//      In the ready step, where a tall draft can make the card reach the bottom
//      place, the first of: the bottom place if it misses the card; 8 under the card
//      if it ends 8 above the window's bottom; 8 above the card if it starts 8 under
//      the toolbar; else 8 under or above the card, on the side with more room, with
//      the text cut to the lines that fit there (at least 2). If not even 2 lines fit
//      beside the card (only when attached files make the card taller than the window
//      less 180), it shows 2 lines, kept off the card's bottom row (Send, the model)
//      and the caret's line if any place allows, else at the bottom place.
// The lines that fit are worked out from the room beside the card and the text as
// laid out at 2 to 5 lines (hidden copies of it), never from the drawn text, so a
// lower cap cannot move the toast back and forth. VoiceOver reads the whole message.
// When its place or its line cap changes while it shows (the first message sent, the
// welcome scrolled, the draft grown, the window resized past a fit), it keeps where it
// was drawn and its cap, fades out (Mac.motion.fast, the exit easing), waits 32 ms,
// moves (and takes its new line cap) while out of sight, waits 32 ms, and fades back in
// (Mac.motion.base, the base easing) at the new place rather than jumping or re-wrapping
// in sight; it decides once the change has settled, so one that ends where it began
// does not fade. Within one place and cap it follows. A new message while one shows
// takes its own place and cap at once. With Reduce Motion it simply moves.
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
        // Mac: a new message while one shows takes its place and lines at once (no fade for
        // the old one's place, nor the new text drawn in the old one's lines)
        const fresh = isMac && root.visible && (label.text !== message || root.actionText !== (actionText || ""))
        if (fresh) {
            placeMove.stop()
            placeHeld = false
            placeFade = 1
            newText = true
        }
        label.text = message
        root.actionText = actionText || ""
        newText = false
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
    // welcome says which of the empty chat's it took ("bottom", "top", "topOverText",
    // "bottomFallback", "belowCard", "aboveCard", "offCardRow"; "" outside the empty
    // chat); lines is the most lines its text may take there.
    readonly property var place: isMac ? root.findPlace() : null
    // Mac, the empty chat: the toast is 16 under the toolbar (places 2 and 3).
    readonly property bool underToolbar: !!place && place.key === "top"
    readonly property string welcomePlace: place ? place.welcome : ""
    // Mac: the toast's height with its text cut at n lines (2 to 5), from the hidden copies
    // of the text (macLook), which never depend on the cap the drawn text has now.
    function heightAt(n) {
        const look = macLook.item
        if (!look)
            return root.height
        const text = look.textHeights[Math.max(2, Math.min(5, n)) - 2]
        return Math.max(36, Math.max(look.otherHeight, text) + 16)
    }
    function findPlace() {
        const H = parent ? parent.height : 0
        const top = Mac.size.toolbar + 16
        if (overComposer && ChatLayout.welcomeVisible) {
            const h = root.heightAt(5)
            const bottom = Math.max(top, H - 32 - h)
            const welcome = bottom - 8 >= ChatLayout.welcomeContentBottom ? "bottom"
                          : top + h + 8 <= ChatLayout.welcomeContentTop ? "top"
                          : top + h + 16 <= ChatLayout.welcomeActionTop ? "topOverText"
                          : "bottomFallback"
            if (welcome === "top" || welcome === "topOverText")
                return { key: "top", welcome: welcome, y: top, lines: 5 }
            if (welcome === "bottom" || !ChatLayout.welcomeCardShown)
                return { key: "welcome", welcome: welcome, y: bottom, lines: 5 }
            return root.besideCard(H, h, bottom)
        }
        // the composer card floats 16 above the window's bottom; the toast 16 above it
        const h = root.height
        const margin = overComposer ? ChatLayout.composerHeight + 32 : bottomClear > 0 ? bottomClear + 16 : 32
        return { key: overComposer ? "chat" : "page", welcome: "", y: H - margin - h, lines: 5 }
    }
    // Mac, the empty chat's ready step, when places 1-3 don't fit: clear of the composer card
    // (h is the toast's height at five lines, bottom the bottom place).
    function besideCard(H, h, bottom) {
        const cardTop = ChatLayout.welcomeCardTop
        const cardBottom = ChatLayout.welcomeCardBottom
        if (bottom >= cardBottom || bottom + h <= cardTop)
            return { key: "welcome", welcome: "bottomFallback", y: bottom, lines: 5 }
        const below = cardBottom + 8
        const belowRoom = H - 8 - below
        const aboveEnd = cardTop - 8
        const aboveRoom = aboveEnd - (Mac.size.toolbar + 8)
        if (h <= belowRoom)
            return { key: "belowCard", welcome: "belowCard", y: below, lines: 5 }
        if (h <= aboveRoom)
            return { key: "aboveCard", welcome: "aboveCard", y: aboveEnd - h, lines: 5 }
        // the side with more room, with the text cut to the lines that fit there
        const room = Math.max(belowRoom, aboveRoom)
        let lines = 4
        while (lines >= 2 && root.heightAt(lines) > room)
            --lines
        if (lines >= 2)
            return belowRoom >= aboveRoom ? { key: "belowCard", welcome: "belowCard", y: below, lines: lines }
                                          : { key: "aboveCard", welcome: "aboveCard", y: aboveEnd - root.heightAt(lines), lines: lines }
        // not even two lines fit beside the card: two lines, off its bottom row and the caret's
        // line if anywhere in the window allows, else at the bottom place
        const h2 = root.heightAt(2)
        const bottom2 = Math.max(Mac.size.toolbar + 16, H - 32 - h2)
        const keep = [[cardBottom - 40, cardBottom],
                      [cardTop + ChatLayout.composerCaretTop, cardTop + ChatLayout.composerCaretBottom]]
        const fits = y => y >= Mac.size.toolbar + 8 && y + h2 <= H - 8
                          && keep.every(k => y >= k[1] || y + h2 <= k[0])
        const tries = [bottom2, keep[0][0] - 8 - h2, keep[1][1] + 8, keep[1][0] - 8 - h2]
        for (const y of tries)
            if (fits(y))
                return { key: "offCardRow", welcome: "offCardRow", y: y, lines: 2 }
        return { key: "welcome", welcome: "bottomFallback", y: bottom2, lines: 2 }
    }
    // Mac: a move between places, or a change of its line cap, while it shows fades it out,
    // moves it (with its new cap), and fades it back in (placeFade dims the drawn toast); any
    // other change within a place (a window resize, the welcome scrolled, the composer growing)
    // it simply follows. On the first sign of such a change it holds where it was drawn and
    // its cap (placeHeld), and decides once the bindings have settled (decideMove, at the next
    // turn of the event loop): one change can pass through half-updated places on its way (the
    // hidden copies are laid out one at a time), and it fades only if the settled place still
    // differs.
    property real placeFade: 1
    property bool placeHeld: false
    property real heldY: 0
    property int heldLines: 5
    property string heldKey: ""
    property bool newText: false
    property string lastKey: ""
    property real lastY: 0
    property int lastLines: 5
    // Mac: the most lines the drawn text takes now (held with the place while it fades out)
    readonly property int lineCap: placeHeld ? heldLines : place ? place.lines : 5
    function movedFrom(key, y, lines) {
        return !!place && ((place.key !== key && Math.abs(place.y - y) > 1) || place.lines !== lines)
    }
    function decideMove() {
        if (!placeHeld)
            return
        // (from where the fade is now, when it was still coming back in)
        if (root.visible && root.movedFrom(heldKey, heldY, heldLines))
            placeMove.restart()
        else
            placeHeld = false
    }
    onPlaceChanged: {
        if (!place)
            return
        if (lastKey !== "" && !placeHeld && !newText && root.visible && Mac.motion.move > 0
                && root.movedFrom(lastKey, lastY, lastLines)) {
            heldKey = lastKey
            heldY = lastY
            heldLines = lastLines
            placeHeld = true
            Qt.callLater(root.decideMove)
        }
        lastKey = place.key
        lastY = place.y
        lastLines = place.lines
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
            // the text's height cut at 2, 3, 4 and 5 lines, and the height of the row's other
            // parts (the symbol, the action), for Toast.heightAt
            readonly property var textHeights: [cut2.height, cut3.height, cut4.height, cut5.height]
            readonly property real otherHeight: Math.max(16, actionButton.visible ? actionButton.implicitHeight : 0)
            Accessible.role: Accessible.AlertMessage
            Accessible.name: label.text
            // hidden copies of the text, as wide as the drawn one, cut at 2-5 lines
            Text { id: cut2; visible: false; width: macText.width; text: label.text; font: Mac.font.body; wrapMode: Text.Wrap; elide: Text.ElideRight; maximumLineCount: 2 }
            Text { id: cut3; visible: false; width: macText.width; text: label.text; font: Mac.font.body; wrapMode: Text.Wrap; elide: Text.ElideRight; maximumLineCount: 3 }
            Text { id: cut4; visible: false; width: macText.width; text: label.text; font: Mac.font.body; wrapMode: Text.Wrap; elide: Text.ElideRight; maximumLineCount: 4 }
            Text { id: cut5; visible: false; width: macText.width; text: label.text; font: Mac.font.body; wrapMode: Text.Wrap; elide: Text.ElideRight; maximumLineCount: 5 }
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
                    id: macText
                    Layout.fillWidth: true
                    Layout.maximumWidth: 520
                    // as wide as at five lines whatever the cap (rounded up, as the layout rounds an
                    // implicit width), so the cap never changes the toast's width
                    Layout.preferredWidth: Math.ceil(cut5.implicitWidth)
                    text: label.text
                    color: theme.text
                    font: Mac.font.body
                    wrapMode: Text.Wrap
                    // at most five lines; fewer in the empty chat when a tall draft leaves less room
                    // beside the composer card (Toast.lineCap); VoiceOver still reads the whole
                    // message (above)
                    maximumLineCount: root.lineCap
                    elide: Text.ElideRight
                }
                MacButton {
                    id: actionButton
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
