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
    // "chat", or one of the Jarvis views in the rail (KitRail).
    property string view: "chat"
    // The chat list folds away in a narrow window; Ctrl+B and Ctrl+K bring it back.
    property bool sidebarOpen: true
    property bool sidebarPeek: false
    readonly property bool sidebarVisible: sidebarOpen && (width >= 760 || sidebarPeek)
    readonly property bool overlayOpen: helpVisible || settings.opened || reader.opened

    function focusComposer() { composer.focusInput() }
    function toggleSidebar() {
        if (sidebarVisible) { sidebarOpen = false; sidebarPeek = false }
        else { sidebarOpen = true; sidebarPeek = width < 760 }
    }
    function showView(name) {
        view = name
        if (name === "chat") focusComposer()
    }
    // A command or example from the rail's views, into the message box.
    function usePrompt(text) {
        view = "chat"
        composer.setText(text)
        focusComposer()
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
    // On the Agents tab's map and cards, "?" shows that view's keys instead.
    Shortcut {
        sequence: "?"; context: Qt.ApplicationShortcut
        onActivated: {
            if (win.view === "agents" && viewLoader.item && viewLoader.item.toggleKeys && viewLoader.item.toggleKeys()) return
            win.helpVisible = !win.helpVisible
        }
    }
    Shortcut { sequences: ["F1", "Ctrl+/"]; context: Qt.ApplicationShortcut; onActivated: win.helpVisible = !win.helpVisible }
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
            else if (reader.opened) reader.close()
            else if (settings.opened) settings.close()
            else if (win.view === "agents" && viewLoader.item && viewLoader.item.closeTop && viewLoader.item.closeTop()) {}
            else if (win.view !== "chat") win.showView("chat")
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
    Connections {
        target: kit
        function onProblem(message) { toast.show(message) }
        function onDone(message) { toast.show(message, true) }
    }
    Connections {
        target: connections
        function onProblem(message) { toast.show(message) }
        function onDone(message) { toast.show(message, true) }
    }
    // "jarvis-chat --view agents" while this window is open: come forward on that view.
    Connections {
        target: typeof viewRequests !== "undefined" ? viewRequests : null
        function onViewRequested(view) {
            win.showView(view)
            if (win.visibility === Window.Minimized || win.visibility === Window.Hidden) win.showNormal()
            win.raise()
            win.requestActivate()
        }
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

            KitRail {
                Layout.fillHeight: true
                Layout.preferredWidth: implicitWidth
                current: win.view
                onChosen: (view) => win.showView(view)
            }

            Rectangle {
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                color: theme.selection
            }

            ConversationSidebar {
                id: sidebar
                Layout.fillHeight: true
                Layout.preferredWidth: 272
                visible: win.sidebarVisible && win.view === "chat"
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

            Loader {
                id: viewLoader
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: win.view !== "chat"
                active: visible
                sourceComponent: win.view === "today" ? todayView
                               : win.view === "work" ? workView
                               : win.view === "agents" ? agentsView
                               : win.view === "night" ? nightView
                               : win.view === "usage" ? usageView
                               : win.view === "commands" ? commandsView
                               : win.view === "controls" ? controlsView
                               : win.view === "connections" ? connectionsView
                               : win.view === "guide" ? guideView
                               : null
            }

            Item {
                id: chatArea
                visible: win.view === "chat"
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
    ReaderPopup { id: reader; objectName: "reader" }

    Component { id: todayView; TodayView {} }
    Component { id: workView; WorkView {} }
    // The Agents tab remembers Map, Cards or List while the window is open.
    property string agentsMode: "map"
    Component {
        id: agentsView
        AgentsView {
            appTheme: theme
            mode: win.agentsMode
            onModeChanged: win.agentsMode = mode
            onReadRequested: (title, markdown) => reader.show(title, markdown)
        }
    }
    Component { id: nightView; NightView { onReadRequested: (title, markdown) => reader.show(title, markdown) } }
    Component { id: usageView; UsageView {} }
    Component { id: commandsView; CommandsView { onPromptChosen: (text) => win.usePrompt(text) } }
    Component { id: controlsView; ControlsView {} }
    Component { id: connectionsView; ConnectionsView {} }
    Component {
        id: guideView
        GuideView {
            onPromptChosen: (text) => win.usePrompt(text)
            onViewRequested: (view) => win.showView(view)
            onShortcutsRequested: win.helpVisible = true
        }
    }

    HelpOverlay {
        anchors.fill: parent
        visible: win.helpVisible
        onDismissed: { win.helpVisible = false; win.focusComposer() }
    }

    Component.onCompleted: {
        const asked = typeof viewRequests !== "undefined" ? viewRequests.initialView : ""
        if (asked) showView(asked)
        else focusComposer()
    }
}
