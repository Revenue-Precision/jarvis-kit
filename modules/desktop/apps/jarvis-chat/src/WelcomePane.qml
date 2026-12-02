import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import "chat"

// The empty chat. On the first day it walks through getting ready (Claude
// Code installed, signed in); after that it's a hello and things to try.
Item {
    id: root
    signal promptChosen(string text, bool sendNow)

    // The Jarvis kit brings calendar, email and agents; without it Jarvis is
    // Claude with the working folder and the web, so suggest what works.
    readonly property var examples: backend.kitInstalled ? [
        { title: qsTr("What's on my calendar today?"), send: true },
        { title: qsTr("Summarise my unread emails"), send: true },
        { title: qsTr("What are my agents working on?"), send: true },
        { title: qsTr("Help me write a reply to…"), send: false },
    ] : [
        { title: qsTr("What can you help me with?"), send: true },
        { title: qsTr("What's in my working folder?"), send: true },
        { title: qsTr("Help me write an email to…"), send: false },
        { title: qsTr("Look up on the web…"), send: false },
    ]
    readonly property bool settingUp: !backend.ready || backend.installing || backend.signingIn

    // Mac: chat/MacWelcome.qml (SPEC 4.3: the mark, one question, the composer
    // under it, a Try list). Linux keeps the page below.
    Loader {
        active: isMac
        anchors.fill: parent
        sourceComponent: MacWelcome { onPromptChosen: (text, sendNow) => root.promptChosen(text, sendNow) }
    }

    Flickable {
        visible: !isMac
        anchors.fill: parent
        contentHeight: Math.max(height, column.implicitHeight + 48)
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        ColumnLayout {
            id: column
            width: Math.min(680, root.width - 48)
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.max(24, (parent.height - implicitHeight) / 2 - 20)
            spacing: 14

            JarvisMark { size: 56; Layout.alignment: Qt.AlignHCenter }

            Text {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 6
                text: qsTr("Hi, I'm Jarvis")
                color: theme.strong
                font.pixelSize: 28
                font.weight: Font.DemiBold
            }
            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: backend.kitInstalled
                      ? qsTr("Ask me anything. I can check your calendar and email, keep an eye on your agents, and work with the files in %1.").arg(backend.displayFolder)
                      : qsTr("Ask me anything, in your own words. I can read and write the files in %1, look things up on the web, and help you write, summarise and plan.").arg(backend.displayFolder)
                color: theme.foreground
                font.pixelSize: 14
                wrapMode: Text.Wrap
                lineHeight: 1.25
            }

            // ---- Getting ready: two steps, each with its own button ----
            Rectangle {
                Layout.fillWidth: true
                Layout.topMargin: 8
                visible: root.settingUp
                implicitHeight: steps.implicitHeight + 36
                radius: theme.radius
                color: theme.surface
                border.color: theme.selection

                ColumnLayout {
                    id: steps
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 18
                    spacing: 16

                    Text {
                        text: qsTr("Two steps before your first message")
                        color: theme.strong
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                    }

                    // 1. Claude Code
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12
                        StepMark { Layout.alignment: Qt.AlignTop; number: 1; done: backend.claudeFound }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            Text {
                                text: backend.claudeFound ? qsTr("Claude Code is installed") : qsTr("Install Claude Code")
                                color: theme.strong
                                font.pixelSize: 14
                                font.weight: Font.Medium
                            }
                            Text {
                                Layout.fillWidth: true
                                visible: !backend.claudeFound
                                text: backend.installing
                                      ? qsTr("Installing… this takes a minute or two.")
                                      : qsTr("Jarvis runs on Claude Code, Anthropic's assistant. The button below installs it for you from claude.ai.")
                                color: theme.foreground
                                font.pixelSize: 13
                                wrapMode: Text.Wrap
                            }
                            Text {
                                Layout.fillWidth: true
                                visible: backend.installing && backend.installLog.length > 0
                                text: backend.installLog.trim().split("\n").slice(-1)[0] || ""
                                color: theme.muted
                                font.pixelSize: 11
                                font.family: monoFont
                                elide: Text.ElideRight
                            }
                            ActionButton {
                                visible: !backend.claudeFound
                                enabled: !backend.installing
                                text: backend.installing ? qsTr("Installing…") : qsTr("Install Claude Code")
                                onClicked: backend.installClaude()
                            }
                        }
                    }

                    // 2. Signed in
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12
                        StepMark {
                            Layout.alignment: Qt.AlignTop
                            number: 2
                            done: backend.claudeFound && backend.authState !== "signedOut"
                                  && backend.authState !== "checking"
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            Text {
                                text: backend.authState === "signedIn"
                                      ? (backend.account.length > 0 ? qsTr("Signed in as %1").arg(backend.account) : qsTr("Signed in to Claude"))
                                      : backend.authState === "checking" ? qsTr("Checking your Claude account…")
                                      : qsTr("Sign in to Claude")
                                color: backend.claudeFound ? theme.strong : theme.muted
                                font.pixelSize: 14
                                font.weight: Font.Medium
                            }
                            Text {
                                Layout.fillWidth: true
                                visible: backend.claudeFound && backend.authState === "signedOut"
                                text: backend.signingIn
                                      ? qsTr("Finish signing in in your browser, then come back here.")
                                      : qsTr("Use your Claude account (Pro, Max or Team). Your browser opens to sign in, once.")
                                color: theme.foreground
                                font.pixelSize: 13
                                wrapMode: Text.Wrap
                            }
                            RowLayout {
                                visible: backend.claudeFound && backend.authState === "signedOut"
                                spacing: 8
                                ActionButton {
                                    enabled: !backend.signingIn
                                    text: backend.signingIn ? qsTr("Waiting for the browser…") : qsTr("Sign in")
                                    onClicked: backend.signIn()
                                }
                                ActionButton {
                                    visible: backend.signingIn
                                    primary: false
                                    text: qsTr("Cancel")
                                    onClicked: backend.cancelSignIn()
                                }
                            }
                            // When the browser didn't open, or can't hand the code back.
                            ColumnLayout {
                                Layout.fillWidth: true
                                visible: backend.signingIn && backend.signInUrl.length > 0
                                spacing: 6
                                Text {
                                    Layout.fillWidth: true
                                    text: qsTr("Browser didn't open? <a href='%1'>Open the sign-in page</a>. If the page shows a code, paste it here:").arg(backend.signInUrl)
                                    textFormat: Text.StyledText
                                    linkColor: theme.accent
                                    color: theme.muted
                                    font.pixelSize: 12
                                    wrapMode: Text.Wrap
                                    onLinkActivated: (link) => backend.openUrl(link)
                                    HoverHandler { cursorShape: parent.hoveredLink ? Qt.PointingHandCursor : Qt.ArrowCursor }
                                }
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8
                                    TextField {
                                        id: code
                                        Layout.fillWidth: true
                                        placeholderText: qsTr("Code from the sign-in page")
                                        onAccepted: { backend.submitSignInCode(text); text = "" }
                                    }
                                    ActionButton {
                                        primary: false
                                        text: qsTr("Send code")
                                        enabled: code.text.trim().length > 0
                                        onClicked: { backend.submitSignInCode(code.text); code.text = "" }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ---- Ready: who's signed in, and things to try ----
            Text {
                Layout.alignment: Qt.AlignHCenter
                visible: !root.settingUp && backend.authState === "signedIn" && backend.account.length > 0
                text: qsTr("Signed in to Claude as %1").arg(backend.account)
                color: theme.muted
                font.pixelSize: 12
            }

            Text {
                Layout.topMargin: 14
                visible: !root.settingUp
                text: qsTr("Things to try")
                color: theme.muted
                font.pixelSize: 12
                font.weight: Font.DemiBold
            }

            GridLayout {
                Layout.fillWidth: true
                visible: !root.settingUp
                columns: root.width > 620 ? 2 : 1
                rowSpacing: 10
                columnSpacing: 10

                Repeater {
                    model: root.examples
                    delegate: Rectangle {
                        id: card
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: 64
                        radius: theme.radius
                        color: cardHover.hovered ? theme.selection : theme.surface
                        border.color: cardHover.hovered ? Qt.alpha(theme.accent, 0.5) : Qt.alpha(theme.selection, 0.9)
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 14
                            spacing: 12
                            Text {
                                Layout.fillWidth: true
                                text: card.modelData.title
                                color: theme.strong
                                font.pixelSize: 14
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }
                            IconGlyph { name: "right"; color: cardHover.hovered ? theme.accent : theme.muted; size: 16 }
                        }
                        HoverHandler { id: cardHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            enabled: backend.ready && !backend.busy
                            onTapped: root.promptChosen(card.modelData.title.replace(/…$/, " "), card.modelData.send)
                        }
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                Layout.topMargin: 6
                visible: !root.settingUp
                horizontalAlignment: Text.AlignHCenter
                text: qsTr("Tip: drop a PDF, spreadsheet or picture here and ask about it.")
                color: theme.muted
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 8
                text: qsTr("Press ? for keyboard shortcuts when you're not typing, or F1 any time.")
                color: theme.muted
                font.pixelSize: 12
            }

            // The language, one click away on the first screen.
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: "<a href=\"en\">English</a> · <a href=\"pt\">Português</a>"
                textFormat: Text.StyledText
                linkColor: theme.muted
                color: theme.muted
                font.pixelSize: 12
                onLinkActivated: (link) => translator.choose(link)
                HoverHandler { cursorShape: parent.hoveredLink ? Qt.PointingHandCursor : Qt.ArrowCursor }
            }
        }
    }

    // A numbered circle that turns into a tick.
    component StepMark: Rectangle {
        property int number
        property bool done
        Layout.preferredWidth: 24
        Layout.preferredHeight: 24
        radius: 12
        color: done ? theme.accent : "transparent"
        border.color: done ? theme.accent : theme.muted
        Text {
            anchors.centerIn: parent
            visible: !parent.done
            text: parent.number
            color: theme.muted
            font.pixelSize: 12
            font.weight: Font.DemiBold
        }
        IconGlyph {
            anchors.centerIn: parent
            visible: parent.done
            name: "check"
            size: 14
            color: theme.accentForeground
        }
    }
}
