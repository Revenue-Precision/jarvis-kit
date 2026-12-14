import QtQuick
import ".."
import "../mac"

// One-click prompts, as rows: the slash commands and skills Claude Code has
// here (they work in a chat too) and things to ask Jarvis. Picking one puts
// it in the message box (promptChosen). Part of Settings › Shortcuts; the
// palette (⌘K) reaches the same commands. Linux keeps CommandsView's cards.
Column {
    id: pane
    spacing: 18
    width: parent ? parent.width : Mac.size.settingsForm
    signal promptChosen(string text)

    property var commands: kit.slashCommands(backend.currentFolder)
    function reload() { commands = kit.slashCommands(backend.currentFolder) }

    readonly property var examples: [
        isWindows ? { title: Mac.pc(qsTr("Your Mac")), say: [qsTr("Open Notepad"), qsTr("Open Spotify"), qsTr("Lock the screen")] }
                  : Qt.platform.os === "osx" || Qt.platform.os === "macos"
            ? { title: qsTr("Your Mac"), say: [qsTr("Open Safari"), qsTr("Put this window on the left half"), qsTr("Turn the volume down"), qsTr("Lock the screen")] }
            : { title: qsTr("Desktop"), say: [qsTr("Open Discord"), qsTr("Go to workspace 2"), qsTr("Set me up for work"), qsTr("Lock the screen")] },
        { title: qsTr("Jobs"), note: qsTr("Go and · look into · research · find out. Runs in the background and reports back."),
          say: [qsTr("Go and find three CRM tools under £50 a month"), qsTr("Look into why the build fails in jarvis-kit"), qsTr("Any jobs running?")] },
        { title: qsTr("Night list"), note: qsTr("Worked through overnight; results land in the morning brief."),
          say: [qsTr("Add tidy up the README to the night list"), qsTr("Tonight, work on the pricing page in jarvis-kit")] },
        { title: qsTr("Focus"), say: [qsTr("Focus for 45 minutes on the proposal"), qsTr("How long left?"), qsTr("Where was I?")] },
        { title: qsTr("Music"), say: [qsTr("Play my liked songs"), qsTr("Put something chill on YouTube"), qsTr("Pause")] },
        { title: qsTr("Documents"), say: [qsTr("Write a one-page brief on our Q1 plan and put it in a doc")] }
    ]

    // A row that puts its text in the message box: the whole row is the button.
    component PromptRow: SettingsRow {
        id: prow
        property string prompt
        clickable: true
        onClicked: pane.promptChosen(prow.prompt)
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("Use")
            color: theme.accentText
            font: Mac.font.callout
            opacity: prow.hovered ? 1 : 0
        }
    }

    SettingsGroup {
        objectName: "commandsGroup"
        title: qsTr("Your commands and skills")
        footnote: qsTr("Your own slash commands and skills work in the chat; Claude Code's built-in ones (/model, /compact, /resume…) need the terminal.")
        SettingsRow {
            visible: pane.commands.length === 0
            title: qsTr("None yet")
            titleColor: theme.text2
            description: qsTr("Commands live in ~/.claude/commands, skills in ~/.claude/skills (or the working folder's .claude).")
        }
        Repeater {
            model: pane.commands
            delegate: PromptRow {
                required property var modelData
                icon: "slash"
                monoTitle: true
                title: "/" + modelData.name
                description: modelData.description || ""
                prompt: "/" + modelData.name + " "
            }
        }
    }

    Repeater {
        model: kit.available ? pane.examples : []
        delegate: SettingsGroup {
            id: group
            required property var modelData
            required property int index
            title: index === 0 ? qsTr("Things to ask: %1").arg(modelData.title) : modelData.title
            footnote: modelData.note || ""
            Repeater {
                model: group.modelData.say
                delegate: PromptRow {
                    required property var modelData
                    icon: "bubble"
                    title: "“" + modelData + "”"
                    prompt: modelData
                }
            }
        }
    }
}
