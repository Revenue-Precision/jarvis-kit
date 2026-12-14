import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "mac"

// How to use Jarvis, in plain words: what it is, the views on the left, things
// to ask (click one to put it in the message box), agents and the terminal,
// connections, voice, privacy and shortcuts. From the kit's START-HERE and
// FIRST-10-MINUTES guides. On a Mac it opens from the palette and Settings ›
// Advanced and reads like the reading window (SPEC 4.12): reading type (15 / 24)
// at most 600 wide, headings in title3, and the prompts as quiet rows.
KitPage {
    icon: "help"
    id: page
    title: qsTr("Guide")
    subtitle: qsTr("Jarvis is Claude set up as your assistant. It reads your calendar and email, keeps an eye on your agents and pull requests, works with the files in your working folder and does things on this computer. Type to it like you'd message a smart colleague; plain sentences are fine.")

    signal promptChosen(string text)
    signal viewRequested(string view)
    signal shortcutsRequested()
    // The Mac wording (⌃⌥ keys, the Jarvis menu) only on a Mac; the Mac look on Linux reads the Linux words.
    readonly property bool macText: isMac && (Qt.platform.os === "osx" || Qt.platform.os === "macos")

    component Para: Text {
        Layout.fillWidth: true
        Layout.maximumWidth: isMac ? 600 : Number.POSITIVE_INFINITY
        color: isMac ? theme.text : theme.foreground
        font.pixelSize: isMac ? 15 : theme.textMd
        font.letterSpacing: isMac ? -0.18 : 0
        lineHeight: isMac ? 24 : 1.25
        lineHeightMode: isMac ? Text.FixedHeight : Text.ProportionalHeight
        wrapMode: Text.Wrap
        textFormat: Text.StyledText
    }
    // Mac headings: title3 in sentence case (SectionTitle's small capitals elsewhere)
    component Heading: SectionTitle {
        Layout.topMargin: isMac ? 20 : 10
        color: isMac ? theme.text : theme.muted
        font.pixelSize: isMac ? 15 : 11
        font.capitalization: isMac ? Font.MixedCase : Font.AllUppercase
        font.letterSpacing: isMac ? -0.18 : 0.6
    }
    // Mac: a prompt as a quiet row (a speech bubble and the words); one click puts it in the message box
    component PromptRows: Column {
        id: prompts
        property var say: []
        visible: isMac
        Layout.fillWidth: true
        Layout.maximumWidth: 600
        Repeater {
            // (Linux: no rows, so they stay out of the accessibility tree)
            model: isMac ? prompts.say : []
            delegate: Item {
                id: promptRow
                required property var modelData
                width: prompts.width
                height: 32
                Rectangle {
                    anchors.fill: parent
                    radius: Mac.radius.row
                    color: promptTap.pressed ? theme.fillPressed : promptHover.hovered ? theme.fillHover : "transparent"
                }
                IconGlyph { x: 8; anchors.verticalCenter: parent.verticalCenter; name: "bubble"; size: 14; color: theme.text2 }
                Text {
                    x: 32
                    width: parent.width - 40
                    anchors.verticalCenter: parent.verticalCenter
                    text: promptRow.modelData
                    color: theme.text
                    font: Mac.font.body
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
                HoverHandler { id: promptHover }
                TapHandler { id: promptTap; onTapped: page.promptChosen(promptRow.modelData) }
                Accessible.role: Accessible.Button
                Accessible.name: promptRow.modelData
                Accessible.onPressAction: page.promptChosen(promptRow.modelData)
            }
        }
    }

    // ---- the views ----
    Heading { text: qsTr("The views on the left") }
    Repeater {
        model: [
            { icon: "chat", name: qsTr("Chat"), says: qsTr("Talk to Jarvis. Past chats are in the list; each one remembers what was said.") },
            { icon: "sun", name: qsTr("Today"), says: qsTr("Status, focus timers, “Where was I?” and the morning brief or day wrap."), kit: true },
            { icon: "git", name: qsTr("Work"), says: qsTr("Pull requests waiting for your review, and backlog items an agent can start."), kit: true },
            { icon: "bot", name: qsTr("Agents"), says: qsTr("Every agent and background job; Open shows an agent's terminal."), kit: true },
            { icon: "moon", name: qsTr("Night"), says: qsTr("Work for Jarvis to do overnight; results land in the morning brief."), kit: true },
            { icon: "chart", name: qsTr("Usage"), says: qsTr("What Jarvis was used for, what it cost, and tips."), kit: true },
            { icon: "slash", name: qsTr("Commands"), says: qsTr("Your slash commands and skills, and things to ask, one click each."), linux: true },
            { icon: "toggle", name: qsTr("Controls"), says: isWindows ? qsTr("Voice replies: whether Jarvis talks back.") : qsTr("Voice replies, wake word, hand gestures, battery saver, task nudges."), kit: true, linux: true },
            { icon: "plug", name: qsTr("Connections"), says: qsTr("Gmail, Calendar, GitHub, Vercel, the Hub: whether each works, and connecting them."), linux: true },
            { icon: "search", name: page.macText ? Mac.keys(qsTr("The palette (⌘K)")) : qsTr("The palette (Ctrl+K)"), says: qsTr("Every view, agent, command, chat and setting, by typing a few letters."), mac: true },
            { icon: "gear", name: page.macText ? Mac.keys(qsTr("Settings (⌘,)")) : qsTr("Settings (Ctrl+,)"), says: isWindows ? qsTr("Voice, connections, models, agents, keys and your slash commands.") : qsTr("Voice, the island, connections, agents, keys and your slash commands."), mac: true }
        ].filter(v => (!v.kit || kit.available) && !(v.linux && page.macText) && !(v.mac && !isMac))
        delegate: RowLayout {
            required property var modelData
            Layout.fillWidth: true
            spacing: theme.sp(8)
            IconGlyph { Layout.alignment: Qt.AlignTop; Layout.topMargin: 1; name: modelData.icon; size: 16; color: theme.muted }
            Para { text: "<b>" + modelData.name + "</b> · " + modelData.says }
        }
    }

    // ---- things to ask ----
    Heading { text: qsTr("Things to ask") }
    Para {
        color: theme.muted
        font.pixelSize: theme.textSm
        text: qsTr("Click one to put it in the message box, change the bits in brackets, and send.")
    }
    Repeater {
        model: [
            { title: qsTr("Calendar"), say: [qsTr("What's on my calendar today, and what should I prepare for each meeting?"),
                                             qsTr("Find a free hour on Thursday for a call with (name)")] },
            { title: qsTr("Email"), note: qsTr("It drafts. It only sends when you say “send it”."),
              say: [qsTr("Find my last emails with (client) and tell me where things stand"),
                    qsTr("Draft a follow-up to (name) after today's call: thank them, recap, suggest Tuesday")] },
            { title: qsTr("Pull requests and code"), say: [qsTr("What PRs are waiting for my review?"),
                                                           qsTr("Explain how login works in (repo), with the files involved")] },
            { title: qsTr("Agents"), say: [qsTr("Tell the (name) agent to fix (bug) and open a PR into dev"),
                                           qsTr("Set up an agent for ~/Work/(repo)"), qsTr("Any jobs running?")] },
            { title: qsTr("The Hub"), say: [qsTr("What's on my plate in the Hub this week?"),
                                            qsTr("Create a Hub task for (project): (what needs doing)")] },
            { title: qsTr("About you"), note: qsTr("It remembers this from now on. Change it the same way."),
              say: [qsTr("Add to my Jarvis persona: I handle sales. Keep answers short.")] }
        ]
        delegate: ColumnLayout {
            id: group
            required property var modelData
            Layout.fillWidth: true
            spacing: theme.sp(4)
            Text {
                Layout.topMargin: isMac ? 6 : 0
                text: group.modelData.title
                color: isMac ? theme.text : theme.strong
                font.pixelSize: theme.textMd
                font.weight: Font.DemiBold
            }
            Para {
                visible: !!group.modelData.note
                color: theme.muted
                font.pixelSize: theme.textSm
                text: group.modelData.note || ""
            }
            PromptRows { say: group.modelData.say }
            Flow {
                visible: !isMac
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

    // ---- agents and the terminal ----
    Heading { text: qsTr("Agents and the terminal") }
    Para {
        text: qsTr("An <b>agent</b> is a Claude that works on one repo by itself: on a fresh branch, ending in a pull request into dev. It never merges or deploys; a person does. Background jobs (“go and research…”) report back with a notification, and their reports are in Agents.")
    }
    Para {
        text: qsTr("Some things only the terminal does: Claude asking before a step, built-in commands like /model or /mcp, and long sessions you watch. The terminal button at the top of a chat carries that chat on in a terminal, and when Jarvis needed your OK for a step, the chat offers <b>Continue in the terminal</b>.")
    }

    // ---- connections ----
    Heading { text: qsTr("Connections") }
    Para {
        text: qsTr("Gmail and Google Calendar are connected to your Claude account on claude.ai (Settings > Connectors). GitHub and Vercel sign in through your browser. The Hub needs its address and a token from the Hub team. Connections shows each one and fixes it in one click; power users can add their own MCP servers there too.")
    }
    ActionButton {
        primary: false
        small: true
        icon: "plug"
        text: qsTr("Open Connections")
        onClicked: page.viewRequested("connections")
    }

    // ---- voice ----
    Heading { text: qsTr("Voice and dictation") }
    Para {
        text: (backend.canDictate ? qsTr("<b>Talk instead of typing:</b> the microphone button in the message box, or %1D (Superwhisper).").arg(mod)
                                  : isWindows ? qsTr("<b>Talk instead of typing:</b> press Win+H in the message box (Windows dictation).")
                                  : page.macText ? qsTr("<b>Talk instead of typing:</b> press the Fn (globe) key twice in the message box.")
                                          : qsTr("<b>Talk instead of typing:</b> install Superwhisper and the microphone button appears."))
              + " " + qsTr("<b>Hear replies:</b> the speaker button reads each reply aloud.")
    }
    Para {
        visible: kit.available
        text: isWindows ? (isMac ? qsTr("Anywhere in Windows: hold Win+Alt+V and speak (one-liners like “open Spotify”, or anything longer). Voice replies are in Settings › Voice.")
                                 : qsTr("Anywhere in Windows: hold Win+Alt+V and speak (one-liners like “open Spotify”, or anything longer). Voice replies are switched in Controls."))
                    : page.macText ? qsTr("Anywhere on your Mac: hold ⌃⌥V (Control-Option-V) and speak, or press ⌃⌥H to type (one-liners like “open Safari”). ⌃⌥N opens Needs you, the list of what is waiting for you. Voice replies and the “Hey Jarvis” wake word are in Settings › Voice.")
                    : qsTr("Anywhere on the desktop: hold SUPER+ALT+V and speak, or SUPER+ALT+J for the quick box (one-liners like “open Spotify”). Voice replies and the “Hey Jarvis” wake word are switched in Controls.")
    }

    // ---- privacy ----
    Heading { text: qsTr("Privacy and stopping it") }
    Para { text: qsTr("It sends emails or messages only when you say “send”.") }
    Para {
        visible: kit.available
        text: isWindows ? qsTr("Win+Alt+. stops it talking; Win+Alt+H keeps it quiet. Win+Alt+P turns the talk key off. In a terminal, jarvis-ctl pause stops every Claude call until jarvis-ctl resume.")
                    : page.macText ? qsTr("⌃⌥. stops it talking; ⌃⌥⇧M keeps it quiet. ⌃⌥⇧P turns camera and mic listening off (the wake word and hand gestures are in Settings too). Pause Jarvis in the Jarvis menu (the Jarvis icon in the menu bar) stops every Claude call until you resume.")
                    : qsTr("SUPER+. stops it talking; SUPER+SHIFT+H keeps it quiet. SUPER+SHIFT+P turns camera and mic listening off (wake word and hand gestures are in Controls too). In a terminal, jarvis-ctl pause stops every Claude call until jarvis-ctl resume.")
    }
    Para {
        text: qsTr("Chats are kept on this computer, in %1. Delete one from its menu in the chat list.").arg(backend.displayDataDirectory)
    }

    // ---- shortcuts ----
    Heading { text: qsTr("Keyboard shortcuts") }
    Para {
        text: page.macText || isWindows ? Mac.keys(qsTr("↩ sends, ⇧↩ starts a new line, esc stops Jarvis. ⌘N new chat, ⌘K the palette, ⌘F find a chat, ⌘O attach files, ⌃⌘S show or hide the sidebar, ⌘, Settings."))
            : isMac ? qsTr("Enter sends, Shift+Enter starts a new line, Esc stops Jarvis. Ctrl+N new chat, Ctrl+K the palette, Ctrl+F find a chat, Ctrl+O attach files, Ctrl+B show or hide the sidebar, Ctrl+J notifications, Ctrl+1…0 the views, Ctrl+, Settings.")
                    : qsTr("Enter sends, Shift+Enter starts a new line, Esc stops Jarvis. %1N new chat, %1K search chats, %1O attach files, %1B show or hide the chat list, %1, settings.").arg(mod)
    }
    ActionButton {
        primary: false
        small: true
        icon: "keyboard"
        text: page.macText || isWindows ? Mac.keys(qsTr("All Shortcuts (⌘/)")) : isMac ? qsTr("All Shortcuts (F1)") : qsTr("All shortcuts (F1)")
        onClicked: page.shortcutsRequested()
    }

    Para {
        Layout.topMargin: theme.sp(6)
        color: theme.muted
        font.pixelSize: isMac ? 12 : theme.textSm
        text: page.macText && !isWindows ? qsTr("Something off? Ask Jarvis “what's wrong with my setup?”, or choose Jarvis menu › Help › Check Jarvis (the Jarvis icon in the menu bar).")
                    : qsTr("Something off? Ask Jarvis “what's wrong with my setup?”, or run jarvis doctor in a terminal.")
    }
}
