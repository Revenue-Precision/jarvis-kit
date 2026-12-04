import QtQuick
import ".."
import "../mac"

// Agents › Map on a Mac: the overview under the Map. MacAgents.qml shows it when the page
// has room for it under every agent (the Map never gives up a line for it: `room` is what
// is left under it, and the cards take three rows of it, or two, or `fits` is false), and
// then the head's strip of marks makes way for its last card. Three cards of one height:
//   Needs you    the questions waiting for an answer; a row opens its question in the
//                suggestions pane, where all of what a yes does is spelled out
//   Coming up    what runs next, the soonest first (one that is running now leads)
//   Works with   the services the agents use, each by its mark, with how many agents use
//                it and whether it is connected; pointing at one lights up those agents
Item {
    id: overview
    objectName: "agentsOverview"

    readonly property int headHeight: 36
    readonly property int rowHeight: 46
    readonly property int gap: Mac.space.l
    readonly property int cardWidth: Math.floor((width - 2 * gap) / 3)
    readonly property int sourceColumns: cardWidth >= 300 ? 2 : 1

    readonly property var asks: tab.questionsWaiting
    readonly property var upcoming: {
        const running = [], next = []
        const list = tab.agents
        for (let i = 0; i < list.length; ++i) {
            const a = list[i]
            if (a.state === "off") continue
            if (a.state === "running") running.push(a)
            else if (a.nextMs > 0) next.push(a)
        }
        next.sort(function (x, y) { return x.nextMs - y.nextMs })
        return running.concat(next)
    }
    readonly property var sources: macAgents.toolsInUse
    // The height there is for it (MacAgents.qml says); as much as it likes while nobody has said.
    property real room: Infinity
    readonly property int chrome: 4 + headHeight + 4
    readonly property bool fits: room >= chrome + 2 * rowHeight
    // As many rows as the fullest card needs, two at least and three at most; two where three don't fit.
    readonly property int wanted: Math.max(2, Math.min(3, Math.max(asks.length, upcoming.length, Math.ceil(sources.length / sourceColumns))))
    readonly property int rows: Math.max(2, Math.min(wanted, Math.floor((room - chrome) / rowHeight)))
    readonly property int sourceCells: rows * sourceColumns
    readonly property int sourcesShown: sources.length > sourceCells ? sourceCells - 1 : sources.length

    implicitHeight: chrome + rows * rowHeight
    height: implicitHeight

    function agentById(id) {
        const list = tab.agents
        for (let i = 0; i < list.length; ++i) if (list[i].id === id) return list[i]
        return null
    }
    // The question, in the suggestions pane (it scrolls to it and picks it out).
    function openQuestion(id) {
        tab.forceActiveFocus()
        tab.openSuggestions()
        Qt.callLater(function () { tab.selectedSuggestion = id })
    }
    function openAgent(id) {
        tab.forceActiveFocus()
        tab.openPanel(id)
    }
    function clock(ms) {
        void translator.language
        return new Date(ms).toLocaleTimeString(Qt.locale(translator.language), "HH:mm")
    }
    function dayWords(ms) {
        void translator.language
        const at = new Date(ms), today = new Date(tab.now)
        if (at.toDateString() === today.toDateString()) return qsTr("Today")
        const tomorrow = new Date(today.getFullYear(), today.getMonth(), today.getDate() + 1)
        if (at.toDateString() === tomorrow.toDateString()) return qsTr("Tomorrow")
        return at.toLocaleDateString(Qt.locale(translator.language), "ddd d")
    }
    // When it runs, under the clock: "in 12 min" inside the hour, else the day.
    function whenWords(a) {
        void translator.language
        if (a.state === "running") return qsTr("Running")
        const m = Math.ceil((a.nextMs - tab.now) / 60000)
        return m <= 0 ? qsTr("Due") : m < 60 ? qsTr("in %n min", "", m) : dayWords(a.nextMs)
    }

    Row {
        spacing: overview.gap

        OverviewCard {
            objectName: "overviewNeeds"
            title: qsTr("Needs you")
            count: overview.asks.length > 0 ? overview.asks.length : -1
            link: tab.waitingItems.length > Math.min(overview.asks.length, overview.rows) ? qsTr("Show All") : ""
            onLinkClicked: tab.openSuggestions()
            Repeater {
                model: overview.asks.slice(0, overview.rows)
                delegate: OverviewRow {
                    id: ask
                    required property var modelData
                    required property int index
                    readonly property var asker: overview.agentById(modelData.to || modelData.agent || "")
                    readonly property var mark: ask.asker && ask.asker.tools && ask.asker.tools.length > 0 ? ask.asker.tools[0] : null
                    objectName: "overviewAsk-" + modelData.id
                    y: index * overview.rowHeight
                    width: parent ? parent.width : 0
                    title: modelData.title || ""
                    subtitle: ask.asker ? ask.asker.name : qsTr("Jarvis")
                    says: qsTr("%1 asks: %2").arg(ask.subtitle).arg(ask.title)
                    onClicked: overview.openQuestion(modelData.id)
                    BrandTile {
                        anchors.verticalCenter: parent.verticalCenter
                        size: 26
                        brand: ask.mark ? ask.mark.id : "jarvis"
                        label: ask.mark ? ask.mark.name : qsTr("Jarvis")
                    }
                    trail: MacButton {
                        objectName: "overviewAnswer-" + ask.modelData.id
                        visible: overview.cardWidth >= 300   // (a narrow card keeps its room for the question)
                        size: "small"
                        text: qsTr("Answer…")
                        onClicked: overview.openQuestion(ask.modelData.id)
                    }
                }
            }
            Column {
                objectName: "overviewNeedsNone"
                visible: overview.asks.length === 0
                anchors.centerIn: parent
                width: parent.width - 2 * Mac.space.l
                spacing: 2
                MacText {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    role: "bodyMedium"
                    text: qsTr("Nothing needs you")
                }
                MacText {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    role: "callout"
                    secondary: true
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    text: tab.waitingItems.length > 0 ? qsTr("There are suggestions to look at in Show All.")
                                                      : qsTr("Your agents ask here when a decision is yours.")
                }
            }
        }

        OverviewCard {
            objectName: "overviewNext"
            title: qsTr("Coming up")
            Repeater {
                model: overview.upcoming.slice(0, overview.rows)
                delegate: OverviewRow {
                    id: run
                    required property var modelData
                    required property int index
                    readonly property bool running: modelData.state === "running"
                    readonly property string at: run.running ? qsTr("Now") : overview.clock(modelData.nextMs)
                    readonly property string when: overview.whenWords(modelData)
                    objectName: "overviewNext-" + modelData.id
                    y: index * overview.rowHeight
                    width: parent ? parent.width : 0
                    leadWidth: 58
                    title: modelData.name
                    subtitle: macAgents.scheduleWords(modelData.schedule) || tab.summaryOf(modelData) || ""
                    says: [run.title, run.at, run.when, run.subtitle].filter(function (x) { return !!x }).join(", ")
                    onClicked: overview.openAgent(modelData.id)
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        MacText {
                            width: parent.width
                            role: "bodyMedium"
                            tabular: true
                            color: run.running ? theme.accentText : theme.text
                            text: run.at
                            Accessible.ignored: true
                        }
                        MacText {
                            width: parent.width
                            role: "callout"
                            secondary: true
                            tabular: true
                            elide: Text.ElideRight
                            text: run.when
                            Accessible.ignored: true
                        }
                    }
                    trail: BrandStack {
                        tools: run.modelData.tools || []
                        max: 3
                        size: 18
                        stateOf: macAgents.toolState
                        picked: macAgents.pickedTool
                    }
                }
            }
            MacText {
                objectName: "overviewNextNone"
                visible: overview.upcoming.length === 0
                anchors.centerIn: parent
                secondary: true
                text: qsTr("Nothing is scheduled.")
            }
        }

        OverviewCard {
            objectName: "overviewSources"
            title: qsTr("Works with")
            count: overview.sources.length > 0 ? overview.sources.length : -1
            link: qsTr("Connections…")
            onLinkClicked: macAgents.openConnections()
            Repeater {
                model: overview.sources.slice(0, overview.sourcesShown)
                delegate: OverviewRow {
                    id: source
                    required property var modelData
                    required property int index
                    readonly property bool off: macAgents.toolState(modelData.id) === "off"
                    objectName: "overviewSource-" + modelData.id
                    x: (index % overview.sourceColumns) * width
                    y: Math.floor(index / overview.sourceColumns) * overview.rowHeight
                    width: parent ? Math.floor(parent.width / overview.sourceColumns) : 0
                    title: modelData.name
                    subtitle: source.off ? qsTr("Not connected") : modelData.agents === 1 ? qsTr("1 agent") : qsTr("%1 agents").arg(modelData.agents)
                    subtitleColor: source.off ? theme.warningText : theme.text2
                    lit: macAgents.pickedTool === modelData.id
                    onHoveredChanged: {
                        if (hovered) macAgents.pickedTool = modelData.id
                        else if (macAgents.pickedTool === modelData.id) macAgents.pickedTool = ""
                    }
                    onClicked: macAgents.openConnections()
                    BrandTile {
                        anchors.verticalCenter: parent.verticalCenter
                        size: 26
                        brand: source.modelData.id
                        label: source.modelData.name
                        dimmed: source.off
                    }
                }
            }
            // The rest, when there are more than the card has cells for.
            OverviewRow {
                id: more
                objectName: "overviewSourcesMore"
                readonly property var rest: overview.sources.slice(overview.sourcesShown)
                visible: more.rest.length > 0
                x: (overview.sourcesShown % overview.sourceColumns) * width
                y: Math.floor(overview.sourcesShown / overview.sourceColumns) * overview.rowHeight
                width: parent ? Math.floor(parent.width / overview.sourceColumns) : 0
                title: qsTr("%1 more").arg(more.rest.length)
                subtitle: more.rest.map(function (t) { return t.name }).join(", ")
                onClicked: macAgents.openConnections()
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 26; height: 26
                    radius: 7
                    color: theme.fillSubtle
                    MacText {
                        anchors.centerIn: parent
                        role: "calloutMedium"
                        secondary: true
                        tabular: true
                        text: "+" + more.rest.length
                        Accessible.ignored: true
                    }
                }
            }
            MacText {
                objectName: "overviewSourcesNone"
                visible: overview.sources.length === 0
                anchors.centerIn: parent
                width: parent.width - 2 * Mac.space.l
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                secondary: true
                text: qsTr("Your agents work on their own for now: none uses a service.")
            }
        }
    }

    // One of the three cards: a head (the title, a count, a link at its right) over the rows.
    component OverviewCard: MacCard {
        id: card
        property string title
        property int count: -1
        property string link: ""
        signal linkClicked()
        default property alias rowItems: rowsArea.data
        width: overview.cardWidth
        height: overview.height
        Accessible.role: Accessible.Grouping
        Accessible.name: card.title

        Item {
            x: 4; y: 4
            width: parent.width - 8
            height: overview.headHeight
            Row {
                x: 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                MacText { role: "headline"; text: card.title }
                MacText { visible: card.count >= 0; secondary: true; tabular: true; text: String(card.count) }
            }
            MacButton {
                visible: card.link !== ""
                anchors.right: parent.right
                anchors.rightMargin: 2
                anchors.verticalCenter: parent.verticalCenter
                kind: "link"
                size: "small"
                text: card.link
                onClicked: card.linkClicked()
            }
        }
        Item {
            id: rowsArea
            x: 4
            y: 4 + overview.headHeight
            width: parent.width - 8
            height: overview.rows * overview.rowHeight
        }
    }

    // A row of two lines: something at its start (a mark, a time), a title over a line about
    // it, and room at its end. The whole row is one button.
    component OverviewRow: Item {
        id: row
        property string title
        property string subtitle
        property color subtitleColor: theme.text2
        property bool lit: false             // picked out from elsewhere
        property string says: ""             // what VoiceOver reads (else the title and the line under it)
        property int leadWidth: 26
        default property alias lead: leadSlot.data
        property alias trail: trailSlot.data
        readonly property bool hovered: hover.hovered
        signal clicked()
        height: overview.rowHeight

        Rectangle {
            anchors.fill: parent
            radius: Mac.radius.row
            color: row.lit && !hover.hovered ? theme.accentSubtle : theme.fillHover
            visible: hover.hovered || row.lit
        }
        Item {
            id: leadSlot
            x: 10
            width: row.leadWidth
            height: parent.height
        }
        Column {
            x: leadSlot.x + leadSlot.width + 10
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - x - 10 - (trailSlot.width > 0 ? trailSlot.width + 8 : 0)
            MacText {
                width: parent.width
                role: "bodyMedium"
                text: row.title
                elide: Text.ElideRight
                Accessible.ignored: true
            }
            MacText {
                visible: row.subtitle !== ""
                width: parent.width
                role: "callout"
                color: row.subtitleColor
                text: row.subtitle
                elide: Text.ElideRight
                Accessible.ignored: true
            }
        }
        Row {
            id: trailSlot
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
        }
        HoverHandler { id: hover }
        TapHandler { onTapped: row.clicked() }
        Accessible.role: Accessible.Button
        Accessible.name: row.says !== "" ? row.says : [row.title, row.subtitle].filter(function (x) { return !!x }).join(", ")
        Accessible.onPressAction: row.clicked()
    }
}
