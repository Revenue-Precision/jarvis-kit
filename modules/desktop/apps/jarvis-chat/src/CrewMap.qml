import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Shapes

// The agents as a map, in the Jarvis HUD look (from Crew): the Jarvis CORE in
// the middle (the council reviews the agents behind it) and the agents in
// bracketed blocks around it by what they're for, left and right. Which agent
// goes in which block comes from jarvis-crew (your crew.json, else the kit's
// defaults). Each block has one tie to the core, and the ties carry what is
// going on:
//   improve   core → agent          (cyan)
//   note      agent → core → agent  (purple)
//   update    you → agent           (white: a quick chat waiting for its reply)
//   question  agent → core          (amber: a question for you)
// Dashed with a moving dot while something waits; plain otherwise. The core's
// rings turn only while something is happening, like the HUD.
Item {
    id: map

    readonly property color tieColor: crew.tint(crew.cyan, 0.16)
    readonly property color glass: Qt.rgba(0.02, 0.07, 0.11, 0.86)

    // ------------------------------------------------------------ blocks
    // Narrow: the blocks one under the other, without the core.
    readonly property bool stacked: width < 700
    readonly property var blocks: {
        const out = []
        for (const g of crew.groups) {
            const agents = crew.agents.filter(function (a) { return a.group === g.key })
            if (agents.length)
                out.push({ key: g.key, title: g.key === "other" ? qsTr("Other") : g.title,
                           side: map.stacked ? 0 : g.side, agents: agents })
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
        for (const s of kit.crewSuggestions) {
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
        for (const id of kit.crewAsking)
            if (ids.indexOf(id) >= 0) { r.inbound = "update"; r.waiting = true }
        return r
    }
    function kindColor(k) {
        return k === "note" ? crew.noteColor : k === "question" ? crew.askColor : k === "update" ? crew.updateColor : crew.cyan
    }
    readonly property int questions: kit.crewSuggestions.filter(function (s) { return s.kind === "question" }).length
    readonly property int waitingCount: kit.crewSuggestions.length
    readonly property bool anyRunning: crew.agents.some(function (a) { return a.state === "running" })

    // The core's state, in the HUD's colours: amber while the council thinks,
    // amber-orange when a question waits for you, cyan otherwise.
    readonly property color coreColor: kit.councilRunning ? crew.thinkColor : questions > 0 ? crew.askColor : crew.cyan
    readonly property bool motion: (kit.councilRunning || questions > 0 || anyRunning) && map.visible && crew.animate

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
        Repeater {
            model: Math.ceil(canvas.width / 80)
            Rectangle { required property int index; x: index * 80; width: 1; height: canvas.height; color: crew.tint(crew.cyan, 0.035) }
        }
        Repeater {
            model: Math.ceil(canvas.height / 80)
            Rectangle { required property int index; y: index * 80; height: 1; width: canvas.width; color: crew.tint(crew.cyan, 0.035) }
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
                    GradientStop { position: 0.0; color: crew.tint(map.coreColor, 0.06) }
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
                color: crew.bg
                border.color: tie.active ? tie.tint : crew.tint(crew.cyan, 0.5)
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
        readonly property real speed: kit.councilRunning ? 0.35 : 1.0  // spins up while the council thinks
        width: design; height: design
        x: map.cx - width / 2
        y: map.cy - height / 2
        scale: k

        // A dark disc, so the ties end at the rim instead of running through the reactor.
        Rectangle {
            anchors.centerIn: parent
            width: 296; height: 296; radius: 148
            color: crew.bg
            opacity: 0.92
        }

        // outer hairline and glow
        Arc { anchors.centerIn: parent; r: 146; sweep: 360; w: 1; c: crew.tint(crew.cyan, 0.3) }
        Arc { anchors.centerIn: parent; r: 141; sweep: 360; w: 6; c: crew.tint(map.coreColor, coreHover.hovered ? 0.14 : 0.07) }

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
                Arc { required property int index; anchors.centerIn: parent; r: 132; start: index * 120 + 92; sweep: 6; w: 3; c: crew.tint(map.coreColor, 0.5) }
            }
        }

        // tick ring
        Item {
            anchors.fill: parent
            RotationAnimation on rotation { from: 360; to: 0; duration: 60000 * core.speed; loops: Animation.Infinite; running: map.motion }
            Repeater {
                model: 72
                Rectangle {
                    required property int index
                    x: core.design / 2 - width / 2; y: core.design / 2 - 120
                    width: index % 6 === 0 ? 2 : 1; height: index % 6 === 0 ? 10 : 5
                    color: crew.tint(crew.cyan, index % 6 === 0 ? 0.7 : 0.35)
                    transform: Rotation { origin.x: width / 2; origin.y: 120; angle: index * 5 }
                }
            }
        }

        // heavy inner arcs
        Item {
            anchors.fill: parent
            RotationAnimation on rotation { from: 0; to: 360; duration: 9000 * core.speed; loops: Animation.Infinite; running: map.motion }
            Arc { anchors.centerIn: parent; r: 100; start: 10; sweep: 130; w: 6; c: crew.tint(map.coreColor, 0.75) }
            Arc { anchors.centerIn: parent; r: 100; start: 190; sweep: 130; w: 6; c: crew.tint(map.coreColor, 0.75) }
        }
        Item {
            anchors.fill: parent
            RotationAnimation on rotation { from: 360; to: 0; duration: 14000 * core.speed; loops: Animation.Infinite; running: map.motion }
            Repeater {
                model: 24
                Arc { required property int index; anchors.centerIn: parent; r: 88; start: index * 15; sweep: 9; w: 2; c: crew.tint(crew.cyan, 0.5) }
            }
        }

        // the core itself, breathing while something is happening
        Rectangle {
            anchors.centerIn: parent
            width: 150; height: 150; radius: 75
            color: crew.tint(map.coreColor, 0.10)
            border.width: 2; border.color: crew.tint(map.coreColor, 0.8)
            SequentialAnimation on scale {
                running: map.motion; loops: Animation.Infinite
                NumberAnimation { from: 0.97; to: 1.03; duration: 1400; easing.type: Easing.InOutSine }
                NumberAnimation { from: 1.03; to: 0.97; duration: 1400; easing.type: Easing.InOutSine }
            }
            // the triangle, faint behind the words
            Shape {
                anchors.centerIn: parent
                width: 104; height: 94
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
                text: "J.A.R.V.I.S."
                font.family: crew.font; font.pixelSize: 10; font.letterSpacing: 3
                color: crew.cyan; opacity: 0.75
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "CORE"
                font.family: crew.font; font.pixelSize: 22; font.bold: true; font.letterSpacing: 6
                color: map.coreColor
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: kit.councilRunning ? qsTr("reviewing…")
                      : map.questions > 0 ? qsTr("%n for you", "", map.questions)
                      : map.waitingCount > 0 ? qsTr("%n waiting", "", map.waitingCount) : qsTr("standing by")
                font.family: crew.font; font.pixelSize: 11; font.letterSpacing: 1
                color: kit.councilRunning || map.waitingCount > 0 ? map.coreColor : crew.dim
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: !kit.councilRunning && crew.nextReviewMs > 0
                text: qsTr("next review %1").arg(crew.aheadShort(crew.nextReviewMs))
                font.family: crew.font; font.pixelSize: 9
                color: crew.text
                opacity: 0.5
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
            TapHandler { onTapped: crew.openSuggestions() }
            ToolTip.visible: coreHover.hovered
            ToolTip.text: qsTr("The council's suggestions: improvements, notes between agents and questions for you")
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
            readonly property int waiting: {
                let n = 0
                for (const a of block.agents) n += a.questions
                return n
            }
            x: modelData.x; y: modelData.y
            width: modelData.w; height: modelData.h

            // The block's panel: a faint plate with long HUD brackets.
            Rectangle {
                anchors.fill: parent
                color: crew.tint(crew.cyan, 0.025)
                border.width: 1
                border.color: crew.tint(crew.cyan, 0.12)
            }
            Repeater {
                model: 4
                Bracket {
                    required property int index
                    corner: index
                    len: 22
                    lineWidth: 2
                    color: crew.tint(crew.cyan, 0.75)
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
                Rectangle { implicitWidth: 3; implicitHeight: 14; color: crew.cyan }
                Text {
                    text: blockItem.block.title
                    font.family: crew.font; font.pixelSize: 12; font.bold: true; font.letterSpacing: 3
                    font.capitalization: Font.AllUppercase
                    color: crew.cyan
                }
                Text {
                    text: blockItem.block.agents.length
                    font.family: crew.font; font.pixelSize: 10
                    color: crew.cyan; opacity: 0.5
                }
                Text {
                    visible: blockItem.waiting > 0
                    text: qsTr("%n waiting", "", blockItem.waiting)
                    font.family: crew.font; font.pixelSize: 10
                    color: crew.askColor
                }
                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignRight
                    visible: !!blockItem.links.latest
                    text: blockItem.links.latest ? blockItem.links.latest.title : ""
                    font.family: crew.font; font.pixelSize: 9; font.letterSpacing: 0.5
                    color: blockItem.links.latest ? map.kindColor(blockItem.links.latest.kind) : crew.text
                    opacity: 0.8
                    elide: Text.ElideRight
                    HoverHandler { id: latestHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: crew.openSuggestions() }
                    ToolTip.visible: latestHover.hovered && !!blockItem.links.latest
                    ToolTip.text: blockItem.links.latest ? blockItem.links.latest.title : ""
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
            model: [[crew.cyan, qsTr("improve")], [crew.noteColor, qsTr("note between agents")],
                    [crew.askColor, qsTr("question for you")], [crew.updateColor, qsTr("your message")]]
            delegate: Row {
                required property var modelData
                spacing: 5
                height: 14
                Rectangle { width: 14; height: 2; color: modelData[0]; anchors.verticalCenter: parent.verticalCenter }
                Text { text: modelData[1]; font.family: crew.font; font.pixelSize: 10; font.letterSpacing: 1; color: crew.cyan; opacity: 0.55 }
            }
        }
    }

    // An arc of a circle, as the Jarvis HUD draws them.
    component Arc: Shape {
        property real r: 100
        property real start: 0
        property real sweep: 90
        property real w: 2
        property color c: crew.cyan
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
        property color color: crew.cyan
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
        NumberAnimation on t { running: pulse.visible && crew.animate; from: 0; to: 1; duration: 1800; loops: Animation.Infinite }
    }

    // One agent as a small bracketed glass card.
    component AgentTile: Item {
        id: tile
        property var agent
        readonly property bool selected: crew.currentId === agent.id
        readonly property var last: crew.lastMessage(agent.id)
        readonly property bool busy: kit.crewAsking.indexOf(agent.id) >= 0
        readonly property color edge: selected ? crew.cyan : nodeHover.hovered ? crew.tint(crew.cyan, 0.7) : crew.tint(crew.cyan, 0.4)

        HoverHandler { id: nodeHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: crew.openPanel(tile.agent.id) }

        // Dark glass plate with HUD corner brackets.
        Rectangle {
            anchors.fill: parent
            color: map.glass
            border.width: 1
            border.color: crew.tint(crew.cyan, tile.selected ? 0.35 : nodeHover.hovered ? 0.2 : 0.1)
        }
        Repeater {
            model: 4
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
                CrewDot { status: tile.agent.state }
                Text {
                    Layout.fillWidth: true
                    text: tile.agent.name
                    font.family: crew.font
                    font.pixelSize: 11
                    font.bold: true
                    font.letterSpacing: 1.5
                    font.capitalization: Font.AllUppercase
                    color: tile.selected ? crew.cyan : crew.text
                    elide: Text.ElideRight
                }
                CrewBadge { count: tile.agent.questions }
                CrewIconButton {
                    icon: "chat"
                    tip: qsTr("Ask or tell %1").arg(tile.agent.name)
                    onClicked: crew.openPanel(tile.agent.id, true)
                }
                CrewIconButton {
                    icon: "terminal"
                    tip: qsTr("Talk to %1 in a terminal: a Claude session that knows it").arg(tile.agent.name)
                    onClicked: crew.talk(tile.agent.id)
                }
            }

            // When it ran, when it runs next.
            Text {
                Layout.fillWidth: true
                text: crew.runLine(tile.agent)
                font.family: crew.font
                font.pixelSize: 10
                color: crew.cyan
                opacity: 0.6
                elide: Text.ElideRight
            }

            // What it did, or its latest reply in the quick chat.
            Text {
                Layout.fillWidth: true
                Layout.fillHeight: true
                text: tile.busy ? "↳ " + qsTr("thinking…")
                      : tile.last && tile.last.who === "agent" ? "↳ " + tile.last.text.replace(/\s+/g, " ")
                      : crew.summaryOf(tile.agent)
                wrapMode: Text.Wrap
                elide: Text.ElideRight
                maximumLineCount: map.tight ? 1 : 2
                font.family: crew.font
                font.pixelSize: 11
                color: tile.busy || (tile.last && tile.last.who === "agent") ? (tile.last && tile.last.failed ? crew.bad : "#7cf7d4") : crew.text
                opacity: tile.agent.summary || tile.busy || tile.last ? 0.85 : 0.4
                verticalAlignment: Text.AlignTop
            }
        }
    }
}
