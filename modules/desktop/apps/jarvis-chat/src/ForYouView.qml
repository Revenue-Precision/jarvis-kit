import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// For you: the steps only the person can do (jarvis-human). Items agents
// left for you in their reports, Hub tasks assigned to you, and your own
// list, in one place. Tick one off, snooze it, or open where it came from.
// A step an agent left as a question has an answer box: what you type ticks it
// off and reaches that agent on its next run.
// Keys on a focused step: Space done, S snooze a day, Enter open, U undo, A answer.
KitPage {
    id: page
    icon: "inbox"
    title: qsTr("For you")
    subtitle: qsTr("Steps only you can do: what your agents left for you in their reports, your Hub tasks and your own list. Done stays done.")
    canRefresh: true
    loading: kit.humanLoading
    onRefreshRequested: { kit.loadHuman(true); kit.loadQuestion(); kit.loadLoop() }
    Component.onCompleted: { kit.loadHuman(false); kit.loadQuestion(); kit.loadLoop(); if (kit.question.waiting) Qt.callLater(question.focusAnswer) }

    // A report, a pull request or a Hub task, opened by the window.
    signal openRequested(var item)

    property string tab: "open"
    readonly property var items: kit.human
    readonly property var openItems: items.filter(i => i.open)
    readonly property var laterItems: items.filter(i => !i.open && !i.done)
    readonly property var doneItems: items.filter(i => !!i.done)
    readonly property var shown: tab === "open" ? openItems : tab === "later" ? laterItems : doneItems
    // Open steps, grouped by where they came from.
    readonly property var groups: tab !== "open" ? [{ title: "", list: shown }] : [
        { title: qsTr("From your agents"), list: shown.filter(i => fromAgents(i)) },
        { title: qsTr("Hub tasks"), list: shown.filter(i => i.source === "hub" && !fromAgents(i)) },
        { title: qsTr("Your list"), list: shown.filter(i => i.source !== "hub" && !fromAgents(i)) }
    ].filter(g => g.list.length > 0)

    // Agent reports, and the agent loop's cards and the steps copied from them.
    function fromAgents(i) { return i.source === "report" || i.source === "loop" || !!i.loop }
    function add() {
        if (kit.addHuman(field.text)) field.text = ""
    }
    function dayLabel(iso) {
        if (!iso || iso.length < 10) return ""
        const d = new Date(iso.slice(0, 10) + "T12:00:00")
        return d.toLocaleDateString(Qt.locale(translator.language), "ddd d MMM")
    }

    // The daily get-to-know-you question, when one is waiting.
    QuestionCard { id: question; Layout.bottomMargin: theme.sp(6) }

    // The agent loop's lane on this machine, when it's on or has cards: one
    // line, plus the cards it's working on. Read from its last pass, no Hub call.
    LoopCard { Layout.bottomMargin: theme.sp(6) }

    RowLayout {
        Layout.fillWidth: true
        spacing: theme.sp(6)
        Field {
            id: field
            Layout.fillWidth: true
            placeholderText: qsTr("Add a step for yourself, e.g. buy a USB-C adapter")
            onAccepted: page.add()
        }
        ActionButton {
            text: qsTr("Add")
            icon: "plus"
            enabled: field.text.trim().length > 0
            onClicked: page.add()
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: theme.sp(8)
        spacing: theme.sp(8)
        Segmented {
            current: page.tab
            options: [
                { value: "open", label: qsTr("Open") + "  " + page.openItems.length },
                { value: "later", label: qsTr("Snoozed") + "  " + page.laterItems.length },
                { value: "done", label: qsTr("Done") + "  " + page.doneItems.length }
            ]
            onPicked: (value) => page.tab = value
        }
        Item { Layout.fillWidth: true }
        Text {
            visible: kit.humanHub !== "ok"
            text: kit.humanHub === "error" ? qsTr("The Hub didn't answer; Hub tasks are from the last read.")
                                           : qsTr("Hub tasks appear when the Hub is connected.")
            color: kit.humanHub === "error" ? theme.warn : theme.subtle
            font.pixelSize: theme.textSm
            elide: Text.ElideRight
            Layout.maximumWidth: page.width * 0.5
        }
    }

    EmptyState {
        Layout.topMargin: theme.sp(8)
        visible: page.shown.length === 0
        loading: kit.humanLoading && page.items.length === 0
        skeletonRows: 3
        icon: page.tab === "done" ? "check" : page.tab === "later" ? "clock" : "inbox"
        title: page.tab === "done" ? qsTr("Nothing done this week yet.")
             : page.tab === "later" ? qsTr("Nothing snoozed.")
             : qsTr("Nothing waiting on you.")
        body: page.tab === "open" ? qsTr("Steps your agents leave for you in their reports, Hub tasks assigned to you and your own show up here.") : ""
    }

    Repeater {
        model: page.groups
        ColumnLayout {
            id: group
            required property var modelData
            Layout.fillWidth: true
            spacing: theme.sp(2)
            SectionTitle {
                visible: group.modelData.title.length > 0
                text: group.modelData.title + "  " + group.modelData.list.length
            }
            Repeater {
                model: group.modelData.list
                StepRow {}
            }
        }
    }

    component LoopCard: Card {
        id: loopCard
        readonly property var info: kit.loop
        readonly property var cards: info.cards || []
        readonly property var recent: info.recent || []
        property bool showRecent: false
        visible: !!info.shown

        function holdLabel(c) {
            return c.why === "person" ? qsTr("needs an answer")
                 : c.why === "attempts" ? qsTr("gave up after %1 tries").arg(c.attempts)
                 : c.why === "size" ? qsTr("too big: split it")
                 : qsTr("on hold")
        }
        function ago(minutes) {
            return minutes < 90 ? qsTr("%1 min").arg(minutes)
                 : minutes < 48 * 60 ? qsTr("%1 h").arg(Math.round(minutes / 60))
                 : qsTr("%1 days").arg(Math.round(minutes / 1440))
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: theme.sp(8)
            Rectangle {
                implicitWidth: theme.sp(8)
                implicitHeight: theme.sp(8)
                radius: width / 2
                color: loopCard.info.stale || loopCard.info.hubError ? theme.warn
                     : loopCard.info.state === "on" ? theme.good : loopCard.info.state === "paused" ? theme.warn : theme.subtle
            }
            Text {
                Layout.fillWidth: true
                text: {
                    const i = loopCard.info
                    const parts = [qsTr("Agent loop")]
                    parts.push(i.state === "on" ? qsTr("on") : i.state === "paused" ? qsTr("paused: %1").arg(i.why) : qsTr("off"))
                    if (i.builds) parts.push(qsTr("builds %1").arg(i.builds))
                    if (i.reviews) parts.push(qsTr("reviews %1").arg(i.reviews))
                    if (i.running > 0) parts.push(qsTr("%1 running").arg(i.running))
                    if (i.waiting > 0) parts.push(qsTr("%1 on hold").arg(i.waiting))
                    return parts.join(" · ")
                }
                color: theme.strong
                font.pixelSize: theme.textSm
                font.features: { "tnum": 1 }
                elide: Text.ElideRight
            }
            Text {
                text: (loopCard.info.at || "").slice(11)
                visible: text.length > 0
                color: loopCard.info.stale ? theme.warn : theme.subtle
                font.pixelSize: theme.textXs
                ToolTip.visible: atHover.hovered
                ToolTip.text: qsTr("Last pass of %1").arg(loopCard.info.lane || "")
                HoverHandler { id: atHover }
            }
            IconButton {
                visible: loopCard.recent.length > 0
                icon: "history"
                tip: loopCard.showRecent ? qsTr("Hide what it did lately") : qsTr("Show what it did lately")
                onClicked: loopCard.showRecent = !loopCard.showRecent
            }
        }
        // Something to look at: it stopped running, or it can't read the Hub.
        Text {
            Layout.fillWidth: true
            visible: !!loopCard.info.stale || (loopCard.info.hubError || "").length > 0
            text: loopCard.info.stale
                  ? qsTr("No pass for %1: the lane is on but isn't running here. Check it with jarvis-loop doctor.").arg(loopCard.ago(loopCard.info.ago))
                  : qsTr("The Hub didn't answer on the last pass: %1").arg(loopCard.info.hubError)
            color: theme.warn
            font.pixelSize: theme.textXs
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }
        Repeater {
            model: loopCard.cards.slice(0, 6)
            RowLayout {
                id: loopRow
                required property var modelData
                readonly property var c: modelData
                Layout.fillWidth: true
                spacing: theme.sp(6)
                Text {
                    text: loopRow.c.code
                    color: theme.subtle
                    font.pixelSize: theme.textXs
                    font.features: { "tnum": 1 }
                }
                Text {
                    Layout.fillWidth: true
                    text: loopRow.c.title
                    color: theme.muted
                    font.pixelSize: theme.textXs
                    elide: Text.ElideRight
                }
                Text {
                    text: {
                        const c = loopRow.c
                        const parts = [c.blocked ? loopCard.holdLabel(c) : c.stage]
                        if (c.waitingOn) parts.push(qsTr("with %1").arg(c.waitingOn))
                        else if (!c.mine) parts.push(qsTr("another lane"))
                        return parts.join(" · ")
                    }
                    color: loopRow.c.blocked ? theme.warn : theme.subtle
                    font.pixelSize: theme.textXs
                    ToolTip.visible: stageHover.hovered && loopRow.c.since.length > 0
                    ToolTip.text: qsTr("At this step since %1").arg(loopRow.c.since)
                    HoverHandler { id: stageHover }
                }
                IconButton {
                    visible: loopRow.c.preview.length > 0
                    icon: "eye"
                    tip: qsTr("Open the preview")
                    onClicked: Qt.openUrlExternally(loopRow.c.preview)
                }
                IconButton {
                    visible: loopRow.c.pr.length > 0
                    icon: "git"
                    tip: qsTr("Open the pull request")
                    onClicked: Qt.openUrlExternally(loopRow.c.pr)
                }
            }
        }
        Text {
            visible: loopCard.cards.length > 6
            text: qsTr("and %1 more").arg(loopCard.cards.length - 6)
            color: theme.subtle
            font.pixelSize: theme.textXs
        }
        // What it did lately, newest first, in plain words.
        ColumnLayout {
            Layout.fillWidth: true
            Layout.topMargin: theme.sp(4)
            visible: loopCard.showRecent
            spacing: theme.sp(1)
            Repeater {
                model: loopCard.recent
                RowLayout {
                    id: eventRow
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: theme.sp(6)
                    Text {
                        text: eventRow.modelData.time
                        color: theme.subtle
                        font.pixelSize: theme.textXs
                        font.features: { "tnum": 1 }
                    }
                    Text {
                        visible: eventRow.modelData.card.length > 0
                        text: eventRow.modelData.card
                        color: theme.subtle
                        font.pixelSize: theme.textXs
                        font.features: { "tnum": 1 }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: eventRow.modelData.text
                        color: theme.muted
                        font.pixelSize: theme.textXs
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }

    component StepRow: Rectangle {
        id: row
        required property var modelData
        readonly property var item: modelData
        readonly property bool isDone: !!item.done
        readonly property bool snoozed: !item.open && !item.done
        readonly property bool canOpen: (item.report || "").length > 0 || (item.url || "").length > 0 || item.source === "hub"
        property bool ticking: false
        readonly property var loop: item.loop || ({})
        readonly property bool isLoop: !!item.loop
        // A step from an agent's report can be answered in words; one that reads like a question starts open.
        readonly property bool canAnswer: item.source === "report" && !isLoop && !isDone && !snoozed
        property bool answering: false
        readonly property bool answerShown: canAnswer && (!!item.asks || answering)

        Layout.fillWidth: true
        implicitHeight: content.implicitHeight + theme.sp(16)
        radius: theme.radius
        color: rowHover.hovered || activeFocus ? theme.hover : "transparent"
        Behavior on color { ColorAnimation { duration: 90 } }
        opacity: ticking ? 0.4 : 1
        Behavior on opacity { NumberAnimation { duration: 160 } }
        activeFocusOnTab: true
        FocusRing {}
        Keys.onSpacePressed: toggle()
        Keys.onReturnPressed: if (canOpen) page.openRequested(item)
        Keys.onPressed: (event) => {
            if (event.key === Qt.Key_S && !isDone) { kit.humanAction("snooze", item.uid, "1"); event.accepted = true }
            else if (event.key === Qt.Key_U) { kit.humanAction(isDone ? "undo" : "unsnooze", item.uid); event.accepted = true }
            else if (event.key === Qt.Key_A && canAnswer) { openAnswer(); event.accepted = true }
        }

        function toggle() {
            if (isDone) { kit.humanAction("undo", item.uid); return }
            ticking = true
            tick.restart()
        }
        // Unblock a loop card, with the answer for its next build when there is one.
        function unblock() {
            if (kit.humanAction("done", item.uid, answer.text.trim())) answer.text = ""
        }
        function openAnswer() {
            answering = true
            Qt.callLater(reply.forceActiveFocus)
        }
        // Answer the agent: the step is done, and its next run reads what you said.
        function sendAnswer() {
            const text = reply.text.trim()
            if (text.length === 0) return
            if (kit.humanAction("done", item.uid, text)) { reply.text = ""; answering = false }
        }
        Timer { id: tick; interval: 220; onTriggered: { row.ticking = false; if (row.isLoop && row.item.kind === "unblock") row.unblock(); else kit.humanAction("done", row.item.uid) } }

        RowLayout {
            id: content
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: theme.sp(8)
            anchors.rightMargin: theme.sp(6)
            spacing: theme.sp(10)

            // The tick: a ring that fills when done.
            Rectangle {
                Layout.alignment: Qt.AlignTop
                Layout.topMargin: 1
                implicitWidth: theme.sp(18)
                implicitHeight: theme.sp(18)
                radius: width / 2
                color: row.isDone || row.ticking ? theme.good : checkHover.hovered ? theme.hover : "transparent"
                border.color: row.isDone || row.ticking ? theme.good : checkHover.hovered ? theme.muted : theme.borderStrong
                border.width: 1.5
                Behavior on color { ColorAnimation { duration: 120 } }
                IconGlyph {
                    anchors.centerIn: parent
                    visible: row.isDone || row.ticking || checkHover.hovered
                    name: "check"
                    size: 11
                    color: row.isDone || row.ticking ? (theme.dark ? "#16161a" : "white") : theme.muted
                }
                HoverHandler { id: checkHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: row.toggle() }
                ToolTip.visible: checkHover.hovered
                ToolTip.delay: 500
                ToolTip.text: row.isDone ? qsTr("Not done yet (U)") : qsTr("Done (Space)")
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: theme.sp(3)
                Text {
                    Layout.fillWidth: true
                    text: row.item.text
                    color: row.isDone ? theme.subtle : theme.strong
                    font.pixelSize: theme.textMd
                    font.strikeout: row.isDone
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    lineHeight: 1.1
                }
                // A loop card: why it needs you, and room to answer.
                Text {
                    Layout.fillWidth: true
                    visible: row.isLoop && !row.isDone && (row.item.detail || "").length > 0
                    text: row.item.detail || ""
                    color: theme.muted
                    font.pixelSize: theme.textSm
                    wrapMode: Text.Wrap
                    maximumLineCount: 6
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
                RowLayout {
                    Layout.fillWidth: true
                    visible: row.isLoop && row.item.kind === "unblock" && !row.isDone && !row.snoozed
                    spacing: theme.sp(6)
                    Field {
                        id: answer
                        Layout.fillWidth: true
                        maximumLength: 2000
                        placeholderText: (row.loop.asks || []).length > 0 ? qsTr("Your answer for the agent")
                                                                         : qsTr("A note for the next build (optional)")
                        onAccepted: row.unblock()
                    }
                    ActionButton {
                        text: answer.text.trim().length > 0 ? qsTr("Answer and unblock") : qsTr("Unblock")
                        icon: "play"
                        small: true
                        onClicked: row.unblock()
                    }
                }
                // A question from an agent's report: answer it here.
                RowLayout {
                    Layout.fillWidth: true
                    visible: row.answerShown
                    spacing: theme.sp(6)
                    Field {
                        id: reply
                        Layout.fillWidth: true
                        maximumLength: 2000
                        placeholderText: qsTr("Your answer for the agent")
                        onAccepted: row.sendAnswer()
                    }
                    ActionButton {
                        text: qsTr("Answer")
                        icon: "send"
                        small: true
                        enabled: reply.text.trim().length > 0
                        onClicked: row.sendAnswer()
                    }
                }
                Text {
                    Layout.fillWidth: true
                    visible: (row.item.answer || "").length > 0
                    text: qsTr("You answered: %1").arg(row.item.answer || "")
                    color: theme.muted
                    font.pixelSize: theme.textSm
                    wrapMode: Text.Wrap
                    maximumLineCount: 4
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
                RowLayout {
                    visible: row.isLoop && row.item.kind === "review" && !row.isDone
                    spacing: theme.sp(6)
                    Repeater {
                        model: {
                            const l = row.loop
                            const chips = []
                            if (l.verdict) chips.push({ text: qsTr("Reviewer: %1").arg(l.verdict), warn: l.verdict !== "pass" })
                            if ((l.flags || []).length > 0) chips.push({ text: qsTr("%1 flagged for you").arg(l.flags.length), warn: true })
                            if (l.preview) chips.push({ text: qsTr("Preview ready"), warn: false })
                            return chips
                        }
                        Rectangle {
                            id: chip
                            required property var modelData
                            implicitWidth: chipText.implicitWidth + theme.sp(10)
                            implicitHeight: chipText.implicitHeight + theme.sp(2)
                            radius: theme.radiusSm
                            color: chip.modelData.warn ? Qt.alpha(theme.warn, 0.12) : Qt.alpha(theme.good, 0.12)
                            Text {
                                id: chipText
                                anchors.centerIn: parent
                                text: chip.modelData.text
                                color: chip.modelData.warn ? theme.warn : theme.good
                                font.pixelSize: theme.textXs
                                font.weight: Font.Medium
                            }
                        }
                    }
                }
                // Where it came from, quietly.
                RowLayout {
                    spacing: theme.sp(6)
                    Rectangle {
                        visible: row.item.kind === "decision" || row.item.kind === "db"
                        implicitWidth: kindText.implicitWidth + theme.sp(10)
                        implicitHeight: kindText.implicitHeight + theme.sp(2)
                        radius: theme.radiusSm
                        color: row.item.kind === "db" ? Qt.alpha(theme.warn, 0.12) : theme.accentSoft
                        Text {
                            id: kindText
                            anchors.centerIn: parent
                            text: row.item.kind === "db" ? qsTr("DB step") : qsTr("Decision")
                            color: row.item.kind === "db" ? theme.warn : theme.accent
                            font.pixelSize: theme.textXs
                            font.weight: Font.Medium
                        }
                    }
                    IconGlyph {
                        name: page.fromAgents(row.item) ? "bot" : row.item.source === "hub" ? "check" : "chat"
                        size: 11
                        color: theme.subtle
                    }
                    Text {
                        Layout.fillWidth: true
                        text: {
                            const i = row.item
                            const parts = []
                            if (i.source === "hub") {
                                parts.push(i.project)
                                if (row.isLoop) {
                                    parts.push(qsTr("agent loop"))
                                    if (row.loop.stage) parts.push(row.loop.stage)
                                    if (row.loop.attempts > 0) parts.push(qsTr("try %1").arg(row.loop.attempts))
                                } else {
                                    const st = { sprint: qsTr("Sprint"), in_progress: qsTr("In progress"), review: qsTr("Review") }[i.status]
                                    if (st) parts.push(st)
                                }
                            } else if (i.source === "report" || i.source === "loop") {
                                parts.push((i.project || "").length > 0 ? i.project : qsTr("Agent report"))
                            } else {
                                parts.push(qsTr("Your list"))
                            }
                            if (row.snoozed) parts.push(qsTr("until %1").arg(page.dayLabel(i.snooze)))
                            else if (row.isDone) parts.push(qsTr("done %1").arg(page.dayLabel(i.done)))
                            else if (i.added) parts.push(page.dayLabel(i.added))
                            return parts.filter(p => p && p.length > 0).join(" · ")
                        }
                        color: theme.subtle
                        font.pixelSize: theme.textXs
                        font.features: { "tnum": 1 }
                        elide: Text.ElideRight
                    }
                }
            }

            // Actions: always there for the focused row, on hover otherwise.
            Row {
                Layout.alignment: Qt.AlignTop
                spacing: 2
                opacity: rowHover.hovered || row.activeFocus ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 120 } }
                IconButton {
                    visible: (row.loop.preview || "").startsWith("https://")
                    icon: "eye"
                    tip: qsTr("Open the preview")
                    onClicked: Qt.openUrlExternally(row.loop.preview)
                }
                IconButton {
                    visible: (row.item.url || "").length > 0
                    icon: "git"
                    tip: qsTr("Open the pull request")
                    onClicked: Qt.openUrlExternally(row.item.url)
                }
                IconButton {
                    visible: row.canAnswer && !row.item.asks
                    icon: "chat"
                    tip: qsTr("Answer the agent (A)")
                    onClicked: row.answering ? row.answering = false : row.openAnswer()
                }
                IconButton {
                    visible: (row.item.report || "").length > 0 || row.item.source === "hub"
                    icon: "file"
                    tip: row.item.source === "hub" ? qsTr("Show the task") : qsTr("Open the report")
                    onClicked: page.openRequested(row.item)
                }
                IconButton {
                    visible: !row.isDone && !row.snoozed
                    icon: "clock"
                    tip: qsTr("Snooze until tomorrow (S); right-click for next week")
                    onClicked: kit.humanAction("snooze", row.item.uid, "1")
                    TapHandler { acceptedButtons: Qt.RightButton; onTapped: kit.humanAction("snooze", row.item.uid, "7") }
                }
                IconButton {
                    visible: row.snoozed
                    icon: "refresh"
                    tip: qsTr("Bring it back now")
                    onClicked: kit.humanAction("unsnooze", row.item.uid)
                }
            }
        }
        HoverHandler { id: rowHover }
    }
}
