import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// The quest log: one feed of everything that happened (agent runs, merges,
// reviews, alerts, briefs, chats), grouped by day, filterable, each entry a
// way into its details. ↑/↓ move, Enter opens, ←/→ change the filter.
FocusScope {
    id: root
    signal entryOpened(var entry)
    // The highlighted entry changed (↑/↓), for the inspector to follow.
    signal currentEntryChanged(var entry)

    // 1% better: each project's aim of the day, when this install has projects.
    readonly property bool hasProgress: (kit.better.projects || []).length > 0
    readonly property bool progress: hasProgress && activity.filter === "progress"

    readonly property var filters: (hasProgress ? [{ id: "progress", label: qsTr("Progress") }] : []).concat([
        { id: "all", label: qsTr("All") },
        { id: "runs", label: qsTr("Runs") },
        { id: "prs", label: qsTr("PRs") },
        { id: "alerts", label: qsTr("Alerts") },
        { id: "briefs", label: qsTr("Briefs") },
        { id: "chats", label: qsTr("Chats") }
    ])

    function focusList() { if (progress) { if (progressPage.item) progressPage.item.forceActiveFocus() } else list.forceActiveFocus() }
    function focusSearch() { search.forceActiveFocus(); search.selectAll() }
    function stepFilter(delta) {
        const i = filters.findIndex(f => f.id === activity.filter)
        activity.filter = filters[(i + delta + filters.length) % filters.length].id
        list.currentIndex = firstEntry(0, 1)
    }
    // The next entry (not a day header) from index, going in step's direction.
    function firstEntry(from, step) {
        const items = activity.items
        for (let i = from; i >= 0 && i < items.length; i += step)
            if (!items[i].header) return i
        return -1
    }
    function dayLabel(day) {
        const today = new Date()
        const d = new Date(day + "T12:00:00")
        const diff = Math.round((new Date(today.getFullYear(), today.getMonth(), today.getDate(), 12) - d) / 86400000)
        if (diff === 0) return qsTr("Today")
        if (diff === 1) return qsTr("Yesterday")
        return d.toLocaleDateString(Qt.locale(translator.language), diff < 7 ? "dddd" : "dddd d MMMM")
    }
    function kindLabel(e) {
        switch (e.kind) {
        case "run": return e.status === "running" ? qsTr("Running") : e.status === "bad" ? qsTr("Run failed")
                         : e.status === "good" ? qsTr("Run complete") : qsTr("Run stopped")
        case "merged": return qsTr("PR merged")
        case "review": return qsTr("Review")
        case "conflict": return qsTr("Conflict")
        case "recheck": return qsTr("Re-check")
        case "rollup": return qsTr("Status")
        case "alert": return qsTr("Alert")
        case "brief": return qsTr("Brief")
        case "night": return qsTr("Night report")
        case "chat": return qsTr("Chat")
        }
        return ""
    }
    function iconFor(e) {
        switch (e.kind) {
        case "run": return e.status === "running" ? "zap" : e.status === "bad" ? "alert" : "bot"
        case "merged": return "git"
        case "review": return "eye"
        case "conflict": return "alert"
        case "recheck": return "refresh"
        case "rollup": return "chart"
        case "alert": return "alert"
        case "brief": return "sun"
        case "night": return "moon"
        case "chat": return "chat"
        }
        return "check"
    }
    function colorFor(status) {
        return status === "running" ? theme.accent : status === "good" ? theme.good : status === "bad" ? theme.danger
             : status === "warn" ? theme.warn : theme.muted
    }

    Keys.onPressed: (event) => {
        if (event.key === Qt.Key_Left && !search.activeFocus) { stepFilter(-1); event.accepted = true }
        else if (event.key === Qt.Key_Right && !search.activeFocus) { stepFilter(1); event.accepted = true }
        else if (event.key === Qt.Key_Slash && !search.activeFocus && !progress) { focusSearch(); event.accepted = true }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        ViewHeader {
            icon: "timeline"
            title: qsTr("Timeline")
            subtitle: root.progress ? qsTr("One small step per project, every day.") : qsTr("Everything Jarvis and your agents did, newest first.")
            scrolled: !root.progress && list.contentY - list.originY > 2
            Rectangle {
                visible: !root.progress
                Layout.preferredWidth: Math.min(280, root.width * 0.32)
                Layout.preferredHeight: theme.controlHeight
                radius: theme.radius
                color: search.activeFocus ? theme.surface2 : theme.surface
                border.color: search.activeFocus ? theme.accentBorder : theme.border
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: theme.sp(8)
                    anchors.rightMargin: theme.sp(6)
                    spacing: theme.sp(6)
                    IconGlyph { name: "search"; size: 13; color: theme.subtle }
                    TextInput {
                        id: search
                        Layout.fillWidth: true
                        color: theme.strong
                        font.pixelSize: theme.textMd
                        clip: true
                        selectByMouse: true
                        selectionColor: Qt.alpha(theme.accent, 0.35)
                        onTextChanged: if (activity.query !== text) activity.query = text
                        // A search set from elsewhere (a project on the start screen) shows here.
                        Component.onCompleted: text = activity.query
                        Connections {
                            target: activity
                            function onItemsChanged() { if (search.text !== activity.query) search.text = activity.query }
                        }
                        Keys.onDownPressed: root.focusList()
                        Keys.onReturnPressed: root.focusList()
                        Keys.onEscapePressed: (event) => {
                            if (text.length > 0) { text = ""; event.accepted = true }
                            else event.accepted = false
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: search.text.length === 0
                            text: qsTr("Search the timeline")
                            color: theme.subtle
                            font.pixelSize: theme.textMd
                        }
                    }
                    Keycap { visible: !search.activeFocus; text: "/" }
                }
            }
        }

        // Filters, with counts, like a quest log's tabs.
        Rectangle {
            Layout.leftMargin: theme.sp(20)
            Layout.topMargin: theme.sp(4)
            Layout.bottomMargin: theme.sp(12)
            implicitWidth: filterRow.implicitWidth + theme.sp(4)
            implicitHeight: filterRow.implicitHeight + theme.sp(4)
            radius: theme.radius + 1
            color: theme.hover
            border.color: theme.border
        Row {
            id: filterRow
            anchors.centerIn: parent
            spacing: 2
            Repeater {
                model: root.filters
                Rectangle {
                    id: tab
                    required property var modelData
                    readonly property bool chosen: activity.filter === modelData.id
                    readonly property int count: activity.counts[modelData.id] || 0
                    width: tabRow.implicitWidth + theme.sp(16)
                    height: theme.controlHeightSm - 2
                    radius: theme.radius - 2
                    color: chosen ? theme.surface3 : tabHover.hovered ? theme.hover : "transparent"
                    border.color: chosen ? theme.border : "transparent"
                    activeFocusOnTab: true
                    FocusRing {}
                    Keys.onReturnPressed: activity.filter = modelData.id
                    Keys.onSpacePressed: activity.filter = modelData.id
                    Behavior on color { ColorAnimation { duration: 90 } }
                    Row {
                        id: tabRow
                        anchors.centerIn: parent
                        spacing: theme.sp(4)
                        Text {
                            text: tab.modelData.label
                            color: tab.chosen || tabHover.hovered ? theme.strong : theme.muted
                            font.pixelSize: theme.textSm
                            font.weight: Font.Medium
                        }
                        Text {
                            visible: tab.modelData.id !== "progress"
                            text: String(tab.count)
                            color: theme.subtle
                            font.pixelSize: theme.textXs
                            font.features: { "tnum": 1 }
                        }
                    }
                    HoverHandler { id: tabHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: { activity.filter = tab.modelData.id; root.focusList() } }
                }
            }
        }
        }

        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: theme.border }

        Loader {
            id: progressPage
            Layout.fillWidth: true
            Layout.fillHeight: true
            active: root.progress
            visible: active
            sourceComponent: ProgressView {}
        }

        ListView {
            id: list
            visible: !root.progress
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            focus: true
            model: activity.items
            boundsBehavior: Flickable.StopAtBounds
            keyNavigationEnabled: true
            highlightMoveDuration: 0
            currentIndex: -1
            ScrollBar.vertical: QuietScrollBar {}
            topMargin: 6
            bottomMargin: 24
            reuseItems: true

            // Day headers aren't stops for ↑/↓.
            property int lastIndex: -1
            onCurrentIndexChanged: {
                const items = activity.items
                if (currentIndex >= 0 && currentIndex < items.length && items[currentIndex].header) {
                    const step = currentIndex >= lastIndex ? 1 : -1
                    let next = root.firstEntry(currentIndex + step, step)
                    if (next < 0) next = root.firstEntry(currentIndex - step, -step)
                    currentIndex = next
                }
                lastIndex = currentIndex
                if (currentIndex >= 0 && currentIndex < activity.items.length && !activity.items[currentIndex].header)
                    root.currentEntryChanged(activity.items[currentIndex])
            }
            onActiveFocusChanged: if (activeFocus && currentIndex < 0) currentIndex = root.firstEntry(0, 1)
            Keys.onReturnPressed: if (currentIndex >= 0) root.entryOpened(activity.items[currentIndex])
            Keys.onSpacePressed: if (currentIndex >= 0) root.entryOpened(activity.items[currentIndex])

            delegate: Loader {
                id: row
                required property var modelData
                required property int index
                width: ListView.view.width
                sourceComponent: modelData.header ? dayHeader : entry
                property bool current: ListView.isCurrentItem
            }

            Component {
                id: dayHeader
                Item {
                    readonly property string day: parent ? parent.modelData.day || "" : ""
                    height: theme.sp(36)
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: theme.sp(24)
                        anchors.rightMargin: theme.sp(24)
                        anchors.topMargin: theme.sp(8)
                        spacing: theme.sp(8)
                        Text {
                            text: root.dayLabel(parent.parent.day)
                            color: theme.muted
                            font.pixelSize: theme.textSm
                            font.weight: Font.DemiBold
                        }
                        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: theme.border }
                    }
                }
            }

            Component {
                id: entry
                Item {
                    id: card
                    readonly property var e: parent ? parent.modelData : ({})
                    readonly property bool current: parent ? parent.current : false
                    readonly property color tone: root.colorFor(e.status)
                    // Status shows in colour only when it needs a look.
                    readonly property bool loud: e.status === "bad" || e.status === "warn" || e.status === "running"
                    height: Math.max(theme.sp(48), body.implicitHeight + theme.sp(16))

                    Rectangle {
                        anchors.fill: parent
                        anchors.leftMargin: theme.sp(16)
                        anchors.rightMargin: theme.sp(16)
                        anchors.topMargin: 2
                        anchors.bottomMargin: 2
                        radius: theme.radius
                        color: card.current && list.activeFocus ? theme.selection
                             : hover.hovered ? theme.hover : "transparent"
                        border.color: card.current && list.activeFocus ? theme.accentBorder : "transparent"
                        Behavior on color { ColorAnimation { duration: 80 } }
                    }

                    // Time
                    Text {
                        x: theme.sp(24)
                        y: theme.sp(11)
                        width: 44
                        text: new Date(card.e.time).toLocaleTimeString(Qt.locale(translator.language), "HH:mm")
                        color: theme.subtle
                        font.pixelSize: theme.textSm
                        font.features: { "tnum": 1 }
                    }
                    // The line and its node.
                    Rectangle {
                        x: theme.sp(24) + 52
                        width: 1
                        height: parent.height
                        color: theme.border
                    }
                    Rectangle {
                        id: node
                        x: theme.sp(24) + 52.5 - width / 2
                        y: theme.sp(8)
                        width: 20
                        height: 20
                        radius: 10
                        color: card.loud ? Qt.alpha(card.tone, 0.12) : theme.surface
                        border.color: card.loud ? Qt.alpha(card.tone, 0.45) : theme.border
                        IconGlyph { anchors.centerIn: parent; name: root.iconFor(card.e); size: 12; color: card.loud ? card.tone : theme.muted }
                        SequentialAnimation on opacity {
                            running: card.e.status === "running"
                            loops: Animation.Infinite
                            NumberAnimation { to: 0.45; duration: 650; easing.type: Easing.InOutSine }
                            NumberAnimation { to: 1; duration: 650; easing.type: Easing.InOutSine }
                        }
                    }

                    ColumnLayout {
                        id: body
                        x: theme.sp(24) + 74
                        y: theme.sp(8)
                        width: parent.width - x - theme.sp(32)
                        spacing: 3
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: theme.sp(6)
                            Text {
                                text: root.kindLabel(card.e)
                                color: card.loud ? card.tone : theme.muted
                                font.pixelSize: theme.textXs
                                font.weight: Font.DemiBold
                            }
                            Text {
                                Layout.fillWidth: true
                                visible: (card.e.meta || "").length > 0
                                text: card.e.meta || ""
                                color: theme.subtle
                                font.pixelSize: theme.textXs
                                elide: Text.ElideRight
                            }
                            // Marked reviewed in the inspector.
                            Row {
                                visible: activity.reviewed.indexOf(card.e.id) >= 0
                                spacing: 3
                                IconGlyph { anchors.verticalCenter: parent.verticalCenter; name: "check"; size: 11; color: theme.good }
                                Text { text: qsTr("Reviewed"); color: theme.subtle; font.pixelSize: theme.textXs }
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            text: card.e.title || ""
                            color: theme.strong
                            font.pixelSize: theme.textBase
                            font.weight: Font.Medium
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            visible: (card.e.detail || "").length > 0
                            text: card.e.detail || ""
                            color: theme.muted
                            font.pixelSize: theme.textMd
                            lineHeight: 1.2
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }
                    }

                    HoverHandler { id: hover; cursorShape: (card.e.action || {}).type !== "none" ? Qt.PointingHandCursor : Qt.ArrowCursor }
                    TapHandler {
                        onTapped: {
                            list.currentIndex = card.parent.index
                            list.forceActiveFocus()
                            root.entryOpened(card.e)
                        }
                    }
                }
            }

            // Nothing to show.
            Column {
                anchors.centerIn: parent
                visible: list.count === 0
                spacing: theme.sp(6)
                IconGlyph { anchors.horizontalCenter: parent.horizontalCenter; name: "timeline"; size: 28; color: theme.subtle }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: activity.query.length > 0 ? qsTr("Nothing matches “%1”.").arg(activity.query)
                          : activity.available ? qsTr("Nothing here yet.")
                          : qsTr("The timeline fills up as Jarvis works: chats here, and agent runs and alerts with the Jarvis kit.")
                    color: theme.muted
                    font.pixelSize: theme.textMd
                    width: Math.min(420, root.width - 48)
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                }
            }
        }
    }

    Component.onCompleted: { kit.loadBetter(); focusList() }
}
