import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

ApplicationWindow {
    id: win
    width: 1100
    height: 760
    minimumWidth: 640
    minimumHeight: 460
    visible: true
    title: backend.currentTitle.length > 0 ? qsTr("%1 — Jarvis").arg(backend.currentTitle) : qsTr("Jarvis")
    color: theme.background

    Material.theme: theme.dark ? Material.Dark : Material.Light
    Material.accent: theme.accent
    Material.primary: theme.accent
    Material.background: theme.background
    Material.foreground: theme.foreground
    Material.roundedScale: theme.radius

    property bool helpVisible: false
    // The chat list folds away in a narrow window; Ctrl+B and Ctrl+K bring it back.
    property bool sidebarOpen: true
    property bool sidebarPeek: false
    readonly property bool sidebarVisible: sidebarOpen && (width >= 760 || sidebarPeek)
    readonly property bool overlayOpen: helpVisible || settings.opened

    function focusComposer() { composer.focusInput() }
    function toggleSidebar() {
        if (sidebarVisible) { sidebarOpen = false; sidebarPeek = false }
        else { sidebarOpen = true; sidebarPeek = width < 760 }
    }
    function startNewChat() {
        backend.newChat()
        composer.clear()
        focusComposer()
    }

    // Plain Q would quit while typing a message, so quitting is Ctrl+Q here.
    Shortcut { sequence: "Ctrl+Q"; context: Qt.ApplicationShortcut; onActivated: Qt.quit() }
    // "?" only reaches this when the message box doesn't have focus (it types
    // a question mark there); F1 and Ctrl+/ work everywhere.
    Shortcut { sequences: ["?", "F1", "Ctrl+/"]; context: Qt.ApplicationShortcut; onActivated: win.helpVisible = !win.helpVisible }
    Shortcut { sequence: "Ctrl+N"; context: Qt.ApplicationShortcut; enabled: !backend.busy; onActivated: win.startNewChat() }
    Shortcut {
        sequence: "Ctrl+K"; context: Qt.ApplicationShortcut
        onActivated: { win.sidebarOpen = true; win.sidebarPeek = true; sidebar.focusSearch() }
    }
    Shortcut { sequence: "Ctrl+,"; context: Qt.ApplicationShortcut; onActivated: settings.open() }
    Shortcut { sequence: "Ctrl+O"; context: Qt.ApplicationShortcut; onActivated: backend.pickAttachments() }
    Shortcut {
        sequence: "Ctrl+D"; context: Qt.ApplicationShortcut; enabled: backend.canDictate
        onActivated: composer.dictate()
    }
    Shortcut { sequence: "Ctrl+B"; context: Qt.ApplicationShortcut; onActivated: win.toggleSidebar() }
    Shortcut {
        sequence: "Esc"; context: Qt.ApplicationShortcut
        onActivated: {
            if (win.helpVisible) win.helpVisible = false
            else if (settings.opened) settings.close()
            else if (backend.busy) backend.stop()
            else if (sidebar.searching || win.sidebarPeek) { sidebar.clearSearch(); win.sidebarPeek = false; win.focusComposer() }
            else win.focusComposer()
        }
    }

    Connections {
        target: backend
        function onProblem(message) { toast.show(message) }
        function onCurrentChanged() { messages.followEnd = true }
    }

    // Right-to-left languages mirror the window; the Translator sets the
    // application's layout direction.
    Item {
        anchors.fill: parent
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true

        RowLayout {
            anchors.fill: parent
            spacing: 0

            ConversationSidebar {
                id: sidebar
                Layout.fillHeight: true
                Layout.preferredWidth: 272
                visible: win.sidebarVisible
                onChosen: { win.sidebarPeek = false; win.focusComposer() }
                onNewChatRequested: win.startNewChat()
                onSettingsRequested: settings.open()
            }

            Rectangle {
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                color: theme.selection
                visible: sidebar.visible
            }

            Item {
                id: chatArea
                Layout.fillWidth: true
                Layout.fillHeight: true

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0

                    ChatHeader {
                        Layout.fillWidth: true
                        onSettingsRequested: settings.open()
                        onSidebarToggled: win.toggleSidebar()
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        WelcomePane {
                            anchors.fill: parent
                            visible: backend.entries.count === 0
                            onPromptChosen: (text, sendNow) => {
                                if (sendNow) backend.send(text)
                                else composer.setText(text)
                                win.focusComposer()
                            }
                        }

                        MessageList {
                            id: messages
                            anchors.fill: parent
                            visible: backend.entries.count > 0
                        }
                    }

                    Composer {
                        id: composer
                        Layout.fillWidth: true
                    }
                }

                DropArea {
                    id: drop
                    anchors.fill: parent
                    keys: ["text/uri-list"]
                    onDropped: (event) => {
                        backend.attachUrls(event.urls)
                        event.acceptProposedAction()
                        win.focusComposer()
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 12
                    visible: drop.containsDrag
                    color: Qt.alpha(theme.accent, 0.08)
                    border.color: theme.accent
                    border.width: 2
                    radius: theme.radius
                    Text {
                        anchors.centerIn: parent
                        text: qsTr("Drop to attach")
                        color: theme.accent
                        font.pixelSize: 18
                        font.weight: Font.DemiBold
                    }
                }
            }
        }

        Toast { id: toast }
    }

    SettingsPanel { id: settings; objectName: "settings"; onClosed: win.focusComposer() }

    HelpOverlay {
        anchors.fill: parent
        visible: win.helpVisible
        onDismissed: { win.helpVisible = false; win.focusComposer() }
    }

    Component.onCompleted: focusComposer()
}
