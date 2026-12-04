import QtQuick
import "../mac"

// A status at the end of a settings row: the one status mark (SPEC 2.4) and
// a word ("Ready", "Connected"). status: done, needs, failed, working, idle,
// off, "busy" (a small spinner) or "" (the word alone).
Row {
    id: root
    property string status: "done"
    property string text
    spacing: 6
    MacStatusDot {
        visible: root.status.length > 0 && root.status !== "busy"
        anchors.verticalCenter: parent.verticalCenter
        status: root.status === "busy" || root.status.length === 0 ? "idle" : root.status
    }
    MacSpinner {
        visible: root.status === "busy"
        anchors.verticalCenter: parent.verticalCenter
        size: 12
    }
    Text {
        anchors.verticalCenter: parent.verticalCenter
        text: root.text
        color: root.status === "failed" ? theme.dangerText : root.status === "needs" ? theme.warningText : theme.text2
        font: Mac.font.callout
        textFormat: Text.PlainText
    }
}
