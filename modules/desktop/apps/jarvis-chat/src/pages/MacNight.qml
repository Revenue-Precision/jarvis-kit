import QtQuick
import ".."
import "../mac"

// The night list on a Mac (SPEC 4.8, Night): a 28 pt field with Add inline,
// tonight's tasks as rows (a round checkbox, the task, its project in text2),
// and the night report as a link row. Made by NightView.qml (`page`).
Item {
    id: night
    implicitHeight: content.implicitHeight

    function add() {
        if (kit.addToNight(field.text)) field.text = ""
    }
    readonly property string reportDay: {
        const name = kit.nightReport.split("/").pop().replace(".md", "")
        const day = new Date(name + "T12:00:00")
        if (isNaN(day.getTime())) return name
        const today = new Date(); today.setHours(12, 0, 0, 0)
        const days = Math.round((today - day) / 86400000)
        return days <= 0 ? qsTr("Today") : days === 1 ? qsTr("Yesterday")
             : day.toLocaleDateString(Qt.locale(translator.language), "d MMM")
    }

    Column {
        id: content
        width: parent.width
        spacing: 0

        Row {
            width: parent.width
            spacing: 8
            MacTextField {
                id: field
                width: parent.width - addButton.width - 8
                placeholderText: qsTr("Add a task for tonight…")
                onAccepted: night.add()
            }
            MacButton {
                id: addButton
                kind: field.text.trim().length > 0 ? "primary" : "secondary"
                enabled: field.text.trim().length > 0
                icon: "plus"
                text: qsTr("Add")
                onClicked: night.add()
            }
        }

        Item { width: 1; height: 28 }

        ListSection {
            width: parent.width
            title: qsTr("Tonight")
            count: kit.night.length

            Item {
                visible: kit.night.length === 0
                width: parent.width
                height: 240
                Column {
                    anchors.centerIn: parent
                    spacing: 14
                    MacEmptyState {
                        anchors.horizontalCenter: parent.horizontalCenter
                        icon: "moon"
                        maximumWidth: 380
                        title: qsTr("Nothing on tonight’s list")
                        text: qsTr("Add a task and an agent works on it overnight. You get a report in the morning.")
                    }
                    MacButton {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: qsTr("Add Task…")
                        onClicked: field.forceActiveFocus()
                    }
                }
            }
            Repeater {
                id: tasks
                model: kit.night
                delegate: ListRow {
                    id: task
                    required property var modelData
                    required property int index
                    width: parent.width
                    height: Mac.size.row
                    first: index === 0
                    previousHovered: index > 0 && tasks.itemAt(index - 1) !== null && tasks.itemAt(index - 1).hovered
                    title: ""
                    Accessible.role: Accessible.CheckBox
                    Accessible.name: [task.modelData.text, task.modelData.project].filter(function (x) { return !!x }).join(", ")
                    Accessible.checkable: true
                    Accessible.checked: !!task.modelData.done
                    Accessible.readOnly: true
                    lead: [ Rectangle {
                        anchors.centerIn: parent
                        width: 16; height: 16; radius: 8
                        color: task.modelData.done ? theme.accent : "transparent"
                        border.width: task.modelData.done ? 0 : 1.5
                        border.color: theme.text4
                        IconGlyph { visible: !!task.modelData.done; anchors.centerIn: parent; name: "check"; size: 10; lineWidth: 2.6; color: theme.onAccent }
                    } ]
                    MacText {
                        x: 34
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 34 - project.width - 16
                        text: task.modelData.text
                        elide: Text.ElideRight
                    }
                    MacText {
                        id: project
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        role: "callout"
                        secondary: true
                        text: task.modelData.project || ""
                    }
                }
            }
        }

        // The latest night report: a link row that opens it in the reading window.
        Item { visible: kit.nightReport.length > 0; width: 1; height: 24 }
        ListRow {
            visible: kit.nightReport.length > 0
            width: parent.width
            height: Mac.size.row
            first: true
            clickable: true
            onClicked: page.readRequested(qsTr("Night shift"), kit.readFile(kit.nightReport), kit.nightReport)
            Accessible.role: Accessible.Button
            Accessible.name: qsTr("Night report") + ", " + night.reportDay
            Accessible.onPressAction: page.readRequested(qsTr("Night shift"), kit.readFile(kit.nightReport), kit.nightReport)
            title: ""
            lead: [ IconGlyph { anchors.centerIn: parent; name: "doc"; size: 16; color: theme.accentText } ]
            Row {
                x: 34
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                MacText { color: theme.accentText; text: qsTr("Night report") }
                MacText { secondary: true; text: "·" }
                MacText { secondary: true; text: night.reportDay }
            }
        }
    }
}
