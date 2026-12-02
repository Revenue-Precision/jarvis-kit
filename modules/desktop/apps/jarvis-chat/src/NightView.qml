import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// The night list: tasks for Jarvis to work through overnight, one at a time
// (jarvis-night, from jtask's list for Claude). Results land in the morning
// brief and in the night report.
KitPage {
    icon: "moon"
    id: page
    title: qsTr("Night list")
    subtitle: qsTr("Jarvis works through this list overnight, one task at a time, quietly. Results land in the morning brief.")
    canRefresh: true
    onRefreshRequested: kit.loadNight()
    Component.onCompleted: kit.loadNight()

    signal readRequested(string title, string markdown)

    RowLayout {
        Layout.fillWidth: true
        spacing: theme.sp(6)
        Field {
            id: field
            Layout.fillWidth: true
            placeholderText: qsTr("Add a task, e.g. tidy up the README in jarvis-kit")
            onAccepted: page.add()
        }
        ActionButton {
            text: qsTr("Add")
            icon: "plus"
            enabled: field.text.trim().length > 0
            onClicked: page.add()
        }
    }
    function add() {
        if (kit.addToNight(field.text)) field.text = ""
    }

    SectionTitle { text: qsTr("Tonight (%1)").arg(kit.night.length) }
    EmptyState {
        visible: kit.night.length === 0
        icon: "moon"
        title: qsTr("Nothing on the list.")
        body: qsTr("Add something above and Jarvis works on it overnight.")
    }
    Repeater {
        model: kit.night
        delegate: Card {
            id: task
            required property var modelData
            RowLayout {
                Layout.fillWidth: true
                spacing: theme.sp(8)
                IconGlyph { name: "moon"; size: 15; color: theme.muted }
                Text {
                    Layout.fillWidth: true
                    text: task.modelData.text
                    color: theme.strong
                    font.pixelSize: theme.textMd
                    wrapMode: Text.Wrap
                }
            }
        }
    }

    ActionButton {
        Layout.topMargin: theme.sp(6)
        visible: kit.nightReport.length > 0
        primary: false
        icon: "file"
        text: qsTr("Read the night report from %1").arg(kit.nightReport.split("/").pop().replace(".md", ""))
        onClicked: page.readRequested(qsTr("Night shift"), kit.readFile(kit.nightReport))
    }
}
