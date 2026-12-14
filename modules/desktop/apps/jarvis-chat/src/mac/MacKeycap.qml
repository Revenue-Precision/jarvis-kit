import QtQuick
import "."
import "Keys.js" as KeyNames

// A keycap with a Mac key glyph (⌘ ⌥ ⇧ ⌃ ↩ esc): 20 tall (18 in footers),
// radius 4, 12 Medium in text2. Keycaps live in footers and the shortcut sheet;
// menus and tooltips show the glyphs unboxed.
//     Row { spacing: 3; MacKeycap { text: "⌘" } MacKeycap { text: "K" } }
Rectangle {
    id: root
    property string text
    property bool small: false
    Accessible.role: Accessible.StaticText
    Accessible.ignored: typeof isMac !== "undefined" && !isMac   // Linux: not in the accessibility tree
    Accessible.name: label.text
    implicitHeight: small ? 18 : Mac.size.keycap
    implicitWidth: Math.max(implicitHeight, label.implicitWidth + 10)
    radius: Mac.radius.keycap
    color: theme.fillSubtle
    border.width: 1
    border.color: theme.border
    Text {
        id: label
        anchors.centerIn: parent
        text: Mac.windows ? Mac.keycap(root.text) : KeyNames.cap(root.text)   // "⌘" is "Ctrl" on Windows and on Linux
        color: theme.text2
        font: Mac.font.calloutMedium
    }
}
