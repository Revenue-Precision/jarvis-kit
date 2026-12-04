import QtQuick
import "."

// Text in one of the Mac type roles (SPEC 2.2), with its line height and the
// colour that goes with it. Set `role` and the text; override color or font
// bits as usual.
//     MacText { role: "pageTitle"; text: "Today" }
//     MacText { role: "callout"; secondary: true; text: "Ran 8 h ago" }
// Roles: pageTitle, toolbarTitle, title2, title3, headline, body, bodyMedium,
// message, reading, callout, calloutMedium, sectionLabel, caption, stat,
// paletteInput, code, codeSmall.
Text {
    id: root
    property string role: "body"
    // text2 instead of text (metadata, descriptions, section labels).
    property bool secondary: role === "sectionLabel"
    // Tabular figures for times, counts and money (Qt 6.6+; ignored before).
    property bool tabular: role === "stat"

    font: Mac.font[role] || Mac.font.body
    lineHeight: Mac.lineHeight[role.replace("Medium", "")] || Mac.lineHeight.body
    lineHeightMode: Text.FixedHeight
    color: secondary ? theme.text2 : theme.text
    verticalAlignment: Text.AlignVCenter
    textFormat: Text.PlainText

    Component.onCompleted: {
        // font.features (tabular figures) only exists from Qt 6.6.
        if (tabular && "features" in root.font) {
            const f = root.font
            f.features = { "tnum": 1 }
            root.font = f
        }
    }
}
