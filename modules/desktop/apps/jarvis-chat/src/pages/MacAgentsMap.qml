import QtQuick
import QtQuick.Shapes
import ".."
import "../mac"

// Agents › Map on a Mac, Plain look (SPEC 4.5): the Jarvis core in the middle, the groups
// around it, and a hairline from the core to each group's header row, dashed orange while a
// question waits, with small dots travelling along it while something is on its way. The
// groups are list cards; a row is three lines (the name with its question badge, when it
// ran and runs next, one line of what it did). A one-line legend sits 24 under the columns.
//
// The Map always keeps that picture, and arranges itself so that every agent is in view
// without scrolling (see `layout`). With the rows as roomy as they can be (three lines,
// then two, then one), it takes the first of these that fits the page:
//   - the groups on the sides agents-view.json gives them, one column each side of the core;
//   - the same two columns with groups moved across, as few as it takes (the columns even out);
//   - three columns: the core in the middle one with a group above it and one below.
// Only when one line a row still isn't enough does it add columns further out (their lines
// pass behind the cards between), and when nothing fits the page scrolls the shortest,
// without the legend.
// A page too narrow for two cards with the core between them (under 720) puts the core on
// top of two columns, with a line down between them: over both, or, when that is too tall,
// over the second one, the first starting beside it. Under 480 the groups stack without it.
Item {
    id: map
    implicitHeight: layout.height

    // The height of the page in view (MacAgents.qml sets it); 0 while it isn't known,
    // and then nothing is made smaller to fit.
    property real fitHeight: 0
    // MacAgents.qml gives the Map the page's whole width. It keeps to a dashboard's
    // width (Mac.size.dashboard), and goes wider only for columns that make everything fit.
    readonly property real baseWidth: Math.min(Mac.size.dashboard, width)

    // A row: three lines, two (no line of what it did) or one (the name, and when it runs next).
    readonly property var rowHeights: [70, 52, 30]
    readonly property int headHeight: 36
    readonly property int groupGap: 16
    readonly property int narrowestColumn: 232
    readonly property int widestColumn: 420
    readonly property int coreSize: 176
    readonly property int coreRoom: 24          // between the core and a group above or below it
    readonly property int coreGap: 256          // the least between the two sides, the core in it
    readonly property int roomyGap: 332         // what SPEC 4.5 draws, while the cards stay wide enough
    readonly property int lane: 44              // between two columns when the core is in one: the lines turn in it
    readonly property int legendRoom: 24 + 16   // 24 under the columns, and its line
    readonly property int sidesFrom: 2 * narrowestColumn + coreGap   // 720: two sides around the core
    readonly property int hubFrom: 3 * narrowestColumn + 2 * lane    // 784: the core's own column between them
    readonly property int treeFrom: 2 * narrowestColumn + groupGap   // 480: the core on top of two columns

    // What `layout` chose.
    readonly property int density: layout.density            // 0: three lines a row, 1: two, 2: one
    readonly property int rowHeight: rowHeights[density]
    readonly property int columns: layout.columns            // columns of groups
    readonly property string arrangement: layout.kind        // sides, hub, tree, corner or stack
    readonly property bool core: layout.core                 // (only a stack has none)
    readonly property bool legend: layout.legend
    readonly property real cardWidth: layout.cardWidth
    readonly property var placed: layout.placed
    // The agents in the order they read, which is the order the arrow keys walk them
    // (tab.ordered): down each column, the columns from left to right.
    readonly property var order: layout.order

    // The kit's own group titles read in your language; one you named reads as you wrote it.
    function blockTitle(g) {
        void translator.language
        const own = { day: ["Your day", qsTr("Your day")], reports: ["Reports", qsTr("Reports")],
                      system: ["System", qsTr("System")], other: ["Other", qsTr("Other")] }[g.key]
        if (own && (!g.title || g.title === own[0])) return own[1]
        return g.title || g.key
    }
    // The groups with agents: the left side's (`side` 0 in agents-view.json), then the right side's.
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
    readonly property var blockOf: {
        const byKey = {}
        for (const b of blocks) byKey[b.key] = b
        return byKey
    }
    readonly property var placeOf: {
        const byKey = {}
        for (const p of placed) byKey[p.block.key] = p
        return byKey
    }
    function groupHeight(b, rowH) { return 4 + headHeight + b.agents.length * rowH + 4 }

    // ---- where the groups go ----
    // An arrangement: `lefts` and `rights` are columns of groups (lists of indexes into
    // `blocks`), from the left of the page to the right; `above` and `below` are the groups
    // over and under the core in its own column (-1: none).
    // How far it is from the sides agents-view.json gives: a group on the other side
    // counts 2, one in the core's column 1.
    function moved(a) {
        let n = 0
        for (const c of a.lefts) for (const i of c) n += blocks[i].side === 0 ? 0 : 2
        for (const c of a.rights) for (const i of c) n += blocks[i].side === 1 ? 0 : 2
        return n + (a.above >= 0 ? 1 : 0) + (a.below >= 0 ? 1 : 0)
    }
    function columnHeight(hs, c) {
        let h = Math.max(0, c.length - 1) * groupGap
        for (const i of c) h += hs[i]
        return h
    }
    function coreColumnHeight(hs, a) {
        return (a.above >= 0 ? hs[a.above] + coreRoom : 0) + coreSize + (a.below >= 0 ? coreRoom + hs[a.below] : 0)
    }
    // Of these arrangements, the one to draw in `room`: among those that fit, the one that
    // moves the fewest groups, then the one whose tallest column is shortest, then the most
    // even; when none fits, the shortest. `overLeft` and `overRight` are what sits over the
    // columns of each side (a core on top).
    function pick(hs, choices, room, overLeft, overRight) {
        let best = null
        for (const a of choices) {
            let tallest = overLeft || overRight ? 0 : coreColumnHeight(hs, a), squares = tallest * tallest
            for (let i = 0; i < a.lefts.length + a.rights.length; ++i) {
                const left = i < a.lefts.length
                const h = (left ? overLeft : overRight) + columnHeight(hs, left ? a.lefts[i] : a.rights[i - a.lefts.length])
                tallest = Math.max(tallest, h)
                squares += h * h
            }
            const fits = tallest <= room, cost = moved(a)
            const better = !best || (fits !== best.fits ? fits
                : fits && cost !== best.cost ? cost < best.cost
                : tallest !== best.tallest ? tallest < best.tallest
                : cost !== best.cost ? cost < best.cost : squares < best.squares)
            if (better) best = { a: a, fits: fits, cost: cost, tallest: tallest, squares: squares }
        }
        return best
    }
    // Every way to split the groups over two columns, each keeping its order.
    function twoColumns(skip) {
        const rest = []
        for (let i = 0; i < blocks.length; ++i) if (skip.indexOf(i) < 0) rest.push(i)
        const out = []
        if (rest.length > 7) {
            // (a great many groups: the sides as given, one split in turns, and one that
            // puts the biggest group first, each on the side with fewer agents so far)
            out.push({ lefts: [rest.filter(function (i) { return blocks[i].side === 0 })],
                       rights: [rest.filter(function (i) { return blocks[i].side === 1 })] })
            out.push({ lefts: [rest.filter(function (i, k) { return k % 2 === 0 })],
                       rights: [rest.filter(function (i, k) { return k % 2 === 1 })] })
            const l = [], r = []
            let nl = 0, nr = 0
            const bySize = rest.slice().sort(function (x, y) { return blocks[y].agents.length - blocks[x].agents.length || x - y })
            for (const i of bySize) {
                const rows = blocks[i].agents.length + 1
                if (nl < nr || (nl === nr && blocks[i].side === 0)) { l.push(i); nl += rows } else { r.push(i); nr += rows }
            }
            const inOrder = function (x, y) { return x - y }
            out.push({ lefts: [l.sort(inOrder)], rights: [r.sort(inOrder)] })
            return out
        }
        for (let bits = 0; bits < (1 << rest.length); ++bits) {
            const l = [], r = []
            for (let k = 0; k < rest.length; ++k) ((bits >> k) & 1 ? r : l).push(rest[k])
            out.push({ lefts: [l], rights: [r] })
        }
        return out
    }
    function sidesChoices() {
        return twoColumns([]).map(function (a) { return { lefts: a.lefts, rights: a.rights, above: -1, below: -1 } })
    }
    // The core's column with one group above it, one below, or both; the rest on two sides.
    function hubChoices() {
        const out = [], n = blocks.length
        for (let above = -1; above < n; ++above)
            for (let below = -1; below < n; ++below) {
                if ((above < 0 && below < 0) || above === below) continue
                if (above >= 0 && below >= 0 && above > below) continue   // (they keep their order)
                for (const a of twoColumns([above, below]))
                    out.push({ lefts: a.lefts, rights: a.rights, above: above, below: below })
            }
        return out
    }
    // (They follow the groups, not the page: made once for each list of groups.)
    readonly property var sidesOptions: sidesChoices()
    readonly property var hubOptions: hubChoices()
    // k columns, the core's in the middle: the tallest group first, each into the column
    // that is shortest so far (its own side's, when two are as short).
    function manyColumns(hs, k) {
        const nl = Math.floor((k - 1) / 2), nr = k - 1 - nl
        const a = { lefts: [], rights: [], above: -1, below: -1 }
        for (let i = 0; i < nl; ++i) a.lefts.push([])
        for (let i = 0; i < nr; ++i) a.rights.push([])
        const byHeight = hs.map(function (h, i) { return i }).sort(function (x, y) { return hs[y] - hs[x] || x - y })
        for (const i of byHeight) {
            let best = null
            const offer = function (h, own, put) { if (!best || h < best.h || (h === best.h && own && !best.own)) best = { h: h, own: own, put: put } }
            a.lefts.forEach(function (c) { offer(columnHeight(hs, c) + (c.length ? groupGap : 0) + hs[i], blocks[i].side === 0, function () { c.push(i) }) })
            a.rights.forEach(function (c) { offer(columnHeight(hs, c) + (c.length ? groupGap : 0) + hs[i], blocks[i].side === 1, function () { c.push(i) }) })
            if (a.above < 0) offer(coreColumnHeight(hs, a) + coreRoom + hs[i], false, function () { a.above = i })
            else if (a.below < 0) offer(coreColumnHeight(hs, a) + coreRoom + hs[i], false, function () { a.below = i })
            best.put()
        }
        for (const c of a.lefts.concat(a.rights)) c.sort(function (x, y) { return x - y })
        if (a.above >= 0 && a.below >= 0 && a.above > a.below) { const t = a.above; a.above = a.below; a.below = t }
        return a
    }
    // An arrangement, drawn across w at density d. `kind`: sides (two columns, the core in
    // the gap between them), hub (the core in a column of its own), tree (the core on top
    // of two columns), corner (the core on top of the second of two columns) or stack (one
    // column, no core).
    function draw(d, kind, a, w) {
        const rowH = rowHeights[d]
        const hs = blocks.map(function (b) { return groupHeight(b, rowH) })
        const nl = a.lefts.length, nr = a.rights.length
        const out = [], order = []
        let cardW, cx, cy, used = w
        const xs = { lefts: [], rights: [] }, top = { left: 0, right: 0 }   // (what a core on top takes)
        if (kind === "stack") {
            cardW = w
            xs.lefts.push(0)
        } else if (kind === "tree" || kind === "corner") {
            cardW = Math.floor((w - groupGap) / 2)
            xs.lefts.push(0); xs.rights.push(cardW + groupGap)
            cx = kind === "tree" ? cardW + groupGap / 2 : cardW + groupGap + cardW / 2
            cy = coreSize / 2
            top.right = coreSize + coreRoom
            if (kind === "tree") top.left = top.right
        } else if (kind === "sides") {
            cardW = Math.max(narrowestColumn, Math.min(widestColumn, Math.floor((w - roomyGap) / 2)))
            xs.lefts.push(0); xs.rights.push(w - cardW)
            cx = w / 2
        } else {
            const k = nl + nr + 1
            cardW = Math.min(widestColumn, Math.floor((w - (k - 1) * lane) / k))
            for (let i = 0; i < nl; ++i) xs.lefts.push(i * (cardW + lane))
            for (let i = 0; i < nr; ++i) xs.rights.push((nl + 1 + i) * (cardW + lane))
            cx = nl * (cardW + lane) + cardW / 2
            used = k * cardW + (k - 1) * lane
        }
        const beside = kind === "sides" || kind === "hub"   // the core among the columns, not over them
        let body = beside ? coreColumnHeight(hs, a) : kind === "stack" ? 0 : coreSize
        for (const c of a.lefts) body = Math.max(body, top.left + columnHeight(hs, c))
        for (const c of a.rights) body = Math.max(body, top.right + columnHeight(hs, c))
        const column = function (c, x, slot, far) {
            let y = top[slot]
            for (const i of c) {
                out.push({ block: blocks[i], x: x, y: y, h: hs[i], slot: slot, far: far })
                y += hs[i] + groupGap
            }
        }
        for (let i = 0; i < nl; ++i) column(a.lefts[i], xs.lefts[i], "left", nl - 1 - i)
        if (beside) {
            // The core at mid-height, or as near it as the groups above and below let it be;
            // they sit coreRoom from it. When that leaves the core's column only a little
            // short of the page's tallest, they keep to the top and the bottom instead, the
            // core half-way between them: the columns then start and end on a line.
            const over = (a.above >= 0 ? hs[a.above] + coreRoom : 0) + coreSize / 2
            const under = (a.below >= 0 ? hs[a.below] + coreRoom : 0) + coreSize / 2
            cy = Math.max(over, Math.min(body - under, body / 2))
            let aboveY = cy - over, belowY = cy + coreSize / 2 + coreRoom
            if (a.above >= 0 && a.below >= 0 && body - coreColumnHeight(hs, a) <= 2 * coreRoom) {
                aboveY = 0
                belowY = body - hs[a.below]
                cy = (hs[a.above] + belowY) / 2
            }
            const x = cx - cardW / 2
            if (a.above >= 0) out.push({ block: blocks[a.above], x: x, y: aboveY, h: hs[a.above], slot: "above", far: 0 })
            if (a.below >= 0) out.push({ block: blocks[a.below], x: x, y: belowY, h: hs[a.below], slot: "below", far: 0 })
        }
        for (let i = 0; i < nr; ++i) column(a.rights[i], xs.rights[i], "right", i)
        for (const p of out) for (const agent of p.block.agents) order.push(agent)
        return { kind: kind, core: kind !== "stack", legend: false, density: d, columns: nl + nr + (a.above >= 0 || a.below >= 0 ? 1 : 0),
                 width: used, cardWidth: cardW, placed: out, order: order, body: body, height: body,
                 cx: cx || 0, cy: cy || 0, coreColumn: kind === "hub" ? cardW : 0 }
    }
    // The roomiest Map that shows every agent in fitHeight: see the top of this file.
    readonly property var layout: {
        const n = blocks.length, last = rowHeights.length - 1
        const room = fitHeight > 0 ? fitHeight : Infinity
        const w = baseWidth
        function heights(d) { return blocks.map(function (b) { return groupHeight(b, rowHeights[d]) }) }
        function withLegend(c) {
            c.legend = c.core && c.height + legendRoom <= room
            if (c.legend) c.height += legendRoom
            return c
        }
        // (what the page scrolls when nothing fits: the shortest there is at one line a row)
        let shortest = null
        function tried(c) { if (c.density === last && (!shortest || c.height < shortest.height)) shortest = c; return c }
        if (w < treeFrom || n === 0) {
            const all = { lefts: [blocks.map(function (b, i) { return i })], rights: [], above: -1, below: -1 }
            if (n === 0) return withLegend(draw(0, "sides", { lefts: [[]], rights: [[]], above: -1, below: -1 }, w))
            for (let d = 0; d <= last; ++d) {
                const c = tried(draw(d, "stack", all, w))
                if (c.height <= room) return c
            }
            return shortest
        }
        if (w < sidesFrom) {
            const over = coreSize + coreRoom
            for (let d = 0; d <= last; ++d) {
                const hs = heights(d)
                const tree = tried(draw(d, "tree", pick(hs, sidesOptions, room, over, over).a, w))
                if (tree.height <= room) return withLegend(tree)
                const corner = draw(d, "corner", pick(hs, sidesOptions, room, 0, over).a, w)
                if (corner.height <= room) return withLegend(corner)
            }
            return shortest
        }
        const sides = sidesOptions, hub = w >= hubFrom ? hubOptions : []
        const given = [{ lefts: [blocks.map(function (b, i) { return i }).filter(function (i) { return blocks[i].side === 0 })],
                         rights: [blocks.map(function (b, i) { return i }).filter(function (i) { return blocks[i].side === 1 })],
                         above: -1, below: -1 }]
        for (let d = 0; d <= last; ++d) {
            const hs = heights(d)
            for (const choices of [given, sides, hub]) {
                if (!choices.length) continue
                const c = tried(draw(d, choices === hub ? "hub" : "sides", pick(hs, choices, room, 0, 0).a, w))
                if (c.height <= room) return withLegend(c)
            }
        }
        // one line a row, and still too tall: more columns, across the whole page, before it scrolls
        const most = Math.min(n + 1, Math.floor((width + lane) / (narrowestColumn + lane)))
        for (let k = 4; k <= most; ++k) {
            const c = tried(draw(last, "hub", manyColumns(heights(last), k), width))
            if (c.height <= room) return withLegend(c)
        }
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
    readonly property real cx: layout.cx
    readonly property real cy: layout.cy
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
    // The line from the core to a group, as an SVG path that starts on the core's outer
    // ring and ends at the group's header row. Around the two sides it is one curve, as
    // SPEC 4.5 draws it. From a column of its own the core has a group right above and
    // below it, so a line to the side leaves the ring level, turns in the lane between the
    // columns and comes in level with the header; one to a column further out carries on
    // behind the cards between (the lines are drawn under the cards). The group above or
    // below gets a short straight one. Under a core on top, each line runs between the two
    // columns and turns into its header (from a core over the second column it first comes
    // level to between them).
    function linkPath(p) {
        if (!p || !layout.core) return ""
        const kind = layout.kind, w = cardWidth
        const n = function (v) { return Math.round(v * 100) / 100 }
        if (p.slot === "above") return "M " + n(cx) + " " + n(cy - ring) + " L " + n(cx) + " " + n(p.y + p.h)
        if (p.slot === "below") return "M " + n(cx) + " " + n(cy + ring) + " L " + n(cx) + " " + n(p.y)
        const dir = p.slot === "left" ? -1 : 1
        const ex = dir < 0 ? p.x + w : p.x, ey = p.y + 4 + headHeight / 2
        if (kind === "tree") {
            const turn = Math.min(6, groupGap / 2)
            return "M " + n(cx) + " " + n(cy + ring) + " L " + n(cx) + " " + n(ey - turn)
                 + " Q " + n(cx) + " " + n(ey) + " " + n(cx + dir * turn) + " " + n(ey) + " L " + n(ex) + " " + n(ey)
        }
        if (kind === "corner") {
            const between = w + groupGap / 2, way = ey < cy ? -1 : 1
            const turn = Math.min(6, groupGap / 2, Math.abs(ey - cy) / 2)
            return "M " + n(cx - ring) + " " + n(cy) + " L " + n(between + turn) + " " + n(cy)
                 + " Q " + n(between) + " " + n(cy) + " " + n(between) + " " + n(cy + way * turn)
                 + " L " + n(between) + " " + n(ey - way * turn)
                 + " Q " + n(between) + " " + n(ey) + " " + n(between + dir * turn) + " " + n(ey) + " L " + n(ex) + " " + n(ey)
        }
        if (kind === "sides") {
            const angle = Math.atan2(ey - cy, ex - cx)
            const sx = cx + ring * Math.cos(angle), sy = cy + ring * Math.sin(angle)
            const c1x = sx + dir * Math.min(48, Math.abs(ex - sx) * 0.4), c1y = sy + (ey - sy) * 0.55
            const c2x = ex - dir * Math.min(46, Math.abs(ex - sx) * 0.45)
            return "M " + n(sx) + " " + n(sy) + " C " + n(c1x) + " " + n(c1y) + " " + n(c2x) + " " + n(ey) + " " + n(ex) + " " + n(ey)
        }
        // from the core's own column: level off the ring (one line each side, clear of the
        // groups above and below the core), branching in the lane
        const sx = cx + dir * ring, sy = cy
        const edge = cx + dir * layout.coreColumn / 2, near = edge + dir * lane, mid = edge + dir * lane / 2
        return "M " + n(sx) + " " + n(sy) + " L " + n(edge) + " " + n(sy)
             + " C " + n(mid) + " " + n(sy) + " " + n(mid) + " " + n(ey) + " " + n(near) + " " + n(ey)
             + (p.far > 0 ? " L " + n(ex) + " " + n(ey) : "")
    }

    // The groups on the page, by key: one row each while the group is there, so a new
    // arrangement (a wider window, a line off the rows) moves the cards and the lines it has
    // instead of making them all again.
    ListModel { id: groupKeys }
    onBlocksChanged: followBlocks()
    Component.onCompleted: followBlocks()
    function followBlocks() {
        for (let i = 0; i < blocks.length; ++i) {
            let at = -1
            for (let j = i; j < groupKeys.count && at < 0; ++j)
                if (groupKeys.get(j).key === blocks[i].key) at = j
            if (at < 0) groupKeys.insert(i, { key: blocks[i].key })
            else if (at !== i) groupKeys.move(at, i, 1)
        }
        if (groupKeys.count > blocks.length) groupKeys.remove(blocks.length, groupKeys.count - blocks.length)
    }

    Repeater {
        model: groupKeys
        delegate: Item {
            id: link
            required property string key
            anchors.fill: parent
            readonly property var place: map.placeOf[key] || null
            readonly property string path: map.linkPath(place)
            visible: path.length > 0
            readonly property var links: place ? map.linksForBlock(place.block) : ({ inbound: "", outbound: "", waiting: false })
            readonly property bool question: links.outbound === "question"
            z: question ? 1 : 0   // where lines share a stretch, the dashed one shows
            Shape {
                anchors.fill: parent
                ShapePath {
                    strokeColor: link.question ? Qt.alpha(theme.warning, 0.7) : theme.borderStrong
                    strokeWidth: 1.25
                    strokeStyle: link.question ? ShapePath.DashLine : ShapePath.SolidLine
                    dashPattern: [2.4, 3.2]
                    fillColor: "transparent"
                    PathSvg { path: link.path }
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
                        path: Path { PathSvg { path: link.path } }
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
        visible: map.core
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
        model: groupKeys
        delegate: MacCard {
            id: group
            required property string key
            readonly property var place: map.placeOf[key] || null
            readonly property var block: map.blockOf[key] || ({ key: key, title: "", side: 0, agents: [] })
            readonly property int waiting: block.agents.reduce(function (n, a) { return n + tab.questionsFor(a.id) }, 0)
            visible: place !== null
            x: place ? place.x : 0
            y: place ? place.y : 0
            width: map.cardWidth
            height: place ? place.h : 0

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
    // ask and talk on hover. With one line, when it runs next sits at the right of the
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
        // the pointer is on a service's mark in the head, and this agent works with it
        readonly property bool pointedAt: macAgents.pickedTool !== "" && macAgents.worksWith(agent, macAgents.pickedTool)

        Rectangle {
            anchors.fill: parent
            radius: Mac.radius.row
            color: row.selected ? theme.fillSelected : row.pointedAt && !hover.hovered ? theme.accentSubtle : theme.fillHover
            visible: row.lit || row.pointedAt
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
                    // what it works with: the services' marks (they make way for the hover buttons)
                    BrandStack {
                        id: marks
                        objectName: "tools-" + row.agent.id
                        visible: !hover.hovered && marks.tools.length > 0 && row.width >= 200
                        anchors.verticalCenter: parent.verticalCenter
                        tools: row.agent.tools || []
                        max: row.lines === 1 ? 2 : row.width >= 300 ? 4 : 3
                        size: 18
                        stateOf: macAgents.toolState
                        picked: macAgents.pickedTool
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
                        icon: "compose"
                        toolTip: qsTr("Talk to %1 in a chat: a Claude session that knows it").arg(row.agent.name)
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
