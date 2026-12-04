import QtQuick
import ".."
import "../mac"
import "."

// A pull request a reply names (SPEC 4.2): a 10-radius card with a branch
// tile coloured by its checks, the title, "repo #number · branch", the checks
// as a tag, and Open on GitHub.
//   pr: an entry of kit.prs {repo, number, title, url, branch, checks}
Rectangle {
    id: root
    property var pr: ({})
    readonly property string checks: pr && pr.checks ? pr.checks : ""

    implicitHeight: 54
    radius: Mac.radius.card
    color: theme.surface
    border.color: theme.border

    Rectangle {
        id: tile
        x: 12
        anchors.verticalCenter: parent.verticalCenter
        width: 32
        height: 32
        radius: 8
        color: root.checks === "passing" ? theme.successBg : root.checks === "failing" ? theme.dangerBg : theme.neutralBg
        IconGlyph {
            anchors.centerIn: parent
            name: "work"
            size: 16
            color: root.checks === "passing" ? theme.successText : root.checks === "failing" ? theme.dangerText : theme.text2
        }
    }
    Column {
        anchors.left: tile.right
        anchors.leftMargin: 12
        anchors.right: trailing.left
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        Text {
            width: parent.width
            text: root.pr.title || ""
            color: theme.text
            font: Mac.font.headline
            elide: Text.ElideRight
        }
        Text {
            width: parent.width
            text: [(root.pr.repo || "") + " #" + root.pr.number, root.pr.branch || ""].filter(s => s.trim().length > 0).join(" · ")
            color: theme.text2
            font: Mac.font.callout
            elide: Text.ElideRight
        }
    }
    Row {
        id: trailing
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12
        MacTag {
            visible: root.checks.length > 0
            anchors.verticalCenter: parent.verticalCenter
            kind: root.checks === "passing" ? "ok" : root.checks === "failing" ? "bad" : "neutral"
            icon: root.checks === "passing" ? "check" : root.checks === "failing" ? "x" : ""
            busy: root.checks === "pending"
            text: root.checks === "passing" ? qsTr("Checks passing") : root.checks === "failing" ? qsTr("Checks failing")
                                            : qsTr("Checks running")
        }
        ChatQuietButton {
            visible: !!root.pr.url
            anchors.verticalCenter: parent.verticalCenter
            bordered: true
            text: qsTr("Open on GitHub")
            trailingIcon: "out"
            onClicked: Qt.openUrlExternally(root.pr.url)
        }
    }
}
