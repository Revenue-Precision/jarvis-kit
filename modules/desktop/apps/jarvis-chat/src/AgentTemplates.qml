import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import "mac"

// New Agent: the kit's ready-made agents (jarvis-routine templates), by what
// they are for. Each says what it does, when it runs and what it needs; one
// button switches it on, and its time can be changed first. Switching one on
// calls no model: jarvis-routine writes the schedule. "Describe Your Own…" is
// the chat prompt New Agent opened before there were templates.
//
// On a Mac in the Plain look it is a sheet under the toolbar, with the Mac
// controls; everywhere else a pop-up in the Agents tab's own look (Plain or HUD).
Popup {
    id: picker
    objectName: "agentTemplates"

    // Inside the Agents tab `theme` is the tab's look (Plain or HUD). The Mac sheet
    // and its Mac controls read the window's own theme, with the Mac tokens.
    readonly property var theme: tab.appTheme
    readonly property bool mac: tab.macPlain
    // On a Mac, Connections is a pane of the Settings window; elsewhere a view.
    readonly property bool macApp: typeof isMac !== "undefined" && isMac
    readonly property string language: typeof translator !== "undefined" && translator.language ? translator.language : ""
    readonly property bool busy: kit.agentTemplateBusy !== ""
    // How far the list's scroll bar sits right of the templates, inside the pop-up's padding.
    readonly property int gutter: 16

    // The kit's categories that have a template, each with its templates, in the kit's order.
    readonly property var groups: {
        const out = []
        const all = kit.agentTemplates
        const cats = kit.agentTemplateCategories
        for (let i = 0; i < cats.length; i++) {
            const inside = all.filter(function (t) { return t.category === cats[i].key })
            if (inside.length > 0) out.push({ key: cats[i].key, name: cats[i].name, templates: inside })
        }
        return out
    }
    // Their keys, top to bottom: what the arrow keys walk.
    readonly property var order: {
        const out = []
        for (let i = 0; i < groups.length; i++)
            for (let j = 0; j < groups[i].templates.length; j++) out.push(groups[i].templates[j].key)
        return out
    }
    property string currentKey: ""   // the one the arrow keys are on
    property string openKey: ""      // the one whose details show
    property string atText: ""       // its time, as typed
    property string folderText: ""   // its folder, as typed
    property string failedKey: ""    // the one the kit said no to
    property string failure: ""      // and what the kit said

    function show() {
        currentKey = ""
        openKey = ""
        failedKey = ""
        failure = ""
        kit.loadAgentTemplates(language)
        // What is connected, so a template that needs Slack can say it isn't.
        if (typeof connections !== "undefined") connections.refresh()
        open()
    }
    function find(key) {
        const all = kit.agentTemplates
        for (let i = 0; i < all.length; i++) if (all[i].key === key) return all[i]
        return null
    }
    // Whether a connection a template needs is there: true, false, or undefined while
    // nobody knows. What Connections sees now comes first; while it is still checking,
    // or for something it doesn't list, the kit's own answer when it gave one.
    function has(need) {
        const list = typeof connections !== "undefined" ? connections.services : []
        for (let i = 0; i < list.length; i++) {
            if (list[i].id !== need.id || list[i].state === "checking") continue
            return list[i].state === "ok"
        }
        return need.connected === true || need.connected === false ? need.connected : undefined
    }
    // The names of the connections it needs and doesn't have.
    function missing(t) {
        const out = []
        const needs = t.needs || []
        for (let i = 0; i < needs.length; i++)
            if (needs[i].id !== "folder" && has(needs[i]) === false) out.push(needs[i].name)
        return out
    }
    // "Needs Slack: connect it in Settings › Connections", a line for each one missing.
    function missingNote(t) {
        return missing(t).map(function (name) {
            return (picker.macApp ? qsTr("Needs %1: connect it in Settings › Connections")
                                 : qsTr("Needs %1: connect it in Connections")).arg(name)
        }).join("\n")
    }
    // "Weekdays at 08:00 and 14:00 · Needs Gmail" (what is missing has its own line).
    function metaLine(t) {
        const parts = [String(t.when || "")]
        const there = (t.needs || []).filter(function (n) { return n.id !== "folder" && picker.has(n) !== false })
        if (there.length > 0) parts.push(qsTr("Needs %1").arg(there.map(function (n) { return n.name }).join(", ")))
        return parts.filter(function (x) { return x.length > 0 }).join(" · ")
    }
    // What VoiceOver reads for a template.
    function spoken(t) {
        return [t.name, t.summary, metaLine(t), t.state === "on" ? qsTr("On") : t.state === "paused" ? qsTr("Paused") : "",
                missingNote(t)].filter(function (x) { return !!x }).join(", ")
    }
    function openConnections() {
        close()
        if (typeof win === "undefined") return
        if (macApp && win.openSettings) win.openSettings("connections")
        else if (win.showView) win.showView("connections")
    }
    function toggleDetails(key) {
        currentKey = key
        if (openKey === key) { openKey = ""; return }
        const t = find(key)
        atText = t && t.at ? t.at.join(", ") : ""
        folderText = t && t.folder ? t.folder : ""
        openKey = key
    }
    function move(step) {
        if (order.length === 0) return
        const i = order.indexOf(currentKey)
        currentKey = order[i < 0 ? (step > 0 ? 0 : order.length - 1) : Math.max(0, Math.min(order.length - 1, i + step))]
    }
    // The one thing to do with a template: switch it on, at the time (or on the
    // folder) typed in its details when they are open, else at its own.
    function switchOn(key) {
        const t = find(key)
        if (!t || busy) return
        currentKey = key
        failedKey = ""
        failure = ""
        const typed = openKey === key
        let folder = ""
        if (t.type === "watch") {
            folder = typed ? folderText.trim() : String(t.folder || "")
            if (folder === "") {
                if (!typed) toggleDetails(key)
                failedKey = key
                failure = qsTr("Say which folder it watches first.")
                return
            }
        }
        const own = t.at ? t.at.join(", ") : ""
        const at = typed && own !== "" && atText.trim() !== "" && atText.trim() !== own ? atText.trim() : ""
        kit.agentTemplateOn(key, at, folder, language)
    }
    // Return on a template: it goes on. One that is on shows its details (its time can change there).
    function act(key) {
        const t = find(key)
        if (!t) return
        if (t.state === "on" && openKey !== key) toggleDetails(key)
        else switchOn(key)
    }
    function describeOwn() {
        close()
        tab.describeAgent()
    }
    function handleKey(event) {
        if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return
        if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
            move(event.key === Qt.Key_Down ? 1 : -1)
            event.accepted = true
        } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && currentKey !== "") {
            act(currentKey)
            event.accepted = true
        } else if (event.key === Qt.Key_Space && currentKey !== "") {
            toggleDetails(currentKey)
            event.accepted = true
        }
    }
    // Esc from the window (AgentsView.closeTop): not while jarvis-routine is working,
    // so what it answers has somewhere to show.
    function dismiss() { if (!busy) close() }

    Connections {
        target: kit
        function onAgentTemplateSwitched(key, ok, message) {
            if (ok) {
                if (picker.openKey === key) picker.openKey = ""
            } else {
                picker.failedKey = key
                picker.failure = message
            }
        }
    }

    parent: Overlay.overlay
    x: parent ? Math.round((parent.width - width) / 2) : 0
    y: mac ? Mac.size.toolbar : parent ? Math.max(12, Math.round((parent.height - height) / 2)) : 0
    width: parent ? Math.min(mac ? 560 : 620, parent.width - 32) : 560
    height: parent ? Math.min(implicitHeight, parent.height - (mac ? Mac.size.toolbar + 24 : 24)) : implicitHeight
    modal: true
    focus: true
    padding: mac ? 20 : 22
    closePolicy: busy ? Popup.NoAutoClose : (Popup.CloseOnEscape | Popup.CloseOnPressOutside)
    Material.theme: tab.dark ? Material.Dark : Material.Light
    Material.accent: tab.accent
    Material.foreground: tab.ink
    Overlay.modal: Rectangle { color: picker.mac ? Qt.rgba(0, 0, 0, picker.theme.dark ? 0.30 : 0.12) : tab.scrim }
    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: picker.mac ? Mac.motion.base : 120 } }
    exit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: picker.mac ? Mac.motion.exit : 90 } }
    background: Item {
        // A click in here stays in here. Without this, one on a template or a button also
        // reaches the tap handlers of the page underneath (an agent's card would open).
        TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds }
        Loader {
            anchors.fill: parent
            active: picker.mac
            sourceComponent: Component { MacShadow { radius: Mac.radius.sheet; shadow: Mac.shadow.modal } }
        }
        Rectangle {
            anchors.fill: parent
            color: picker.mac ? picker.theme.surfaceRaised : tab.plate
            radius: picker.mac ? Mac.radius.sheet : tab.radius
            border.width: picker.mac ? 0.5 : 1
            border.color: picker.mac ? Mac.shadow.hairline : tab.line
        }
    }
    onClosed: tab.forceActiveFocus()

    // A Loader is a focus scope: with focus here the body takes the keys.
    contentItem: Loader {
        id: bodyLoader
        focus: true
        sourceComponent: picker.mac ? macBody : plainBody
    }

    // ------------------------------------------------------------ the Mac sheet
    Component {
        id: macBody
        FocusScope {
            id: sheet
            implicitWidth: 520
            implicitHeight: sheetColumn.implicitHeight
            focus: true
            Keys.onPressed: (event) => picker.handleKey(event)
            // Keeps the template the arrow keys are on in view.
            function reveal(item) {
                const top = item.mapToItem(list, 0, 0).y, bottom = top + item.height
                if (top < flick.contentY) flick.contentY = Math.max(0, top - 8)
                else if (bottom > flick.contentY + flick.height) flick.contentY = Math.min(bottom - flick.height + 8, Math.max(0, flick.contentHeight - flick.height))
            }

            ColumnLayout {
                id: sheetColumn
                anchors.fill: parent
                spacing: 0

                MacText { Layout.fillWidth: true; role: "title2"; text: qsTr("New Agent") }
                MacText {
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    role: "callout"
                    secondary: true
                    wrapMode: Text.Wrap
                    text: qsTr("Ready-made agents: switch one on and it runs by itself. They read, draft and list. None of them sends, posts, pays or deletes without asking you first.")
                }
                MacSeparator { Layout.fillWidth: true; Layout.topMargin: 14 }

                Flickable {
                    id: flick
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredHeight: list.implicitHeight
                    Layout.minimumHeight: 96
                    // The scroll bar runs in the sheet's own margin, clear of the buttons.
                    Layout.rightMargin: -picker.gutter
                    contentWidth: width
                    contentHeight: list.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                    Column {
                        id: list
                        width: flick.width - picker.gutter
                        bottomPadding: 10

                        // Before the kit has answered, and when it couldn't.
                        Row {
                            visible: !kit.agentTemplatesLoaded
                            topPadding: 18
                            spacing: 8
                            MacSpinner { anchors.verticalCenter: reading.verticalCenter }
                            MacText { id: reading; secondary: true; text: qsTr("Reading the templates…") }
                        }
                        MacText {
                            objectName: "templatesError"
                            visible: kit.agentTemplatesLoaded && kit.agentTemplatesError !== ""
                            width: list.width
                            topPadding: 18
                            color: theme.dangerText
                            wrapMode: Text.Wrap
                            text: kit.agentTemplatesError
                        }
                        MacText {
                            visible: kit.agentTemplatesLoaded && kit.agentTemplatesError === "" && picker.order.length === 0
                            width: list.width
                            topPadding: 18
                            secondary: true
                            wrapMode: Text.Wrap
                            text: qsTr("There are no templates on this computer yet.")
                        }

                        Repeater {
                            model: picker.groups
                            delegate: Column {
                                id: group
                                readonly property var g: modelData
                                width: list.width
                                MacText {
                                    width: parent.width
                                    topPadding: 14
                                    bottomPadding: 4
                                    leftPadding: 10
                                    role: "sectionLabel"
                                    text: group.g.name
                                    Accessible.role: Accessible.Heading
                                }
                                Repeater {
                                    model: group.g.templates
                                    delegate: Rectangle {
                                        id: row
                                        readonly property var t: modelData
                                        readonly property bool current: picker.currentKey === t.key
                                        readonly property bool open: picker.openKey === t.key
                                        readonly property bool on: t.state === "on"
                                        readonly property string note: picker.missingNote(t)
                                        // Its times of day, as the time field shows them; none: its time can't change.
                                        readonly property string ownAt: (t.at || []).join(", ")
                                        objectName: "template-" + t.key
                                        width: group.width
                                        height: rowColumn.implicitHeight + 20
                                        radius: Mac.radius.row
                                        color: current ? theme.fillSelected : rowHover.hovered ? theme.fillHover : "transparent"
                                        Accessible.role: Accessible.Button
                                        Accessible.name: picker.spoken(t)
                                        Accessible.description: String(t.what || "")
                                        Accessible.selected: current
                                        Accessible.onPressAction: picker.act(t.key)
                                        HoverHandler { id: rowHover }
                                        Connections {
                                            target: picker
                                            function onCurrentKeyChanged() { if (row.current) sheet.reveal(row) }
                                        }

                                        Column {
                                            id: rowColumn
                                            x: 10
                                            y: 10
                                            width: parent.width - 20
                                            spacing: 8

                                            Item {
                                                width: parent.width
                                                height: Math.max(texts.implicitHeight, action.implicitHeight)
                                                // The name, the line and when it runs: a click shows or hides the details.
                                                Column {
                                                    id: texts
                                                    width: parent.width - action.width - 12
                                                    spacing: 2
                                                    Row {
                                                        spacing: 6
                                                        MacText { role: "headline"; text: row.t.name; Accessible.ignored: true }
                                                        IconGlyph {
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            name: row.open ? "down" : "right"
                                                            size: 10
                                                            color: theme.text3
                                                        }
                                                    }
                                                    MacText {
                                                        width: parent.width
                                                        role: "callout"
                                                        secondary: true
                                                        wrapMode: Text.Wrap
                                                        text: row.t.summary
                                                        Accessible.ignored: true
                                                    }
                                                    MacText {
                                                        objectName: "templateWhen"
                                                        width: parent.width
                                                        role: "callout"
                                                        color: theme.text3
                                                        wrapMode: Text.Wrap
                                                        text: picker.metaLine(row.t)
                                                        Accessible.ignored: true
                                                    }
                                                    TapHandler { onTapped: picker.toggleDetails(row.t.key) }
                                                }
                                                Row {
                                                    id: action
                                                    anchors.right: parent.right
                                                    spacing: 8
                                                    MacSpinner { anchors.verticalCenter: parent.verticalCenter; visible: kit.agentTemplateBusy === row.t.key }
                                                    MacTag { objectName: "templateOn"; visible: row.on; kind: "ok"; icon: "check"; text: qsTr("On") }
                                                    MacTag { visible: row.t.state === "paused"; text: qsTr("Paused") }
                                                    // The page's one filled button is on the template the keys are on.
                                                    MacButton {
                                                        objectName: "templateSwitchOn"
                                                        visible: !row.on
                                                        enabled: !picker.busy
                                                        size: "small"
                                                        kind: row.current ? "primary" : "secondary"
                                                        text: qsTr("Switch On")
                                                        onClicked: picker.switchOn(row.t.key)
                                                    }
                                                }
                                            }

                                            // A connection it needs isn't there: say so, with the way to it.
                                            Item {
                                                visible: row.note !== ""
                                                width: parent.width
                                                height: Math.max(noteText.implicitHeight, connect.implicitHeight)
                                                IconGlyph { id: noteIcon; y: noteText.y + 1; name: "alert"; size: 14; color: theme.warningText }
                                                MacText {
                                                    id: noteText
                                                    objectName: "templateNeeds"
                                                    anchors.left: noteIcon.right
                                                    anchors.leftMargin: 6
                                                    anchors.right: connect.left
                                                    anchors.rightMargin: 8
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    role: "callout"
                                                    color: theme.warningText
                                                    wrapMode: Text.Wrap
                                                    text: row.note
                                                }
                                                MacButton {
                                                    id: connect
                                                    objectName: "templateConnect"
                                                    anchors.right: parent.right
                                                    size: "small"
                                                    kind: "link"
                                                    text: qsTr("Open Connections…")
                                                    onClicked: picker.openConnections()
                                                }
                                            }

                                            // The details: what it does, what it never does, and its time or folder.
                                            Loader {
                                                width: parent.width
                                                active: row.open
                                                visible: active
                                                sourceComponent: Column {
                                                    spacing: 8
                                                    MacText { width: parent.width; wrapMode: Text.Wrap; text: row.t.what }
                                                    MacText { width: parent.width; secondary: true; wrapMode: Text.Wrap; text: row.t.never }
                                                    Row {
                                                        visible: row.ownAt !== ""
                                                        spacing: 8
                                                        MacText { anchors.verticalCenter: parent.verticalCenter; role: "callout"; secondary: true; text: qsTr("Time") }
                                                        MacTextField {
                                                            id: atField
                                                            objectName: "templateTime"
                                                            width: 190
                                                            small: true
                                                            placeholderText: qsTr("Time")
                                                            Component.onCompleted: text = picker.atText
                                                            onTextChanged: picker.atText = text
                                                            Keys.onReturnPressed: picker.switchOn(row.t.key)
                                                            Keys.onEnterPressed: picker.switchOn(row.t.key)
                                                        }
                                                        MacButton {
                                                            objectName: "templateChangeTime"
                                                            visible: row.on
                                                            enabled: !picker.busy && atField.text.trim() !== "" && atField.text.trim() !== row.ownAt
                                                            size: "small"
                                                            text: qsTr("Change Time")
                                                            onClicked: picker.switchOn(row.t.key)
                                                        }
                                                    }
                                                    MacText {
                                                        visible: row.ownAt !== ""
                                                        width: parent.width
                                                        role: "callout"
                                                        color: theme.text3
                                                        wrapMode: Text.Wrap
                                                        text: qsTr("24-hour times, like 08:30. For more than one, put commas between them. The days stay as they are.")
                                                    }
                                                    Row {
                                                        visible: row.t.type === "watch" && !row.on
                                                        spacing: 8
                                                        MacText { anchors.verticalCenter: parent.verticalCenter; role: "callout"; secondary: true; text: qsTr("Folder") }
                                                        MacTextField {
                                                            objectName: "templateFolder"
                                                            width: 300
                                                            small: true
                                                            placeholderText: "~/Documents/Contracts"
                                                            Component.onCompleted: text = picker.folderText
                                                            onTextChanged: picker.folderText = text
                                                            Keys.onReturnPressed: picker.switchOn(row.t.key)
                                                            Keys.onEnterPressed: picker.switchOn(row.t.key)
                                                        }
                                                    }
                                                }
                                            }

                                            // What the kit said when it wouldn't.
                                            MacText {
                                                objectName: "templateFailure"
                                                visible: picker.failedKey === row.t.key && picker.failure !== ""
                                                width: parent.width
                                                role: "callout"
                                                color: theme.dangerText
                                                wrapMode: Text.Wrap
                                                text: picker.failure
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                MacSeparator { Layout.fillWidth: true }
                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 14
                    spacing: 8
                    MacButton {
                        objectName: "templatesDescribe"
                        text: qsTr("Describe Your Own…")
                        toolTip: qsTr("Tell Jarvis in the chat what the agent should do and when")
                        onClicked: picker.describeOwn()
                    }
                    Item { Layout.fillWidth: true }
                    MacButton { objectName: "templatesDone"; enabled: !picker.busy; text: qsTr("Done"); onClicked: picker.close() }
                }
            }
        }
    }

    // ------------------------------------- the pop-up in the tab's own look (Plain or HUD)
    Component {
        id: plainBody
        FocusScope {
            id: pane
            implicitWidth: 576
            implicitHeight: paneColumn.implicitHeight
            focus: true
            Keys.onPressed: (event) => picker.handleKey(event)
            function reveal(item) {
                const top = item.mapToItem(plist, 0, 0).y, bottom = top + item.height
                if (top < pflick.contentY) pflick.contentY = Math.max(0, top - 8)
                else if (bottom > pflick.contentY + pflick.height) pflick.contentY = Math.min(bottom - pflick.height + 8, Math.max(0, pflick.contentHeight - pflick.height))
            }

            ColumnLayout {
                id: paneColumn
                anchors.fill: parent
                spacing: 0

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        Layout.fillWidth: true
                        text: qsTr("New Agent")
                        font.family: tab.font
                        font.pixelSize: 17
                        font.weight: tab.hud ? Font.Bold : Font.DemiBold
                        color: tab.strong
                    }
                    IconGlyph {
                        name: "close"; size: 16
                        color: closeHover.hovered ? tab.ink : tab.dim
                        HoverHandler { id: closeHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: picker.dismiss() }
                    }
                }
                Text {
                    Layout.fillWidth: true
                    Layout.topMargin: 6
                    text: qsTr("Ready-made agents: switch one on and it runs by itself. They read, draft and list. None of them sends, posts, pays or deletes without asking you first.")
                    font.family: tab.font
                    font.pixelSize: 12
                    color: tab.dim
                    wrapMode: Text.Wrap
                }
                Rectangle { Layout.fillWidth: true; Layout.topMargin: 14; implicitHeight: 1; color: tab.line }

                Flickable {
                    id: pflick
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredHeight: plist.implicitHeight
                    Layout.minimumHeight: 96
                    Layout.rightMargin: -picker.gutter
                    contentWidth: width
                    contentHeight: plist.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                    Column {
                        id: plist
                        width: pflick.width - picker.gutter
                        bottomPadding: 10

                        Text {
                            visible: !kit.agentTemplatesLoaded
                            topPadding: 18
                            text: qsTr("Reading the templates…")
                            font.family: tab.font
                            font.pixelSize: 13
                            color: tab.dim
                        }
                        Text {
                            objectName: "templatesError"
                            visible: kit.agentTemplatesLoaded && kit.agentTemplatesError !== ""
                            width: plist.width
                            topPadding: 18
                            text: kit.agentTemplatesError
                            font.family: tab.font
                            font.pixelSize: 13
                            color: tab.bad
                            wrapMode: Text.Wrap
                        }
                        Text {
                            visible: kit.agentTemplatesLoaded && kit.agentTemplatesError === "" && picker.order.length === 0
                            width: plist.width
                            topPadding: 18
                            text: qsTr("There are no templates on this computer yet.")
                            font.family: tab.font
                            font.pixelSize: 13
                            color: tab.dim
                            wrapMode: Text.Wrap
                        }

                        Repeater {
                            model: picker.groups
                            delegate: Column {
                                id: pgroup
                                readonly property var g: modelData
                                width: plist.width
                                Text {
                                    width: parent.width
                                    topPadding: 14
                                    bottomPadding: 4
                                    leftPadding: 10
                                    text: tab.hud ? String(pgroup.g.name).toUpperCase() : pgroup.g.name
                                    font.family: tab.font
                                    font.pixelSize: 11
                                    font.bold: true
                                    font.letterSpacing: tab.hud ? 1 : 0
                                    color: tab.dim
                                }
                                Repeater {
                                    model: pgroup.g.templates
                                    delegate: Rectangle {
                                        id: prow
                                        readonly property var t: modelData
                                        readonly property bool current: picker.currentKey === t.key
                                        readonly property bool open: picker.openKey === t.key
                                        readonly property bool on: t.state === "on"
                                        readonly property string note: picker.missingNote(t)
                                        readonly property string ownAt: (t.at || []).join(", ")
                                        objectName: "template-" + t.key
                                        width: pgroup.width
                                        height: prowColumn.implicitHeight + 20
                                        radius: tab.radius
                                        color: current ? tab.tint(tab.accent, 0.10) : prowHover.hovered ? tab.plateHover : "transparent"
                                        border.width: 1
                                        border.color: current ? tab.tint(tab.accent, 0.5) : "transparent"
                                        Accessible.role: Accessible.Button
                                        Accessible.name: picker.spoken(t)
                                        Accessible.description: String(t.what || "")
                                        Accessible.onPressAction: picker.act(t.key)
                                        HoverHandler { id: prowHover }
                                        Connections {
                                            target: picker
                                            function onCurrentKeyChanged() { if (prow.current) pane.reveal(prow) }
                                        }

                                        Column {
                                            id: prowColumn
                                            x: 10
                                            y: 10
                                            width: parent.width - 20
                                            spacing: 8

                                            Item {
                                                width: parent.width
                                                height: Math.max(ptexts.implicitHeight, paction.implicitHeight)
                                                Column {
                                                    id: ptexts
                                                    width: parent.width - paction.width - 12
                                                    spacing: 3
                                                    Row {
                                                        spacing: 6
                                                        Text {
                                                            text: prow.t.name
                                                            textFormat: Text.PlainText
                                                            font.family: tab.font
                                                            font.pixelSize: 14
                                                            font.weight: tab.hud ? Font.Bold : Font.DemiBold
                                                            color: tab.strong
                                                        }
                                                        IconGlyph {
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            name: prow.open ? "down" : "right"
                                                            size: 11
                                                            color: tab.dim
                                                        }
                                                    }
                                                    Text {
                                                        width: parent.width
                                                        text: prow.t.summary
                                                        textFormat: Text.PlainText
                                                        font.family: tab.font
                                                        font.pixelSize: 12
                                                        color: tab.ink
                                                        wrapMode: Text.Wrap
                                                    }
                                                    Text {
                                                        objectName: "templateWhen"
                                                        width: parent.width
                                                        text: picker.metaLine(prow.t)
                                                        textFormat: Text.PlainText
                                                        font.family: tab.font
                                                        font.pixelSize: 11
                                                        color: tab.dim
                                                        wrapMode: Text.Wrap
                                                    }
                                                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                                                    TapHandler { onTapped: picker.toggleDetails(prow.t.key) }
                                                }
                                                Row {
                                                    id: paction
                                                    anchors.right: parent.right
                                                    spacing: 8
                                                    Row {
                                                        objectName: "templateOn"
                                                        visible: prow.on
                                                        height: 26
                                                        spacing: 4
                                                        IconGlyph { anchors.verticalCenter: parent.verticalCenter; name: "check"; size: 12; lineWidth: 2.4; color: tab.ok }
                                                        Text {
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            text: qsTr("On")
                                                            font.family: tab.font
                                                            font.pixelSize: 12
                                                            font.bold: true
                                                            color: tab.ok
                                                        }
                                                    }
                                                    Text {
                                                        visible: prow.t.state === "paused"
                                                        height: 26
                                                        verticalAlignment: Text.AlignVCenter
                                                        text: qsTr("Paused")
                                                        font.family: tab.font
                                                        font.pixelSize: 12
                                                        color: tab.dim
                                                    }
                                                    AgentButton {
                                                        objectName: "templateSwitchOn"
                                                        visible: !prow.on
                                                        enabled: !picker.busy
                                                        small: true
                                                        primary: true
                                                        text: kit.agentTemplateBusy === prow.t.key ? qsTr("Working…") : qsTr("Switch On")
                                                        onClicked: picker.switchOn(prow.t.key)
                                                    }
                                                }
                                            }

                                            Item {
                                                visible: prow.note !== ""
                                                width: parent.width
                                                height: Math.max(pnoteText.implicitHeight, pconnect.implicitHeight)
                                                IconGlyph { id: pnoteIcon; y: pnoteText.y + 1; name: "alert"; size: 14; color: tab.askColor }
                                                Text {
                                                    id: pnoteText
                                                    objectName: "templateNeeds"
                                                    anchors.left: pnoteIcon.right
                                                    anchors.leftMargin: 6
                                                    anchors.right: pconnect.left
                                                    anchors.rightMargin: 8
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: prow.note
                                                    textFormat: Text.PlainText
                                                    font.family: tab.font
                                                    font.pixelSize: 12
                                                    color: tab.askColor
                                                    wrapMode: Text.Wrap
                                                }
                                                AgentButton {
                                                    id: pconnect
                                                    objectName: "templateConnect"
                                                    anchors.right: parent.right
                                                    small: true
                                                    tone: tab.accent
                                                    text: qsTr("Open Connections")
                                                    onClicked: picker.openConnections()
                                                }
                                            }

                                            Loader {
                                                width: parent.width
                                                active: prow.open
                                                visible: active
                                                sourceComponent: Column {
                                                    spacing: 8
                                                    Text {
                                                        width: parent.width
                                                        text: prow.t.what
                                                        textFormat: Text.PlainText
                                                        font.family: tab.font
                                                        font.pixelSize: 13
                                                        color: tab.ink
                                                        wrapMode: Text.Wrap
                                                    }
                                                    Text {
                                                        width: parent.width
                                                        text: prow.t.never
                                                        textFormat: Text.PlainText
                                                        font.family: tab.font
                                                        font.pixelSize: 12
                                                        color: tab.dim
                                                        wrapMode: Text.Wrap
                                                    }
                                                    Row {
                                                        visible: prow.ownAt !== ""
                                                        spacing: 8
                                                        Text {
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            text: qsTr("Time")
                                                            font.family: tab.font
                                                            font.pixelSize: 12
                                                            color: tab.dim
                                                        }
                                                        TextField {
                                                            id: patField
                                                            objectName: "templateTime"
                                                            width: 190
                                                            implicitHeight: 32
                                                            color: tab.ink
                                                            font.family: tab.font
                                                            font.pixelSize: 13
                                                            leftPadding: 10
                                                            rightPadding: 10
                                                            topPadding: 5
                                                            bottomPadding: 5
                                                            selectByMouse: true
                                                            background: Rectangle {
                                                                radius: tab.hud ? 3 : Math.max(4, tab.radius)
                                                                color: tab.field
                                                                border.color: patField.activeFocus ? tab.accent : tab.line
                                                            }
                                                            Component.onCompleted: text = picker.atText
                                                            onTextChanged: picker.atText = text
                                                            Keys.onReturnPressed: picker.switchOn(prow.t.key)
                                                            Keys.onEnterPressed: picker.switchOn(prow.t.key)
                                                        }
                                                        AgentButton {
                                                            objectName: "templateChangeTime"
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            visible: prow.on
                                                            enabled: !picker.busy && patField.text.trim() !== "" && patField.text.trim() !== prow.ownAt
                                                            small: true
                                                            text: qsTr("Change Time")
                                                            onClicked: picker.switchOn(prow.t.key)
                                                        }
                                                    }
                                                    Text {
                                                        visible: prow.ownAt !== ""
                                                        width: parent.width
                                                        text: qsTr("24-hour times, like 08:30. For more than one, put commas between them. The days stay as they are.")
                                                        font.family: tab.font
                                                        font.pixelSize: 11
                                                        color: tab.dim
                                                        wrapMode: Text.Wrap
                                                    }
                                                    Row {
                                                        visible: prow.t.type === "watch" && !prow.on
                                                        spacing: 8
                                                        Text {
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            text: qsTr("Folder")
                                                            font.family: tab.font
                                                            font.pixelSize: 12
                                                            color: tab.dim
                                                        }
                                                        TextField {
                                                            id: pfolderField
                                                            objectName: "templateFolder"
                                                            width: 300
                                                            implicitHeight: 32
                                                            placeholderText: activeFocus || text !== "" ? "" : "~/Documents/Contracts"
                                                            placeholderTextColor: tab.tint(tab.ink, 0.45)
                                                            color: tab.ink
                                                            font.family: tab.font
                                                            font.pixelSize: 13
                                                            leftPadding: 10
                                                            rightPadding: 10
                                                            topPadding: 5
                                                            bottomPadding: 5
                                                            selectByMouse: true
                                                            background: Rectangle {
                                                                radius: tab.hud ? 3 : Math.max(4, tab.radius)
                                                                color: tab.field
                                                                border.color: pfolderField.activeFocus ? tab.accent : tab.line
                                                            }
                                                            Component.onCompleted: text = picker.folderText
                                                            onTextChanged: picker.folderText = text
                                                            Keys.onReturnPressed: picker.switchOn(prow.t.key)
                                                            Keys.onEnterPressed: picker.switchOn(prow.t.key)
                                                        }
                                                    }
                                                }
                                            }

                                            Text {
                                                objectName: "templateFailure"
                                                visible: picker.failedKey === prow.t.key && picker.failure !== ""
                                                width: parent.width
                                                text: picker.failure
                                                textFormat: Text.PlainText
                                                font.family: tab.font
                                                font.pixelSize: 12
                                                color: tab.bad
                                                wrapMode: Text.Wrap
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: tab.line }
                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 12
                    spacing: 8
                    AgentButton {
                        objectName: "templatesDescribe"
                        icon: "chat"
                        text: qsTr("Describe Your Own…")
                        tip: qsTr("Tell Jarvis in the chat what the agent should do and when")
                        onClicked: picker.describeOwn()
                    }
                    Item { Layout.fillWidth: true }
                    AgentButton { objectName: "templatesDone"; enabled: !picker.busy; text: qsTr("Done"); onClicked: picker.close() }
                }
            }
        }
    }
}
