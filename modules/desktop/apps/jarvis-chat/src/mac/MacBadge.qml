import QtQuick
import "."

// A count badge: 16 tall. "warning" is the orange needs-you pill with dark
// digits (both modes); "grey" a quiet count; "accent" the accent.
//     MacBadge { count: kit.status.agents || 0; kind: "warning" }
Rectangle {
    id: root
    property int count: 0
    property string text: String(count)
    property string kind: "warning"

    visible: count > 0 || (text.length > 0 && text !== "0")
    Accessible.role: Accessible.StaticText
    Accessible.ignored: typeof isMac !== "undefined" && !isMac   // Linux: not in the accessibility tree
    Accessible.name: text
    implicitHeight: Mac.size.badge
    implicitWidth: Math.max(Mac.size.badge, label.implicitWidth + 10)
    radius: height / 2
    color: kind === "warning" ? theme.warning : kind === "accent" ? theme.accent : theme.fillPressed
    Text {
        id: label
        anchors.centerIn: parent
        text: root.text
        color: root.kind === "warning" ? theme.onWarning : root.kind === "accent" ? theme.onAccent : theme.text2
        font: Mac.font.caption
    }
}
