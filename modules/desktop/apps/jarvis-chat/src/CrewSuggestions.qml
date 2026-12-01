import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// The council's suggestions (from Crew), from the right: improvements, notes
// one agent passes to another, and questions only you can answer. Two switches
// let notes or improvements go ahead without asking; questions always wait.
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
    Material.theme: Material.Dark
    Material.accent: crew.cyan
    Material.foreground: crew.text
    Overlay.modal: Rectangle { color: "#99050a12" }
    background: Rectangle { color: "#060e18"; border.color: crew.line }
    onClosed: crew.forceActiveFocus()

    contentItem: FocusScope {
        focus: true
        Keys.onPressed: (event) => crew.handleKey(event)

        ColumnLayout {
            anchors.fill: parent
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: kit.crewSuggestions.length > 0 ? qsTr("Suggestions: %1 waiting").arg(kit.crewSuggestions.length)
                                                         : qsTr("Suggestions")
                    font.family: crew.font
                    font.pixelSize: 15
                    font.bold: true
                    color: crew.text
                }
                IconGlyph {
                    name: "close"; size: 16
                    color: closeHover.hovered ? crew.text : crew.dim
                    HoverHandler { id: closeHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: drawer.close() }
                }
            }
            Text {
                Layout.fillWidth: true
                text: qsTr("The council reads every agent's script, brief and recent reports and suggests up to 12 small changes. Approve one and a background Jarvis job makes it; skip one and it isn't suggested again for 30 days.")
                font.family: crew.font
                font.pixelSize: 11
                color: crew.text
                opacity: 0.55
                wrapMode: Text.Wrap
            }

            CrewToggle {
                Layout.topMargin: 4
                text: qsTr("Notes go ahead")
                tip: qsTr("Agents pass notes to each other without asking you first")
                value: !!kit.crewSettings.notesGoAhead
                onToggled: (on) => kit.crewSetting("notes", on)
            }
            CrewToggle {
                text: qsTr("Improvements go ahead")
                tip: qsTr("The council's improvements are made without asking you first")
                value: !!kit.crewSettings.improvementsGoAhead
                onToggled: (on) => kit.crewSetting("improvements", on)
            }
            Text {
                Layout.fillWidth: true
                text: crew.you.length > 0 ? qsTr("Questions always wait for %1.").arg(crew.you) : qsTr("Questions always wait for you.")
                font.family: crew.font
                font.pixelSize: 11
                color: crew.askColor
                opacity: 0.8
                wrapMode: Text.Wrap
            }

            RowLayout {
                spacing: 8
                CrewButton {
                    primary: !kit.councilRunning
                    enabled: !kit.councilRunning
                    text: kit.councilRunning ? qsTr("Reviewing…") : isMac ? qsTr("Get Suggestions (S)") : qsTr("Get suggestions (S)")
                    tip: qsTr("Have the council review every agent now (a Claude call; it takes a few minutes)")
                    onClicked: kit.crewCouncil("")
                }
                BusyIndicator { visible: kit.councilRunning; running: visible; implicitWidth: 22; implicitHeight: 22 }
            }

            Text {
                Layout.fillWidth: true
                visible: kit.crewSuggestions.length === 0
                text: kit.councilRunning ? qsTr("Reviewing your agents; suggestions appear here.")
                                         : qsTr("Nothing waiting. Press S to have the council review your agents.")
                font.family: crew.font
                font.pixelSize: 12
                color: crew.text
                opacity: 0.45
                wrapMode: Text.Wrap
            }
            ListView {
                id: list
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 6
                model: kit.crewSuggestions
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                delegate: CrewSuggestion { width: list.width - 10 }
            }
        }
    }
}
