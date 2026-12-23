import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// 1% better every day (jarvis-better): one line per project with its owner and
// today's aim, and its working days as a chart of squares beside them.
// Projects without progress come first. A line opens to what the aim moves
// (and how it reaches money), its checklist, the project's number, and the days
// before, each with room for a note. Pinned projects stay on top of any sort.
// ↑/↓ move, Enter opens, P pins.
FocusScope {
    id: root
    objectName: "progressPage"
    readonly property var projects: kit.orderBetter(kit.better, backend.progressPins, backend.progressSort)
    readonly property var stuck: (kit.better.projects || []).filter(p => p.stuck >= 2)
    readonly property bool narrow: width < 720
    // The selected and the opened project, by key: they stay the same project when the order changes.
    property string selected: ""
    readonly property int current: projects.findIndex(p => p.key === selected)
    property string open: ""
    readonly property var sorts: [
        { text: qsTr("Needs attention"), value: "attention" }, { text: qsTr("Name"), value: "name" },
        { text: qsTr("Owner"), value: "owner" }, { text: qsTr("Most days better"), value: "better" },
        { text: qsTr("Last progress"), value: "progress" }]

    // The last working days up to today, oldest first ("yyyy-MM-dd"): four weeks, two on a narrow window.
    readonly property var dates: {
        const out = []
        const d = new Date((kit.better.today || Qt.formatDate(new Date(), "yyyy-MM-dd")) + "T12:00:00")
        while (out.length < (narrow ? 10 : 20)) {
            if (d.getDay() !== 0 && d.getDay() !== 6) out.unshift(Qt.formatDate(d, "yyyy-MM-dd"))
            d.setDate(d.getDate() - 1)
        }
        return out
    }
    // Where each day's square starts: a little air before every Monday.
    readonly property var places: {
        let x = 0
        return dates.map((date, i) => {
            if (i > 0) x += theme.sp(17) + (new Date(date + "T12:00:00").getDay() === 1 ? theme.sp(7) : 0)
            return x
        })
    }
    readonly property int mark: theme.sp(14)
    readonly property int chartWidth: places[places.length - 1] + mark
    readonly property int scoreWidth: theme.sp(54)

    // This week, over every project: what was marked, and what a person or a number confirmed.
    readonly property var week: {
        const monday = new Date((kit.better.today || Qt.formatDate(new Date(), "yyyy-MM-dd")) + "T12:00:00")
        monday.setDate(monday.getDate() - (monday.getDay() + 6) % 7)
        const from = Qt.formatDate(monday, "yyyy-MM-dd")
        const days = []
        for (const p of projects) for (const d of p.days) if (d.date >= from && d.status !== "open") days.push(d)
        const count = s => days.filter(d => d.status === s).length
        return { days: days.length, better: count("better"), shipped: count("shipped"), none: count("none") }
    }
    function areaName(area) {
        return { product: qsTr("Product"), marketing: qsTr("Marketing"), sales: qsTr("Sales"), cost: qsTr("Cost") }[area] || ""
    }

    // What a project is for right now. The keys are jarvis-better's.
    readonly property var goals: [
        { text: qsTr("No main goal"), value: "" }, { text: qsTr("Make money"), value: "money" },
        { text: qsTr("Get customers"), value: "customers" }, { text: qsTr("Keep customers happy"), value: "keep" },
        { text: qsTr("Prove it works"), value: "prove" }, { text: qsTr("Spend less"), value: "cost" }]
    function goalName(goal) { const g = goals.find(g => g.value === goal); return g && goal ? g.text : "" }
    function pushed(p, name) { const who = (p.pushes || []).find(x => x.name === name); return who ? who.count : 0 }
    // The team, with what each pushed to this project; an owner who isn't on the list stays choosable.
    function ownerChoices(p) {
        const names = (kit.better.people || []).slice()
        if (p.owner && names.indexOf(p.owner) < 0) names.push(p.owner)
        return [{ text: qsTr("No owner"), value: "" }].concat(names.map(n => {
            const count = pushed(p, n)
            return { text: count ? qsTr("%1, %2 pushed this week").arg(n).arg(count) : n, value: n }
        }))
    }
    function headline() {
        const a = stuck.length === 0 ? qsTr("Every project is moving.")
                : stuck.length === 1 ? qsTr("%1 is stuck.").arg(stuck[0].title)
                : stuck.length === 2 ? qsTr("%1 and %2 are stuck.").arg(stuck[0].title).arg(stuck[1].title)
                : qsTr("%1 projects are stuck.").arg(stuck.length)
        return a
    }
    function dayName(date) {
        if (date === kit.better.today) return qsTr("Today")
        return new Date(date + "T12:00:00").toLocaleDateString(Qt.locale(translator.language), "ddd d MMM")
    }
    function numberText(n) {
        if (!n.label) return qsTr("None chosen")
        if (!n.count) return qsTr("%1: not measured yet").arg(n.label)
        if (n.count === 1) return qsTr("%1: %2").arg(n.label).arg(n.last)
        return qsTr("%1: %2, was %3 on %4").arg(n.label).arg(n.last).arg(n.first).arg(dayName(n.since))
    }
    function toggle(i) { selected = projects[i].key; open = open === selected ? "" : selected }
    function pinned(key) { return backend.progressPins.indexOf(key) >= 0 }
    function pin(key) { backend.setProgressPinned(key, !pinned(key)) }
    function move(step) {
        if (!projects.length) return
        selected = projects[Math.max(0, Math.min(projects.length - 1, current + step))].key
        reveal()
    }
    // The keys to the lines: a focus scope alone would hand them back to the sort, if it had them last.
    function focusLines() { sort.focus = false; forceActiveFocus() }
    // Scrolls just enough to show the selected line.
    function reveal() {
        body.forceLayout()   // new lines stand at 0 until then
        const row = rows.itemAt(current)
        if (row) flick.contentY = Math.max(0, Math.min(Math.max(0, flick.contentHeight - flick.height), Math.max(Math.min(flick.contentY, row.y + body.y), row.y + body.y + theme.sp(60) - flick.height)))
    }
    Keys.onDownPressed: move(1)
    Keys.onUpPressed: move(-1)
    Keys.onReturnPressed: if (current >= 0) toggle(current)
    Keys.onSpacePressed: if (current >= 0) toggle(current)
    Keys.onPressed: (event) => {
        if (event.key !== Qt.Key_P || event.modifiers !== Qt.NoModifier || current < 0) return
        event.accepted = true
        if (event.isAutoRepeat) return
        pin(selected)
        reveal()
    }
    Keys.onEscapePressed: (event) => { if (open) open = ""; else event.accepted = false }

    Flickable {
        id: flick
        anchors.fill: parent
        contentHeight: body.implicitHeight + theme.sp(48)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: QuietScrollBar {}

        Column {
            id: body
            x: theme.sp(24)
            y: theme.sp(20)
            width: Math.min(flick.width - theme.sp(48), 1040)

            Text {
                width: Math.min(parent.width, theme.sp(620))
                text: root.headline()
                color: theme.strong
                font.pixelSize: theme.textDisplay
                font.weight: Font.DemiBold
                font.letterSpacing: -0.4
                lineHeight: 1.12
                wrapMode: Text.Wrap
            }
            Text {
                topPadding: theme.sp(6)
                width: parent.width
                visible: root.week.days > 0
                text: qsTr("This week: %1 of %2 days confirmed better, %3 out but not confirmed, %4 without progress.")
                      .arg(root.week.better).arg(root.week.days).arg(root.week.shipped).arg(root.week.none)
                color: theme.muted
                font.pixelSize: theme.textMd
                wrapMode: Text.Wrap
            }
            Text {
                topPadding: theme.sp(6)
                width: parent.width
                visible: text.length > 0
                text: kit.better.error ? qsTr("The Hub couldn't be reached. This is the copy from %1.").arg(kit.better.at || "?") : ""
                color: theme.warn
                font.pixelSize: theme.textSm
                wrapMode: Text.Wrap
            }

            // The sort, and the weeks above their squares.
            Item {
                width: parent.width
                height: theme.sp(40)
                Select {
                    id: sort
                    objectName: "progressSort"
                    x: -theme.sp(8)
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: theme.sp(1)
                    implicitWidth: sortText.implicitWidth + theme.sp(23)
                    implicitHeight: theme.controlHeightSm
                    menuWidth: theme.sp(180)
                    font.pixelSize: theme.textSm
                    textRole: "text"
                    valueRole: "value"
                    model: root.sorts
                    currentIndex: Math.max(0, root.sorts.findIndex(s => s.value === backend.progressSort))
                    Accessible.name: qsTr("Sort the projects")
                    onActivated: (index) => backend.progressSort = root.sorts[index].value
                    // Back to the lines: ↑/↓ move there again.
                    popup.onClosed: root.focusLines()
                    indicator: IconGlyph {
                        x: sort.width - width - theme.sp(8)
                        y: (sort.height - height) / 2
                        name: "down"
                        size: 11
                        color: sortText.color
                    }
                    contentItem: Text {
                        id: sortText
                        leftPadding: theme.sp(8)
                        text: qsTr("Sort: %1").arg(sort.displayText)
                        font: sort.font
                        color: sort.hovered || sort.popup.visible ? theme.strong : theme.muted
                        verticalAlignment: Text.AlignVCenter
                    }
                    background: Rectangle {
                        radius: theme.radius
                        color: sort.hovered || sort.popup.visible ? theme.hover : "transparent"
                        FocusRing { target: sort; visible: sort.visualFocus }
                    }
                }
                Item {
                    visible: !root.narrow
                    x: parent.width - root.chartWidth - root.scoreWidth
                    width: root.chartWidth
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: theme.sp(6) + Math.ceil(weekText.height)
                    TextMetrics { id: weekText; font.pixelSize: theme.textXs; text: "0" }
                    Repeater {
                        model: root.dates
                        Text {
                            required property string modelData
                            required property int index
                            readonly property var day: new Date(modelData + "T12:00:00")
                            visible: day.getDay() === 1 && index < root.dates.length - 2
                            x: root.places[index]
                            text: day.toLocaleDateString(Qt.locale(translator.language), "d MMM")
                            color: theme.subtle
                            font.pixelSize: theme.textXs
                            font.features: { "tnum": 1 }
                        }
                    }
                }
                Text {
                    visible: !root.narrow
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: theme.sp(6)
                    text: qsTr("Better")
                    color: theme.subtle
                    font.pixelSize: theme.textXs
                }
            }

            Repeater {
                id: rows
                model: root.projects
                Column {
                    id: project
                    required property var modelData
                    required property int index
                    readonly property var p: modelData
                    readonly property bool opened: root.open === p.key
                    readonly property bool isStuck: p.stuck >= 2
                    readonly property bool pinned: root.pinned(p.key)
                    readonly property string aim: p.today && p.today.aim ? p.today.aim : ""
                    // Without an aim the line says what was done today instead.
                    readonly property string did: p.today && p.today.outcome ? p.today.outcome
                        : (p.done || []).length ? qsTr("Done today: %1").arg(p.done.join("; ")) : ""
                    width: body.width

                    Rectangle { width: parent.width; height: 1; color: theme.border }

                    Item {
                        width: parent.width
                        height: root.narrow ? theme.sp(72) + aimText.implicitHeight : Math.max(theme.sp(64), aimText.implicitHeight + theme.sp(44))
                        Rectangle {
                            anchors.fill: parent
                            anchors.leftMargin: -theme.sp(10)
                            anchors.rightMargin: -theme.sp(10)
                            anchors.topMargin: 2
                            anchors.bottomMargin: 2
                            radius: theme.radius
                            color: root.activeFocus && root.current === project.index ? theme.selection : lineHover.hovered ? theme.hover : "transparent"
                        }
                        Row {
                            id: nameLine
                            y: theme.sp(12)
                            spacing: theme.sp(8)
                            Text {
                                id: nameText
                                text: project.p.title
                                color: theme.strong
                                font.pixelSize: theme.textBase
                                font.weight: Font.DemiBold
                            }
                            Text {
                                anchors.baseline: nameText.baseline
                                text: [project.p.owner || qsTr("No owner"), root.goalName(project.p.main_goal)].filter(t => t).join(" · ")
                                color: project.p.owner ? theme.subtle : theme.warn
                                font.pixelSize: theme.textSm
                            }
                            Text {
                                anchors.baseline: nameText.baseline
                                visible: project.isStuck
                                text: qsTr("%1 days without progress").arg(project.p.stuck)
                                color: theme.danger
                                font.pixelSize: theme.textSm
                            }
                            // The pin: always on a pinned line, else with the pointer, the selection or the opened line.
                            Item {
                                objectName: "pin-" + project.p.key
                                width: theme.sp(14)
                                height: nameText.height
                                visible: project.pinned || project.opened || lineHover.hovered || (root.activeFocus && root.current === project.index)
                                IconGlyph {
                                    anchors.centerIn: parent
                                    name: project.pinned ? "pinned" : "pin"
                                    size: 13
                                    color: pinHover.hovered ? theme.strong : project.pinned ? theme.muted : theme.subtle
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    anchors.margins: -theme.sp(6)
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.pin(project.p.key)
                                    HoverHandler { id: pinHover; cursorShape: Qt.PointingHandCursor }
                                }
                                Accessible.role: Accessible.Button
                                Accessible.name: (project.pinned ? qsTr("Unpin %1") : qsTr("Pin %1 to the top")).arg(project.p.title)
                                Accessible.onPressAction: root.pin(project.p.key)
                                ToolTip.visible: pinHover.hovered
                                ToolTip.delay: 500
                                ToolTip.text: project.pinned ? qsTr("Unpin (P)") : qsTr("Pin to the top (P)")
                            }
                        }
                        Text {
                            id: aimText
                            y: theme.sp(33)
                            width: root.narrow ? parent.width : parent.width - root.chartWidth - root.scoreWidth - theme.sp(28)
                            text: project.aim || project.did || qsTr("No aim set for today")
                            color: project.aim || project.did ? theme.text : theme.subtle
                            font.pixelSize: theme.textMd
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }
                        Item {
                            id: chart
                            x: root.narrow ? 0 : parent.width - root.chartWidth - root.scoreWidth
                            y: root.narrow ? parent.height - theme.sp(27) : (parent.height - height) / 2
                            width: root.chartWidth
                            height: root.mark
                            Repeater {
                                model: root.dates
                                DayMark {
                                    required property string modelData
                                    required property int index
                                    readonly property var d: project.p.days.find(d => d.date === modelData) || {}
                                    x: root.places[index]
                                    size: root.mark
                                    status: d.status || ""
                                }
                            }
                        }
                        Text {
                            anchors.verticalCenter: chart.verticalCenter
                            x: chart.x + chart.width
                            width: root.scoreWidth
                            horizontalAlignment: Text.AlignRight
                            visible: project.p.marked > 0
                            text: project.p.better + "/" + project.p.marked
                            color: project.p.better > 0 ? theme.strong : theme.subtle
                            font.pixelSize: theme.textMd
                            font.weight: Font.Medium
                            font.features: { "tnum": 1 }
                        }
                        HoverHandler { id: lineHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: { root.focusLines(); root.toggle(project.index) } }
                    }

                    // ---- opened ----
                    Loader {
                        active: project.opened
                        visible: active
                        width: Math.min(parent.width, theme.sp(680))
                        sourceComponent: Column {
                            spacing: theme.sp(18)
                            topPadding: theme.sp(4)
                            bottomPadding: theme.sp(24)

                            Text {
                                width: parent.width
                                text: qsTr("Where it's going: %1").arg(project.p.direction)
                                color: theme.muted
                                font.pixelSize: theme.textMd
                                lineHeight: 1.25
                                wrapMode: Text.Wrap
                            }

                            // What it moves, the number that tells, and who owns it.
                            Grid {
                                columns: 2
                                columnSpacing: theme.sp(16)
                                rowSpacing: theme.sp(6)
                                readonly property int valueWidth: parent.width - theme.sp(140)
                                Text { width: theme.sp(124); text: qsTr("Effect on revenue"); color: theme.subtle; font.pixelSize: theme.textMd; wrapMode: Text.Wrap }
                                Text {
                                    width: parent.valueWidth
                                    text: [root.areaName((project.p.today || {}).area), (project.p.today || {}).revenue].filter(t => t).join(": ") || qsTr("Not written down yet")
                                    color: (project.p.today || {}).revenue ? theme.text : theme.subtle
                                    font.pixelSize: theme.textMd
                                    wrapMode: Text.Wrap
                                }
                                Text { width: theme.sp(124); text: qsTr("Its number"); color: theme.subtle; font.pixelSize: theme.textMd; wrapMode: Text.Wrap }
                                Text {
                                    width: parent.valueWidth
                                    text: root.numberText(project.p.number || {})
                                    color: (project.p.number || {}).count ? theme.text : theme.subtle
                                    font.pixelSize: theme.textMd
                                    font.features: { "tnum": 1 }
                                    wrapMode: Text.Wrap
                                }
                                Text { width: theme.sp(124); text: qsTr("Pushed this week"); color: theme.subtle; font.pixelSize: theme.textMd; wrapMode: Text.Wrap }
                                Text {
                                    width: parent.valueWidth
                                    text: (project.p.pushes || []).map(x => x.name + " " + x.count).join(", ") || qsTr("Nothing")
                                    color: (project.p.pushes || []).length ? theme.text : theme.subtle
                                    font.pixelSize: theme.textMd
                                    font.features: { "tnum": 1 }
                                    wrapMode: Text.Wrap
                                }
                                Text { width: theme.sp(124); text: qsTr("Merged today"); color: theme.subtle; font.pixelSize: theme.textMd; wrapMode: Text.Wrap }
                                Text {
                                    width: parent.valueWidth
                                    readonly property var done: project.p.done || []
                                    text: done.slice(0, 8).concat(done.length > 8 ? [qsTr("and %1 more").arg(done.length - 8)] : []).join("\n") || qsTr("Nothing")
                                    textFormat: Text.PlainText
                                    color: done.length ? theme.text : theme.subtle
                                    font.pixelSize: theme.textMd
                                    lineHeight: 1.2
                                    wrapMode: Text.Wrap
                                }
                                Text { width: theme.sp(124); visible: used.visible; text: qsTr("Used today"); color: theme.subtle; font.pixelSize: theme.textMd; wrapMode: Text.Wrap }
                                Text {
                                    id: used
                                    width: parent.valueWidth
                                    visible: (project.p.used || []).length > 0
                                    readonly property var rows: (project.p.used || []).filter(u => u.today.others + u.today.team > 0)
                                    text: rows.map(u => u.today.team ? qsTr("%1: %2, and %3 by us").arg(u.label).arg(u.today.others).arg(u.today.team)
                                                                     : u.label + ": " + u.today.others).join("\n") || qsTr("Nothing")
                                    textFormat: Text.PlainText
                                    color: rows.length ? theme.text : theme.subtle
                                    font.pixelSize: theme.textMd
                                    font.features: { "tnum": 1 }
                                    lineHeight: 1.2
                                    wrapMode: Text.Wrap
                                }
                                Text { text: qsTr("Main goal"); color: theme.subtle; font.pixelSize: theme.textMd; height: theme.controlHeight; verticalAlignment: Text.AlignVCenter }
                                Select {
                                    width: theme.sp(260)
                                    textRole: "text"
                                    valueRole: "value"
                                    model: root.goals
                                    currentIndex: Math.max(0, root.goals.findIndex(g => g.value === (project.p.main_goal || "")))
                                    enabled: !kit.betterBusy
                                    Accessible.name: qsTr("Main goal")
                                    onActivated: (index) => { if (root.goals[index].value !== (project.p.main_goal || "")) kit.aimBetter(project.p.key, root.goals[index].value) }
                                }
                                Text { text: qsTr("Owner"); color: theme.subtle; font.pixelSize: theme.textMd; height: theme.controlHeight; verticalAlignment: Text.AlignVCenter }
                                Select {
                                    id: ownerSelect
                                    readonly property var choices: root.ownerChoices(project.p)
                                    visible: (kit.better.people || []).length > 0
                                    width: theme.sp(260)
                                    textRole: "text"
                                    valueRole: "value"
                                    model: choices
                                    currentIndex: Math.max(0, choices.findIndex(c => c.value === (project.p.owner || "")))
                                    displayText: project.p.owner || qsTr("No owner")
                                    enabled: !kit.betterBusy
                                    Accessible.name: qsTr("Owner")
                                    onActivated: (index) => { if (choices[index].value !== (project.p.owner || "")) kit.ownBetter(project.p.key, choices[index].value) }
                                }
                                // Without a list of people, the name is typed.
                                Field {
                                    id: ownerField
                                    visible: !ownerSelect.visible
                                    width: theme.sp(190)
                                    text: project.p.owner || ""
                                    placeholderText: qsTr("Who owns it?")
                                    enabled: !kit.betterBusy
                                    Accessible.name: qsTr("Owner")
                                    onEditingFinished: if (text.trim() !== (project.p.owner || "")) kit.ownBetter(project.p.key, text)
                                }
                            }

                            // Today's checklist.
                            Column {
                                width: parent.width
                                visible: project.aim.length > 0
                                spacing: theme.sp(7)
                                Text {
                                    text: qsTr("It's better today if")
                                    color: theme.strong
                                    font.pixelSize: theme.textMd
                                    font.weight: Font.DemiBold
                                }
                                Repeater {
                                    model: (project.p.today || {}).checks || []
                                    Row {
                                        id: check
                                        required property var modelData
                                        width: parent.width
                                        spacing: theme.sp(8)
                                        Rectangle {
                                            y: 2
                                            width: 14; height: 14; radius: 4
                                            color: check.modelData.ok === true ? theme.good : "transparent"
                                            border.width: check.modelData.ok === true ? 0 : 1.5
                                            border.color: check.modelData.ok === false ? theme.danger : theme.borderStrong
                                            IconGlyph { anchors.centerIn: parent; visible: check.modelData.ok === true; name: "check"; size: 10; color: theme.background }
                                        }
                                        Text {
                                            width: parent.width - 14 - parent.spacing
                                            text: check.modelData.text
                                            color: theme.text
                                            font.pixelSize: theme.textMd
                                            wrapMode: Text.Wrap
                                        }
                                    }
                                }
                                Text {
                                    width: parent.width
                                    visible: text.length > 0
                                    text: (project.p.today || {}).why || ""
                                    color: theme.subtle
                                    font.pixelSize: theme.textSm
                                    wrapMode: Text.Wrap
                                }
                                DayNotes {
                                    visible: (project.p.today || {}).status === "open"
                                    width: parent.width
                                    project: project.p.key
                                    day: project.p.today || ({})
                                }
                            }

                            // The days before, newest first.
                            Repeater {
                                model: project.p.days.filter(d => d.status !== "open").slice(0, 10)
                                Row {
                                    id: day
                                    required property var modelData
                                    readonly property var d: modelData
                                    width: parent.width
                                    spacing: theme.sp(10)
                                    DayMark { y: 2; size: 14; status: day.d.status }
                                    Column {
                                        width: parent.width - 14 - parent.spacing
                                        spacing: theme.sp(3)
                                        RowLayout {
                                            width: parent.width
                                            spacing: theme.sp(12)
                                            Text {
                                                Layout.fillWidth: true
                                                text: root.dayName(day.d.date) + (day.d.aim ? "  " + day.d.aim : "")
                                                color: theme.strong
                                                font.pixelSize: theme.textMd
                                                font.weight: Font.Medium
                                                wrapMode: Text.Wrap
                                            }
                                            Text {
                                                id: noteLink
                                                Layout.alignment: Qt.AlignTop
                                                visible: day.d.status !== "shipped" && !notes.saying
                                                text: qsTr("Add a note")
                                                color: linkHover.hovered || activeFocus ? theme.strong : theme.subtle
                                                font.pixelSize: theme.textSm
                                                font.underline: activeFocus
                                                activeFocusOnTab: true
                                                Accessible.role: Accessible.Button
                                                Accessible.name: text
                                                Keys.onReturnPressed: notes.say("note")
                                                Keys.onSpacePressed: notes.say("note")
                                                HoverHandler { id: linkHover; cursorShape: Qt.PointingHandCursor }
                                                TapHandler { onTapped: notes.say("note") }
                                            }
                                        }
                                        Text {
                                            width: parent.width
                                            visible: text.length > 0
                                            text: [day.d.outcome, day.d.status === "none" ? day.d.reason : "", day.d.status === "better" ? day.d.proof : ""].filter(t => t).join(" ")
                                            color: theme.muted
                                            font.pixelSize: theme.textMd
                                            lineHeight: 1.2
                                            wrapMode: Text.Wrap
                                        }
                                        Text {
                                            width: parent.width
                                            visible: day.d.status === "shipped" && text.length > 0
                                            text: day.d.ask || ""
                                            color: theme.text
                                            font.pixelSize: theme.textMd
                                            wrapMode: Text.Wrap
                                        }
                                        Text {
                                            width: parent.width
                                            visible: text.length > 0
                                            text: [root.areaName(day.d.area), day.d.revenue || ""].filter(t => t).join(": ")
                                            color: theme.subtle
                                            font.pixelSize: theme.textSm
                                            wrapMode: Text.Wrap
                                        }
                                        DayNotes {
                                            id: notes
                                            width: parent.width
                                            project: project.p.key
                                            day: day.d
                                            quiet: day.d.status !== "shipped"
                                            judge: day.d.status === "shipped"
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Rectangle { width: parent.width; height: 1; color: theme.border }

            // What the marks mean.
            Flow {
                width: parent.width
                topPadding: theme.sp(14)
                spacing: theme.sp(18)
                Repeater {
                    model: [["better", qsTr("Better, and confirmed")], ["shipped", qsTr("Out, not confirmed")],
                            ["none", qsTr("No progress")], ["open", qsTr("Today, not marked yet")]]
                    Row {
                        id: key
                        required property var modelData
                        spacing: theme.sp(6)
                        DayMark { anchors.verticalCenter: parent.verticalCenter; size: 12; status: key.modelData[0] }
                        Text { text: key.modelData[1]; color: theme.subtle; font.pixelSize: theme.textXs }
                    }
                }
            }
        }
    }
}
