import QtQuick
import QtQuick.Controls
import ".."
import "../mac"

// The suggestions in the Mac inspector (SPEC 4.5, 4.7): Get Suggestions first,
// the two switches (notes or improvements go ahead without asking; questions
// always wait), then every improvement, note and question.
Item {
    id: pane

    Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight + 32
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        // The suggestion picked with the arrows (A and X act on it): in view.
        Connections {
            target: tab
            function onSelectedSuggestionChanged() {
                const i = kit.agentSuggestions.findIndex(function (s) { return s.id === tab.selectedSuggestion })
                const item = i >= 0 ? items.itemAt(i) : null
                if (!item) return
                const top = list.y + item.y, bottom = top + item.height
                if (top < flick.contentY) flick.contentY = Math.max(0, top - 12)
                else if (bottom > flick.contentY + flick.height) flick.contentY = bottom - flick.height + 12
            }
        }

        Column {
            id: column
            x: 16
            y: 14
            width: flick.width - 32
            spacing: 12

            Row {
                spacing: 8
                MacText { role: "title3"; text: qsTr("Suggestions") }
                MacText {
                    visible: tab.waitingItems.length > 0
                    anchors.verticalCenter: parent.verticalCenter
                    secondary: true
                    tabular: true
                    text: String(tab.waitingItems.length)
                }
            }
            Row {
                spacing: 8
                MacButton {
                    kind: "primary"
                    enabled: !kit.reviewRunning
                    icon: "sparkle"
                    text: kit.reviewRunning ? qsTr("Reviewing Your Agents…") : qsTr("Get Suggestions")
                    toolTip: qsTr("Review every agent now and suggest small improvements (a Claude call; it takes a few minutes)")
                    shortcut: "S"
                    onClicked: kit.agentsReview("")
                }
                MacSpinner { visible: kit.reviewRunning; anchors.verticalCenter: parent.verticalCenter; size: 14 }
            }
            MacText {
                width: parent.width
                role: "callout"
                secondary: true
                wrapMode: Text.Wrap
                text: qsTr("A review reads every agent's script, brief and recent reports, changes nothing, and suggests up to 12 small improvements. Approve one and a background Jarvis job makes it; skip one and it isn't suggested again for 30 days.")
            }

            // the two switches
            Column {
                width: parent.width
                spacing: 8
                Repeater {
                    model: [
                        { title: qsTr("Notes go ahead"), tip: qsTr("Agents pass notes to each other without asking you first"), key: "notes", on: !!kit.agentSettings.notesGoAhead },
                        { title: qsTr("Improvements go ahead"), tip: qsTr("Suggested improvements are made without asking you first"), key: "improvements", on: !!kit.agentSettings.improvementsGoAhead }
                    ]
                    delegate: Item {
                        required property var modelData
                        width: parent.width
                        height: Math.max(text.implicitHeight, 20)
                        Column {
                            id: text
                            width: parent.width - 40
                            MacText { text: modelData.title }
                            MacText { width: parent.width; role: "callout"; secondary: true; wrapMode: Text.Wrap; text: modelData.tip }
                        }
                        MacSwitch {
                            anchors.right: parent.right
                            y: 2
                            accessibleName: modelData.title
                            Accessible.description: modelData.tip
                            checked: modelData.on
                            onToggled: (on) => { kit.agentsSetting(modelData.key, on); checked = Qt.binding(function () { return modelData.on }) }
                        }
                    }
                }
                MacText {
                    width: parent.width
                    role: "callout"
                    color: theme.warningText
                    wrapMode: Text.Wrap
                    text: tab.you.length > 0 ? qsTr("Questions always wait for %1.").arg(tab.you) : qsTr("Questions always wait for you.")
                }
            }

            Rectangle { width: parent.width; height: 1; color: theme.separator }

            MacText {
                visible: kit.agentSuggestions.length === 0
                width: parent.width
                role: "callout"
                secondary: true
                wrapMode: Text.Wrap
                text: kit.reviewRunning ? qsTr("Reviewing your agents; suggestions appear here.")
                                        : qsTr("Nothing waiting. Press S to get suggestions for your agents.")
            }
            Column {
                id: list
                width: parent.width
                spacing: 10
                Repeater {
                    id: items
                    model: kit.agentSuggestions
                    delegate: MacSuggestionBlock { width: list.width }
                }
            }
        }
    }
}
