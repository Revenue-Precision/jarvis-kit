pragma Singleton
import QtQuick

// What the Mac chat's parts tell each other (SPEC 4.2, 4.3): the composer
// card's height (the list's bottom padding, the empty chat's gap) and where
// the empty chat wants the composer (in a slot under its heading).
QtObject {
    // The composer card's height, as drawn now.
    property real composerHeight: 0
    // The empty chat (MacWelcome) is showing its hello: the composer sits in
    // the slot under the heading, this far from the top of the chat's content.
    property bool welcomeShown: false
    property real welcomeSlotY: 0
}
