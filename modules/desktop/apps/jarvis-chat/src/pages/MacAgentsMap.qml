import QtQuick
import QtQuick.Shapes
import ".."
import "../mac"

// Agents › Map on a Mac, Plain look (SPEC 4.5). The groups are list cards
// (Your day on the left; Reports and System on the right), each row three
// lines (the name with its question badge, when it ran and runs next, one line
// of what it did). The Jarvis core sits between the columns, centred on the
// taller one; a hairline curve runs from the core to each group's header row,
// dashed orange while a question waits, and small dots travel along it while
// something is on its way. A one-line legend sits 24 under the taller column.
//
// That is the Map while it fits the page. With more agents than the page is
// tall it rearranges itself so that every agent stays in view without
// scrolling (see `layout`): the groups go into as many columns as the width
// holds, without the core; then the rows give up a line (three, two, one).
// Only when one line a row in every column still isn't enough does the page
// scroll. In a narrow page the groups stack, without the core, as before.
Item {
    id: map
    implicitHeight: layout.height

    // The height of the page in view (MacAgents.qml sets it); 0 while it isn't known,
    // and then nothing is made smaller to fit.
    property real fitHeight: 0
    // MacAgents.qml gives the Map the page's whole width. It keeps to a dashboard's
    // width (Mac.size.dashboard), and goes wider only for a column that makes everything fit.
    readonly property real baseWidth: Math.min(Mac.size.dashboard, width)

    // A row: three lines, two (no line of what it did) or one (the name, and when it runs next).
    readonly property var rowHeights: [70, 52, 30]
    readonly property int headHeight: 36
    readonly property int groupGap: 16
    readonly property int narrowestColumn: 240
    readonly property int coreSize: 176
    readonly property int legendRoom: 24 + 16   // 24 under the columns, and its line

    // What `layout` chose.
    readonly property int density: layout.density            // 0: three lines a row, 1: two, 2: one
    readonly property int rowHeight: rowHeights[density]
    readonly property int columns: layout.columns
    readonly property bool classic: layout.classic           // two sides around the core
    readonly property bool legend: layout.legend
    readonly property real cardWidth: layout.cardWidth
    readonly property var placed: layout.placed

    // The kit's own group titles read in your language; one you named reads as you wrote it.
    function blockTitle(g) {
        void translator.language
        const own = { day: ["Your day", qsTr("Your day")], reports: ["Reports", qsTr("Reports")],
                      system: ["System", qsTr("System")], other: ["Other", qsTr("Other")] }[g.key]
        if (own && (!g.title || g.title === own[0])) return own[1]
        return g.title || g.key
    }
    // The groups in the order they read, which is the order the arrow keys walk them
    // (tab.ordered): the left side's (`side` 0 in agents-view.json), then the right side's.
    readonly property var blocks: {
        const out = []
        for (let side = 0; side < 2; ++side)
            for (const g of tab.groups) {
                if ((g.side === 1 ? 1 : 0) !== side) continue
                const agents = tab.agentsIn(g.key)
                if (agents.length) out.push({ key: g.key, title: blockTitle(g), side: side, agents: agents })
            }
        return out
    }
    function groupHeight(b, rowH) { return 4 + headHeight + b.agents.length * rowH + 4 }

    // The Map as drawn in SPEC 4.5: each group on the side agents-view.json gives it,
    // the core between the two columns.
    function classicLayout(d) {
        const rowH = rowHeights[d], w = baseWidth
        const cardW = Math.max(280, Math.min(420, (w - 332) / 2))
        const out = [], y = [0, 0]
        for (const b of blocks) {
            const h = groupHeight(b, rowH)
            out.push({ block: b, x: b.side === 0 ? 0 : w - cardW, y: y[b.side], h: h })
            y[b.side] += h + groupGap
        }
        // (never shorter than the core, which is centred on the taller column)
        const body = Math.max(coreSize, y[0] - groupGap, y[1] - groupGap)
        return { classic: true, legend: false, density: d, columns: 2, width: w, cardWidth: cardW, placed: out, body: body, height: body }
    }
    // The groups in k columns across w, without the core. They keep their order (down a
    // column, then the next one), so a left-side group never comes after a right-side one
    // and the arrow keys still walk them as they read; `side` no longer names the column.
    // Of the ways to cut that order into k columns this takes the one whose tallest column
    // is shortest; among those, one that doesn't put groups of both sides in a column when
    // that can be helped, with the columns as even as they come.
    function columnsLayout(d, k, w) {
        const rowH = rowHeights[d], n = blocks.length
        const sum = [0]   // sum[i]: the heights of the first i groups
        for (const b of blocks) sum.push(sum[sum.length - 1] + groupHeight(b, rowH))
        function span(i, j) { return sum[j] - sum[i] + (j - i - 1) * groupGap }   // groups i to j-1 as one column
        // least[i]: the shortest the tallest column can be with the first i groups in up to c columns
        let least = [0]
        for (let i = 1; i <= n; ++i) least.push(span(0, i))
        for (let c = 2; c <= k; ++c) {
            const next = [0]
            for (let i = 1; i <= n; ++i) {
                let best = least[i]
                for (let m = 1; m < i; ++m) best = Math.min(best, Math.max(least[m], span(m, i)))
                next.push(best)
            }
            least = next
        }
        const tallest = least[n]
        // cost[c][i]: the first i groups in exactly c columns, none taller than `tallest`;
        // from[c][i]: the group its last column starts with.
        const cost = [], from = []
        for (let c = 0; c <= k; ++c) {
            cost.push([]); from.push([])
            for (let i = 0; i <= n; ++i) { cost[c].push(Infinity); from[c].push(0) }
        }
        cost[0][0] = 0
        for (let c = 1; c <= k; ++c)
            for (let i = c; i <= n; ++i)
                for (let m = c - 1; m < i; ++m) {
                    const h = span(m, i)
                    if (h > tallest || cost[c - 1][m] === Infinity) continue
                    const v = cost[c - 1][m] + (blocks[m].side !== blocks[i - 1].side ? 1e12 : 0) + h * h
                    if (v < cost[c][i]) { cost[c][i] = v; from[c][i] = m }
                }
        const starts = []
        for (let c = k, i = n; c >= 1; --c) { i = from[c][i]; starts.unshift(i) }
        const cardW = Math.floor((w - (k - 1) * groupGap) / k)
        const out = []
        for (let c = 0; c < k; ++c) {
            let y = 0
            for (let i = starts[c]; i < (c + 1 < k ? starts[c + 1] : n); ++i) {
                const h = groupHeight(blocks[i], rowH)
                out.push({ block: blocks[i], x: c * (cardW + groupGap), y: y, h: h })
                y += h + groupGap
            }
        }
        return { classic: false, legend: false, density: d, columns: k, width: w, cardWidth: cardW, placed: out, body: tallest, height: tallest }
    }
    // The roomiest arrangement that shows every agent in fitHeight. Rows of three lines
    // first, then two, then one; with each, the Map of SPEC 4.5 (two sides and the core)
    // when the page is wide enough for it, else the groups in columns, as few as it takes:
    // within a dashboard's width first, then across the whole page. The legend, which
    // explains the core's lines, stays while there is room under the columns. When nothing
    // fits, the page scrolls what is shortest: one line a row, in the columns that make it so.
    readonly property var layout: {
        const n = blocks.length, last = rowHeights.length - 1
        const room = fitHeight > 0 ? fitHeight : Infinity
        const wide = baseWidth >= 820   // narrower, the groups stack without the core
        function columnsIn(w) { return Math.max(1, Math.floor((w + groupGap) / (narrowestColumn + groupGap))) }
        const most = Math.min(n, columnsIn(width)), mostInBase = columnsIn(baseWidth)
        let shortest = null
        for (let d = 0; d <= last; ++d) {
            if (wide || n === 0) {
                const c = classicLayout(d)
                if (c.height <= room || n === 0) {
                    c.legend = c.height + legendRoom <= room
                    if (c.legend) c.height += legendRoom
                    return c
                }
                if (d === last) shortest = c
            }
            for (let k = wide ? 2 : 1; k <= most; ++k) {
                const c = columnsLayout(d, k, k <= mostInBase ? baseWidth : width)
                if (c.height <= room) return c
                if (d === last && (!shortest || c.height < shortest.height)) shortest = c
            }
        }
        if (shortest.classic) { shortest.legend = true; shortest.height += legendRoom }
        return shortest
    }
    // Where an agent's row is (the arrow keys keep it in view).
    function rowTop(id) {
        for (const p of placed) {
            const i = p.block.agents.findIndex(function (a) { return a.id === id })
            if (i >= 0) return { y: p.y + 4 + headHeight + i * rowHeight, h: rowHeight, x: p.x, w: cardWidth }
        }
        return null
    }

    // ---- the core and the links ----
    readonly property real cx: layout.width / 2
    readonly property real cy: layout.body / 2
    readonly property real ring: 86
    readonly property int questions: tab.questionsWaiting.length
    readonly property int waitingCount: tab.waitingItems.length
    readonly property bool anyRunning: tab.agents.some(function (a) { return a.state === "running" })
    readonly property bool motion: (kit.reviewRunning || questions > 0 || anyRunning) && map.visible && tab.animate
    // What's moving between the core and one group (as on the old map).
    function linksForBlock(b) {
        const r = { inbound: "", outbound: "", waiting: false }
        const ids = b.agents.map(function (a) { return a.id })
        for (const s of kit.agentSuggestions) {
            const toHere = ids.indexOf(s.to) >= 0 || (s.kind !== "note" && ids.indexOf(s.agent) >= 0)
            const fromHere = ids.indexOf(s.from) >= 0
            if (!toHere && !fromHere) continue
            if (toHere) {
                if (s.kind === "question") r.outbound = "question"
                else if (s.kind === "note") r.inbound = r.inbound === "update" ? "update" : "note"
                else if (!r.inbound) r.inbound = "improve"
            }
            if (fromHere && s.kind === "note" && !toHere) r.outbound = r.outbound === "question" ? "question" : "note"
            r.waiting = true
        }
        for (const id of kit.agentAsking)
            if (ids.indexOf(id) >= 0) { r.inbound = "update"; r.waiting = true }
        return r
    }
    function kindColor(k) {
        return k === "note" ? theme.note : k === "question" ? theme.warning : k === "update" ? theme.text3 : theme.accent
    }

    Repeater {
        model: map.classic ? map.placed : []
        delegate: Item {
            id: link
            required property var modelData
            anchors.fill: parent
            readonly property var links: map.linksForBlock(modelData.block)
            readonly property bool onLeft: modelData.block.side === 0
            // The end: the group's header row, at its inner edge.
            readonly property real ex: onLeft ? modelData.x + map.cardWidth : modelData.x
            readonly property real ey: modelData.y + 4 + map.headHeight / 2
            // The start: on the core's outer ring, towards the group.
            readonly property real angle: Math.atan2(ey - map.cy, ex - map.cx)
            readonly property real sx: map.cx + map.ring * Math.cos(angle)
            readonly property real sy: map.cy + map.ring * Math.sin(angle)
            readonly property real dir: onLeft ? -1 : 1
            readonly property real c1x: sx + dir * Math.min(48, Math.abs(ex - sx) * 0.4)
            readonly property real c1y: sy + (ey - sy) * 0.55
            readonly property real c2x: ex - dir * Math.min(46, Math.abs(ex - sx) * 0.45)
            readonly property real c2y: ey
            readonly property bool question: links.outbound === "question"
            Shape {
                anchors.fill: parent
                ShapePath {
                    strokeColor: link.question ? Qt.alpha(theme.warning, 0.7) : theme.borderStrong
                    strokeWidth: 1.25
                    strokeStyle: link.question ? ShapePath.DashLine : ShapePath.SolidLine
                    dashPattern: [2.4, 3.2]
                    fillColor: "transparent"
                    startX: link.sx; startY: link.sy
                    PathCubic { x: link.ex; y: link.ey; control1X: link.c1x; control1Y: link.c1y; control2X: link.c2x; control2Y: link.c2y }
                }
            }
            // A dot on its way: out to the group, or in to the core.
            Repeater {
                model: [link.links.inbound, link.links.outbound].filter(function (k) { return k !== "" && link.links.waiting })
                delegate: Item {
                    id: traveller
                    required property var modelData
                    required property int index
                    readonly property bool outward: index === 0 && link.links.inbound !== ""
                    PathInterpolator {
                        id: along
                        path: Path {
                            startX: link.sx; startY: link.sy
                            PathCubic { x: link.ex; y: link.ey; control1X: link.c1x; control1Y: link.c1y; control2X: link.c2x; control2Y: link.c2y }
                        }
                        property real t: traveller.outward ? 0.55 : 0.45
                        progress: traveller.outward ? t : 1 - t
                        NumberAnimation on t {
                            running: map.motion && !Mac.motion.reduced
                            from: 0.1; to: 0.9; duration: 4200; loops: Animation.Infinite
                        }
                    }
                    Rectangle {
                        x: along.x - width / 2
                        y: along.y - height / 2
                        width: 7; height: 7; radius: 3.5
                        color: map.kindColor(traveller.modelData)
                    }
                }
            }
        }
    }

    // The core: a surface disc with a soft accent glow, a hairline ring, and
    // short accent and orange arcs that turn slowly while agents work.
    Item {
        id: core
        visible: map.classic
        width: 176
        height: 176
        x: map.cx - 88
        y: map.cy - 88
        Shape {
            anchors.fill: parent
            ShapePath {
                strokeColor: theme.border; strokeWidth: 1; fillColor: "transparent"
                PathAngleArc { centerX: 88; centerY: 88; radiusX: 86; radiusY: 86; startAngle: 0; sweepAngle: 360 }
            }
            ShapePath {
                strokeColor: theme.border; strokeWidth: 1; fillColor: "transparent"
                PathAngleArc { centerX: 88; centerY: 88; radiusX: 72; radiusY: 72; startAngle: 0; sweepAngle: 360 }
            }
        }
        Shape {
            anchors.fill: parent
            RotationAnimation on rotation {
                running: map.motion; from: 0; to: 360; duration: 60000; loops: Animation.Infinite
            }
            ShapePath {
                strokeColor: Qt.alpha(theme.accent, 0.45)
                strokeWidth: 2; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                PathAngleArc { centerX: 88; centerY: 88; radiusX: 72; radiusY: 72; startAngle: -40; sweepAngle: 95 }
            }
            ShapePath {
                strokeColor: Qt.alpha(theme.warning, map.questions > 0 ? 0.6 : 0.3)
                strokeWidth: 2; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                PathAngleArc { centerX: 88; centerY: 88; radiusX: 72; radiusY: 72; startAngle: 160; sweepAngle: 32 }
            }
        }
        MacShadow {
            anchors.centerIn: parent
            width: 112; height: 112
            radius: 56
            shadow: ({ y: 6, blur: 20, color: Qt.alpha(theme.accent, theme.dark ? 0.22 : 0.14) })
        }
        Rectangle {
            id: face
            anchors.centerIn: parent
            width: 112; height: 112; radius: 56
            color: theme.surface
            border.width: 1
            border.color: theme.border
            Column {
                anchors.centerIn: parent
                MacText { anchors.horizontalCenter: parent.horizontalCenter; role: "title3"; text: qsTr("Jarvis") }
                MacText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    role: "calloutMedium"
                    color: kit.reviewRunning || map.questions > 0 ? theme.warningText : theme.text2
                    text: kit.reviewRunning ? qsTr("Reviewing…")
                        : map.questions > 0 ? qsTr("%n need you", "", map.questions)
                        : map.waitingCount > 0 ? qsTr("%n suggestions", "", map.waitingCount) : qsTr("All quiet")
                }
                MacText {
                    visible: !kit.reviewRunning && tab.nextReviewMs > 0
                    anchors.horizontalCenter: parent.horizontalCenter
                    font.pixelSize: 11
                    lineHeight: 14
                    secondary: true
                    tabular: true
                    text: qsTr("Review %1").arg(macAgents.clockWords(tab.nextReviewMs))
                }
            }
            HoverHandler { id: coreHover }
            TapHandler { onTapped: tab.openSuggestions() }
            Accessible.role: Accessible.Button
            Accessible.name: qsTr("Suggestions: improvements, notes between agents and questions for you")
            Accessible.onPressAction: tab.openSuggestions()
            MacToolTip { visible: coreHover.hovered; text: qsTr("Suggestions: improvements, notes between agents and questions for you") }
        }
    }

    // The groups.
    Repeater {
        model: map.placed
        delegate: MacCard {
            id: group
            required property var modelData
            readonly property var block: modelData.block
            readonly property int waiting: block.agents.reduce(function (n, a) { return n + tab.questionsFor(a.id) }, 0)
            x: modelData.x
            y: modelData.y
            width: map.cardWidth
            height: modelData.h

            Item {
                x: 4; y: 4
                width: parent.width - 8
                height: map.headHeight
                Row {
                    x: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8
                    MacText { role: "headline"; text: group.block.title }
                    MacText { secondary: true; tabular: true; text: String(group.block.agents.length) }
                }
                MacTag {
                    visible: group.waiting > 0
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    kind: "warn"
                    text: qsTr("%n need you", "", group.waiting)
                }
            }
            Repeater {
                id: rows
                model: group.block.agents
                delegate: AgentRow {
                    required property var modelData
                    required property int index
                    agent: modelData
                    x: 4
                    y: 4 + map.headHeight + index * map.rowHeight
                    width: group.width - 8
                    height: map.rowHeight
                    first: index === 0
                    previousLit: index > 0 && rows.itemAt(index - 1) !== null && rows.itemAt(index - 1).lit
                }
            }
        }
    }

    // The legend: what the map shows.
    Row {
        visible: map.legend
        y: map.layout.body + 24
        spacing: 16
        Repeater {
            model: [[theme.accent, qsTr("Improvement"), false], [theme.note, qsTr("Note between agents"), false],
                    [theme.warning, qsTr("Question for you"), true], [theme.text3, qsTr("Your message"), false]]
            Row {
                required property var modelData
                spacing: 6
                Rectangle {
                    visible: !modelData[2]
                    anchors.verticalCenter: parent.verticalCenter
                    width: 6; height: 6; radius: 3
                    color: modelData[0]
                }
                Row {
                    visible: modelData[2]
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    Repeater { model: 4; Rectangle { width: 3; height: 1.5; color: theme.warning } }
                }
                MacText { role: "callout"; secondary: true; text: modelData[1] }
            }
        }
    }

    // One agent in a group: three lines, or two or one when the page is short (map.density);
    // chat and terminal on hover. With one line, when it runs next sits at the right of the
    // name and makes way for the hover buttons. The dot, the question badge and the selected
    // fill are the same at every height, and so is what VoiceOver reads.
    component AgentRow: Item {
        id: row
        property var agent
        property bool first: false
        property bool previousLit: false
        readonly property int lines: 3 - map.density
        readonly property int textTop: lines === 1 ? Math.round((height - Mac.lineHeight.body) / 2) : 8
        readonly property bool selected: tab.currentId === agent.id && (tab.panelShown || tab.activeFocus)
        readonly property bool lit: hover.hovered || selected
        readonly property var last: tab.lastMessage(agent.id)
        readonly property bool busy: kit.agentAsking.indexOf(agent.id) >= 0

        Rectangle {
            anchors.fill: parent
            radius: Mac.radius.row
            color: row.selected ? theme.fillSelected : theme.fillHover
            visible: row.lit
        }
        Rectangle {
            visible: !row.first && !row.lit && !row.previousLit
            x: 28
            width: parent.width - 38
            height: 1
            color: theme.separator
        }
        MacStatusDot { x: 10; y: row.textTop + 5; status: macAgents.dotStatus(row.agent) }
        Column {
            x: 28
            y: row.textTop
            width: parent.width - 38
            Item {
                width: parent.width
                height: Mac.lineHeight.body
                MacText {
                    width: parent.width - tools.width - (tools.width > 0 ? 8 : 0)
                    role: "bodyMedium"
                    color: row.agent.state === "off" ? theme.text2 : theme.text
                    text: row.agent.name
                    elide: Text.ElideRight
                }
                Row {
                    id: tools
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6
                    MacText {
                        visible: row.lines === 1 && !hover.hovered
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, Math.round(row.width * 0.42))
                        role: "callout"
                        secondary: true
                        tabular: true
                        text: row.busy ? qsTr("Thinking…") : macAgents.shortLine(row.agent)
                        elide: Text.ElideRight
                        Accessible.ignored: true   // the row's own name says when it ran and runs next
                    }
                    MacBadge {
                        id: badge
                        anchors.verticalCenter: parent.verticalCenter
                        count: tab.questionsFor(row.agent.id)
                    }
                    MacIconButton {
                        visible: hover.hovered
                        anchors.verticalCenter: parent.verticalCenter
                        width: 22; height: 20
                        small: true
                        icon: "bubble"
                        toolTip: qsTr("Ask or tell %1").arg(row.agent.name)
                        onClicked: tab.openPanel(row.agent.id, true)
                    }
                    MacIconButton {
                        visible: hover.hovered
                        anchors.verticalCenter: parent.verticalCenter
                        width: 22; height: 20
                        small: true
                        icon: "terminal"
                        toolTip: qsTr("Talk to %1 in a terminal: a Claude session that knows it").arg(row.agent.name)
                        onClicked: tab.talk(row.agent.id)
                    }
                }
            }
            MacText {
                visible: row.lines >= 2
                width: parent.width
                topPadding: 1
                role: "callout"
                secondary: true
                tabular: true
                text: row.busy && row.lines === 2 ? qsTr("Thinking…") : macAgents.runLine(row.agent)
                elide: Text.ElideRight
            }
            MacText {
                visible: row.lines >= 3
                width: parent.width
                topPadding: 3
                role: "callout"
                color: row.agent.state === "failed" && !row.agent.summary && !row.busy ? theme.dangerText : theme.text2
                text: row.busy ? qsTr("Thinking…")
                    : row.last && row.last.who === "agent" ? "↳ " + row.last.text.replace(/\s+/g, " ")
                    : tab.summaryOf(row.agent)
                elide: Text.ElideRight
            }
        }
        HoverHandler { id: hover }
        TapHandler { onTapped: { tab.forceActiveFocus(); tab.openPanel(row.agent.id) } }
        Accessible.role: Accessible.Button
        Accessible.name: [row.agent.name, macAgents.runLine(row.agent), tab.summaryOf(row.agent)].filter(function (x) { return !!x }).join(", ")
        Accessible.selected: row.selected
        Accessible.onPressAction: { tab.forceActiveFocus(); tab.openPanel(row.agent.id) }
    }
}
