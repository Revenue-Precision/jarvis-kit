import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "settings"

// One-click prompts: the slash commands and skills Claude Code has here (they
// work in a chat too), and things to ask Jarvis. Picking one puts it in the
// message box. On a Mac they live in Settings › Shortcuts and the palette
// (⌘K); reached here (--view commands) the page shows them as rows.
KitPage {
    icon: "slash"
    id: page
    // On a Mac these live in Settings (its panes below); the Mac look on Linux keeps this page's own content.
    readonly property bool macPanes: isMac && (Qt.platform.os === "osx" || Qt.platform.os === "macos")
    title: qsTr("Commands")
    subtitle: qsTr("Click one to put it in the message box, add any details and send. Your own slash commands and skills work in the chat; Claude Code's built-in ones (/model, /compact, /resume…) need the terminal.")
    canRefresh: true
    onRefreshRequested: { commands = kit.slashCommands(backend.currentFolder); if (macPane.item) macPane.item.reload() }

    signal promptChosen(string text)
    property var commands: kit.slashCommands(backend.currentFolder)

    // Example phrases from the bar panel's help view (the kit's voice commands
    // work in the chat as well, and more besides).
    readonly property var examples: [
        page.macPanes ? { title: qsTr("Your Mac"), say: [qsTr("Open Safari"), qsTr("Put this window on the left half"), qsTr("Turn the volume down"), qsTr("Lock the screen")] }
              : { title: qsTr("Desktop"), say: [qsTr("Open Discord"), qsTr("Go to workspace 2"), qsTr("Set me up for work"), qsTr("Lock the screen")] },
        { title: qsTr("Jobs"), note: qsTr("Go and · look into · research · find out. Runs in the background and reports back."),
          say: [qsTr("Go and find three CRM tools under £50 a month"), qsTr("Look into why the build fails in jarvis-kit"), qsTr("Any jobs running?")] },
        { title: qsTr("Night list"), note: qsTr("Worked through overnight; results land in the morning brief."),
          say: [qsTr("Add tidy up the README to the night list"), qsTr("Tonight, work on the pricing page in jarvis-kit")] },
        { title: qsTr("Focus"), say: [qsTr("Focus for 45 minutes on the proposal"), qsTr("How long left?"), qsTr("Where was I?")] },
        { title: qsTr("Music"), say: [qsTr("Play my liked songs"), qsTr("Put something chill on YouTube"), qsTr("Pause")] },
        { title: qsTr("Documents"), say: [qsTr("Write a one-page brief on our Q1 plan and put it in a doc")] }
    ]

    SectionTitle { visible: !page.macPanes; text: qsTr("Your commands and skills") }
    Text {
        Layout.fillWidth: true
        visible: !page.macPanes && page.commands.length === 0
        text: qsTr("None yet. Commands live in ~/.claude/commands, skills in ~/.claude/skills (or the working folder's .claude).")
        color: theme.muted
        font.pixelSize: theme.textMd
        wrapMode: Text.Wrap
    }
    GridLayout {
        visible: !page.macPanes
        Layout.fillWidth: true
        columns: page.width > 700 ? 2 : 1
        rowSpacing: theme.sp(6)
        columnSpacing: theme.sp(6)
        Repeater {
            model: page.commands
            delegate: Card {
                id: command
                required property var modelData
                clickable: true
                onClicked: page.promptChosen("/" + modelData.name + " ")
                Text {
                    Layout.fillWidth: true
                    text: "/" + command.modelData.name
                    color: theme.strong
                    font.pixelSize: theme.textMd
                    font.family: monoFont
                    elide: Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: command.modelData.description
                    color: theme.muted
                    font.pixelSize: theme.textXs
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
            }
        }
    }

    Repeater {
        model: kit.available && !page.macPanes ? page.examples : []
        delegate: ColumnLayout {
            id: group
            required property var modelData
            required property int index
            Layout.fillWidth: true
            spacing: theme.sp(4)
            SectionTitle { text: group.index === 0 ? qsTr("Things to ask: %1").arg(group.modelData.title) : group.modelData.title }
            Text {
                Layout.fillWidth: true
                visible: !!group.modelData.note
                text: group.modelData.note || ""
                color: theme.muted
                font.pixelSize: theme.textSm
                wrapMode: Text.Wrap
            }
            Flow {
                Layout.fillWidth: true
                spacing: theme.sp(4)
                Repeater {
                    model: group.modelData.say
                    delegate: ActionButton {
                        required property var modelData
                        primary: false
                        small: true
                        text: "“" + modelData + "”"
                        onClicked: page.promptChosen(modelData)
                    }
                }
            }
        }
    }

    // Mac: the same commands and things to ask, as Settings rows
    Loader {
        id: macPane
        active: page.macPanes
        visible: page.macPanes
        Layout.fillWidth: true
        Layout.maximumWidth: 560
        sourceComponent: CommandsPane { onPromptChosen: (text) => page.promptChosen(text) }
    }
}
