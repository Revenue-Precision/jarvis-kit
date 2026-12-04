import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "settings"

// What Jarvis is connected to, whether each one works, and a one-click way to
// connect or fix it (the services' own browser sign-ins). Below, MCP servers
// added by hand, for power users (claude mcp add / remove). On a Mac this is
// Settings › Connections; reached here (--view connections) the page shows that pane.
KitPage {
    icon: "plug"
    id: page
    title: qsTr("Connections")
    subtitle: qsTr("What Jarvis can reach, and whether it's working. Connecting happens in your browser, with each service's own sign-in.")
    canRefresh: true
    loading: connections.checking
    onRefreshRequested: isMac && macPane.item ? macPane.item.check() : page.check()
    Component.onCompleted: if (!isMac) page.check()

    property bool hubFormOpen: false
    property string removing: ""
    property double lastCheck: 0

    function check() {
        connections.folder = backend.currentFolder
        connections.refresh()
        backend.checkSignIn()
        lastCheck = Date.now()
    }
    function act(service, secondary) {
        if (service.id === "hub") { hubFormOpen = true; return }
        if (service.id === "discord" && secondary) { connections.turnOffDiscord(); return }
        connections.fix(service.id)
    }
    function stateColor(state) {
        return state === "ok" ? theme.good : state === "attention" ? theme.danger : theme.subtle
    }

    // Back from the browser: look again (at most every 10 seconds).
    Connections {
        target: Qt.application
        function onStateChanged() {
            if (Qt.application.state === Qt.ApplicationActive && page.visible && Date.now() - page.lastCheck > 10000)
                page.check()
        }
    }

    // A browser sign-in in progress (GitHub, Vercel).
    Card {
        visible: !isMac && connections.loginFor.length > 0
        ColumnLayout {
            Layout.fillWidth: true
            spacing: theme.sp(6)
            Text {
                Layout.fillWidth: true
                text: connections.loginFor === "github" ? qsTr("Finish signing in to GitHub in your browser.")
                                                        : qsTr("Finish signing in to Vercel in your browser.")
                color: theme.strong
                font.pixelSize: theme.textBase
                font.weight: Font.Medium
                wrapMode: Text.Wrap
            }
            Text {
                Layout.fillWidth: true
                visible: connections.loginCode.length > 0
                text: qsTr("If it asks for a code, enter this one:")
                color: theme.muted
                font.pixelSize: theme.textSm
                wrapMode: Text.Wrap
            }
            RowLayout {
                visible: connections.loginCode.length > 0
                spacing: theme.sp(8)
                Text {
                    text: connections.loginCode
                    color: theme.strong
                    font.pixelSize: theme.textXl
                    font.family: monoFont
                    font.weight: Font.DemiBold
                }
                ActionButton {
                    small: true
                    primary: false
                    icon: "copy"
                    text: qsTr("Copy")
                    onClicked: backend.copyText(connections.loginCode)
                }
            }
            Text {
                Layout.fillWidth: true
                visible: connections.loginUrl.length === 0
                text: qsTr("Starting…")
                color: theme.muted
                font.pixelSize: theme.textSm
            }
            Row {
                spacing: theme.sp(6)
                ActionButton {
                    visible: connections.loginUrl.length > 0
                    small: true
                    icon: "external"
                    text: qsTr("Open the sign-in page")
                    onClicked: connections.openLoginPage()
                }
                ActionButton {
                    small: true
                    primary: false
                    text: qsTr("Cancel")
                    onClicked: connections.cancelLogin()
                }
            }
        }
    }

    SectionTitle { visible: !isMac; text: qsTr("Accounts and services") }

    // Claude itself: everything else goes through it.
    Card {
        visible: !isMac
        RowLayout {
            Layout.fillWidth: true
            spacing: theme.sp(8)
            Rectangle {
                Layout.alignment: Qt.AlignTop
                Layout.topMargin: theme.sp(4)
                width: 8; height: 8; radius: 4
                color: !backend.claudeFound || backend.authState === "signedOut" ? theme.danger
                     : backend.authState === "checking" ? theme.subtle : theme.good
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text { text: "Claude"; color: theme.strong; font.pixelSize: theme.textBase; font.weight: Font.Medium }
                Text {
                    Layout.fillWidth: true
                    text: qsTr("Jarvis runs on your Claude account; the connectors below belong to it")
                    color: theme.muted
                    font.pixelSize: theme.textSm
                    wrapMode: Text.Wrap
                }
                Text {
                    Layout.fillWidth: true
                    text: !backend.claudeFound ? qsTr("Claude Code isn't installed (the chat's first screen installs it)")
                        : backend.authState === "signedOut" ? qsTr("Not signed in")
                        : backend.authState === "checking" ? qsTr("Checking…")
                        : backend.account.length > 0 ? qsTr("Signed in as %1").arg(backend.account) : qsTr("Signed in")
                    color: theme.foreground
                    font.pixelSize: theme.textSm
                    wrapMode: Text.Wrap
                }
            }
            ActionButton {
                visible: backend.claudeFound && backend.authState === "signedOut"
                small: true
                text: backend.signingIn ? qsTr("Signing in…") : qsTr("Sign in")
                enabled: !backend.signingIn
                onClicked: backend.signIn()
            }
        }
    }

    Repeater {
        model: connections.services
        delegate: Card {
            id: service
            visible: !isMac
            required property var modelData
            RowLayout {
                Layout.fillWidth: true
                spacing: theme.sp(8)
                Rectangle {
                    Layout.alignment: Qt.AlignTop
                    Layout.topMargin: theme.sp(4)
                    width: 8; height: 8; radius: 4
                    color: page.stateColor(service.modelData.state)
                    border.color: theme.muted
                    border.width: service.modelData.state === "off" || service.modelData.state === "missing" ? 1 : 0
                    opacity: service.modelData.state === "off" || service.modelData.state === "missing" ? 0.5 : 1
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: service.modelData.name
                        color: theme.strong
                        font.pixelSize: theme.textBase
                        font.weight: Font.Medium
                    }
                    Text {
                        Layout.fillWidth: true
                        text: service.modelData.what
                        color: theme.muted
                        font.pixelSize: theme.textSm
                        wrapMode: Text.Wrap
                    }
                    Text {
                        Layout.fillWidth: true
                        text: service.modelData.detail
                        color: service.modelData.state === "attention" ? theme.danger : theme.foreground
                        font.pixelSize: theme.textSm
                        wrapMode: Text.Wrap
                    }
                }
                ActionButton {
                    visible: !!service.modelData.secondary
                    small: true
                    primary: false
                    text: service.modelData.secondary || ""
                    enabled: !connections.working
                    onClicked: page.act(service.modelData, true)
                }
                ActionButton {
                    visible: !!service.modelData.action
                    small: true
                    icon: service.modelData.kind === "connector" ? "external" : ""
                    text: service.modelData.action || ""
                    enabled: !connections.working && connections.loginFor.length === 0
                    onClicked: page.act(service.modelData, false)
                }
            }
        }
    }

    // The Hub's address, token and the person's email. The token field never
    // shows a kept token; empty keeps it.
    Card {
        visible: !isMac && page.hubFormOpen
        ColumnLayout {
            Layout.fillWidth: true
            spacing: theme.sp(6)
            Text {
                Layout.fillWidth: true
                text: qsTr("Connect the Hub")
                color: theme.strong
                font.pixelSize: theme.textBase
                font.weight: Font.Medium
            }
            Text {
                Layout.fillWidth: true
                text: qsTr("Ask the Hub team for its MCP address and a token. The token is kept in ~/.config/jarvis/secrets.env (only you can read it) and in Claude Code's settings, and isn't shown again.")
                color: theme.muted
                font.pixelSize: theme.textSm
                wrapMode: Text.Wrap
            }
            Field {
                id: hubUrl
                Layout.fillWidth: true
                placeholderText: qsTr("Hub address, e.g. https://hub.example.com/api/mcp")
                text: connections.hubUrl
            }
            Field {
                id: hubToken
                Layout.fillWidth: true
                echoMode: TextInput.Password
                placeholderText: connections.hasHubToken ? qsTr("Token (leave empty to keep the current one)")
                                                         : qsTr("Token")
            }
            Field {
                id: hubEmail
                Layout.fillWidth: true
                placeholderText: qsTr("Your work email (how the Hub knows you)")
                text: connections.hubEmail
            }
            Row {
                spacing: theme.sp(6)
                ActionButton {
                    text: qsTr("Connect")
                    enabled: hubUrl.text.trim().length > 0 && !connections.working
                    onClicked: {
                        if (connections.connectHub(hubUrl.text, hubToken.text, hubEmail.text)) {
                            hubToken.text = ""
                            page.hubFormOpen = false
                        }
                    }
                }
                ActionButton {
                    primary: false
                    text: qsTr("Cancel")
                    onClicked: { hubToken.text = ""; page.hubFormOpen = false }
                }
            }
        }
    }

    SectionTitle { visible: !isMac; text: qsTr("Your MCP servers") }
    Text {
        visible: !isMac
        Layout.fillWidth: true
        text: qsTr("For power users: other tools Claude can use, added the way claude mcp add does. A web address, or the command that starts the server.")
        color: theme.muted
        font.pixelSize: theme.textSm
        wrapMode: Text.Wrap
    }
    Text {
        Layout.fillWidth: true
        visible: !isMac && connections.servers.length === 0
        text: connections.checking ? qsTr("Checking…") : qsTr("None added.")
        color: theme.muted
        font.pixelSize: theme.textMd
    }
    Repeater {
        model: connections.servers
        delegate: Card {
            id: server
            visible: !isMac
            required property var modelData
            RowLayout {
                Layout.fillWidth: true
                spacing: theme.sp(8)
                Rectangle {
                    Layout.alignment: Qt.AlignTop
                    Layout.topMargin: theme.sp(4)
                    width: 8; height: 8; radius: 4
                    color: server.modelData.status === "ok" ? theme.good : theme.danger
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        Layout.fillWidth: true
                        text: server.modelData.name
                        color: theme.strong
                        font.pixelSize: theme.textMd
                        font.family: monoFont
                        elide: Text.ElideRight
                    }
                    Text {
                        Layout.fillWidth: true
                        text: server.modelData.target
                        color: theme.muted
                        font.pixelSize: theme.textXs
                        font.family: monoFont
                        elide: Text.ElideMiddle
                    }
                    Text {
                        Layout.fillWidth: true
                        text: (server.modelData.status === "ok" ? qsTr("Connected")
                               : server.modelData.status === "auth" ? qsTr("Needs a sign-in: run /mcp in the terminal")
                               : qsTr("Can't connect"))
                              + " · " + (server.modelData.scope === "user" ? qsTr("every chat")
                                         : server.modelData.scope === "local" ? qsTr("this folder only")
                                         : server.modelData.scope === "project" ? qsTr("the folder's .mcp.json")
                                         : qsTr("from a plugin"))
                        color: server.modelData.status === "ok" ? theme.foreground : theme.danger
                        font.pixelSize: theme.textSm
                        wrapMode: Text.Wrap
                    }
                }
                ActionButton {
                    visible: (server.modelData.scope || "").length > 0
                    small: true
                    primary: page.removing === server.modelData.name
                    icon: "trash"
                    text: page.removing === server.modelData.name ? qsTr("Remove it?") : qsTr("Remove")
                    enabled: !connections.working
                    onClicked: {
                        if (page.removing === server.modelData.name) {
                            connections.removeServer(server.modelData.name, server.modelData.scope)
                            page.removing = ""
                        } else {
                            page.removing = server.modelData.name
                        }
                    }
                }
            }
        }
    }

    Card {
        visible: !isMac
        ColumnLayout {
            Layout.fillWidth: true
            spacing: theme.sp(6)
            Text { text: qsTr("Add a server"); color: theme.strong; font.pixelSize: theme.textBase; font.weight: Font.Medium }
            RowLayout {
                Layout.fillWidth: true
                spacing: theme.sp(6)
                Field {
                    id: serverName
                    Layout.preferredWidth: 180
                    placeholderText: qsTr("Name, e.g. docs")
                }
                Field {
                    id: serverTarget
                    Layout.fillWidth: true
                    placeholderText: qsTr("https://… or a command, e.g. npx -y some-mcp-server")
                    onAccepted: page.addServer()
                }
            }
            CheckBox {
                id: folderOnly
                text: qsTr("Only for chats in %1").arg(backend.displayFolder)
            }
            ActionButton {
                text: connections.working ? qsTr("Working…") : qsTr("Add")
                icon: "plus"
                enabled: serverName.text.trim().length > 0 && serverTarget.text.trim().length > 0 && !connections.working
                onClicked: page.addServer()
            }
        }
    }
    // Mac: Settings › Connections
    Loader {
        id: macPane
        active: isMac
        visible: isMac
        Layout.fillWidth: true
        Layout.maximumWidth: 560
        sourceComponent: ConnectionsPane {}
    }
    function addServer() {
        connections.folder = backend.currentFolder
        if (connections.addServer(serverName.text, serverTarget.text, folderOnly.checked)) {
            serverName.text = ""
            serverTarget.text = ""
        }
    }
}
