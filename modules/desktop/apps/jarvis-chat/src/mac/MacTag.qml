import QtQuick
import ".."
import "."

// A status tag: 20 tall, 12 Medium, the state colour's tint with its text
// colour, an optional symbol or spinner.
//   kind: "ok" | "warn" | "bad" | "neutral" | "accent"
//     MacTag { kind: "ok"; icon: "check"; text: "Checks passing" }
//     MacTag { kind: "neutral"; busy: true; text: "Checks running" }
Rectangle {
    id: root
    property string text
    property string kind: "neutral"
    property string icon: ""
    property bool busy: false
    readonly property color foreground: kind === "ok" ? theme.successText : kind === "warn" ? theme.warningText
                                      : kind === "bad" ? theme.dangerText : kind === "accent" ? theme.accentText
                                      : theme.text2

    implicitHeight: Mac.size.tag
    Accessible.role: Accessible.StaticText
    Accessible.ignored: typeof isMac !== "undefined" && !isMac   // Linux: not in the accessibility tree
    Accessible.name: text
    implicitWidth: row.implicitWidth + 16
    radius: height / 2
    color: kind === "ok" ? theme.successBg : kind === "warn" ? theme.warningBg : kind === "bad" ? theme.dangerBg
         : kind === "accent" ? theme.accentSubtle : theme.neutralBg
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 5
        MacSpinner { visible: root.busy; size: 10; color: root.foreground; anchors.verticalCenter: parent.verticalCenter }
        IconGlyph {
            visible: root.icon.length > 0 && !root.busy
            anchors.verticalCenter: parent.verticalCenter
            name: root.icon
            size: 12
            lineWidth: 2.2
            color: root.foreground
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            color: root.foreground
            font: Mac.font.calloutMedium
        }
    }
}
