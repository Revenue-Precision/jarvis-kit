import QtQuick
import QtQuick.Controls
import ".."
import "../mac"

// Agents › Templates on a Mac, Plain look: the kit's ready-made agents (jarvis-routine
// templates) as a page of cards, by what they are for. A card shows the marks of the
// services the agent works with, what it does in a line, when it runs and whether it is
// on; one button switches it on as it is. Customise… opens a sheet where it becomes the
// person's own: a name, its times of day, weekends, the folder it watches, and notes for
// its job (what to look at, how they like the report). The notes never change what the
// agent may do: a template's job only reads, drafts and lists, whatever any text says.
// Search and the category chips narrow the page; "Describe Your Own…" starts one in the chat.
// Made by MacAgents.qml (`macAgents`), in AgentsView.qml (`tab`).
Item {
    id: page
    // Inside the Agents tab `theme` is the tab's look; the Mac page reads the window's own.
    readonly property var theme: tab.appTheme
    readonly property bool scrolled: flick.contentY > 1
    readonly property string language: typeof translator !== "undefined" && translator.language ? translator.language : ""
    readonly property bool busy: kit.agentTemplateBusy !== ""
    readonly property int inset: macAgents.inset

    property string query: ""
    property string category: ""     // "" is all of them, "on" the ones switched on, else a category's key
    property string openKey: ""      // the one in the sheet
    property string failedKey: ""    // the one the kit said no to
    property string failure: ""      // and what the kit said

    // ---- what a template is ----
    function find(key) {
        const all = kit.agentTemplates
        for (let i = 0; i < all.length; i++) if (all[i].key === key) return all[i]
        return null
    }
    readonly property var current: openKey !== "" ? find(openKey) : null
    function titleOf(t) { return t.called ? t.called : t.name }
    // The services it works with, for their marks: what it needs, what it also uses where
    // connected, then what its job's tools name (your task list, the web, GitHub).
    function marksOf(t) {
        const out = [], seen = {}
        function put(id, name, need) {
            if (seen[id]) return
            seen[id] = true
            out.push({ id: id, name: name, used: false, need: need })
        }
        const needs = t.needs || [], uses = t.uses || [], tools = t.tools || []
        for (let i = 0; i < needs.length; i++)
            put(needs[i].id, needs[i].id === "folder" ? (t.folder || qsTr("A folder you choose")) : needs[i].name, true)
        for (let i = 0; i < uses.length; i++) put(uses[i].id, uses[i].name, false)
        for (let i = 0; i < tools.length; i++) {
            const tool = String(tools[i])
            const m = /^mcp__(?:claude_ai_)?([A-Za-z0-9_]+?)__/.exec(tool)
            if (m) {
                const server = m[1].toLowerCase()
                const id = ({ google_calendar: "calendar", google_drive: "drive" })[server] || server.replace(/_/g, "-")
                put(id, ({ calendar: "Google Calendar", drive: "Google Drive", gmail: "Gmail", slack: "Slack",
                           meetings: "Claude Meetings" })[id] || m[1].replace(/_/g, " "), false)
            } else if (/^Bash\(gh /.test(tool)) put("github", "GitHub", false)
            else if (/^Bash\(jtask /.test(tool)) put("tasks", qsTr("Your task list"), false)
            else if (/^Web(Search|Fetch)$/.test(tool)) put("web", qsTr("The web"), false)
        }
        // one of the kit's own (the morning brief, the day wrap): Jarvis itself
        if (out.length === 0) put("jarvis", "Jarvis", false)
        return out
    }
    // Whether a connection it needs is there: true, false, or undefined while nobody knows.
    // What Connections sees now comes first; else the kit's own answer when it gave one.
    function has(need) {
        const state = macAgents.toolState(need.id)
        if (state !== "") return state === "ok"
        return need.connected === true || need.connected === false ? need.connected : undefined
    }
    function markState(id) { return macAgents.toolState(id) }
    function missing(t) {
        const out = [], needs = t.needs || []
        for (let i = 0; i < needs.length; i++)
            if (needs[i].id !== "folder" && has(needs[i]) === false) out.push(needs[i].name)
        return out
    }
    function matches(t) {
        if (category === "on" ? t.state === "off" : category !== "" && t.category !== category) return false
        const q = query.trim().toLowerCase()
        if (q === "") return true
        const hay = [t.name, t.called, t.summary, t.what].concat(marksOf(t).map(function (m) { return m.name })).join(" ").toLowerCase()
        return q.split(/\s+/).every(function (word) { return hay.indexOf(word) >= 0 })
    }
    // The kit's categories that have a template to show, each with its templates, in the kit's order.
    readonly property var groups: {
        const out = [], all = kit.agentTemplates, cats = kit.agentTemplateCategories
        for (let i = 0; i < cats.length; i++) {
            const inside = all.filter(function (t) { return t.category === cats[i].key && page.matches(t) })
            if (inside.length > 0) out.push({ key: cats[i].key, name: cats[i].name, templates: inside })
        }
        return out
    }
    readonly property int onCount: kit.agentTemplates.filter(function (t) { return t.state !== "off" }).length
    readonly property var chips: {
        const out = [{ key: "", name: qsTr("All") }]
        const cats = kit.agentTemplateCategories
        for (let i = 0; i < cats.length; i++) out.push({ key: cats[i].key, name: cats[i].name })
        if (onCount > 0) out.push({ key: "on", name: qsTr("On · %1").arg(onCount) })
        return out
    }

    // ---- what to do with one ----
    function openConnections() { sheet.close(); macAgents.openConnections() }
    function customise(key) {
        const t = find(key)
        if (!t) return
        if (failedKey !== key) { failedKey = ""; failure = "" }
        openKey = key
        nameField.text = t.called || ""
        atField.text = t.at && t.at.length > 0 ? t.at.join(", ") : ""
        folderField.text = t.folder || ""
        weekends.checked = t.weekends === true
        notes.text = t.note || ""
        sheet.open()
    }
    // Switch it on as it is (a template that watches a folder asks for the folder first).
    function switchOn(key) {
        const t = find(key)
        if (!t || busy) return
        if (t.type === "watch" && !t.folder) { customise(key); return }
        failedKey = ""
        failure = ""
        kit.agentTemplateSet(key, {}, language)
    }
    // Switch it on, or save it, with what the sheet's fields say. Only what changed goes to
    // the kit, so one that is on keeps running as it was but for that.
    function apply() {
        const t = current
        if (!t || busy) return
        failedKey = ""
        failure = ""
        const o = {}
        if (t.type !== "unit") {
            const typedAt = atField.text.trim(), hadAt = t.at && t.at.length > 0 ? t.at.join(", ") : ""
            const canWeekends = sheet.canWeekends
            if (hadAt !== "" && typedAt !== "" && (typedAt !== hadAt || (canWeekends && weekends.checked !== (t.weekends === true)))) {
                o.at = typedAt
                if (canWeekends && weekends.checked) o.weekends = true
            }
            if (t.type === "watch") {
                const folder = folderField.text.trim()
                if (folder === "") { failedKey = t.key; failure = qsTr("Choose the folder it should watch, like ~/Downloads."); return }
                if (t.state !== "on" || folder !== (t.folder || "")) o.folder = folder   // one that is on: only another folder
            }
            const name = nameField.text.trim()
            if (name !== "" && name !== titleOf(t)) o.name = name
            else if (name === "" && t.called) o.name = t.name   // back to the template's own name
            if (notes.text.trim() !== (t.note || "")) o.note = notes.text.trim()
        }
        if (t.state === "on" && Object.keys(o).length === 0) { sheet.close(); return }
        kit.agentTemplateSet(t.key, o, language)
    }
    function ownVersion() {
        const t = current
        sheet.close()
        if (t && typeof win !== "undefined" && win.usePrompt)
            win.usePrompt(qsTr("Make me a new scheduled agent like the “%1” template (%2) but ").arg(t.name).arg(t.summary))
    }
    Connections {
        target: kit
        function onAgentTemplateSwitched(key, ok, message) {
            if (ok) { if (page.openKey === key) sheet.close(); return }
            page.failedKey = key
            page.failure = message
            if (page.openKey !== key || !sheet.opened) page.customise(key)   // where the kit's words can be read
        }
    }

    // ------------------------------------------------------------ the page
    Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: body.height + Mac.space.x40
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Column {
            id: body
            x: page.inset
            width: Math.max(0, Math.min(Mac.size.dashboard, flick.width - 2 * page.inset))
            spacing: Mac.space.l20
            readonly property int columns: width >= 880 ? 3 : width >= 540 ? 2 : 1
            readonly property int gap: 12
            readonly property real cardWidth: Math.floor((width - (columns - 1) * gap) / columns)

            // Search, and the categories as chips.
            Flow {
                width: parent.width
                spacing: 8
                MacSearchField {
                    id: search
                    objectName: "gallerySearch"
                    width: Math.min(240, parent.width)
                    placeholderText: qsTr("Search templates")
                    onTextChanged: page.query = text
                }
                Repeater {
                    model: page.chips
                    delegate: Rectangle {
                        id: chip
                        required property var modelData
                        readonly property bool selected: page.category === modelData.key
                        objectName: "galleryChip-" + (modelData.key === "" ? "all" : modelData.key)
                        width: chipText.implicitWidth + 22
                        height: Mac.size.field
                        radius: height / 2
                        color: selected ? theme.fillSelected : chipHover.hovered ? theme.fillHover : "transparent"
                        border.width: selected ? 0 : 1
                        border.color: theme.border
                        MacText {
                            id: chipText
                            anchors.centerIn: parent
                            role: chip.selected ? "calloutMedium" : "callout"
                            color: chip.selected ? theme.text : theme.text2
                            text: chip.modelData.name
                        }
                        HoverHandler { id: chipHover }
                        TapHandler { onTapped: page.category = chip.modelData.key }
                        Accessible.role: Accessible.RadioButton
                        Accessible.name: chip.modelData.name
                        Accessible.checked: chip.selected
                        Accessible.onPressAction: page.category = chip.modelData.key
                    }
                }
            }

            // Not read yet, or the kit couldn't say.
            MacText {
                visible: !kit.agentTemplatesLoaded || kit.agentTemplatesError.length > 0
                width: parent.width
                secondary: kit.agentTemplatesError.length === 0
                color: kit.agentTemplatesError.length > 0 ? theme.dangerText : theme.text2
                wrapMode: Text.Wrap
                lineHeightMode: Text.ProportionalHeight
                lineHeight: 1.2
                text: kit.agentTemplatesError.length > 0 ? kit.agentTemplatesError : qsTr("Reading the templates…")
            }

            Repeater {
                model: page.groups
                delegate: Column {
                    id: section
                    required property var modelData
                    width: body.width
                    spacing: 10
                    Row {
                        spacing: 8
                        MacText { anchors.verticalCenter: parent.verticalCenter; role: "title3"; text: section.modelData.name }
                        MacText { anchors.verticalCenter: parent.verticalCenter; secondary: true; tabular: true; text: String(section.modelData.templates.length) }
                    }
                    Flow {
                        width: parent.width
                        spacing: body.gap
                        Repeater {
                            model: section.modelData.templates
                            delegate: TemplateCard { required property var modelData; template: modelData; width: body.cardWidth }
                        }
                    }
                }
            }

            // Nothing matches the search.
            Column {
                visible: kit.agentTemplatesLoaded && kit.agentTemplatesError.length === 0 && page.groups.length === 0
                width: parent.width
                topPadding: Mac.space.xl
                MacEmptyState {
                    objectName: "galleryNone"
                    anchors.horizontalCenter: parent.horizontalCenter
                    icon: "search"
                    maximumWidth: 360
                    title: qsTr("No template matches")
                    text: qsTr("Try other words, or tell Jarvis what the agent should do and it builds it with you in the chat.")
                    buttonText: qsTr("Describe Your Own…")
                    onActivated: tab.describeAgent()
                }
            }

            // One of your own, from a sentence.
            Rectangle {
                id: describe
                objectName: "galleryDescribe"
                visible: page.groups.length > 0
                width: parent.width
                height: 64
                radius: Mac.radius.card
                color: describeHover.hovered ? theme.fillHover : "transparent"
                border.width: 1
                border.color: describeHover.hovered ? theme.borderStrong : theme.border
                Rectangle {
                    id: describeTile
                    x: 16
                    anchors.verticalCenter: parent.verticalCenter
                    width: 32; height: 32
                    radius: 8
                    color: theme.accentSubtle
                    IconGlyph { anchors.centerIn: parent; name: "sparkle"; size: 16; color: theme.accent }
                }
                Column {
                    x: 60
                    width: parent.width - 60 - 16 - describeGo.width - 12
                    anchors.verticalCenter: parent.verticalCenter
                    MacText { width: parent.width; role: "headline"; text: qsTr("Describe Your Own…"); elide: Text.ElideRight }
                    MacText {
                        width: parent.width
                        role: "callout"
                        secondary: true
                        elide: Text.ElideRight
                        text: qsTr("Say what the agent should do and when, in a sentence. Jarvis builds it with you in the chat.")
                    }
                }
                IconGlyph {
                    id: describeGo
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    name: "compose"
                    size: 16
                    color: theme.text3
                }
                HoverHandler { id: describeHover }
                TapHandler { onTapped: tab.describeAgent() }
                Accessible.role: Accessible.Button
                Accessible.name: qsTr("Describe Your Own…")
                Accessible.onPressAction: tab.describeAgent()
            }
        }
    }

    // ------------------------------------------------------------ a card
    component TemplateCard: Item {
        id: card
        property var template
        readonly property var marks: page.marksOf(template)
        readonly property var lacks: page.missing(template)
        readonly property bool on: template.state === "on"
        readonly property bool working: kit.agentTemplateBusy === template.key
        objectName: "galleryCard-" + template.key
        height: 178

        Rectangle {
            anchors.fill: parent
            radius: Mac.radius.card
            color: theme.surface
            border.width: 1
            border.color: card.on ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.55)
                        : hover.hovered ? theme.borderStrong : theme.border
        }
        // the marks of what it works with, and whether it is on
        BrandStack {
            id: stack
            objectName: "cardMarks"
            x: 16
            y: 16
            tools: card.marks
            max: 5
            size: 26
            stateOf: page.markState
        }
        MacTag {
            objectName: "cardState"
            visible: card.template.state !== "off"
            anchors.right: parent.right
            anchors.rightMargin: 14
            y: 19
            kind: card.on ? "ok" : "neutral"
            icon: card.on ? "check" : "pause"
            text: card.on ? qsTr("On") : qsTr("Paused")
        }
        MacText {
            x: 16
            y: 52
            width: parent.width - 32
            role: "headline"
            text: page.titleOf(card.template)
            elide: Text.ElideRight
        }
        MacText {
            x: 16
            y: 72
            width: parent.width - 32
            height: 2 * Mac.lineHeight.callout
            role: "callout"
            secondary: true
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            verticalAlignment: Text.AlignTop
            text: card.template.summary
        }
        // when it runs; or what it still needs, which is the thing to know first
        Row {
            x: 16
            y: 112
            width: parent.width - 32
            spacing: 5
            IconGlyph {
                anchors.verticalCenter: parent.verticalCenter
                name: card.lacks.length > 0 ? "alert" : card.template.type === "watch" ? "folder" : "clock"
                size: 12
                color: card.lacks.length > 0 ? theme.warningText : theme.text3
            }
            MacText {
                objectName: "cardWhen"
                width: parent.width - 17
                role: "callout"
                color: card.lacks.length > 0 ? theme.warningText : theme.text3
                elide: Text.ElideRight
                text: card.lacks.length > 0 ? qsTr("Needs %1").arg(card.lacks.join(", ")) : card.template.when
            }
        }
        MacButton {
            id: customiseButton
            objectName: "cardCustomise"
            x: 10
            y: 140
            kind: "quiet"
            size: "small"
            icon: card.template.type === "unit" ? "" : "sliders"
            text: card.template.type === "unit" ? qsTr("Details…") : qsTr("Customise…")
            onClicked: page.customise(card.template.key)
        }
        MacButton {
            id: switchButton
            objectName: "cardSwitchOn"
            visible: !card.on
            anchors.right: parent.right
            anchors.rightMargin: 14
            y: 140
            size: "small"
            enabled: !page.busy
            text: card.working ? qsTr("Switching On…") : qsTr("Switch On")
            onClicked: page.switchOn(card.template.key)
        }
        HoverHandler { id: hover }
        // The card itself opens the sheet. A tap on one of its buttons reaches the card too
        // (a button only watches the tap), and is the button's alone.
        TapHandler {
            onTapped: (point) => {
                const at = point.position, buttons = [customiseButton, switchButton]
                for (let i = 0; i < buttons.length; i++) {
                    const b = buttons[i]
                    if (b.visible && at.x >= b.x && at.x <= b.x + b.width && at.y >= b.y && at.y <= b.y + b.height) return
                }
                page.customise(card.template.key)
            }
        }
        Accessible.role: Accessible.Button
        Accessible.name: [page.titleOf(card.template), card.template.summary, card.template.when,
                          card.on ? qsTr("On") : card.template.state === "paused" ? qsTr("Paused") : "",
                          card.lacks.length > 0 ? qsTr("Needs %1").arg(card.lacks.join(", ")) : ""].filter(function (x) { return !!x }).join(", ")
        Accessible.onPressAction: page.customise(card.template.key)
    }

    // ------------------------------------------------------------ the sheet
    MacSheet {
        id: sheet
        objectName: "templateSheet"
        width: Math.min(560, (parent ? parent.width : 640) - 48)
        padding: 0
        onClosed: page.openKey = ""
        readonly property var t: page.current
        readonly property bool unit: !!t && t.type === "unit"
        readonly property bool on: !!t && t.state === "on"
        readonly property bool timed: !!t && !!t.at && t.at.length > 0
        // "Saturdays and Sundays too" means something for one that runs Monday to Friday
        readonly property bool canWeekends: timed && t.weekdays === true && t.allWeek !== true
        readonly property real room: (parent ? parent.height : 700) - topOffset - 24

        contentItem: Item {
            implicitHeight: Math.min(sheet.room, sheetBody.height + footer.height)
            Flickable {
                id: sheetFlick
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: footer.top
                contentWidth: width
                contentHeight: sheetBody.height
                boundsBehavior: Flickable.StopAtBounds
                clip: true
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                Column {
                    id: sheetBody
                    x: 24
                    width: sheetFlick.width - 48
                    topPadding: 22
                    bottomPadding: 18
                    spacing: 14

                    // what it is
                    Item {
                        width: parent.width
                        height: 30
                        BrandStack {
                            anchors.verticalCenter: parent.verticalCenter
                            tools: sheet.t ? page.marksOf(sheet.t) : []
                            max: 7
                            size: 30
                            stateOf: page.markState
                        }
                        MacTag {
                            visible: !!sheet.t && sheet.t.state !== "off"
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            kind: sheet.on ? "ok" : "neutral"
                            icon: sheet.on ? "check" : "pause"
                            text: sheet.on ? qsTr("On") : qsTr("Paused")
                        }
                    }
                    Column {
                        width: parent.width
                        spacing: 4
                        MacText { objectName: "sheetTitle"; width: parent.width; role: "title2"; text: sheet.t ? page.titleOf(sheet.t) : ""; elide: Text.ElideRight }
                        MacText {
                            width: parent.width
                            secondary: true
                            wrapMode: Text.Wrap
                            lineHeightMode: Text.ProportionalHeight
                            lineHeight: 1.25
                            text: sheet.t ? sheet.t.what : ""
                        }
                    }
                    // what it never does
                    Rectangle {
                        width: parent.width
                        height: neverText.implicitHeight + 16
                        radius: Mac.radius.button
                        color: theme.fillSubtle
                        IconGlyph { x: 10; y: 9; name: "shield"; size: 14; color: theme.text2 }
                        MacText {
                            id: neverText
                            objectName: "sheetNever"
                            x: 32
                            y: 8
                            width: parent.width - 42
                            role: "callout"
                            wrapMode: Text.Wrap
                            lineHeightMode: Text.ProportionalHeight
                            lineHeight: 1.2
                            text: sheet.t ? sheet.t.never : ""
                        }
                    }
                    // what it works with, and whether each is connected
                    Column {
                        objectName: "sheetWorksWith"
                        visible: marksList.count > 0
                        width: parent.width
                        spacing: 6
                        MacText { role: "sectionLabel"; text: qsTr("Works with") }
                        Repeater {
                            id: marksList
                            model: sheet.t ? page.marksOf(sheet.t) : []
                            delegate: Item {
                                id: markRow
                                required property var modelData
                                readonly property string state: page.markState(modelData.id)
                                // the task list, the web and a folder are there without connecting anything
                                readonly property bool own: ["tasks", "web", "folder", "jarvis"].indexOf(modelData.id) >= 0
                                objectName: "sheetMark-" + modelData.id
                                width: parent.width
                                height: 26
                                BrandTile {
                                    anchors.verticalCenter: parent.verticalCenter
                                    size: 22
                                    brand: markRow.modelData.id
                                    label: markRow.modelData.name
                                    dimmed: markRow.state === "off"
                                }
                                MacText {
                                    x: 32
                                    width: parent.width - 32 - status.width - 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: markRow.modelData.name
                                    elide: Text.ElideMiddle
                                }
                                Row {
                                    id: status
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 8
                                    MacText {
                                        anchors.verticalCenter: parent.verticalCenter
                                        role: "callout"
                                        color: markRow.state === "off" && markRow.modelData.need ? theme.warningText : theme.text3
                                        text: markRow.state === "ok" ? qsTr("Connected")
                                            : markRow.state === "off" ? (markRow.modelData.need ? qsTr("Not connected") : qsTr("Not connected: it goes without"))
                                            : markRow.own || markRow.modelData.need ? "" : qsTr("Used when connected")
                                    }
                                    MacButton {
                                        visible: markRow.state === "off"
                                        anchors.verticalCenter: parent.verticalCenter
                                        kind: "link"
                                        size: "small"
                                        text: qsTr("Connect…")
                                        onClicked: page.openConnections()
                                    }
                                }
                            }
                        }
                    }
                    // part of the kit: nothing of it to change
                    MacText {
                        visible: sheet.unit
                        width: parent.width
                        role: "callout"
                        secondary: true
                        wrapMode: Text.Wrap
                        lineHeightMode: Text.ProportionalHeight
                        lineHeight: 1.2
                        text: sheet.t ? qsTr("Part of the kit: it keeps its own schedule and job. %1.").arg(sheet.t.when) : ""
                    }

                    // make it yours
                    Column {
                        id: yours
                        objectName: "sheetYours"
                        visible: !!sheet.t && !sheet.unit
                        width: parent.width
                        spacing: 10
                        Rectangle { width: parent.width; height: 1; color: theme.separator }
                        MacText { role: "sectionLabel"; text: qsTr("Make it yours") }

                        component Field: Item {
                            property string label
                            property string hint: ""
                            default property alias content: holder.data
                            width: yours.width
                            height: Math.max(Mac.size.field, holder.childrenRect.height) + (hintText.visible ? hintText.height + 4 : 0)
                            MacText {
                                width: 96
                                height: Mac.size.field
                                verticalAlignment: Text.AlignVCenter
                                role: "callout"
                                secondary: true
                                elide: Text.ElideRight
                                text: parent.label
                            }
                            Item { id: holder; x: 108; width: parent.width - 108; height: childrenRect.height }
                            MacText {
                                id: hintText
                                visible: parent.hint.length > 0
                                x: 108
                                y: Math.max(Mac.size.field, holder.childrenRect.height) + 4
                                width: parent.width - 108
                                role: "callout"
                                color: theme.text3
                                wrapMode: Text.Wrap
                                lineHeightMode: Text.ProportionalHeight
                                lineHeight: 1.15
                                text: parent.hint
                            }
                        }
                        Field {
                            label: qsTr("Name")
                            MacTextField {
                                id: nameField
                                objectName: "sheetName"
                                width: parent.width
                                placeholderText: sheet.t ? sheet.t.name : ""
                                input.maximumLength: 60
                                onAccepted: page.apply()
                            }
                        }
                        Field {
                            visible: sheet.timed
                            label: qsTr("Runs at")
                            hint: qsTr("A time of day like 08:30, or a few: 09:00, 14:00")
                            MacTextField {
                                id: atField
                                objectName: "sheetAt"
                                width: Math.min(220, parent.width)
                                placeholderText: "08:30"
                                onAccepted: page.apply()
                            }
                        }
                        Field {
                            visible: !!sheet.t && !sheet.timed && sheet.t.type !== "watch"
                            label: qsTr("Runs")
                            MacText {
                                height: Mac.size.field
                                width: parent.width
                                verticalAlignment: Text.AlignVCenter
                                text: sheet.t ? sheet.t.when : ""
                                elide: Text.ElideRight
                            }
                        }
                        Field {
                            visible: sheet.canWeekends
                            label: qsTr("Weekends")
                            Row {
                                height: Mac.size.field
                                spacing: 8
                                MacSwitch {
                                    id: weekends
                                    objectName: "sheetWeekends"
                                    anchors.verticalCenter: parent.verticalCenter
                                    accessibleName: qsTr("Saturdays and Sundays too")
                                }
                                MacText { anchors.verticalCenter: parent.verticalCenter; role: "callout"; secondary: true; text: qsTr("Saturdays and Sundays too") }
                            }
                        }
                        Field {
                            visible: !!sheet.t && sheet.t.type === "watch"
                            label: qsTr("Folder")
                            hint: qsTr("It runs when something new lands there.")
                            MacTextField {
                                id: folderField
                                objectName: "sheetFolder"
                                width: parent.width
                                placeholderText: "~/Downloads"
                                onAccepted: page.apply()
                            }
                        }
                        Field {
                            label: qsTr("Notes")
                            hint: qsTr("What to look at and how you like the report. Notes never change what the agent may do.")
                            Rectangle {
                                width: parent.width
                                height: 76
                                radius: Mac.radius.field
                                color: theme.dark ? Qt.rgba(1, 1, 1, 0.06) : theme.surface
                                border.width: 1
                                border.color: notes.activeFocus ? theme.accent : theme.borderStrong
                                Rectangle {
                                    anchors.fill: parent
                                    anchors.margins: -3
                                    radius: Mac.radius.field + 3
                                    color: "transparent"
                                    border.width: 3
                                    border.color: theme.focusRing
                                    visible: notes.activeFocus
                                }
                                Flickable {
                                    id: notesFlick
                                    anchors.fill: parent
                                    anchors.margins: 6
                                    contentWidth: width
                                    contentHeight: notes.implicitHeight
                                    clip: true
                                    boundsBehavior: Flickable.StopAtBounds
                                    TextEdit {
                                        id: notes
                                        objectName: "sheetNotes"
                                        width: notesFlick.width
                                        height: Math.max(notesFlick.height, implicitHeight)
                                        wrapMode: TextEdit.Wrap
                                        textFormat: TextEdit.PlainText
                                        color: theme.text
                                        selectionColor: theme.accentSubtle
                                        selectedTextColor: theme.text
                                        font: Mac.font.body
                                        activeFocusOnTab: true
                                        Accessible.role: Accessible.EditableText
                                        Accessible.name: qsTr("Notes")
                                        // as many as the kit keeps
                                        onTextChanged: if (length > 600) remove(600, length)
                                        onCursorRectangleChanged: {
                                            if (cursorRectangle.y < notesFlick.contentY) notesFlick.contentY = cursorRectangle.y
                                            else if (cursorRectangle.y + cursorRectangle.height > notesFlick.contentY + notesFlick.height)
                                                notesFlick.contentY = cursorRectangle.y + cursorRectangle.height - notesFlick.height
                                        }
                                        Text {
                                            anchors.fill: parent
                                            visible: notes.length === 0 && !notes.preeditText
                                            text: qsTr("For example: only the clients on my list, and lead with what costs money.")
                                            color: theme.text3
                                            font: notes.font
                                            wrapMode: Text.Wrap
                                        }
                                    }
                                }
                            }
                        }
                    }
                    // what the kit said, when it said no
                    MacText {
                        objectName: "sheetFailure"
                        visible: !!sheet.t && page.failedKey === sheet.t.key && page.failure.length > 0
                        width: parent.width
                        role: "callout"
                        color: theme.dangerText
                        wrapMode: Text.Wrap
                        lineHeightMode: Text.ProportionalHeight
                        lineHeight: 1.2
                        text: page.failure
                    }
                }
            }
            Item {
                id: footer
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 56
                Rectangle { width: parent.width; height: 1; color: theme.separator }
                MacButton {
                    objectName: "sheetOwnVersion"
                    visible: !sheet.unit
                    x: 16
                    anchors.verticalCenter: parent.verticalCenter
                    kind: "quiet"
                    text: qsTr("Make Your Own Version…")
                    toolTip: qsTr("Start from this one in the chat and tell Jarvis what should be different")
                    onClicked: page.ownVersion()
                }
                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8
                    MacButton {
                        objectName: "sheetCancel"
                        text: sheet.unit && sheet.on ? qsTr("Done") : qsTr("Cancel")
                        onClicked: sheet.close()
                    }
                    MacButton {
                        objectName: "sheetApply"
                        visible: !(sheet.unit && sheet.on)
                        kind: "primary"
                        enabled: !page.busy
                        text: page.busy ? qsTr("Working…") : sheet.on ? qsTr("Save") : qsTr("Switch On")
                        onClicked: page.apply()
                    }
                }
            }
        }
    }
}
