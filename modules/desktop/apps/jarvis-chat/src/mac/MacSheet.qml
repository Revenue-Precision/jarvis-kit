import QtQuick
import QtQuick.Controls
import "."

// A Mac sheet: a modal panel that drops from under the toolbar, centred on the
// window, radius 14, the modal shadow, a light dim behind it. Put the content
// inside; Esc closes it (Main.qml's Esc closes the topmost pop-up). A Popup is
// a Dialog to VoiceOver by itself.
//     MacSheet {
//         id: sheet
//         width: 300
//         Column { ... MacButton { text: "Cancel"; onClicked: sheet.close() } }
//     }
//     ... sheet.open()
Popup {
    id: root
    // The distance from the top of the window (under the toolbar band).
    property int topOffset: Mac.size.toolbar

    parent: Overlay.overlay
    x: parent ? Math.round((parent.width - width) / 2) : 0
    y: topOffset
    modal: true
    focus: true
    padding: 20
    closePolicy: Popup.CloseOnEscape
    // The keyboard is the sheet's while it is open. The tap that opened it may hand the focus
    // to the page underneath a moment later (a page takes it on any tap): take it back.
    function keepFocus() { if (visible && !activeFocus) forceActiveFocus() }
    onAboutToShow: Qt.callLater(root.keepFocus)
    onOpened: keepFocus()
    // A click on the sheet or on the dimmed window around it stays there. Without these, it
    // also reaches the tap handlers of the page underneath (a card there would open).
    Overlay.modal: Rectangle {
        color: Qt.rgba(0, 0, 0, theme.dark ? 0.30 : 0.12)
        TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds }
    }

    enter: Transition {
        ParallelAnimation {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Mac.motion.base; easing.type: Mac.motion.baseEasing }
            NumberAnimation { property: "y"; from: root.topOffset - (Mac.motion.move > 0 ? 12 : 0); to: root.topOffset; duration: Mac.motion.move; easing.type: Mac.motion.baseEasing }
        }
    }
    exit: Transition {
        NumberAnimation { property: "opacity"; from: 1; to: 0; duration: Mac.motion.exit; easing.type: Mac.motion.exitEasing }
    }

    background: Item {
        TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds }
        MacShadow { anchors.fill: parent; radius: Mac.radius.sheet; shadow: Mac.shadow.modal }
        Rectangle {
            anchors.fill: parent
            radius: Mac.radius.sheet
            color: theme.surfaceRaised
            border.width: 0.5
            border.color: Mac.shadow.hairline
        }
    }
}
