import QtQuick
import ".."
import "../mac"
import "../chat"
import "../Brands.js" as Brands

// Settings › Connections (SPEC 4.10, the `settings-connections` picture): what
// Jarvis can reach and whether it works, in three groups. Each service has its
// own mark on a tile (a letter when it has none), a name, one line of what it's
// for, and either a green "Connected" or one action (Sign In…). A service that
// isn't connected has its mark faded. The same backend as ConnectionsView, which Linux keeps.
Column {
    id: pane
    spacing: 18
    width: parent ? parent.width : Mac.size.settingsForm

    property bool hubFormOpen: false
    property bool addFormOpen: false
    property string removing: ""
    property double lastCheck: 0

    readonly property var accounts: connections.services.filter(s => s.kind !== "connector")
    readonly property var connectors: connections.services.filter(s => s.kind === "connector")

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
    // The services' own words (from C++), in Mac title case. Connecting is
    // always "Sign In…" on a Mac (SPEC 4.10: one action word).
    function macLabel(action) {
        if (action === qsTranslate("Connections", "Sign in")
                || action === qsTranslate("Connections", "Connect")
                || action === qsTranslate("Connections", "Connect…")) return qsTr("Sign In…")
        if (action === qsTranslate("Connections", "Open connectors")) return qsTr("Open Connectors…")
        if (action === qsTranslate("Connections", "Turn on")) return qsTr("Turn On")
        if (action === qsTranslate("Connections", "Turn off")) return qsTr("Turn Off")
        return action
    }
    function addServer() {
        connections.folder = backend.currentFolder
        if (connections.addServer(serverName.text, serverTarget.text, folderOnly.checked)) {
            serverName.text = ""
            serverTarget.text = ""
            addFormOpen = false
        }
    }

    Component.onCompleted: check()
    // Back from the browser: look again (at most every 10 seconds).
    Connections {
        target: Qt.application
        function onStateChanged() {
            if (Qt.application.state === Qt.ApplicationActive && pane.visible && Date.now() - pane.lastCheck > 10000)
                pane.check()
        }
    }

    // A browser sign-in in progress (GitHub, Vercel).
    SettingsGroup {
        visible: connections.loginFor.length > 0
        title: qsTr("Signing in")
        SettingsRow {
            brand: connections.loginFor
            title: connections.loginFor === "github" ? qsTr("Finish signing in to GitHub in your browser.")
                                                     : qsTr("Finish signing in to Vercel in your browser.")
            description: connections.loginCode.length > 0 ? qsTr("If it asks for a code, enter this one:")
                       : connections.loginUrl.length === 0 ? qsTr("Starting…") : ""
            extra: Row {
                visible: connections.loginCode.length > 0
                spacing: 8
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: connections.loginCode
                    color: theme.text
                    font.family: Mac.font.code.family
                    font.pixelSize: 20
                    font.weight: Font.DemiBold
                }
                MacIconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    small: true
                    icon: "copy"
                    toolTip: qsTr("Copy")
                    onClicked: backend.copyText(connections.loginCode)
                }
            }
            MacButton {
                anchors.verticalCenter: parent.verticalCenter
                size: "small"
                text: qsTr("Cancel")
                onClicked: connections.cancelLogin()
            }
            MacButton {
                anchors.verticalCenter: parent.verticalCenter
                visible: connections.loginUrl.length > 0
                kind: "primary"
                size: "small"
                text: qsTr("Open Sign-In Page")
                onClicked: connections.openLoginPage()
            }
        }
    }

    component ServiceRow: SettingsRow {
        id: row
        required property var service
        objectName: "service-" + service.id
        brand: service.id
        brandLabel: service.name
        brandDimmed: service.state === "off" || service.state === "missing"
        title: service.name
        // one line of what it's for; what's wrong only when there's no action to fix it
        description: service.what
        extra: Text {
            visible: !row.service.action && row.service.state !== "ok" && row.service.state !== "checking" && !!row.service.detail
            width: parent ? parent.width : 300
            text: row.service.detail || ""
            color: row.service.state === "attention" ? theme.dangerText : theme.text2
            font: Mac.font.callout
            wrapMode: Text.Wrap
        }
        SettingsStatus {
            anchors.verticalCenter: parent.verticalCenter
            visible: row.service.state === "ok" || row.service.state === "checking" || !row.service.action
            status: row.service.state === "ok" ? "done" : row.service.state === "checking" ? "busy"
                  : row.service.state === "attention" ? "failed" : "off"
            text: row.service.state === "ok" ? qsTr("Connected") : row.service.state === "checking" ? qsTr("Checking…")
                : row.service.state === "missing" ? qsTr("Not installed") : row.service.state === "attention" ? qsTr("Needs you") : qsTr("Off")
        }
        // a second, lesser action (the Hub's Change…): quiet text after the status
        ChatQuietButton {
            anchors.verticalCenter: parent.verticalCenter
            visible: !!row.service.secondary
            text: pane.macLabel(row.service.secondary || "")
            font: Mac.font.callout
            enabled: !connections.working
            onClicked: pane.act(row.service, true)
        }
        MacButton {
            anchors.verticalCenter: parent.verticalCenter
            visible: !!row.service.action && row.service.state !== "checking"
            size: "small"
            text: pane.macLabel(row.service.action || "")
            enabled: !connections.working && connections.loginFor.length === 0
            onClicked: pane.act(row.service, false)
        }
    }

    SettingsGroup {
        objectName: "accountsGroup"
        title: qsTr("Accounts and services")
        // Claude itself: everything else goes through it.
        SettingsRow {
            objectName: "service-claude"
            brand: "claude"
            brandDimmed: !backend.claudeFound || backend.authState === "signedOut"
            title: "Claude"
            description: !backend.claudeFound ? qsTr("Claude Code isn't installed. The chat's first screen installs it.")
                       : backend.authState === "signedOut" ? qsTr("Jarvis runs on your Claude account. Not signed in.")
                       : backend.account.length > 0 ? qsTr("Signed in as %1").arg(backend.account)
                       : qsTr("Jarvis runs on your Claude account")
            SettingsStatus {
                anchors.verticalCenter: parent.verticalCenter
                visible: !(backend.claudeFound && backend.authState === "signedOut")
                status: !backend.claudeFound ? "failed" : backend.authState === "checking" ? "busy" : "done"
                text: !backend.claudeFound ? qsTr("Not installed") : backend.authState === "checking" ? qsTr("Checking…") : qsTr("Connected")
            }
            MacButton {
                anchors.verticalCenter: parent.verticalCenter
                visible: backend.claudeFound && backend.authState === "signedOut"
                enabled: !backend.signingIn
                size: "small"
                text: backend.signingIn ? qsTr("Signing In…") : qsTr("Sign In…")
                onClicked: backend.signIn()
            }
        }
        Repeater {
            model: pane.accounts
            delegate: ServiceRow { required property var modelData; service: modelData }
        }
    }
    // Check every connection again now (it also checks when the pane opens).
    Item {
        width: parent.width
        height: checkAgain.height
        MacButton {
            id: checkAgain
            objectName: "checkConnectionsAgain"
            anchors.right: parent.right
            icon: "retry"
            text: connections.checking ? qsTr("Checking…") : qsTr("Check Again")
            enabled: !connections.checking
            onClicked: pane.check()
        }
    }

    // The Hub's address, token and the person's email. The token field never
    // shows a kept token; empty keeps it.
    SettingsGroup {
        visible: pane.hubFormOpen
        title: qsTr("Connect the Hub")
        footnote: qsTr("Ask the Hub team for its MCP address and a token. The token is kept in ~/.config/jarvis/secrets.env (only you can read it) and in Claude Code's settings, and isn't shown again.")
        SettingsRow {
            title: qsTr("Address")
            MacTextField {
                id: hubUrl
                anchors.verticalCenter: parent.verticalCenter
                width: 320
                placeholderText: qsTr("e.g. https://hub.example.com/api/mcp")
                text: connections.hubUrl
            }
        }
        SettingsRow {
            title: qsTr("Token")
            MacTextField {
                id: hubToken
                anchors.verticalCenter: parent.verticalCenter
                width: 320
                echoMode: TextInput.Password
                placeholderText: connections.hasHubToken ? qsTr("Leave empty to keep the current one") : qsTr("Token")
            }
        }
        SettingsRow {
            title: qsTr("Your work email")
            description: qsTr("How the Hub knows you")
            MacTextField {
                id: hubEmail
                anchors.verticalCenter: parent.verticalCenter
                width: 320
                text: connections.hubEmail
            }
        }
        SettingsRow {
            MacButton {
                anchors.verticalCenter: parent.verticalCenter
                size: "small"
                text: qsTr("Cancel")
                onClicked: { hubToken.text = ""; pane.hubFormOpen = false }
            }
            MacButton {
                anchors.verticalCenter: parent.verticalCenter
                size: "small"
                kind: "primary"
                text: qsTr("Connect")
                enabled: hubUrl.text.trim().length > 0 && !connections.working
                onClicked: {
                    if (connections.connectHub(hubUrl.text, hubToken.text, hubEmail.text)) {
                        hubToken.text = ""
                        pane.hubFormOpen = false
                    }
                }
            }
        }
    }

    SettingsGroup {
        visible: pane.connectors.length > 0
        title: qsTr("From your Claude account")
        footnote: qsTr("Connected on claude.ai, in Settings › Connectors.")
        Repeater {
            model: pane.connectors
            delegate: ServiceRow { required property var modelData; service: modelData }
        }
    }

    SettingsGroup {
        title: qsTr("Your MCP servers")
        SettingsRow {
            visible: connections.servers.length === 0
            title: connections.checking ? qsTr("Checking…") : qsTr("None added")
            titleColor: theme.text2
            description: qsTr("For power users: other tools Claude can use, added the way claude mcp add does.")
        }
        Repeater {
            model: connections.servers
            delegate: SettingsRow {
                id: server
                required property var modelData
                readonly property bool confirming: pane.removing === modelData.name
                // its mark, by its name or by what it runs (npx -y @notionhq/notion-mcp-server,
                // https://mcp.linear.app/mcp); a letter of its own when it is nobody's
                objectName: "server-" + modelData.name
                brand: Brands.server(modelData.name, modelData.target)
                brandLabel: modelData.name
                brandByLabel: false
                brandDimmed: modelData.status !== "ok"
                singleLine: true
                title: modelData.name
                description: modelData.target + " · " + (modelData.scope === "user" ? qsTr("every chat")
                             : modelData.scope === "local" ? qsTr("this folder only")
                             : modelData.scope === "project" ? qsTr("the folder's .mcp.json")
                             : qsTr("from a plugin"))
                SettingsStatus {
                    anchors.verticalCenter: parent.verticalCenter
                    // on hover, Remove takes the status's place
                    visible: !server.confirming && !(server.hovered && (server.modelData.scope || "").length > 0)
                    status: server.modelData.status === "ok" ? "done" : server.modelData.status === "auth" ? "needs" : "failed"
                    text: server.modelData.status === "ok" ? qsTr("Connected")
                        : server.modelData.status === "auth" ? qsTr("Sign in with /mcp in the terminal")
                        : qsTr("Can't connect")
                }
                MacIconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: (server.modelData.scope || "").length > 0 && !server.confirming && server.hovered
                    small: true
                    icon: "trash"
                    toolTip: qsTr("Remove")
                    enabled: !connections.working
                    onClicked: pane.removing = server.modelData.name
                }
                MacButton {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: server.confirming
                    size: "small"
                    text: qsTr("Cancel")
                    onClicked: pane.removing = ""
                }
                MacButton {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: server.confirming
                    size: "small"
                    kind: "danger"
                    text: qsTr("Remove")
                    enabled: !connections.working
                    onClicked: {
                        connections.removeServer(server.modelData.name, server.modelData.scope)
                        pane.removing = ""
                    }
                }
            }
        }
    }

    // Add Server…: a small form in place, then the button at the bottom right.
    SettingsGroup {
        visible: pane.addFormOpen
        title: qsTr("Add a server")
        footnote: qsTr("A web address, or the command that starts the server.")
        SettingsRow {
            title: qsTr("Name")
            MacTextField {
                id: serverName
                anchors.verticalCenter: parent.verticalCenter
                width: 320
                placeholderText: qsTr("e.g. docs")
            }
        }
        SettingsRow {
            title: qsTr("Address or command")
            MacTextField {
                id: serverTarget
                anchors.verticalCenter: parent.verticalCenter
                width: 320
                placeholderText: qsTr("https://… or npx -y some-mcp-server")
                onAccepted: pane.addServer()
            }
        }
        SettingsSwitchRow {
            id: folderOnlyRow
            property bool checked: false
            title: qsTr("Only for chats in %1").arg(backend.displayFolder)
            value: checked
            onToggled: (on) => checked = on
        }
        SettingsRow {
            MacButton {
                anchors.verticalCenter: parent.verticalCenter
                size: "small"
                text: qsTr("Cancel")
                onClicked: pane.addFormOpen = false
            }
            MacButton {
                anchors.verticalCenter: parent.verticalCenter
                size: "small"
                kind: "primary"
                text: connections.working ? qsTr("Working…") : qsTr("Add")
                enabled: serverName.text.trim().length > 0 && serverTarget.text.trim().length > 0 && !connections.working
                onClicked: pane.addServer()
            }
        }
    }
    QtObject { id: folderOnly; readonly property bool checked: folderOnlyRow.checked }

    Item {
        width: parent.width
        height: addButton.height
        visible: !pane.addFormOpen
        MacButton {
            id: addButton
            anchors.right: parent.right
            icon: "plus"
            text: qsTr("Add Server…")
            onClicked: { pane.addFormOpen = true; serverName.forceActiveFocus() }
        }
    }
}
