import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Shapes

// The agents as a map: the Jarvis core in the middle (the review of the
// agents sits behind it) and the agents in blocks around it by what they're
// for, left and right. Which agent goes in which block comes from
// jarvis-agents (your agents-view.json, else the kit's defaults). Each block
// has one tie to the core, and the ties carry what is going on:
//   improve   core → agent          (blue; the cyan accent in HUD)
//   note      agent → core → agent  (violet)
//   update    you → agent           (a quick chat waiting for its reply)
//   question  agent → core          (amber: a question for you)
// Dashed with a moving dot while something waits; plain otherwise. The core's
// rings turn only while something is happening. In the HUD look the blocks
// and cards get corner brackets, a faint grid sits behind and the core is the
// full reactor; in Plain it is all drawn in the window's own colours.
Item {
    id: map

    readonly property color tieColor: tab.tint(tab.accent, 0.16)
    readonly property color glass: tab.hud ? Qt.rgba(0.02, 0.07, 0.11, 0.86) : tab.bg

    // ------------------------------------------------------------ blocks
    // Narrow: the blocks one under the other, without the core.
    readonly property bool stacked: width < 700
    // The kit's own block titles read in your language; a title you gave a
    // block (in agents-view.json) shows as you wrote it.
    function blockTitle(g) {
        void translator.language
        const own = { day: ["Your day", qsTr("Your day")], reports: ["Reports", qsTr("Reports")],
                      system: ["System", qsTr("System")], other: ["Other", qsTr("Other")] }[g.key]
        if (own && (!g.title || g.title === own[0])) return own[1]
        return g.title || g.key
    }
    readonly property var blocks: {
        const out = []
        for (const g of tab.groups) {
            const agents = tab.agents.filter(function (a) { return a.group === g.key })
            if (agents.length)
                out.push({ key: g.key, title: blockTitle(g), side: map.stacked ? 0 : g.side, agents: agents })
        }
        return out
    }

    // Layout: two side columns of blocks and the core in the middle column.
    readonly property real pad: 8
    readonly property real gap: 8
    readonly property real headH: 30
    readonly property real blockGap: 14
    readonly property real sideW: stacked ? width : Math.max(240, Math.min(600, (width - 260) / 2))
    readonly property int cols: sideW >= 430 ? 2 : 1
    readonly property real tileW: (sideW - 2 * pad - (cols - 1) * gap) / cols
    readonly property var sideRows: {
        const r = [0, 0], n = [0, 0]
        for (const b of blocks) { r[b.side] += Math.ceil(b.agents.length / cols); n[b.side]++ }
        return { rows: r, count: n }
    }
    // Cards share the height there is, but never get smaller than readable;
    // past that the map scrolls.
    readonly property real tileH: {
        let h = 84
        for (let s = 0; s < 2; ++s) {
            const rows = sideRows.rows[s], n = sideRows.count[s]
            if (!rows) continue
            const room = height - 2 * pad - n * (headH + pad) - (n - 1) * blockGap - rows * gap
            h = Math.min(h, room / rows)
        }
        return Math.max(66, h)
    }
    readonly property bool tight: tileH < 80
    function blockHeight(b) { const rows = Math.ceil(b.agents.length / cols); return headH + rows * tileH + (rows - 1) * gap + 2 * pad }
    readonly property var placed: {
        const out = [], h = [0, 0]
        for (const b of blocks) h[b.side] += blockHeight(b)
        for (let s = 0; s < 2; ++s) {
            const n = blocks.filter(function (b) { return b.side === s }).length
            h[s] += Math.max(0, n - 1) * blockGap
        }
        const total = Math.max(h[0], h[1])
        const y = [Math.max(pad, (Math.max(height, total + 2 * pad) - h[0]) / 2),
                   Math.max(pad, (Math.max(height, total + 2 * pad) - h[1]) / 2)]
        for (const b of blocks) {
            const bh = blockHeight(b)
            out.push({ block: b, x: b.side === 0 ? 0 : width - sideW, y: y[b.side], w: sideW, h: bh })
            y[b.side] += bh + blockGap
        }
        return out
    }
    readonly property real contentH: {
        let m = height
        for (const p of placed) m = Math.max(m, p.y + p.h + pad)
        return m
    }

    readonly property real cx: width / 2
    readonly property real cy: canvas.height / 2
    readonly property real coreRoom: stacked ? 0 : Math.min((width - 2 * sideW) / 2 - 10, height / 2 - 14)
    readonly property bool showCore: !stacked && coreRoom > 60

    // What's moving between the core and one block.
    function linksForBlock(b) {
        const r = { inbound: "", outbound: "", waiting: false, count: 0, latest: null }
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
            r.count++
            if (!r.latest) r.latest = s
        }
        for (const id of kit.agentAsking)
            if (ids.indexOf(id) >= 0) { r.inbound = "update"; r.waiting = true }
        return r
    }
    function kindColor(k) {
        return k === "note" ? tab.noteColor : k === "question" ? tab.askColor : k === "update" ? tab.updateColor : tab.improveColor
    }
    // The same counts as the header and the Suggestions button: questions
    // waiting for you, and everything that wants something from you.
    readonly property int questions: tab.questionsWaiting.length
    readonly property int waitingCount: tab.waitingItems.length
    readonly property bool anyRunning: tab.agents.some(function (a) { return a.state === "running" })

    // The core's state: amber while a review runs,
    // amber-orange when a question waits for you, the accent otherwise.
    readonly property color coreColor: kit.reviewRunning ? tab.thinkColor : questions > 0 ? tab.askColor : tab.accent
    readonly property bool motion: (kit.reviewRunning || questions > 0 || anyRunning) && map.visible && tab.animate

    // Keeps an agent's card in view (the arrow keys move past the fold).
    function ensureVisible(id) {
        for (const p of placed) {
            const i = p.block.agents.findIndex(function (a) { return a.id === id })
            if (i < 0) continue
            const top = p.y + headH + pad + Math.floor(i / cols) * (tileH + gap)
            const bottom = top + tileH
            if (top < flick.contentY) flick.contentY = Math.max(0, top - pad)
            else if (bottom > flick.contentY + flick.height)
                flick.contentY = Math.min(flick.contentHeight - flick.height, bottom - flick.height + pad)
            return
        }
    }

    Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: canvas.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

    Item {
        id: canvas
        width: map.width
        height: map.contentH

    // ---------------------------------------------------------- backdrop
    // A faint HUD grid and a vignette that keeps the middle clear.
    Item {
        anchors.fill: parent
        z: -1
        visible: tab.hud
        Repeater {
            model: Math.ceil(canvas.width / 80)
            Rectangle { required property int index; x: index * 80; width: 1; height: canvas.height; color: tab.tint(tab.accent, 0.035) }
        }
        Repeater {
            model: Math.ceil(canvas.height / 80)
            Rectangle { required property int index; y: index * 80; height: 1; width: canvas.width; color: tab.tint(tab.accent, 0.035) }
        }
        Shape {
            anchors.fill: parent
            visible: map.showCore
            ShapePath {
                strokeColor: "transparent"
                fillGradient: RadialGradient {
                    centerX: map.cx; centerY: map.cy
                    centerRadius: Math.max(canvas.width, canvas.height) * 0.7
                    focalX: centerX; focalY: centerY
                    GradientStop { position: 0.0; color: tab.tint(map.coreColor, 0.06) }
                    GradientStop { position: 0.45; color: "transparent" }
                    GradientStop { position: 1.0; color: Qt.rgba(0.0, 0.02, 0.05, 0.6) }
                }
                startX: 0; startY: 0
                PathLine { x: canvas.width; y: 0 }
                PathLine { x: canvas.width; y: canvas.height }
                PathLine { x: 0; y: canvas.height }
                PathLine { x: 0; y: 0 }
            }
        }
    }

    // --------------------------------------------------------------- ties
    // One tie from the core to each block, entering the block at its inner edge.
    Repeater {
        model: map.showCore ? map.placed : []
        delegate: Item {
            id: tie
            required property var modelData
            anchors.fill: parent
            readonly property var links: map.linksForBlock(modelData.block)
            readonly property point p: Qt.point(modelData.block.side === 0 ? modelData.x + modelData.w : modelData.x,
                                                modelData.y + Math.min(modelData.h / 2, 60))
            readonly property bool active: links.inbound !== "" || links.outbound !== ""
            readonly property color tint: map.kindColor(links.outbound === "question" ? "question" : links.inbound || links.outbound)

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: tie.active ? tie.tint : map.tieColor
                    strokeWidth: tie.active ? 2 : 1.2
                    strokeStyle: tie.active && tie.links.waiting ? ShapePath.DashLine : ShapePath.SolidLine
                    dashPattern: [4, 3]
                    fillColor: "transparent"
                    startX: map.cx; startY: map.cy
                    PathLine { x: tie.p.x; y: tie.p.y }
                }
            }
            // A node where the tie meets the block.
            Rectangle {
                width: 8; height: 8; radius: 4
                x: tie.p.x - 4; y: tie.p.y - 4
                color: tab.bg
                border.color: tie.active ? tie.tint : tab.tint(tab.accent, tab.hud ? 0.5 : 0.6)
                border.width: 1.5
            }
            Pulse {
                visible: tie.links.inbound !== "" && tie.links.waiting
                from: Qt.point(map.cx, map.cy); to: tie.p
                color: map.kindColor(tie.links.inbound)
            }
            Pulse {
                visible: tie.links.outbound !== "" && tie.links.waiting
                from: tie.p; to: Qt.point(map.cx, map.cy)
                color: map.kindColor(tie.links.outbound)
                phase: 0.5
            }
        }
    }

    // ------------------------------------------------------- Jarvis CORE
    // The Jarvis HUD reactor, scaled to the middle column between the blocks.
    // Click: the suggestions (improvements, notes between agents, questions).
    Item {
        id: core
        visible: map.showCore
        readonly property real design: 300                    // drawn at 300 px, then scaled
        readonly property real k: Math.max(0.45, Math.min(1, 2 * map.coreRoom / design))
        readonly property real speed: kit.reviewRunning ? 0.35 : 1.0  // spins up while a review runs
        width: design; height: design
        x: map.cx - width / 2
        y: map.cy - height / 2
        scale: k

        // A dark disc, so the ties end at the rim instead of running through the reactor.
        Rectangle {
            anchors.centerIn: parent
            width: 296; height: 296; radius: 148
            color: tab.hud ? tab.bg : tab.plate
            opacity: tab.hud ? 0.92 : 1
            border.width: tab.hud ? 0 : 1
            border.color: tab.line
        }

        // outer hairline and glow
        Arc { anchors.centerIn: parent; r: 146; sweep: 360; w: 1; c: tab.tint(tab.accent, 0.3) }
        Arc { anchors.centerIn: parent; r: 141; sweep: 360; w: 6; c: tab.tint(map.coreColor, coreHover.hovered ? 0.14 : 0.07) }

        // segmented outer ring
        Item {
            anchors.fill: parent
            RotationAnimation on rotation { from: 0; to: 360; duration: 26000 * core.speed; loops: Animation.Infinite; running: map.motion }
            Repeater {
                model: 3
                Arc { required property int index; anchors.centerIn: parent; r: 132; start: index * 120; sweep: 86; w: 3; c: map.coreColor }
            }
            Repeater {
                model: 3
                Arc { required property int index; anchors.centerIn: parent; r: 132; start: index * 120 + 92; sweep: 6; w: 3; c: tab.tint(map.coreColor, 0.5) }
            }
        }

        // tick ring
        Item {
            anchors.fill: parent
            visible: tab.hud
            RotationAnimation on rotation { from: 360; to: 0; duration: 60000 * core.speed; loops: Animation.Infinite; running: map.motion }
            Repeater {
                model: 72
                Rectangle {
                    required property int index
                    x: core.design / 2 - width / 2; y: core.design / 2 - 120
                    width: index % 6 === 0 ? 2 : 1; height: index % 6 === 0 ? 10 : 5
                    color: tab.tint(tab.accent, index % 6 === 0 ? 0.7 : 0.35)
                    transform: Rotation { origin.x: width / 2; origin.y: 120; angle: index * 5 }
                }
            }
        }

        // heavy inner arcs
        Item {
            anchors.fill: parent
            RotationAnimation on rotation { from: 0; to: 360; duration: 9000 * core.speed; loops: Animation.Infinite; running: map.motion }
            Arc { anchors.centerIn: parent; r: 100; start: 10; sweep: 130; w: 6; c: tab.tint(map.coreColor, 0.75) }
            Arc { anchors.centerIn: parent; r: 100; start: 190; sweep: 130; w: 6; c: tab.tint(map.coreColor, 0.75) }
        }
        Item {
            anchors.fill: parent
            RotationAnimation on rotation { from: 360; to: 0; duration: 14000 * core.speed; loops: Animation.Infinite; running: map.motion }
            visible: tab.hud
            Repeater {
                model: 24
                Arc { required property int index; anchors.centerIn: parent; r: 88; start: index * 15; sweep: 9; w: 2; c: tab.tint(tab.accent, 0.5) }
            }
        }

        // the core itself, breathing while something is happening
        Rectangle {
            anchors.centerIn: parent
            width: 150; height: 150; radius: 75
            color: tab.tint(map.coreColor, tab.hud ? 0.10 : 0.08)
            border.width: 2; border.color: tab.tint(map.coreColor, tab.hud ? 0.8 : 0.7)
            SequentialAnimation on scale {
                running: map.motion; loops: Animation.Infinite
                NumberAnimation { from: 0.97; to: 1.03; duration: 1400; easing.type: Easing.InOutSine }
                NumberAnimation { from: 1.03; to: 0.97; duration: 1400; easing.type: Easing.InOutSine }
            }
            // the triangle, faint behind the words
            Shape {
                anchors.centerIn: parent
                width: 104; height: 94
                visible: tab.hud
                opacity: 0.35
                RotationAnimation on rotation { from: 0; to: 360; duration: 20000 * core.speed; loops: Animation.Infinite; running: map.motion }
                ShapePath {
                    strokeColor: map.coreColor; strokeWidth: 2; fillColor: "transparent"; joinStyle: ShapePath.MiterJoin
                    startX: 52; startY: 2
                    PathLine { x: 102; y: 90 }
                    PathLine { x: 2; y: 90 }
                    PathLine { x: 52; y: 2 }
                }
            }
        }

        // The words: who it is, then what the agents need.
        Column {
            anchors.centerIn: parent
            spacing: 2
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: tab.hud
                text: "J.A.R.V.I.S."
                font.family: tab.font; font.pixelSize: 10; font.letterSpacing: 3
                color: tab.accent; opacity: 0.75
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: tab.hud ? "CORE" : "Jarvis"
                font.family: tab.font; font.pixelSize: tab.hud ? 22 : 24; font.bold: true; font.letterSpacing: tab.hud ? 6 : 0
                color: tab.hud ? map.coreColor : tab.strong
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: kit.reviewRunning ? qsTr("reviewing…")
                      : map.questions > 0 ? qsTr("%n for you", "", map.questions)
                      : map.waitingCount > 0 ? qsTr("suggestions: %1").arg(map.waitingCount) : qsTr("standing by")
                font.family: tab.font; font.pixelSize: tab.hud ? 11 : 12; font.letterSpacing: tab.hud ? 1 : 0
                color: kit.reviewRunning || map.waitingCount > 0 ? map.coreColor : tab.dim
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: !kit.reviewRunning && tab.nextReviewMs > 0
                text: qsTr("next review %1").arg(tab.aheadShort(tab.nextReviewMs))
                font.family: tab.font; font.pixelSize: tab.hud ? 9 : 10
                color: tab.ink
                opacity: tab.hud ? 0.5 : 0.6
            }
        }

        // Only the disc itself takes the mouse, not the square around it.
        Item {
            anchors.centerIn: parent
            width: 296; height: 296
            containmentMask: QtObject {
                function contains(p: point): bool { return Math.hypot(p.x - 148, p.y - 148) <= 148 }
            }
            HoverHandler { id: coreHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: tab.openSuggestions() }
            ToolTip.visible: coreHover.hovered
            ToolTip.text: qsTr("Suggestions: improvements, notes between agents and questions for you")
            ToolTip.delay: 400
        }
    }

    // ------------------------------------------------------------ blocks
    Repeater {
        model: map.placed
        delegate: Item {
            id: blockItem
            required property var modelData
            readonly property var block: modelData.block
            readonly property var links: map.linksForBlock(block)
            // Questions waiting for you here: the header's count, block by block.
            readonly property int waiting: {
                const ids = block.agents.map(function (a) { return a.id })
                return ids.reduce(function (n, id) { return n + tab.questionsFor(id) }, 0)
            }
            x: modelData.x; y: modelData.y
            width: modelData.w; height: modelData.h

            // The block's panel: a faint plate (with long brackets in the HUD).
            Rectangle {
                anchors.fill: parent
                radius: tab.hud ? 0 : Math.max(6, tab.radius)
                color: tab.hud ? tab.tint(tab.accent, 0.025) : tab.plate
                border.width: 1
                border.color: tab.hud ? tab.tint(tab.accent, 0.12) : tab.line
            }
            Repeater {
                model: tab.hud ? 4 : 0
                Bracket {
                    required property int index
                    corner: index
                    len: 22
                    lineWidth: 2
                    color: tab.tint(tab.accent, 0.75)
                    x: corner % 2 === 1 ? blockItem.width - len : 0
                    y: corner >= 2 ? blockItem.height - len : 0
                }
            }

            // Title, how many agents, what's waiting, and the latest thing that went through.
            RowLayout {
                x: map.pad + 6; y: 6
                width: blockItem.width - 2 * map.pad - 12
                height: map.headH - 8
                spacing: 8
                Rectangle { implicitWidth: 3; implicitHeight: 14; radius: tab.hud ? 0 : 1.5; color: tab.accent }
                Text {
                    text: blockItem.block.title
                    textFormat: Text.PlainText
                    font.family: tab.font; font.pixelSize: tab.hud ? 12 : 13; font.bold: true; font.letterSpacing: tab.hud ? 3 : 0
                    font.capitalization: tab.hud ? Font.AllUppercase : Font.MixedCase
                    color: tab.hud ? tab.accent : tab.strong
                }
                Text {
                    text: blockItem.block.agents.length
                    font.family: tab.font; font.pixelSize: tab.hud ? 10 : 11
                    color: tab.hud ? tab.accent : tab.dim; opacity: tab.hud ? 0.5 : 1
                }
                Text {
                    visible: blockItem.waiting > 0
                    text: qsTr("%n waiting", "", blockItem.waiting)
                    font.family: tab.font; font.pixelSize: 10
                    color: tab.askColor
                }
                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignRight
                    visible: !!blockItem.links.latest
                    text: blockItem.links.latest ? blockItem.links.latest.title : ""
                    textFormat: Text.PlainText
                    font.family: tab.font; font.pixelSize: tab.hud ? 9 : 10; font.letterSpacing: tab.hud ? 0.5 : 0
                    color: blockItem.links.latest ? map.kindColor(blockItem.links.latest.kind) : tab.ink
                    opacity: 0.8
                    elide: Text.ElideRight
                    HoverHandler { id: latestHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: tab.openSuggestions() }
                    ToolTip.visible: latestHover.hovered && !!blockItem.links.latest
                    ToolTip.text: blockItem.links.latest ? tab.flat(blockItem.links.latest.title) : ""
                    ToolTip.delay: 300
                }
                Item { Layout.fillWidth: true; visible: !blockItem.links.latest }
            }

            Grid {
                x: map.pad; y: map.headH + map.pad
                columns: map.cols
                spacing: map.gap
                Repeater {
                    model: blockItem.block.agents
                    delegate: AgentTile {
                        required property var modelData
                        agent: modelData
                        width: map.tileW
                        height: map.tileH
                    }
                }
            }
        }
    }

    }   // canvas
    }   // Flickable

    // ------------------------------------------------------------ legend
    // Under the core, in the middle column, clear of the blocks.
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 6
        visible: map.showCore && map.coreRoom > 80 && map.height > 420
        Repeater {
            model: [[tab.improveColor, qsTr("improve")], [tab.noteColor, qsTr("note between agents")],
                    [tab.askColor, qsTr("question for you")], [tab.updateColor, qsTr("your message")]]
            delegate: Row {
                required property var modelData
                spacing: 5
                height: 14
                Rectangle { width: 14; height: tab.hud ? 2 : 3; radius: tab.hud ? 0 : 1.5; color: modelData[0]; anchors.verticalCenter: parent.verticalCenter }
                Text { text: modelData[1]; font.family: tab.font; font.pixelSize: tab.hud ? 10 : 11; font.letterSpacing: tab.hud ? 1 : 0; color: tab.hud ? tab.accent : tab.ink; opacity: tab.hud ? 0.55 : 0.7 }
            }
        }
    }

    // An arc of a circle, as the Jarvis HUD draws them.
    component Arc: Shape {
        property real r: 100
        property real start: 0
        property real sweep: 90
        property real w: 2
        property color c: tab.accent
        width: 2 * (r + w); height: width
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: c; strokeWidth: w; fillColor: "transparent"; capStyle: ShapePath.FlatCap
            PathAngleArc { centerX: r + w; centerY: r + w; radiusX: r; radiusY: r; startAngle: start; sweepAngle: sweep }
        }
    }

    // A HUD corner bracket: 0 top left, 1 top right, 2 bottom left, 3 bottom right.
    component Bracket: Shape {
        property int corner: 0
        property real len: 14
        property real lineWidth: 1.5
        property color color: tab.accent
        readonly property bool isRight: corner % 2 === 1
        readonly property bool isBottom: corner >= 2
        width: len; height: len
        ShapePath {
            strokeColor: color; strokeWidth: lineWidth; fillColor: "transparent"
            startX: isRight ? 0 : len; startY: isBottom ? len : 0
            PathLine { x: isRight ? len : 0; y: isBottom ? len : 0 }
            PathLine { x: isRight ? len : 0; y: isBottom ? 0 : len }
        }
    }

    // A dot travelling along a tie, from → to, over and over.
    component Pulse: Rectangle {
        id: pulse
        property point from
        property point to
        property real phase: 0
        property real t: 0
        width: 8; height: 8; radius: 4
        x: from.x + (to.x - from.x) * ((t + phase) % 1) - width / 2
        y: from.y + (to.y - from.y) * ((t + phase) % 1) - height / 2
        NumberAnimation on t { running: pulse.visible && tab.animate; from: 0; to: 1; duration: 1800; loops: Animation.Infinite }
    }

    // One agent as a small bracketed glass card.
    component AgentTile: Item {
        id: tile
        property var agent
        readonly property bool selected: tab.currentId === agent.id
        readonly property var last: tab.lastMessage(agent.id)
        readonly property bool busy: kit.agentAsking.indexOf(agent.id) >= 0
        readonly property color edge: selected ? tab.accent : nodeHover.hovered ? tab.tint(tab.accent, 0.7) : tab.tint(tab.accent, 0.4)
        readonly property bool replied: tile.busy || (!!tile.last && tile.last.who === "agent")

        HoverHandler { id: nodeHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: tab.openPanel(tile.agent.id) }

        // A card: dark glass with corner brackets in the HUD, a quiet box in Plain.
        Rectangle {
            anchors.fill: parent
            radius: tab.hud ? 0 : Math.max(4, tab.radius)
            color: tab.hud ? map.glass : nodeHover.hovered ? tab.plateHover : map.glass
            border.width: tab.hud || !tile.selected ? 1 : 2
            border.color: tab.hud ? tab.tint(tab.accent, tile.selected ? 0.35 : nodeHover.hovered ? 0.2 : 0.1)
                                  : tile.selected ? tab.accent : nodeHover.hovered ? tab.tint(tab.accent, 0.5) : tab.line
        }
        Repeater {
            model: tab.hud ? 4 : 0
            Bracket {
                required property int index
                corner: index
                len: 14
                lineWidth: tile.selected ? 2 : 1.5
                color: tile.edge
                x: corner % 2 === 1 ? tile.width - len : 0
                y: corner >= 2 ? tile.height - len : 0
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 8
            spacing: 3

            // Status and name; the quick chat and the terminal on the right.
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                AgentDot { status: tile.agent.state }
                Text {
                    Layout.fillWidth: true
                    text: tile.agent.name
                    textFormat: Text.PlainText
                    font.family: tab.font
                    font.pixelSize: tab.hud ? 11 : 13
                    font.bold: true
                    font.letterSpacing: tab.hud ? 1.5 : 0
                    font.capitalization: tab.hud ? Font.AllUppercase : Font.MixedCase
                    color: tile.selected && tab.hud ? tab.accent : tab.strong
                    elide: Text.ElideRight
                }
                AgentBadge { count: tab.questionsFor(tile.agent.id) }
                AgentIconButton {
                    icon: "chat"
                    tip: qsTr("Ask or tell %1").arg(tile.agent.name)
                    onClicked: tab.openPanel(tile.agent.id, true)
                }
                AgentIconButton {
                    icon: "terminal"
                    tip: qsTr("Talk to %1 in a terminal: a Claude session that knows it").arg(tile.agent.name)
                    onClicked: tab.talk(tile.agent.id)
                }
            }

            // When it ran, when it runs next.
            Text {
                Layout.fillWidth: true
                text: tab.runLine(tile.agent)
                font.family: tab.font
                font.pixelSize: tab.hud ? 10 : 11
                color: tab.hud ? tab.accent : tab.dim
                opacity: tab.hud ? 0.6 : 1
                elide: Text.ElideRight
            }

            // What it did, or its latest reply in the quick chat.
            Text {
                Layout.fillWidth: true
                Layout.fillHeight: true
                text: tile.busy ? "↳ " + qsTr("thinking…")
                      : tile.last && tile.last.who === "agent" ? "↳ " + tile.last.text.replace(/\s+/g, " ")
                      : tab.summaryOf(tile.agent)
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                elide: Text.ElideRight
                maximumLineCount: map.tight ? 1 : 2
                font.family: tab.font
                font.pixelSize: tab.hud ? 11 : 12
                color: tile.replied ? (tile.last && tile.last.failed ? tab.bad : tab.replyColor)
                     : tile.agent.state === "failed" && !tile.agent.summary ? tab.bad : tab.ink
                opacity: tile.agent.summary || tile.replied ? 0.85 : tile.agent.state === "failed" ? 0.9 : 0.5
                verticalAlignment: Text.AlignTop
            }
        }
    }
}
