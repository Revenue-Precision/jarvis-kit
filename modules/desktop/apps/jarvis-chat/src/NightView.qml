import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "mac"
import "pages"

// The night list: tasks for Jarvis to work through overnight, one at a time
// (jarvis-night, from jtask's list for Claude). Results land in the morning
// brief and in the night report. On a Mac: pages/MacNight.qml, a list page.
KitPage {
    id: page
    title: typeof isMac !== "undefined" && isMac ? qsTr("Night") : qsTr("Night list")
    subtitle: qsTr("Jarvis works through this list overnight, one task at a time, quietly. Results land in the morning brief.")
    canRefresh: true
    onRefreshRequested: kit.loadNight()
    Component.onCompleted: kit.loadNight()

    // ---- on a Mac ----
    macContent: typeof isMac !== "undefined" && isMac ? macNight : null
    macDashboard: false
    macWidth: 880
    Component { id: macNight; MacNight {} }

    signal readRequested(string title, string markdown, string path)

    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        TextField {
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
    Text {
        visible: kit.night.length === 0
        text: qsTr("Nothing on the list.")
        color: theme.muted
        font.pixelSize: 13
    }
    Repeater {
        model: kit.night
        delegate: Card {
            id: task
            required property var modelData
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                IconGlyph { name: "moon"; size: 15; color: theme.muted }
                Text {
                    Layout.fillWidth: true
                    text: task.modelData.text
                    color: theme.strong
                    font.pixelSize: 13
                    wrapMode: Text.Wrap
                }
            }
        }
    }

    ActionButton {
        Layout.topMargin: 8
        visible: kit.nightReport.length > 0
        primary: false
        icon: "file"
        text: qsTr("Read the night report from %1").arg(kit.nightReport.split("/").pop().replace(".md", ""))
        onClicked: page.readRequested(qsTr("Night shift"), kit.readFile(kit.nightReport), kit.nightReport)
    }
}
