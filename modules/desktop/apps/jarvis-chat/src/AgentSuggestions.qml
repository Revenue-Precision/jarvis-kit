import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// The suggestions, from the right: improvements, notes one agent passes to
// another, and questions only you can answer. Two switches let notes or
// improvements go ahead without asking; questions always wait.
Popup {
    id: drawer
    x: parent.width - width
    y: 0
    width: Math.min(460, parent.width * 0.92)
    height: parent.height
    modal: true
    focus: true
    padding: 14
    closePolicy: Popup.CloseOnPressOutside
    Material.theme: tab.dark ? Material.Dark : Material.Light
    Material.accent: tab.accent
    Material.foreground: tab.ink
    Overlay.modal: Rectangle { color: tab.scrim }
    background: Rectangle {
        color: tab.drawer
        border.color: tab.line
        // A hairline on the open side is enough in the window's own look.
        border.width: tab.hud ? 1 : 0
        Rectangle { visible: !tab.hud; width: 1; height: parent.height; color: tab.line }
    }
    onOpened: tab.selectedSuggestion = ""
    onClosed: { tab.selectedSuggestion = ""; tab.forceActiveFocus() }
    // The suggestion picked with the arrows (A and X act on it): in view.
    Connections {
        target: tab
        function onSelectedSuggestionChanged() {
            if (!drawer.opened) return
            const i = kit.agentSuggestions.findIndex(function (s) { return s.id === tab.selectedSuggestion })
            if (i >= 0) list.positionViewAtIndex(i, ListView.Contain)
        }
    }

    contentItem: FocusScope {
        focus: true
        Keys.onPressed: (event) => tab.handleKey(event)

        ColumnLayout {
            anchors.fill: parent
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: tab.waitingItems.length > 0 ? qsTr("Suggestions · %1").arg(tab.waitingItems.length)
                                                      : qsTr("Suggestions")
                    font.family: tab.font
                    font.pixelSize: 15
                    font.bold: true
                    color: tab.strong
                }
                IconGlyph {
                    name: "close"; size: 16
                    color: closeHover.hovered ? tab.ink : tab.dim
                    HoverHandler { id: closeHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: drawer.close() }
                }
            }
            Text {
                Layout.fillWidth: true
                // In a short window the suggestions need the room more.
                visible: drawer.height >= 560
                text: qsTr("A review reads every agent's script, brief and recent reports, changes nothing, and suggests up to 12 small improvements. Approve one and a background Jarvis job makes it; skip one and it isn't suggested again for 30 days.")
                font.family: tab.font
                font.pixelSize: 11
                color: tab.ink
                opacity: 0.6
                wrapMode: Text.Wrap
            }

            AgentToggle {
                Layout.topMargin: 4
                text: qsTr("Notes go ahead")
                tip: qsTr("Agents pass notes to each other without asking you first")
                value: !!kit.agentSettings.notesGoAhead
                onToggled: (on) => kit.agentsSetting("notes", on)
            }
            AgentToggle {
                text: qsTr("Improvements go ahead")
                tip: qsTr("Suggested improvements are made without asking you first")
                value: !!kit.agentSettings.improvementsGoAhead
                onToggled: (on) => kit.agentsSetting("improvements", on)
            }
            Text {
                Layout.fillWidth: true
                text: tab.you.length > 0 ? qsTr("Questions always wait for %1.").arg(tab.you) : qsTr("Questions always wait for you.")
                textFormat: Text.PlainText
                font.family: tab.font
                font.pixelSize: 11
                color: tab.askColor
                opacity: 0.9
                wrapMode: Text.Wrap
            }

            RowLayout {
                spacing: 8
                AgentButton {
                    primary: !kit.reviewRunning
                    enabled: !kit.reviewRunning
                    text: kit.reviewRunning ? qsTr("Reviewing your agents…") : isMac ? qsTr("Get Suggestions (S)") : qsTr("Get suggestions (S)")
                    tip: qsTr("Review every agent now and suggest small improvements (a Claude call; it takes a few minutes)")
                    onClicked: kit.agentsReview("")
                }
                BusyIndicator { visible: kit.reviewRunning; running: visible; implicitWidth: 22; implicitHeight: 22 }
            }

            Text {
                Layout.fillWidth: true
                visible: kit.agentSuggestions.length === 0
                text: kit.reviewRunning ? qsTr("Reviewing your agents; suggestions appear here.")
                                        : qsTr("Nothing waiting. Press S to get suggestions for your agents.")
                font.family: tab.font
                font.pixelSize: 12
                color: tab.ink
                opacity: 0.5
                wrapMode: Text.Wrap
            }
            ListView {
                id: list
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 6
                model: kit.agentSuggestions
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                delegate: AgentSuggestion { width: list.width - 10 }
            }
        }
    }
}
