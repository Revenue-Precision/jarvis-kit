pragma Singleton
import QtQuick

// What the Mac chat's parts tell each other (SPEC 4.2, 4.3): the composer
// card's height (the list's bottom padding, the empty chat's gap), where
// the empty chat wants the composer (in a slot under its heading), and where
// the empty chat's parts are, so the toast keeps clear of them (Toast.qml).
QtObject {
    // The composer card's height, as drawn now.
    property real composerHeight: 0
    // The empty chat (MacWelcome) is showing its hello: the composer sits in
    // the slot under the heading, this far from the top of the chat's content.
    property bool welcomeShown: false
    property real welcomeSlotY: 0
    // The empty chat (MacWelcome) is on screen, in any step (install, sign in, ready),
    // and, in window coordinates as scrolled now: where its first visible part starts
    // (the mark, or the toolbar's bottom once that scrolled under it), the top of its
    // first control in view (the composer card, or the Install / Sign In button), and
    // where its visible parts end (at most the window's bottom).
    property bool welcomeVisible: false
    property real welcomeContentTop: 0
    property real welcomeActionTop: 0
    property real welcomeContentBottom: 0
    // The empty chat's ready step: its composer card, in window coordinates as scrolled
    // now (MacWelcome), so a toast keeps off it when a tall draft makes it reach the
    // toast's places.
    property bool welcomeCardShown: false
    property real welcomeCardTop: 0
    property real welcomeCardBottom: 0
    // The line the caret is on in the composer card, from the card's top, clipped to the
    // message field (MacComposer).
    property real composerCaretTop: 0
    property real composerCaretBottom: 0
}
