import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// 1% better every day (jarvis-better): a ledger with one line per project, the
// last ten working days as marks and today's aim beside them. Projects without
// progress come first. A line opens to the aim's checklist, what is waiting
// for someone to try it, and the days before. ↑/↓ move, Enter opens.
FocusScope {
    id: root
    readonly property var projects: kit.better.projects || []
    readonly property var stuck: projects.filter(p => p.stuck >= 2)
    readonly property int waiting: projects.reduce((n, p) => n + p.waiting, 0)
    readonly property bool narrow: width < 720
    property int current: -1
    property string open: ""

    // The last working days up to today, oldest first ("yyyy-MM-dd").
    readonly property var dates: {
        const out = []
        const d = new Date((kit.better.today || Qt.formatDate(new Date(), "yyyy-MM-dd")) + "T12:00:00")
        // From the first day on record: ten at most, five at least.
        const first = projects.reduce((f, p) => p.days.length && p.days[p.days.length - 1].date < f ? p.days[p.days.length - 1].date : f, "9999")
        while (out.length < 5 || (!narrow && out.length < 10 && out[0] > first)) {
            if (d.getDay() !== 0 && d.getDay() !== 6) out.unshift(Qt.formatDate(d, "yyyy-MM-dd"))
            d.setDate(d.getDate() - 1)
        }
        return out
    }
    readonly property int cell: theme.sp(24)
    readonly property int nameWidth: theme.sp(narrow ? 92 : 128)

    function headline() {
        const a = stuck.length === 0 ? qsTr("Every project is moving.")
                : stuck.length === 1 ? qsTr("%1 is stuck.").arg(stuck[0].title)
                : stuck.length === 2 ? qsTr("%1 and %2 are stuck.").arg(stuck[0].title).arg(stuck[1].title)
                : qsTr("%1 projects are stuck.").arg(stuck.length)
        const b = waiting === 0 ? "" : waiting === 1 ? qsTr("1 change isn't confirmed yet.")
                : qsTr("%1 changes aren't confirmed yet.").arg(waiting)
        return b ? a + " " + b : a
    }
    function dayName(date) {
        if (date === kit.better.today) return qsTr("Today")
        return new Date(date + "T12:00:00").toLocaleDateString(Qt.locale(translator.language), "ddd d MMM")
    }
    function toggle(i) { current = i; open = open === projects[i].key ? "" : projects[i].key }
    function move(step) {
        current = Math.max(0, Math.min(projects.length - 1, current + step))
        const row = rows.itemAt(current)
        if (row) flick.contentY = Math.max(0, Math.min(Math.max(0, flick.contentHeight - flick.height), Math.max(Math.min(flick.contentY, row.y + body.y), row.y + body.y + theme.sp(60) - flick.height)))
    }
    Keys.onDownPressed: move(1)
    Keys.onUpPressed: move(-1)
    Keys.onReturnPressed: if (current >= 0) toggle(current)
    Keys.onSpacePressed: if (current >= 0) toggle(current)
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
                visible: text.length > 0
                text: kit.better.error ? qsTr("The Hub couldn't be reached. This is the copy from %1.").arg(kit.better.at || "?") : ""
                color: theme.warn
                font.pixelSize: theme.textSm
                wrapMode: Text.Wrap
            }

            // The days, above their column of marks.
            Item {
                width: parent.width
                height: theme.sp(52)
                Row {
                    x: root.nameWidth
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: theme.sp(6)
                    Repeater {
                        model: root.dates
                        Column {
                            id: dateCell
                            required property string modelData
                            readonly property bool now: modelData === kit.better.today
                            width: root.cell
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: new Date(dateCell.modelData + "T12:00:00").toLocaleDateString(Qt.locale(translator.language), "ddd").charAt(0).toUpperCase()
                                color: dateCell.now ? theme.strong : theme.subtle
                                font.pixelSize: theme.textXs
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: Number(dateCell.modelData.slice(8))
                                color: dateCell.now ? theme.strong : theme.subtle
                                font.pixelSize: theme.textXs
                                font.weight: dateCell.now ? Font.DemiBold : Font.Normal
                                font.features: { "tnum": 1 }
                            }
                        }
                    }
                }
                Text {
                    visible: !root.narrow
                    x: root.nameWidth + root.cell * root.dates.length + theme.sp(20)
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: theme.sp(6)
                    text: qsTr("Today's aim")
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
                    readonly property string aim: p.today && p.today.aim ? p.today.aim : ""
                    width: body.width

                    Rectangle { width: parent.width; height: 1; color: theme.border }

                    Item {
                        width: parent.width
                        height: Math.max(theme.sp(48), aimText.implicitHeight + (root.narrow ? theme.sp(46) : theme.sp(26)))
                        Rectangle {
                            anchors.fill: parent
                            anchors.leftMargin: -theme.sp(10)
                            anchors.rightMargin: -theme.sp(10)
                            anchors.topMargin: 2
                            anchors.bottomMargin: 2
                            radius: theme.radius
                            color: root.activeFocus && root.current === project.index ? theme.selection : lineHover.hovered ? theme.hover : "transparent"
                        }
                        Text {
                            y: theme.sp(13)
                            width: root.nameWidth - theme.sp(8)
                            text: project.p.title
                            color: theme.strong
                            font.pixelSize: theme.textBase
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        Row {
                            x: root.nameWidth
                            y: theme.sp(15)
                            Repeater {
                                model: root.dates
                                Item {
                                    required property string modelData
                                    width: root.cell
                                    height: 14
                                    DayMark {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        status: (project.p.days.find(d => d.date === modelData) || {}).status || ""
                                        alarm: project.isStuck
                                    }
                                }
                            }
                        }
                        Column {
                            x: root.narrow ? 0 : root.nameWidth + root.cell * root.dates.length + theme.sp(20)
                            y: root.narrow ? theme.sp(36) : theme.sp(13)
                            width: parent.width - x
                            Text {
                                id: aimText
                                width: parent.width
                                text: project.aim || qsTr("No aim set for today")
                                color: project.aim ? theme.text : theme.subtle
                                font.pixelSize: theme.textBase
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }
                        }
                        HoverHandler { id: lineHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: { root.forceActiveFocus(); root.toggle(project.index) } }
                    }

                    // ---- opened ----
                    Loader {
                        active: project.opened
                        visible: active
                        x: root.narrow ? 0 : root.nameWidth
                        width: Math.min(parent.width - x, theme.sp(640))
                        sourceComponent: Column {
                            spacing: theme.sp(18)
                            topPadding: theme.sp(4)
                            bottomPadding: theme.sp(24)

                            Text {
                                width: parent.width
                                text: (project.isStuck ? qsTr("No progress for %1 working days.").arg(project.p.stuck) + " " : "")
                                      + qsTr("Where it's going: %1").arg(project.p.direction)
                                color: theme.muted
                                font.pixelSize: theme.textMd
                                lineHeight: 1.25
                                wrapMode: Text.Wrap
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
                            }

                            // The days before, newest first.
                            Repeater {
                                model: project.p.days.filter(d => d.status !== "open")
                                Row {
                                    id: day
                                    required property var modelData
                                    readonly property var d: modelData
                                    property bool saying: false
                                    width: parent.width
                                    spacing: theme.sp(10)
                                    DayMark { y: 2; status: day.d.status }
                                    Column {
                                        width: parent.width - 14 - parent.spacing
                                        spacing: theme.sp(3)
                                        Text {
                                            width: parent.width
                                            text: root.dayName(day.d.date) + (day.d.aim ? "  " + day.d.aim : "")
                                            color: theme.strong
                                            font.pixelSize: theme.textMd
                                            font.weight: Font.Medium
                                            wrapMode: Text.Wrap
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
                                        RowLayout {
                                            visible: day.d.status === "shipped"
                                            width: parent.width
                                            height: implicitHeight + theme.sp(6)
                                            spacing: theme.sp(6)
                                            ActionButton {
                                                small: true
                                                visible: !day.saying
                                                enabled: !kit.betterBusy
                                                primary: false
                                                text: qsTr("It worked")
                                                onClicked: kit.answerBetter(project.p.key, day.d.date, true)
                                            }
                                            ActionButton {
                                                small: true
                                                visible: !day.saying
                                                enabled: !kit.betterBusy
                                                primary: false
                                                text: qsTr("Not fixed")
                                                onClicked: { day.saying = true; note.forceActiveFocus() }
                                            }
                                            Field {
                                                id: note
                                                visible: day.saying
                                                Layout.fillWidth: true
                                                placeholderText: qsTr("What's still wrong?")
                                                onAccepted: send.clicked()
                                                Keys.onEscapePressed: day.saying = false
                                            }
                                            ActionButton {
                                                id: send
                                                small: true
                                                visible: day.saying
                                                enabled: !kit.betterBusy
                                                text: qsTr("Save")
                                                onClicked: if (kit.answerBetter(project.p.key, day.d.date, false, note.text)) day.saying = false
                                            }
                                            Item { visible: !day.saying; Layout.fillWidth: true }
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
                        DayMark { anchors.verticalCenter: parent.verticalCenter; size: 11; status: key.modelData[0] }
                        Text { text: key.modelData[1]; color: theme.subtle; font.pixelSize: theme.textXs }
                    }
                }
            }
        }
    }
}
