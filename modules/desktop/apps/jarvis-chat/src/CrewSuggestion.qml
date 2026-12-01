import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// One suggestion from the council (from Crew): what it is, who it's from and
// for, and the decision. Approve starts a background Jarvis job that makes the
// smallest change; Skip means it isn't suggested again for 30 days; a question
// has its answers as buttons. Click it to see exactly what it would change.
Rectangle {
    id: row
    required property var modelData
    readonly property var s: modelData
    readonly property bool handling: kit.crewPending.indexOf(s.id) >= 0
    property bool expanded: false

    implicitHeight: body.implicitHeight + 16
    radius: 4
    color: "#091320"
    border.color: "#132c45"

    readonly property color kindColor: s.kind === "note" ? crew.noteColor : s.kind === "question" ? crew.askColor : crew.cyan

    TapHandler { onTapped: row.expanded = !row.expanded }

    ColumnLayout {
        id: body
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 8
        anchors.leftMargin: 10
        spacing: 4

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                Layout.alignment: Qt.AlignTop
                radius: 3
                color: "transparent"
                border.color: row.kindColor
                implicitWidth: kind.implicitWidth + 10
                implicitHeight: kind.implicitHeight + 4
                Text {
                    id: kind
                    anchors.centerIn: parent
                    text: row.s.kind === "note" ? qsTr("Note") : row.s.kind === "question" ? qsTr("Asks you") : qsTr("Improve")
                    font.family: crew.font
                    font.pixelSize: 10
                    font.bold: true
                    color: row.kindColor
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Text {
                    Layout.fillWidth: true
                    text: row.s.title
                    font.family: crew.font
                    font.pixelSize: 13
                    font.bold: true
                    color: crew.text
                    elide: row.expanded ? Text.ElideNone : Text.ElideRight
                    wrapMode: row.expanded ? Text.Wrap : Text.NoWrap
                }
                Text {
                    Layout.fillWidth: true
                    text: row.s.kind === "note" && row.s.from && row.s.to
                          ? qsTr("%1 → %2").arg(crew.nameOf(row.s.from)).arg(crew.nameOf(row.s.to))
                          : crew.nameOf(row.s.agent)
                    font.family: crew.font
                    font.pixelSize: 11
                    color: crew.text
                    opacity: 0.55
                    elide: Text.ElideRight
                }
            }

            // Improvements and notes: approve or skip. Questions get their answers below.
            RowLayout {
                Layout.alignment: Qt.AlignTop
                visible: !row.handling && row.s.kind !== "question"
                spacing: 2
                CrewButton {
                    small: true
                    bold: true
                    text: qsTr("Approve")
                    tone: crew.cyan
                    tip: qsTr("A background Jarvis job makes the smallest change that does this, and reports back")
                    onClicked: kit.crewApply(row.s.id)
                }
                CrewButton {
                    small: true
                    text: qsTr("Skip")
                    tone: crew.dim
                    tip: qsTr("Not suggested again for 30 days")
                    onClicked: kit.crewSkip(row.s.id)
                }
            }
            RowLayout {
                Layout.alignment: Qt.AlignTop
                visible: row.handling
                spacing: 6
                BusyIndicator { running: parent.visible; implicitWidth: 18; implicitHeight: 18 }
                Text { text: qsTr("Working on it…"); font.family: crew.font; font.pixelSize: 11; color: crew.text; opacity: 0.7 }
            }
        }

        Flow {
            Layout.fillWidth: true
            visible: !row.handling && row.s.kind === "question"
            spacing: 4
            Repeater {
                model: row.s.kind === "question" ? row.s.answers : []
                delegate: CrewButton {
                    required property var modelData
                    small: true
                    text: modelData
                    tone: crew.askColor
                    onClicked: kit.crewAnswer(row.s.id, modelData)
                }
            }
            CrewButton {
                small: true
                text: qsTr("Skip")
                tone: crew.dim
                onClicked: kit.crewSkip(row.s.id)
            }
        }
        Text {
            Layout.fillWidth: true
            visible: row.s.detail.length > 0 && (row.expanded || row.s.kind === "question")
            text: row.s.detail
            wrapMode: Text.Wrap
            maximumLineCount: row.expanded ? 40 : 2
            elide: Text.ElideRight
            font.family: crew.font
            font.pixelSize: 11
            color: crew.text
            opacity: 0.7
            textFormat: Text.PlainText
        }
    }
}
