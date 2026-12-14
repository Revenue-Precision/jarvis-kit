import QtQuick
import QtQuick.Controls
import ".."
import "../mac"
import "."

// The empty chat on a Mac (SPEC 4.3). A centred group about 15% down: the
// Jarvis mark in text3, "What can I do for you?", one sentence; the composer
// sits in the slot under it (MacComposer reads ChatLayout), then a Try list
// of four quiet rows and one hint. Until Claude Code is installed and signed
// in, the same layout asks for that instead: mark, title, one sentence, one
// primary button, and a quiet three-step line (chat-signin).
Item {
    id: root
    signal promptChosen(string text, bool sendNow)
    // The recap's ("Since you were last here", RecapCard), as on the default look's start screen.
    signal entryChosen(var entry)
    signal timelineRequested()
    signal projectRequested(string project)
    signal forYouRequested()

    readonly property string folderName: backend.currentFolder.split("/").filter(p => p.length > 0).pop() || backend.displayFolder
    readonly property string step: !backend.claudeFound ? "install"
                                 : backend.authState === "signedOut" || backend.signingIn ? "signin"
                                 : "ready"
    readonly property bool ready: step === "ready" && !backend.installing

    // The kit brings calendar, email and agents; without it Jarvis is Claude
    // with the working folder and the web, so suggest what works.
    readonly property var examples: backend.kitInstalled ? [
        { icon: "calendar", title: qsTr("What's on my calendar today?"), send: true },
        { icon: "tray", title: qsTr("Summarise my unread emails"), send: true },
        { icon: "agents", title: qsTr("What are my agents working on?"), send: true },
        { icon: "folder", title: qsTr("What's in my working folder?"), send: true },
    ] : [
        { icon: "bubble", title: qsTr("What can you help me with?"), send: true },
        { icon: "folder", title: qsTr("What's in my working folder?"), send: true },
        { icon: "pencil", title: qsTr("Help me write an email to…"), send: false },
        { icon: "globe", title: qsTr("Look up on the web…"), send: false },
    ]

    Binding { target: ChatLayout; property: "welcomeShown"; value: root.visible && root.ready }
    Binding {
        target: ChatLayout
        property: "welcomeSlotY"
        value: column.y + slot.y - flick.contentY
        when: root.visible && root.ready
    }
    // Where its parts are, in window coordinates (the chat starts under the toolbar), as
    // scrolled now: the toast keeps clear of them (Toast.qml).
    Binding { target: ChatLayout; property: "welcomeVisible"; value: root.visible }
    Binding {
        target: ChatLayout
        property: "welcomeContentTop"
        value: Mac.size.toolbar + Math.max(0, column.y - flick.contentY)
        when: root.visible
    }
    Binding {
        target: ChatLayout
        property: "welcomeActionTop"
        // the composer card stays in view while the welcome scrolls (MacComposer)
        value: Mac.size.toolbar + (root.ready ? Math.max(Mac.space.s, column.y + slot.y - flick.contentY)
                                              : Math.max(0, column.y + setup.y - flick.contentY))
        when: root.visible
    }
    Binding {
        target: ChatLayout
        property: "welcomeContentBottom"
        value: Mac.size.toolbar + Math.min(flick.height, Math.max(column.y + column.height - flick.contentY,
                   root.ready ? Math.max(Mac.space.s, column.y + slot.y - flick.contentY) + ChatLayout.composerHeight : 0))
        when: root.visible
    }
    // the composer card in the slot (it stays in view while the welcome scrolls, MacComposer)
    Binding { target: ChatLayout; property: "welcomeCardShown"; value: root.visible && root.ready }
    Binding {
        target: ChatLayout
        property: "welcomeCardTop"
        value: Mac.size.toolbar + Math.max(Mac.space.s, column.y + slot.y - flick.contentY)
        when: root.visible && root.ready
    }
    Binding {
        target: ChatLayout
        property: "welcomeCardBottom"
        value: Mac.size.toolbar + Math.max(Mac.space.s, column.y + slot.y - flick.contentY) + ChatLayout.composerHeight
        when: root.visible && root.ready
    }
    Component.onDestruction: { ChatLayout.welcomeShown = false; ChatLayout.welcomeVisible = false; ChatLayout.welcomeCardShown = false }

    Flickable {
        id: flick
        anchors.fill: parent
        contentHeight: Math.max(height, column.y + column.implicitHeight + 32)
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        interactive: contentHeight > height

        Column {
            id: column
            readonly property real columnWidth: Math.min(Mac.size.chatColumn, root.width)
            x: (root.width - columnWidth) / 2 + Mac.space.xl
            width: columnWidth - 2 * Mac.space.xl
            y: Math.max(Mac.space.xl, Math.round(root.height * (root.ready ? 0.158 : 0.2)))

            JarvisMark {
                anchors.horizontalCenter: parent.horizontalCenter
                size: 44
                markColor: theme.text3
            }
            Item { width: 1; height: 14 }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: root.step === "install" ? qsTr("Install Claude Code")
                    : root.step === "signin" ? qsTr("Sign in to Claude")
                    : qsTr("What can I do for you?")
                color: theme.text
                font.pixelSize: 22
                font.weight: Font.DemiBold
                font.letterSpacing: -0.44
                lineHeight: 28
                lineHeightMode: Text.FixedHeight
                wrapMode: Text.Wrap
            }
            Item { width: 1; height: 6 }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(440, parent.width)
                horizontalAlignment: Text.AlignHCenter
                text: root.step === "install"
                      ? qsTr("Jarvis runs on Claude Code, Anthropic's assistant. Install it once and you can start asking.")
                    : root.step === "signin"
                      ? (backend.signingIn ? qsTr("Finish signing in in your browser, then come back here.")
                                           : qsTr("Jarvis answers with your Claude account. Sign in once in the browser and you can start asking."))
                    : backend.kitInstalled
                      ? qsTr("Ask in your own words. I can check your calendar and email, keep an eye on your agents, and work with the files in %1.").arg(root.folderName)
                      : qsTr("Ask in your own words. I can read and write the files in %1, look things up on the web, and help you write, summarise and plan.").arg(root.folderName)
                color: theme.text2
                font: Mac.font.body
                lineHeight: 19
                lineHeightMode: Text.FixedHeight
                wrapMode: Text.Wrap
            }
            Item { width: 1; height: Mac.space.xl }

            // ---- ready: the composer's slot, then things to try ----
            Item {
                id: slot
                visible: root.ready
                width: parent.width
                height: visible ? ChatLayout.composerHeight : 0
            }
            Item { visible: root.ready; width: 1; height: 20 }
            MacText {
                visible: root.ready
                leftPadding: 12
                role: "sectionLabel"
                text: qsTr("Try")
            }
            Item { visible: root.ready; width: 1; height: 6 }
            Repeater {
                model: root.ready ? root.examples : []
                delegate: Item {
                    id: suggestion
                    required property var modelData
                    width: column.width
                    height: Mac.size.row
                    Accessible.role: Accessible.Button
                    Accessible.name: suggestion.modelData.title
                    Accessible.onPressAction: if (tap.enabled) suggestion.choose()
                    function choose() {
                        root.promptChosen(suggestion.modelData.title.replace(/…$/, " "), suggestion.modelData.send)
                    }
                    Rectangle {
                        anchors.fill: parent
                        radius: Mac.radius.row
                        color: tap.pressed ? theme.fillPressed : hover.hovered ? theme.fillHover : "transparent"
                    }
                    IconGlyph {
                        x: 12 + 4
                        anchors.verticalCenter: parent.verticalCenter
                        name: suggestion.modelData.icon
                        size: 16
                        color: theme.text3
                    }
                    Text {
                        x: 12 + 24 + 10
                        width: parent.width - x - 36
                        anchors.verticalCenter: parent.verticalCenter
                        text: suggestion.modelData.title
                        color: theme.text
                        font: Mac.font.body
                        elide: Text.ElideRight
                    }
                    IconGlyph {
                        visible: hover.hovered
                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        name: "chevR"
                        size: 14
                        color: theme.text3
                    }
                    HoverHandler { id: hover; enabled: backend.ready && !backend.busy }
                    TapHandler {
                        id: tap
                        enabled: backend.ready && !backend.busy
                        onTapped: suggestion.choose()
                    }
                }
            }
            Item { visible: root.ready; width: 1; height: 18 }
            Text {
                visible: root.ready
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: qsTr("Drop a PDF, spreadsheet or picture here to ask about it.")
                color: theme.text2
                font: Mac.font.callout
                wrapMode: Text.Wrap
            }

            // ---- returning: what happened while you were away ----
            Item { visible: recap.visible; width: 1; height: 20 }
            RecapCard {
                id: recap
                objectName: "macRecap"
                visible: root.ready && activity.available && backend.conversations.length > 0 && hasNews
                width: parent.width
                onEntryChosen: (entry) => root.entryChosen(entry)
                onAllRequested: root.timelineRequested()
                onProjectChosen: (project) => root.projectRequested(project)
                onForYouRequested: root.forYouRequested()
            }

            // ---- install or sign in: one primary button, then the three steps ----
            Column {
                id: setup
                visible: !root.ready
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width
                spacing: 12
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 8
                    MacButton {
                        kind: "primary"
                        size: "large"
                        enabled: !backend.installing && !backend.signingIn
                        text: root.step === "install" ? (backend.installing ? qsTr("Installing…") : qsTr("Install Claude Code"))
                                                      : (backend.signingIn ? qsTr("Waiting for the Browser…") : qsTr("Sign In…"))
                        onClicked: root.step === "install" ? backend.installClaude() : backend.signIn()
                    }
                    MacButton {
                        visible: backend.signingIn
                        size: "large"
                        text: qsTr("Cancel")
                        onClicked: backend.cancelSignIn()
                    }
                }
                Row {
                    visible: !backend.installing && !backend.signingIn
                    anchors.horizontalCenter: parent.horizontalCenter
                    Text {
                        text: root.step === "install" ? qsTr("Installs from claude.ai. It takes a minute or two.")
                                                      : (Mac.windows ? Mac.pc(qsTr("Uses Claude Code on this Mac")) : ((Qt.platform.os === "osx") ? qsTr("Uses Claude Code on this Mac") : qsTr("Uses Claude Code on this computer")))
                        color: theme.text2
                        font: Mac.font.callout
                    }
                    // or sign in the way Claude Code does it itself: claude /login in a terminal
                    Text {
                        visible: root.step === "signin" && backend.canOpenTerminal
                        text: " · "
                        color: theme.text2
                        font: Mac.font.callout
                    }
                    Text {
                        id: terminalLink
                        visible: root.step === "signin" && backend.canOpenTerminal
                        text: qsTr("Sign in from Terminal instead")
                        color: theme.accentText
                        font: Mac.font.callout
                        activeFocusOnTab: visible
                        Keys.onSpacePressed: backend.signInInTerminal()
                        Keys.onReturnPressed: backend.signInInTerminal()
                        Accessible.role: Accessible.Link
                        Accessible.name: text
                        Accessible.onPressAction: backend.signInInTerminal()
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: backend.signInInTerminal() }
                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: -3
                            radius: 4
                            color: "transparent"
                            border.width: 3
                            border.color: theme.focusRing
                            visible: terminalLink.activeFocus
                        }
                    }
                }
                // the installer's last line while it runs
                Text {
                    visible: backend.installing && backend.installLog.length > 0
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: backend.installLog.trim().split("\n").slice(-1)[0] || ""
                    color: theme.text2
                    font: Mac.font.codeSmall
                    elide: Text.ElideRight
                }
                // when the browser didn't open, or can't hand the code back
                Column {
                    visible: backend.signingIn && backend.signInUrl.length > 0
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(440, parent.width)
                    spacing: 8
                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: qsTr("Browser didn't open? <a href='%1'>Open the sign-in page</a>. If the page shows a code, paste it here:").arg(backend.signInUrl)
                        textFormat: Text.StyledText
                        linkColor: theme.accentText
                        color: theme.text2
                        font: Mac.font.callout
                        wrapMode: Text.Wrap
                        onLinkActivated: (link) => backend.openUrl(link)
                    }
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 8
                        MacTextField {
                            id: code
                            width: 260
                            placeholderText: qsTr("Code from the sign-in page")
                            onAccepted: { backend.submitSignInCode(text); text = "" }
                        }
                        MacButton {
                            text: qsTr("Send Code")
                            enabled: code.text.trim().length > 0
                            onClicked: { backend.submitSignInCode(code.text); code.text = "" }
                        }
                    }
                }
                Item { width: 1; height: 20 }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 28
                    Step { number: 1; done: backend.claudeFound; current: root.step === "install"; text: qsTr("Claude Code installed") }
                    Step { number: 2; done: false; current: root.step === "signin"; text: qsTr("Sign in") }
                    Step { number: 3; done: false; current: false; text: qsTr("Ask your first question") }
                }
            }
        }
    }

    // One of the three steps: a 20 pt circle (green check when done, the
    // accent when current, a ring for later) and its words.
    component Step: Row {
        id: step
        property int number
        property bool done
        property bool current
        property string text
        spacing: 8
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 20
            height: 20
            radius: 10
            color: step.done ? theme.success : step.current ? theme.accent : "transparent"
            border.width: step.done || step.current ? 0 : 1.5
            border.color: theme.text4
            Text {
                visible: !step.done
                anchors.centerIn: parent
                text: step.number
                color: step.current ? theme.onAccent : theme.text2
                font: Mac.font.sectionLabel
            }
            IconGlyph {
                visible: step.done
                anchors.centerIn: parent
                name: "check"
                size: 12
                lineWidth: 2.6
                color: "#FFFFFF"
            }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: step.text
            color: step.current ? theme.text : theme.text2
            font: step.current ? Mac.font.calloutMedium : Mac.font.callout
        }
    }
}
