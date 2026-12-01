import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// How to use Jarvis, in plain words: what it is, the views on the left, things
// to ask (click one to put it in the message box), agents and the terminal,
// connections, voice, privacy and shortcuts. From the kit's START-HERE and
// FIRST-10-MINUTES guides.
KitPage {
    id: page
    title: qsTr("Guide")
    subtitle: qsTr("Jarvis is Claude set up as your assistant. It reads your calendar and email, keeps an eye on your agents and pull requests, works with the files in your working folder and does things on this computer. Type to it like you'd message a smart colleague; plain sentences are fine.")

    signal promptChosen(string text)
    signal viewRequested(string view)
    signal shortcutsRequested()

    component Para: Text {
        Layout.fillWidth: true
        color: theme.foreground
        font.pixelSize: 13
        lineHeight: 1.25
        wrapMode: Text.Wrap
        textFormat: Text.StyledText
    }

    // ---- the views ----
    SectionTitle { text: qsTr("The views on the left") }
    Repeater {
        model: [
            { icon: "chat", name: qsTr("Chat"), says: qsTr("Talk to Jarvis. Past chats are in the list; each one remembers what was said.") },
            { icon: "sun", name: qsTr("Today"), says: qsTr("Status, focus timers, “Where was I?” and the morning brief or day wrap."), kit: true },
            { icon: "git", name: qsTr("Work"), says: qsTr("Pull requests waiting for your review, and backlog items an agent can start."), kit: true },
            { icon: "bot", name: qsTr("Agents"), says: qsTr("Every agent and background job; Open shows an agent's terminal."), kit: true },
            { icon: "moon", name: qsTr("Night"), says: qsTr("Work for Jarvis to do overnight; results land in the morning brief."), kit: true },
            { icon: "chart", name: qsTr("Usage"), says: qsTr("What Jarvis was used for, what it cost, and tips."), kit: true },
            { icon: "slash", name: qsTr("Commands"), says: qsTr("Your slash commands and skills, and things to ask, one click each.") },
            { icon: "toggle", name: qsTr("Controls"), says: qsTr("Voice replies, wake word, hand gestures, battery saver, task nudges."), kit: true },
            { icon: "plug", name: qsTr("Connections"), says: qsTr("Gmail, Calendar, GitHub, Vercel, the Hub: whether each works, and connecting them.") }
        ].filter(v => !v.kit || kit.available)
        delegate: RowLayout {
            required property var modelData
            Layout.fillWidth: true
            spacing: 10
            IconGlyph { Layout.alignment: Qt.AlignTop; Layout.topMargin: 1; name: modelData.icon; size: 16; color: theme.accent }
            Para { text: "<b>" + modelData.name + "</b> · " + modelData.says }
        }
    }

    // ---- things to ask ----
    SectionTitle { text: qsTr("Things to ask") }
    Para {
        color: theme.muted
        font.pixelSize: 12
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
            spacing: 6
            Text {
                text: group.modelData.title
                color: theme.strong
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }
            Para {
                visible: !!group.modelData.note
                color: theme.muted
                font.pixelSize: 12
                text: group.modelData.note || ""
            }
            Flow {
                Layout.fillWidth: true
                spacing: 6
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
    SectionTitle { text: qsTr("Agents and the terminal") }
    Para {
        text: qsTr("An <b>agent</b> is a Claude that works on one repo by itself: on a fresh branch, ending in a pull request into dev. It never merges or deploys; a person does. Background jobs (“go and research…”) report back with a notification, and their reports are in Agents.")
    }
    Para {
        text: qsTr("Some things only the terminal does: Claude asking before a step, built-in commands like /model or /mcp, and long sessions you watch. The terminal button at the top of a chat carries that chat on in a terminal, and when Jarvis needed your OK for a step, the chat offers <b>Continue in the terminal</b>.")
    }

    // ---- connections ----
    SectionTitle { text: qsTr("Connections") }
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
    SectionTitle { text: qsTr("Voice and dictation") }
    Para {
        text: (backend.canDictate ? qsTr("<b>Talk instead of typing:</b> the microphone button in the message box, or %1D (Superwhisper).").arg(mod)
                                  : isMac ? qsTr("<b>Talk instead of typing:</b> press the Fn (globe) key twice in the message box.")
                                          : qsTr("<b>Talk instead of typing:</b> install Superwhisper and the microphone button appears."))
              + " " + qsTr("<b>Hear replies:</b> the speaker button reads each reply aloud.")
    }
    Para {
        visible: kit.available
        text: isMac ? qsTr("Anywhere on your Mac: hold ⌃⌥V (Control-Option-V) and speak, or press ⌃⌥H to type (one-liners like “open Safari”). ⌃⌥N opens Needs you, the list of what is waiting for you. Voice replies and the “Hey Jarvis” wake word are switched in Controls.")
                    : qsTr("Anywhere on the desktop: hold SUPER+ALT+V and speak, or SUPER+ALT+J for the quick box (one-liners like “open Spotify”). Voice replies and the “Hey Jarvis” wake word are switched in Controls.")
    }

    // ---- privacy ----
    SectionTitle { text: qsTr("Privacy and stopping it") }
    Para { text: qsTr("It sends emails or messages only when you say “send”.") }
    Para {
        visible: kit.available
        text: isMac ? qsTr("⌃⌥. stops it talking; ⌃⌥⇧M keeps it quiet. ⌃⌥⇧P turns camera and mic listening off (wake word and hand gestures are in Controls too). Pause Jarvis in the Jarvis menu (the J in the menu bar) stops every Claude call until you resume.")
                    : qsTr("SUPER+. stops it talking; SUPER+SHIFT+H keeps it quiet. SUPER+SHIFT+P turns camera and mic listening off (wake word and hand gestures are in Controls too). In a terminal, jarvis-ctl pause stops every Claude call until jarvis-ctl resume.")
    }
    Para {
        text: qsTr("Chats are kept on this computer, in %1. Delete one from its menu in the chat list.").arg(backend.displayDataDirectory)
    }

    // ---- shortcuts ----
    SectionTitle { text: qsTr("Keyboard shortcuts") }
    Para {
        text: qsTr("Enter sends, Shift+Enter starts a new line, Esc stops Jarvis. %1N new chat, %1K search chats, %1O attach files, %1B show or hide the chat list, %1, settings.").arg(mod)
    }
    ActionButton {
        primary: false
        small: true
        icon: "keyboard"
        text: qsTr("All shortcuts (F1)")
        onClicked: page.shortcutsRequested()
    }

    Para {
        Layout.topMargin: 8
        color: theme.muted
        font.pixelSize: 12
        text: isMac ? qsTr("Something off? Ask Jarvis “what's wrong with my setup?”, or choose Check Jarvis in the Jarvis menu (the J in the menu bar).")
                    : qsTr("Something off? Ask Jarvis “what's wrong with my setup?”, or run jarvis doctor in a terminal.")
    }
}
