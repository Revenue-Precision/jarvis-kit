import QtQuick
import ".."
import "../mac"

// Today on a Mac (SPEC 4.4): four stat tiles, then the decision first on the
// left (Needs you, the morning brief, what agents did) and the day on the
// right (the schedule, tonight's list). Made by TodayView.qml (`page`).
Item {
    id: today
    implicitHeight: content.implicitHeight

    readonly property var s: page.s
    readonly property bool narrow: width < 720
    readonly property int sideWidth: 360

    // ---- what the tiles and cards read ----
    readonly property var agents: kit.agentsView.agents || []
    readonly property var questions: kit.agentSuggestions.filter(function (q) { return q.kind === "question" && q.status === "pending" })
    readonly property var askingAgents: {
        const ids = []
        for (const q of questions) { const id = q.to || q.agent; if (ids.indexOf(id) < 0) ids.push(id) }
        return ids
    }
    readonly property var runningAgents: agents.filter(function (a) { return a.state === "running" })
    readonly property var runningJobs: kit.jobs.filter(function (j) { return j.status === "running" })
    readonly property int jobsRunning: Math.max(s.agents || 0, runningAgents.length)
    readonly property int failing: kit.prs.filter(function (p) { return p.checks === "failing" }).length
    readonly property int pending: kit.prs.filter(function (p) { return p.checks !== "failing" && p.checks !== "passing" }).length
    readonly property var nightAgent: {
        for (const a of agents) if (a.id === "night") return a
        return null
    }
    readonly property var didList: agents.filter(function (a) { return a.lastMs > 0 && a.state !== "off" })
                                         .sort(function (a, b) { return b.lastMs - a.lastMs }).slice(0, 4)
    property real now: Date.now()
    // The clock for the schedule, and the agents' questions (the other lists refresh with ⌘R).
    Timer {
        interval: 30000; running: today.visible; repeat: true
        onTriggered: { today.now = Date.now(); if (kit.hasAgentsView) kit.loadAgentsView(); kit.loadTasks() }
    }

    function nameOf(id) {
        for (const a of agents) if (a.id === id) return a.name
        return id
    }
    function goTo(view) { if (typeof win !== "undefined" && win.showView) win.showView(view) }
    function ago(ms) {
        void translator.language
        const m = Math.floor((now - ms) / 60000)
        if (m < 1) return qsTr("just now")
        if (m < 60) return qsTr("%n min ago", "", m)
        const h = Math.floor(m / 60)
        if (h < 24) return qsTr("%n h ago", "", h)
        const d = Math.floor(h / 24)
        return d === 1 ? qsTr("yesterday") : qsTr("%n days ago", "", d)
    }
    function clock(ms) { return new Date(ms).toLocaleTimeString(Qt.locale(translator.language), "HH:mm") }
    // Mac title case for a short answer a model wrote ("Yes, book it" → "Yes, Book It").
    function titleCase(t) {
        const small = ["a", "an", "and", "as", "at", "but", "by", "for", "in", "of", "on", "or", "the", "to"]
        const words = String(t).split(" ")
        if (words.length > 6 || translator.language !== "en") return t
        return words.map(function (w, i) {
            return i > 0 && small.indexOf(w) >= 0 ? w : w.charAt(0).toUpperCase() + w.slice(1)
        }).join(" ")
    }

    // ---- the brief: its calendar becomes the Schedule card, the rest reads as a document ----
    readonly property bool briefIsToday: !!page.brief && !page.brief.eod && page.brief.date === Qt.formatDate(new Date(), "yyyy-MM-dd")
    readonly property var parsed: parseBrief(page.briefText)
    function inline(t) {
        return t.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
                .replace(/\*\*(.+?)\*\*/g, "<b>$1</b>").replace(/`([^`]+)`/g, "<tt>$1</tt>")
                .replace(/\[([^\]]+)\]\([^)]+\)/g, "$1")
    }
    function parseBrief(md) {
        const blocks = [], events = []
        let calendar = false
        for (const raw of String(md || "").split("\n")) {
            const line = raw.trim()
            if (!line) { if (blocks.length && blocks[blocks.length - 1].kind === "p") blocks.push({ kind: "gap" }); continue }
            const heading = line.match(/^#{1,6}\s+(.*)$/) || line.match(/^\*\*([^*]+)\*\*:?$/)
            if (heading) {
                const text = heading[1].replace(/:$/, "")
                calendar = /^(calendar|schedule|agenda|today'?s calendar)$/i.test(text)
                if (!calendar) blocks.push({ kind: blocks.length === 0 && line.startsWith("#") ? "lead" : "h", text: text })
                continue
            }
            const bullet = line.match(/^[-*•]\s+(.*)$/)
            if (calendar && bullet) {
                const ev = bullet[1].match(/^(\d{1,2})[:.](\d{2})\s*[-–:]?\s*(.*)$/)
                if (ev) {
                    let title = ev[3], note = ""
                    const paren = title.match(/^(.*?)\s*\(([^)]+)\)\s*$/)
                    if (paren) { title = paren[1]; note = paren[2].charAt(0).toUpperCase() + paren[2].slice(1) }
                    events.push({ h: parseInt(ev[1]), m: parseInt(ev[2]), time: ("0" + ev[1]).slice(-2) + ":" + ev[2],
                                  title: title.replace(/\*\*/g, ""), note: note })
                    continue
                }
            }
            // "- [ ] #12 Pay the invoice": one of your tasks (jtask), a checkbox that ticks it off
            const task = bullet && bullet[1].match(/^\[([ xX])\]\s+#(\d+)\b\s*(.*)$/)
            if (task) { blocks.push({ kind: "task", id: parseInt(task[2]), text: task[3], ticked: task[1] !== " " }); continue }
            if (bullet) { blocks.push({ kind: "li", text: bullet[1] }); continue }
            const last = blocks.length ? blocks[blocks.length - 1] : null
            if (last && last.kind === "p") last.text += " " + line
            else blocks.push({ kind: "p", text: line })
        }
        // A gap only between two paragraphs (headings and lists keep their own spacing).
        const out = blocks.filter(function (b, i) {
            return b.kind !== "gap" || (i + 1 < blocks.length && blocks[i + 1].kind === "p")
        })
        return { blocks: out, events: events }
    }
    readonly property var events: briefIsToday ? parsed.events : []
    readonly property int nextEvent: {
        const d = new Date(now)
        const mins = d.getHours() * 60 + d.getMinutes()
        for (let i = 0; i < events.length; ++i) if (events[i].h * 60 + events[i].m >= mins) return i
        return -1
    }
    function eventLine(i) {
        const e = events[i], d = new Date(now)
        const left = e.h * 60 + e.m - (d.getHours() * 60 + d.getMinutes())
        const parts = []
        if (left >= 0 && i === nextEvent)
            parts.push(left < 60 ? qsTr("In %n min", "", left)
                                 : left % 60 === 0 ? qsTr("In %n h", "", left / 60)
                                 : qsTr("In %1 h %2 min").arg(Math.floor(left / 60)).arg(left % 60))
        if (e.note) parts.push(e.note)
        return parts.join(" · ")
    }

    Column {
        id: content
        width: parent.width
        spacing: 16

        // ---------------------------------------------------------- tiles
        Grid {
            id: tiles
            width: parent.width
            columns: today.width < 560 ? 2 : 4
            spacing: 12
            readonly property real tileWidth: (width - (columns - 1) * spacing) / columns
            StatTile {
                width: tiles.tileWidth
                icon: "hand"; tone: "warn"
                zero: today.questions.length === 0
                label: qsTr("Needs you")
                value: String(today.questions.length)
                context: today.questions.length === 0 ? qsTr("Nothing waiting")
                       : today.askingAgents.length === 1 ? qsTr("From %1").arg(today.nameOf(today.askingAgents[0]))
                       : qsTr("Questions from %1 agents").arg(today.askingAgents.length)
                clickable: today.questions.length > 0
                onClicked: page.macScrollTo(cols.y + needs.y)
            }
            StatTile {
                width: tiles.tileWidth
                icon: "bolt"; tone: "accent"
                zero: today.jobsRunning === 0
                label: qsTr("Jobs running")
                value: String(today.jobsRunning)
                context: {
                    if (today.jobsRunning === 0) return qsTr("Say “go and find out…”")
                    const names = today.runningAgents.map(function (a) { return a.name })
                    if (today.runningJobs.length === 1) names.push(qsTr("a research job"))
                    else if (today.runningJobs.length > 1) names.push(qsTr("%n research jobs", "", today.runningJobs.length))
                    return names.length ? names.join(", ") : qsTr("%n running", "", today.jobsRunning)
                }
                clickable: kit.available
                onClicked: today.goTo("agents")
            }
            StatTile {
                width: tiles.tileWidth
                icon: "work"; tone: "grey"
                zero: kit.prs.length === 0
                label: qsTr("To review")
                value: String(kit.prs.length)
                contextBad: today.failing > 0
                context: kit.prs.length === 0 ? qsTr("No pull requests")
                       : today.failing > 0 ? qsTr("%1 failing").arg(today.failing)
                       : today.pending > 0 ? qsTr("Checks running") : qsTr("Checks passing")
                clickable: kit.hasWork
                onClicked: today.goTo("work")
            }
            StatTile {
                width: tiles.tileWidth
                icon: "moon"; tone: "indigo"
                zero: kit.night.length === 0
                label: qsTr("On tonight’s list")
                value: String(kit.night.length)
                context: kit.night.length === 0 ? qsTr("Add a task for tonight")
                       : today.nightAgent && today.nightAgent.nextMs > 0 ? qsTr("Starts at %1").arg(today.clock(today.nightAgent.nextMs))
                       : qsTr("Tonight")
                clickable: kit.hasNight
                onClicked: today.goTo("night")
            }
        }

        // ---------------------------------------------------------- columns
        Item {
            id: cols
            width: parent.width
            height: today.narrow ? left.height + 16 + right.height : Math.max(left.height, right.height)

            Column {
                id: left
                width: today.narrow ? parent.width : parent.width - today.sideWidth - 16
                spacing: 16

                // Needs you: the questions, each with its answers (only the first answer of the first one is primary).
                PageCard {
                    id: needs
                    visible: today.questions.length > 0
                    width: parent.width
                    icon: "hand"
                    title: qsTr("Needs you")
                    trailing: [ MacBadge { anchors.verticalCenter: parent.verticalCenter; count: today.questions.length } ]
                    Repeater {
                        model: today.questions
                        delegate: Item {
                            id: q
                            required property var modelData
                            required property int index
                            readonly property bool busy: kit.agentPending.indexOf(modelData.id) >= 0
                            width: needs.width - 32
                            height: qCol.implicitHeight + 10 + (index === today.questions.length - 1 ? 6 : 10)
                            Rectangle { visible: q.index > 0; width: parent.width; height: 1; color: theme.separator }
                            Column {
                                id: qCol
                                y: 10
                                width: parent.width
                                spacing: 3
                                Row {
                                    spacing: 6
                                    MacStatusDot { anchors.verticalCenter: parent.verticalCenter; status: "needs" }
                                    MacText { role: "callout"; secondary: true; text: qsTr("%1 asks").arg(today.nameOf(q.modelData.to || q.modelData.agent)) }
                                }
                                MacText { width: parent.width; text: q.modelData.title; wrapMode: Text.Wrap }
                                Item { width: 1; height: 5 }
                                Flow {
                                    width: parent.width
                                    spacing: 8
                                    visible: !q.busy
                                    Repeater {
                                        model: q.modelData.answers || []
                                        delegate: MacButton {
                                            required property var modelData
                                            required property int index
                                            size: "small"
                                            kind: q.index === 0 && index === 0 ? "primary" : "secondary"
                                            text: today.titleCase(modelData === "Yes, go ahead" ? qsTr("Yes, go ahead") : modelData === "No" ? qsTr("No") : modelData)
                                            onClicked: kit.suggestionAnswer(q.modelData.id, modelData)
                                        }
                                    }
                                }
                                Row {
                                    visible: q.busy
                                    spacing: 6
                                    MacSpinner { anchors.verticalCenter: parent.verticalCenter; size: 12 }
                                    MacText { role: "callout"; secondary: true; text: qsTr("Working on it…") }
                                }
                            }
                        }
                    }
                }

                // The morning brief, read as a document.
                PageCard {
                    id: briefCard
                    width: parent.width
                    icon: "sun"
                    title: page.brief && page.brief.eod ? qsTr("Day wrap") : qsTr("Morning brief")
                    trailing: [
                        MacPopUpButton {
                            visible: kit.briefs.length > 0
                            anchors.verticalCenter: parent.verticalCenter
                            plain: true
                            model: kit.briefs.map(function (b) { return page.briefName(b) })
                            currentIndex: page.briefIndex
                            displayText: page.brief ? new Date(page.brief.date + "T12:00:00").toLocaleDateString(Qt.locale(translator.language), "ddd d MMM") : ""
                            menuWidth: 220
                            onActivated: (index) => page.briefIndex = index
                        },
                        MacButton {
                            visible: today.briefIsToday
                            anchors.verticalCenter: parent.verticalCenter
                            kind: "quiet"
                            size: "small"
                            icon: "speaker"
                            text: qsTr("Read It to Me")
                            onClicked: kit.readBriefAloud()
                        }
                    ]
                    Repeater {
                        model: today.parsed.blocks
                        delegate: Item {
                            id: block
                            required property var modelData
                            required property int index
                            width: briefCard.width - 32
                            height: modelData.kind === "gap" ? 8 : line.y + line.height + (modelData.kind === "lead" ? 4 : modelData.kind === "task" ? 2 : 0)
                            readonly property bool first: index === 0
                            readonly property bool isTask: modelData.kind === "task"
                            // done now (the task list), else as the brief wrote it
                            readonly property bool ticked: isTask && (kit.tasks[String(modelData.id)] !== undefined
                                                                      ? kit.tasks[String(modelData.id)] === true : !!modelData.ticked)
                            Text {
                                id: line
                                visible: block.modelData.kind !== "gap"
                                y: block.modelData.kind === "h" && !block.first ? 14 : block.modelData.kind === "lead" ? 2 : block.modelData.kind === "li" || block.isTask ? 2 : 0
                                x: block.modelData.kind === "li" ? 18 : block.isTask ? 26 : 0
                                width: parent.width - x
                                text: block.isTask && block.ticked ? "<s>" + today.inline(block.modelData.text || "") + "</s>"
                                      : today.inline(block.modelData.text || "")
                                textFormat: Text.StyledText
                                wrapMode: Text.Wrap
                                color: block.ticked ? theme.text3 : theme.text
                                font.pixelSize: block.modelData.kind === "lead" ? 17 : block.modelData.kind === "h" ? 13 : 14
                                font.weight: block.modelData.kind === "lead" || block.modelData.kind === "h" ? Font.DemiBold : Font.Normal
                                font.letterSpacing: block.modelData.kind === "lead" ? -0.29 : block.modelData.kind === "h" ? 0 : -0.14
                                lineHeight: block.modelData.kind === "lead" ? 22 : block.modelData.kind === "h" ? 22 : 22
                                lineHeightMode: Text.FixedHeight
                                onLinkActivated: (link) => Qt.openUrlExternally(link)
                            }
                            // the task's checkbox: a ring, filled with a tick once it's done
                            Rectangle {
                                id: box
                                visible: block.isTask
                                x: 2
                                y: line.y + 3
                                width: 16
                                height: 16
                                radius: 8
                                color: block.ticked ? theme.accent : "transparent"
                                border.width: block.ticked ? 0 : 1.5
                                border.color: boxMouse.containsMouse ? theme.text2 : theme.text4
                                Text {
                                    anchors.centerIn: parent
                                    visible: block.ticked
                                    text: "✓"
                                    color: "white"
                                    font.pixelSize: 11
                                    font.weight: Font.Bold
                                }
                                Accessible.role: Accessible.CheckBox
                                Accessible.name: block.modelData.text || ""
                                Accessible.checked: block.ticked
                                MouseArea {
                                    id: boxMouse
                                    anchors.fill: parent
                                    anchors.margins: -4
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: kit.setTaskDone(block.modelData.id, !block.ticked)
                                }
                                MacToolTip { visible: boxMouse.containsMouse; text: block.ticked ? qsTr("Open It Again") : qsTr("Mark as Done") }
                            }
                            Rectangle {
                                visible: block.modelData.kind === "li"
                                x: 6
                                y: line.y + 8
                                width: 4
                                height: 4
                                radius: 2
                                color: theme.text3
                            }
                        }
                    }
                    // No brief yet: the shared empty state, in the middle of the card.
                    Item {
                        visible: kit.briefs.length === 0
                        width: briefCard.width - 32
                        height: 250
                        MacEmptyState {
                            id: briefEmpty
                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: -14
                            icon: "sun"
                            title: qsTr("No brief yet")
                            text: qsTr("Jarvis writes one each morning from your calendar, email and agents.")
                            // morning-brief on demand (it reads and writes; it sends nothing).
                            buttonText: kit.canMakeBrief && !kit.makingBrief ? qsTr("Make It Now") : ""
                            onActivated: kit.makeBrief()
                        }
                        // A brief brief-watch (or another window) is making shows as being made,
                        // and appears once it's written. This starts nothing.
                        Timer {
                            running: parent.visible && kit.canMakeBrief && !kit.makingBrief
                            interval: 5000
                            repeat: true
                            triggeredOnStart: true
                            onTriggered: if (kit.lookForBrief) kit.lookForBrief()
                        }
                        // While it's being made: a spinner where the button was.
                        Row {
                            visible: kit.makingBrief
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: briefEmpty.y + briefEmpty.height + 14
                            spacing: 6
                            Accessible.role: Accessible.StaticText
                            Accessible.name: qsTr("Making your brief…")
                            MacSpinner { anchors.verticalCenter: parent.verticalCenter; size: 12 }
                            MacText { role: "callout"; secondary: true; text: qsTr("Making your brief…") }
                        }
                    }
                }

                // What the agents did: newest first.
                PageCard {
                    visible: today.didList.length > 0
                    width: parent.width
                    icon: "agents"
                    title: qsTr("What agents did")
                    trailing: [ MacButton { anchors.verticalCenter: parent.verticalCenter; kind: "link"; size: "small"; text: qsTr("Show All"); onClicked: today.goTo("agents") } ]
                    Repeater {
                        model: today.didList
                        delegate: Item {
                            id: did
                            required property var modelData
                            width: parent.width
                            height: didCol.implicitHeight + 14
                            MacStatusDot {
                                y: 12
                                status: did.modelData.state === "running" ? "working" : did.modelData.state === "failed" ? "failed"
                                      : did.modelData.state === "ok" ? "done" : "idle"
                            }
                            Column {
                                id: didCol
                                x: 18
                                y: 7
                                width: parent.width - 18 - when.width - 12
                                MacText { width: parent.width; text: did.modelData.name; elide: Text.ElideRight }
                                MacText {
                                    width: parent.width
                                    role: "callout"
                                    color: did.modelData.state === "failed" && !did.modelData.summary ? theme.dangerText : theme.text2
                                    text: did.modelData.summary || (did.modelData.state === "failed" ? qsTr("The last run failed.") : qsTr("No report from the last run."))
                                    elide: Text.ElideRight
                                }
                            }
                            MacText {
                                id: when
                                anchors.right: parent.right
                                y: 7
                                role: "callout"
                                secondary: true
                                tabular: true
                                text: did.modelData.state === "running" ? qsTr("Running now") : today.ago(did.modelData.lastMs)
                            }
                        }
                    }
                }
            }

            Column {
                id: right
                x: today.narrow ? 0 : parent.width - width
                y: today.narrow ? left.height + 16 : 0
                width: today.narrow ? parent.width : today.sideWidth
                spacing: 16

                // Today's events, from the brief's calendar.
                PageCard {
                    visible: today.events.length > 0
                    width: parent.width
                    icon: "calendar"
                    title: qsTr("Schedule")
                    Repeater {
                        model: today.events
                        delegate: Item {
                            id: ev
                            required property var modelData
                            required property int index
                            readonly property string sub: today.eventLine(index)
                            width: parent.width
                            height: evCol.implicitHeight + 14
                            MacText {
                                y: 7
                                width: 40
                                role: "calloutMedium"
                                secondary: true
                                tabular: true
                                lineHeight: 18
                                text: ev.modelData.time
                            }
                            Rectangle {
                                x: 52
                                y: 7
                                width: 3
                                height: evCol.implicitHeight
                                radius: 1.5
                                color: ev.index === today.nextEvent ? theme.accent : theme.fillPressed
                            }
                            Column {
                                id: evCol
                                x: 67
                                y: 7
                                width: parent.width - 67
                                MacText { width: parent.width; text: ev.modelData.title; elide: Text.ElideRight }
                                MacText { visible: ev.sub.length > 0; width: parent.width; role: "callout"; secondary: true; text: ev.sub; elide: Text.ElideRight }
                            }
                        }
                    }
                }

                // Tonight's list.
                PageCard {
                    width: parent.width
                    icon: "moon"
                    title: qsTr("Tonight")
                    trailing: [ MacButton { visible: kit.hasNight; anchors.verticalCenter: parent.verticalCenter; kind: "link"; size: "small"; text: qsTr("Add Task…"); onClicked: today.goTo("night") } ]
                    MacText {
                        visible: kit.night.length === 0
                        width: parent.width
                        role: "callout"
                        secondary: true
                        lineHeight: 18
                        wrapMode: Text.Wrap
                        text: qsTr("Nothing on tonight’s list. Agents work through it while you sleep.")
                    }
                    Repeater {
                        model: kit.night
                        delegate: Item {
                            id: task
                            required property var modelData
                            required property int index
                            width: parent.width
                            height: 32
                            Accessible.role: Accessible.CheckBox
                            Accessible.name: [task.modelData.text, task.modelData.project].filter(function (x) { return !!x }).join(", ")
                            Accessible.checkable: true
                            Accessible.checked: false
                            Accessible.readOnly: true
                            Rectangle { visible: task.index > 0; x: 26; width: parent.width - 26; height: 1; color: theme.separator }
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 16
                                height: 16
                                radius: 8
                                color: "transparent"
                                border.width: 1.5
                                border.color: theme.text4
                            }
                            MacText {
                                x: 26
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 26 - project.width - (project.width > 0 ? 12 : 0)
                                text: task.modelData.text
                                elide: Text.ElideRight
                            }
                            MacText {
                                id: project
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                role: "callout"
                                secondary: true
                                text: task.modelData.project || ""
                            }
                        }
                    }
                }
            }
        }
    }
}
