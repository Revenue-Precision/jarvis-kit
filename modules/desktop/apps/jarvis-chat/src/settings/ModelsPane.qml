import QtQuick
import ".."
import "../mac"

// Settings › Models: the other models Jarvis can hand work to, and a way to
// connect each without a terminal. Four groups: the switch that lets Jarvis
// choose (with Claude under it), the command-line tools you are signed in to
// (ChatGPT through codex, Gemini), a model on this computer (Ollama, LM Studio,
// and whether a chat can be put on it), and services paid per use with an API
// key (Grok, OpenAI, ...). A tool that isn't connected has its mark faded and
// one action; a connected model has its state and, behind its chevron, what it
// takes ahead of Claude, its key, Test and Disconnect.
// Everything is the kit's jarvis-models (`models`, models.h): this pane only
// shows what it says and asks it for changes. An API key goes from its field
// straight to that program and is never shown again.
Column {
    id: pane
    spacing: 18
    width: parent ? parent.width : Mac.size.settingsForm

    property string connecting: ""       // the service whose key form is open
    property string editing: ""          // the model whose options are open
    property string removing: ""         // the model asked about before it is disconnected
    property bool reloadChats: false     // the chat's model menu reads the list again after a change here
    property double lastCheck: 0

    // How each tool is shown: its name, its mark (BrandTile) and a line of what it is.
    readonly property var faces: ({
        codex: { name: "ChatGPT", brand: "openai", what: qsTr("Through the Codex command line, on your ChatGPT plan"), needs: "codex" },
        // Two different Google tools: the Gemini CLI (`gemini`) and Antigravity (`agy`). Both run Gemini.
        gemini: { name: qsTr("Gemini CLI"), brand: "gemini", what: qsTr("Google's gemini command line, on your Google account. Not the same tool as Antigravity (agy)."), needs: "gemini" },
        agy: { name: qsTr("Antigravity (agy)"), brand: "antigravity", what: qsTr("Gemini models through the agy command line, on your Antigravity plan"), needs: "agy" },
        ollama: { name: "Ollama", brand: "ollama", what: qsTr("Open the Ollama app, or run ollama serve in Terminal") },
        lmstudio: { name: "LM Studio", brand: "lmstudio", what: qsTr("Open LM Studio and start its server (Developer › Start Server)") },
        openai: { name: "OpenAI", brand: "openai" },
        google: { name: "Google Gemini API", brand: "gemini" },
        mistral: { name: "Mistral", brand: "mistral" },
        groq: { name: "Groq", brand: "groq" },
        deepseek: { name: "DeepSeek", brand: "deepseek" },
        openrouter: { name: "OpenRouter", brand: "openrouter" },
        xai: { name: "Grok (xAI)", brand: "grok" },
    })
    function face(tool) { return faces[tool] || { name: tool, brand: tool } }
    function toolOf(id) { return models.tools.find(t => t.tool === id) || null }

    // The tools of each group, by id. A list here changes only when the tools themselves do,
    // so a look that finds nothing new never rebuilds a row (or a form someone is typing in).
    property var planIds: []
    property var hereIds: []
    property var keyIds: []
    property var otherNames: []
    property var localNames: []
    function keep(name, list) { if (JSON.stringify(pane[name]) !== JSON.stringify(list)) pane[name] = list }
    function sync() {
        const ids = (group) => models.tools.filter(t => t.group === group).map(t => t.tool)
        keep("planIds", ids("plan"))
        keep("hereIds", ids("here"))
        // with a key: what is connected first, then what has its key on this computer already
        const rank = (t) => t.models.length > 0 ? 0 : t.found ? 1 : 2
        keep("keyIds", models.tools.filter(t => t.group === "key").map((t, i) => ({ id: t.tool, at: rank(t) * 100 + i }))
                             .sort((a, b) => a.at - b.at).map(e => e.id))
        const other = toolOf("api")
        keep("otherNames", other ? other.models.map(m => m.name) : [])
        keep("localNames", models.local.map(m => m.name))
        if (connecting.length > 0 && toolOf(connecting) && toolOf(connecting).models.length > 0) {
            // its key form did its job: on to what the model takes
            editing = toolOf(connecting).models[0].name
            models.forgetOffer(connecting)
            connecting = ""
        }
        if (reloadChats && !models.working && !models.checking) {
            reloadChats = false
            backend.reloadModels()
        }
    }
    readonly property bool anyConnected: models.tools.some(t => t.models.length > 0)

    // ---- words ----
    readonly property var kinds: [
        { id: "chat", label: qsTr("Questions") }, { id: "summarise", label: qsTr("Summaries") },
        { id: "write", label: qsTr("Writing") }, { id: "code", label: qsTr("Code") },
        { id: "research", label: qsTr("Research") }, { id: "ops", label: qsTr("Chores") },
    ]
    readonly property var tiers: ["simple", "standard", "complex"]
    readonly property var tierNames: [qsTr("Simple"), qsTr("Standard"), qsTr("Complex")]
    function typesOf(m) {
        if (!m || !m.takes) return []
        return m.takes.types.indexOf("*") >= 0 ? kinds.map(k => k.id) : m.takes.types
    }
    function tierOf(m) {
        const t = m && m.takes ? m.takes.tiers : []
        return t.indexOf("complex") >= 0 ? 2 : t.indexOf("standard") >= 0 ? 1 : 0
    }
    function takesWords(m) {
        const types = typesOf(m)
        if (types.length === 0) return qsTr("Given nothing by itself")
        const what = types.length === kinds.length ? qsTr("anything")
                   : kinds.filter(k => types.indexOf(k.id) >= 0).map(k => k.label.toLowerCase()).join(", ")
        return qsTr("Takes %1, up to %2").arg(what).arg(tierNames[tierOf(m)].toLowerCase())
    }
    function costWords(m) {
        return m.here ? qsTr("on this computer") : m.cost === "metered" ? qsTr("paid per use") : qsTr("on a plan you already pay")
    }
    // ready, off, key (it has no API key yet) or down
    function stateOf(m) { return m.available ? "ready" : !m.enabled ? "off" : m.key === "" ? "key" : "down" }
    function serverName(url) { return (url || "").indexOf(":1234") >= 0 ? "LM Studio" : "Ollama" }
    function sameModel(a, b) { return a === b || a === b + ":latest" || a.split(":")[0] === b }

    // ---- actions ----
    function check() {
        models.refresh()
        lastCheck = Date.now()
    }
    function connect(tool, pick) {
        if (tool.group === "key") {
            removing = ""
            connecting = tool.tool
            return
        }
        const has = tool.has || []
        models.connectTool(tool.tool, tool.group === "here" && has.length > 1 ? has[pick] : "", "")
    }
    function toggleKind(m, kind) {
        const types = typesOf(m).slice()
        const at = types.indexOf(kind)
        if (at >= 0) types.splice(at, 1)
        else types.push(kind)
        models.give(m.name, types, tiers[tierOf(m)])
    }
    // Switching the chat's local model on: the server that answers, and a model it has.
    function switchLocal(m, on) {
        let model = "", url = ""
        if (on) {
            const servers = models.tools.filter(t => t.group === "here" && t.found)
            const own = servers.find(t => t.url === m.url + "/v1")
            const server = own || (servers.length === 1 ? servers[0] : null)
            if (server) {
                if (!own) url = server.url.replace(/\/v1$/, "")
                const has = server.has || []
                if (has.length > 0 && !has.some(h => sameModel(h, m.model))) model = has[0]
            }
        }
        reloadChats = true
        models.setLocal(m.name, on, model, url)
    }

    Component.onCompleted: { sync(); check() }
    Connections {
        target: models
        function onChanged() { pane.sync() }
    }
    // Back from another app (Ollama was started, a tool was installed): look again, at most every 10 seconds.
    Connections {
        target: Qt.application
        function onStateChanged() {
            if (Qt.application.state === Qt.ApplicationActive && pane.visible && Date.now() - pane.lastCheck > 10000)
                pane.check()
        }
    }

    // A kind of task a model takes, on or off.
    component Chip: Rectangle {
        id: chip
        property string text
        property bool on: false
        signal toggled()
        height: 22
        width: chipLabel.implicitWidth + 18
        radius: 11
        color: on ? theme.accent : chipHover.hovered ? theme.fillHover : theme.fillSubtle
        border.width: on ? 0 : 1
        border.color: theme.border
        opacity: enabled ? 1 : 0.5
        Accessible.role: Accessible.CheckBox
        Accessible.name: text
        Accessible.checked: on
        Accessible.onPressAction: toggled()
        Text {
            id: chipLabel
            anchors.centerIn: parent
            text: chip.text
            color: chip.on ? theme.onAccent : theme.text
            font: Mac.font.callout
        }
        HoverHandler { id: chipHover }
        TapHandler { onTapped: chip.toggled() }
    }

    // One connected model: its state, and behind the chevron what it takes, its key, Test and Disconnect.
    component ModelBlock: Column {
        id: mb
        property var tool                 // the tool it came from
        property string name
        property real above: 0            // what is over this block in its group (a hairline when there is something)
        readonly property var model: tool ? (tool.models.find(m => m.name === name) || null) : null
        readonly property var face: pane.face(tool ? tool.tool : "")
        readonly property bool open: pane.editing === name
        readonly property string condition: model ? pane.stateOf(model) : "off"
        readonly property bool testing: models.busy === "test:" + name
        readonly property var tested: models.tests[name] || null
        width: parent ? parent.width : Mac.size.settingsForm
        visible: model !== null

        SettingsRow {
            objectName: "model-" + mb.name
            hairline: mb.y + mb.above > 0
            brand: mb.face.brand
            brandLabel: mb.model ? mb.model.label : mb.name
            brandByLabel: mb.tool && mb.tool.tool === "api"
            brandDimmed: mb.condition !== "ready"
            title: !mb.model ? "" : mb.tool.group === "plan" || mb.tool.tool === "api" ? mb.model.label : mb.face.name
            description: !mb.model ? "" : (mb.tool.group === "plan" || mb.tool.tool === "api" ? "" : mb.model.model + " · ")
                         + pane.takesWords(mb.model) + " · " + pane.costWords(mb.model)
            extra: Column {
                width: parent ? parent.width : 300
                Text {
                    objectName: "why-" + mb.name
                    visible: mb.condition === "down" && !!mb.model && !!mb.model.why
                    width: parent.width
                    text: mb.model ? (mb.model.why || "") : ""
                    color: theme.warningText
                    font: Mac.font.callout
                    wrapMode: Text.Wrap
                    textFormat: Text.PlainText
                }
                Text {
                    objectName: "tested-" + mb.name
                    visible: mb.tested !== null && !mb.testing
                    width: parent.width
                    text: !mb.tested ? "" : mb.tested.ok ? qsTr("It answered.") : qsTr("It didn't answer: %1").arg(mb.tested.detail)
                    color: mb.tested && mb.tested.ok ? theme.successText : theme.dangerText
                    font: Mac.font.callout
                    wrapMode: Text.Wrap
                    textFormat: Text.PlainText
                }
            }
            SettingsStatus {
                objectName: "state-" + mb.name
                anchors.verticalCenter: parent.verticalCenter
                status: mb.testing ? "busy" : mb.condition === "ready" ? "done" : mb.condition === "off" ? "off"
                      : mb.condition === "key" ? "needs" : "failed"
                text: mb.testing ? qsTr("Testing…") : mb.condition === "ready" ? qsTr("Ready") : mb.condition === "off" ? qsTr("Off")
                    : mb.condition === "key" ? qsTr("Needs a key") : qsTr("Not answering")
            }
            MacIconButton {
                objectName: "options-" + mb.name
                anchors.verticalCenter: parent.verticalCenter
                small: true
                icon: mb.open ? "chevD" : "chevR"
                toolTip: mb.open ? qsTr("Hide Options") : qsTr("Options")
                onClicked: { pane.removing = ""; pane.editing = mb.open ? "" : mb.name }
            }
        }
        SettingsRow {
            objectName: "takes-" + mb.name
            visible: mb.open
            title: qsTr("Give it")
            description: qsTr("What it takes ahead of Claude, when a task needs nothing but an answer.")
            extra: Flow {
                width: parent ? parent.width : 300
                topPadding: 4
                spacing: 6
                Repeater {
                    model: pane.kinds
                    Chip {
                        required property var modelData
                        objectName: "kind-" + mb.name + "-" + modelData.id
                        text: modelData.label
                        on: pane.typesOf(mb.model).indexOf(modelData.id) >= 0
                        enabled: !models.working
                        onToggled: pane.toggleKind(mb.model, modelData.id)
                    }
                }
            }
        }
        SettingsRow {
            visible: mb.open && pane.typesOf(mb.model).length > 0
            title: qsTr("Up to")
            description: qsTr("How hard a task it may be given.")
            MacSegmentedControl {
                objectName: "upTo-" + mb.name
                anchors.verticalCenter: parent.verticalCenter
                enabled: !models.working
                model: pane.tierNames
                currentIndex: pane.tierOf(mb.model)
                onActivated: (i) => models.give(mb.name, pane.typesOf(mb.model), pane.tiers[i])
            }
        }
        SettingsRow {
            visible: mb.open && !!mb.model && mb.model.key !== undefined
            title: qsTr("API key")
            description: !mb.model ? "" : mb.model.key === "file" ? qsTr("One is kept. A new one replaces it.")
                       : mb.model.key === "env" ? qsTr("Taken from %1 on this computer.").arg(mb.tool.key_env || "")
                       : qsTr("None yet.")
            MacTextField {
                id: newKey
                objectName: "newKey-" + mb.name
                anchors.verticalCenter: parent.verticalCenter
                width: 220
                echoMode: TextInput.Password
                placeholderText: qsTr("Paste a key")
                onAccepted: saveKey.clicked()
            }
            MacButton {
                id: saveKey
                objectName: "saveKey-" + mb.name
                anchors.verticalCenter: parent.verticalCenter
                size: "small"
                text: qsTr("Save")
                enabled: newKey.text.trim().length > 0 && !models.working
                onClicked: if (models.saveKey(mb.name, newKey.text)) newKey.clear()
            }
        }
        SettingsRow {
            visible: mb.open
            MacButton {
                objectName: "test-" + mb.name
                anchors.verticalCenter: parent.verticalCenter
                visible: pane.removing !== mb.name
                size: "small"
                text: mb.testing ? qsTr("Testing…") : qsTr("Test")
                toolTip: qsTr("One small real call: does it answer?")
                enabled: !models.working
                onClicked: models.test(mb.name)
            }
            MacButton {
                objectName: "disconnect-" + mb.name
                anchors.verticalCenter: parent.verticalCenter
                visible: pane.removing !== mb.name
                size: "small"
                text: qsTr("Disconnect…")
                enabled: !models.working
                onClicked: pane.removing = mb.name
            }
            MacButton {
                anchors.verticalCenter: parent.verticalCenter
                visible: pane.removing === mb.name
                size: "small"
                text: qsTr("Cancel")
                onClicked: pane.removing = ""
            }
            MacButton {
                objectName: "confirmDisconnect-" + mb.name
                anchors.verticalCenter: parent.verticalCenter
                visible: pane.removing === mb.name
                size: "small"
                kind: "danger"
                text: qsTr("Disconnect")
                enabled: !models.working
                onClicked: {
                    pane.removing = ""
                    pane.editing = ""
                    models.remove(mb.name)
                }
            }
        }
    }

    // One tool: the offer to connect it, its key form (a service paid per use), or its models once connected.
    component ToolBlock: Column {
        id: block
        property string toolId
        readonly property var tool: pane.toolOf(toolId) || ({ tool: toolId, group: "", found: false, models: [], has: [] })
        readonly property var face: pane.face(toolId)
        readonly property bool connected: tool.models.length > 0
        // Signed in, though not handed tasks yet: agy answers `agy usage` (the same check as Usage),
        // and its models are already in each chat's model menu.
        readonly property bool signedIn: toolId === "agy" && typeof agyUsage !== "undefined" && agyUsage.state === "ok"
        readonly property bool byKey: tool.group === "key"
        readonly property var has: tool.has || []
        property int pick: 0
        // its models' names; a list that changes only when they do (see pane.keep)
        property var names: []
        onToolChanged: {
            const now = tool.models.map(m => m.name)
            if (JSON.stringify(now) !== JSON.stringify(names)) names = now
        }
        width: parent ? parent.width : Mac.size.settingsForm

        SettingsRow {
            objectName: "tool-" + block.toolId
            visible: !block.connected
            hairline: block.y > 0
            brand: block.face.brand
            brandLabel: block.face.name
            brandByLabel: false
            brandDimmed: !block.signedIn
            title: block.face.name
            description: block.byKey ? (block.tool.found ? qsTr("%1 is set on this computer").arg(block.tool.key_env || "")
                                                         : qsTr("With an API key from your account there"))
                       : block.tool.group === "here"
                             ? (!block.tool.found ? block.face.what
                                : block.has.length === 0 ? qsTr("Running, but with no model yet. Get one first (for example: ollama pull gemma3:4b).")
                                : block.has.length === 1 ? qsTr("Running, with %1").arg(block.has[0]) : qsTr("Running. Which of its models?"))
                       : block.signedIn ? qsTr("Signed in. Its Gemini models are in each chat's model menu and its limits are in Usage. Use for Tasks also lets Jarvis hand it background work.")
                       : block.tool.found ? block.face.what
                       : qsTr("Needs the %1 command line, installed and signed in").arg(block.face.needs || block.toolId)
            SettingsStatus {
                objectName: "missing-" + block.toolId
                anchors.verticalCenter: parent.verticalCenter
                visible: !block.byKey && !block.tool.found
                status: "off"
                text: block.tool.group === "here" ? qsTr("Not running") : qsTr("Not installed")
            }
            SettingsStatus {
                objectName: "signedIn-" + block.toolId
                anchors.verticalCenter: parent.verticalCenter
                visible: block.signedIn
                status: "done"
                text: qsTr("Connected")
            }
            MacPopUpButton {
                objectName: "pick-" + block.toolId
                anchors.verticalCenter: parent.verticalCenter
                visible: block.tool.group === "here" && block.tool.found && block.has.length > 1
                model: block.has
                currentIndex: Math.min(block.pick, Math.max(0, block.has.length - 1))
                onActivated: (i) => block.pick = i
            }
            MacButton {
                objectName: "connect-" + block.toolId
                anchors.verticalCenter: parent.verticalCenter
                visible: block.byKey ? pane.connecting !== block.toolId
                                     : block.tool.found && (block.tool.group !== "here" || block.has.length > 0)
                size: "small"
                text: block.byKey ? qsTr("Connect…") : models.busy === "connect:" + block.toolId ? qsTr("Connecting…")
                    : block.signedIn ? qsTr("Use for Tasks") : qsTr("Connect")
                enabled: !models.working
                onClicked: pane.connect(block.tool, block.pick)
            }
        }
        // The key, then which of the service's models (asked of the service with that key, or typed).
        Loader {
            width: block.width
            active: block.byKey && !block.connected && pane.connecting === block.toolId
            sourceComponent: Column {
                id: form
                readonly property var offer: models.offers[block.toolId] || null
                readonly property bool offered: offer !== null && offer.ok && offer.models.length > 0
                readonly property bool looking: models.busy === "lookup:" + block.toolId
                property int picked: 0
                readonly property string chosen: offered ? offer.models[Math.min(picked, offer.models.length - 1)] : typed.text.trim()
                readonly property bool hasKey: keyField.text.trim().length > 0 || block.tool.found
                width: block.width
                Component.onCompleted: keyField.forceActiveFocus()
                function lookUp() { if (hasKey && !models.working) models.lookUp(block.toolId, keyField.text) }

                SettingsRow {
                    title: qsTr("API key")
                    description: block.tool.found ? qsTr("Leave it empty to use %1.").arg(block.tool.key_env || "")
                                                  : qsTr("Kept in a file only you can read, and never shown again.")
                    MacTextField {
                        id: keyField
                        objectName: "key-" + block.toolId
                        anchors.verticalCenter: parent.verticalCenter
                        width: 280
                        echoMode: TextInput.Password
                        placeholderText: qsTr("Paste the key")
                        onAccepted: form.lookUp()
                    }
                }
                SettingsRow {
                    objectName: "offer-" + block.toolId
                    title: qsTr("Model")
                    description: form.looking ? qsTr("Asking which models it has…")
                               : form.offered ? ""
                               : form.offer === null ? qsTr("Find the models your key can use, or type one's name.")
                               : form.offer.reason === "key"
                                     ? (form.offer.key_for ? qsTr("That key is for %1. This service needs a key of its own: they start with %2 and come from %3.")
                                                                 .arg(form.offer.key_for).arg(form.offer.key_starts || "").arg(form.offer.key_from || "")
                                        : form.offer.said ? qsTr("It refused that key: %1").arg(form.offer.said)
                                        : qsTr("It refused that key."))
                               : form.offer.ok ? qsTr("It listed no models. Type the name of one.")
                               : qsTr("It didn't say which models it has. Type the name of one.")
                    descriptionColor: form.offer !== null && !form.offer.ok && !form.looking ? theme.dangerText : theme.text2
                    MacPopUpButton {
                        objectName: "offered-" + block.toolId
                        anchors.verticalCenter: parent.verticalCenter
                        visible: form.offered
                        menuWidth: 280
                        model: form.offered ? form.offer.models : []
                        currentIndex: form.picked
                        onActivated: (i) => form.picked = i
                    }
                    MacTextField {
                        id: typed
                        objectName: "typed-" + block.toolId
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !form.offered
                        width: 170
                        placeholderText: qsTr("its name")
                        onAccepted: if (go.enabled) go.clicked()
                    }
                    MacButton {
                        objectName: "find-" + block.toolId
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !form.offered
                        size: "small"
                        text: form.looking ? qsTr("Asking…") : qsTr("Find Models")
                        enabled: form.hasKey && !models.working
                        onClicked: form.lookUp()
                    }
                }
                SettingsRow {
                    MacButton {
                        anchors.verticalCenter: parent.verticalCenter
                        size: "small"
                        text: qsTr("Cancel")
                        onClicked: { models.forgetOffer(block.toolId); pane.connecting = "" }
                    }
                    MacButton {
                        id: go
                        objectName: "go-" + block.toolId
                        anchors.verticalCenter: parent.verticalCenter
                        size: "small"
                        kind: "primary"
                        text: models.busy === "connect:" + block.toolId ? qsTr("Connecting…") : qsTr("Connect")
                        enabled: form.chosen.length > 0 && form.hasKey && !models.working
                        onClicked: models.connectTool(block.toolId, form.chosen, keyField.text)
                    }
                }
            }
        }
        Repeater {
            model: block.names
            ModelBlock {
                required property string modelData
                tool: block.tool
                name: modelData
                above: block.y
            }
        }
    }

    // ---- the pane ----

    KitMissing {
        visible: !models.installed
        what: qsTr("These settings")
    }

    SettingsGroup {
        visible: models.installed && models.error.length > 0
        SettingsRow {
            objectName: "modelsError"
            icon: "alert"
            title: qsTr("The models couldn't be read")
            description: models.error
        }
    }

    SettingsGroup {
        visible: models.installed && models.loaded
        SettingsSwitchRow {
            objectName: "routingSwitch"
            icon: "sliders"
            title: qsTr("Let Jarvis choose the model for each task")
            description: models.routing === "on" ? qsTr("Small jobs go to the cheapest model that fits. Anything that uses tools stays on Claude.")
                       : models.routing === "suggest" ? qsTr("For now it only notes what it would pick (jarvis-models log shows it).")
                       : pane.anyConnected ? qsTr("Off. What is connected below takes work once this is on.")
                       : qsTr("Off. Every task uses the model it asks for.")
            value: models.routing === "on"
            switchEnabled: !models.working && models.error.length === 0
            onToggled: (on) => models.setRouting(on)
        }
        SettingsRow {
            objectName: "claudeRow"
            brand: "claude"
            title: "Claude"
            description: qsTr("What Jarvis runs on: %1. Everything that uses tools or your connections stays here.")
                             .arg(models.claude.map(m => m.label).join(", "))
        }
    }

    SettingsGroup {
        objectName: "planGroup"
        visible: models.installed && models.loaded && pane.planIds.length > 0
        title: qsTr("Tools you are signed in to")
        footnote: qsTr("Each uses that plan's own allowance. Jarvis hands it small tasks that need only an answer, and you can pick ChatGPT or Gemini in a chat's model menu to talk to it there. Your connections (Gmail, Calendar and the rest) stay with Claude.")
        Repeater {
            model: pane.planIds
            ToolBlock { required property string modelData; toolId: modelData }
        }
    }

    SettingsGroup {
        objectName: "hereGroup"
        visible: models.installed && models.loaded && pane.hereIds.length > 0
        title: qsTr("On this computer")
        footnote: qsTr("Free, and nothing sent to it leaves this computer. Connected, it answers small tasks; in the chat's model menu, a whole conversation can run on it.")
        Repeater {
            model: pane.hereIds
            ToolBlock { required property string modelData; toolId: modelData }
        }
        Repeater {
            model: pane.localNames
            Column {
                id: lb
                required property string modelData
                readonly property var model: models.local.find(m => m.name === modelData) || null
                // the names its server has, when it says
                readonly property var has: model && model.has ? model.has : []
                width: parent ? parent.width : Mac.size.settingsForm
                visible: model !== null
                SettingsSwitchRow {
                    objectName: "local-" + lb.modelData
                    hairline: true
                    brand: !lb.model ? "" : pane.serverName(lb.model.url) === "LM Studio" ? "lmstudio" : "ollama"
                    brandByLabel: false
                    brandDimmed: !lb.model || !lb.model.available
                    title: qsTr("In the chat's model menu")
                    description: !lb.model ? "" : qsTr("%1 through %2, run by Claude Code: pick it in a chat and that conversation stays here.")
                                                      .arg(lb.model.model).arg(pane.serverName(lb.model.url))
                    value: !!lb.model && lb.model.enabled
                    switchEnabled: !models.working
                    onToggled: (on) => pane.switchLocal(lb.model, on)
                    extra: Text {
                        objectName: "localWhy-" + lb.modelData
                        visible: !!lb.model && lb.model.enabled && !lb.model.available
                        width: parent ? parent.width : 300
                        text: lb.model ? qsTr("Nothing answers at %1 yet.").arg(lb.model.url || "") : ""
                        color: theme.warningText
                        font: Mac.font.callout
                        wrapMode: Text.Wrap
                    }
                }
                SettingsRow {
                    visible: !!lb.model && lb.model.enabled && lb.has.length > 1
                    title: qsTr("Its model")
                    MacPopUpButton {
                        objectName: "localModel-" + lb.modelData
                        anchors.verticalCenter: parent.verticalCenter
                        enabled: !models.working
                        menuWidth: 280
                        model: lb.has
                        currentIndex: Math.max(0, lb.has.findIndex(h => !!lb.model && pane.sameModel(h, lb.model.model)))
                        onActivated: (i) => { pane.reloadChats = true; models.setLocal(lb.modelData, true, lb.has[i], "") }
                    }
                }
            }
        }
    }

    SettingsGroup {
        objectName: "keyGroup"
        visible: models.installed && models.loaded && pane.keyIds.length > 0
        title: qsTr("With an API key")
        footnote: qsTr("Paid per use, on your account with that service, so each is given nothing until you say what it takes. A key is kept in ~/.config/jarvis/keys, in a file only you can read.")
        Repeater {
            model: pane.keyIds
            ToolBlock { required property string modelData; toolId: modelData }
        }
    }

    SettingsGroup {
        objectName: "otherGroup"
        visible: models.installed && models.loaded && pane.otherNames.length > 0
        title: qsTr("Others")
        footnote: qsTr("Added in Terminal with jarvis-models connect.")
        Repeater {
            model: pane.otherNames
            ModelBlock {
                required property string modelData
                tool: pane.toolOf("api")
                name: modelData
            }
        }
    }

    Item {
        width: parent.width
        height: again.height
        visible: models.installed
        MacButton {
            objectName: "connectFound"
            anchors.right: again.left
            anchors.rightMargin: 8
            visible: models.ready.length > 1
            text: qsTr("Connect What Was Found")
            enabled: !models.working
            onClicked: models.connectAll()
        }
        MacButton {
            id: again
            objectName: "checkAgain"
            anchors.right: parent.right
            text: models.checking ? qsTr("Looking…") : qsTr("Look Again")
            enabled: !models.checking
            onClicked: pane.check()
        }
    }
}
