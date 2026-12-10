import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// The HUD: what's going on, readable at a glance from every view, each chip a
// shortcut to the view behind it. Chips without data hide themselves.
Rectangle {
    id: root
    signal viewRequested(string view)
    signal timelineRequested(string filter)
    signal paletteRequested()
    signal notificationsRequested()
    property bool notificationsOpen: false
    // A narrow window: only the chips that need you, and the palette as a key.
    property bool compact: false

    implicitHeight: theme.barHeight
    color: theme.background

    readonly property int running: activity.running
    readonly property int done: activity.doneToday
    readonly property int failed: activity.failedToday
    readonly property real spend: kit.todayStats.cost || 0
    readonly property var services: connections.services
    readonly property int servicesOk: services.filter(s => s.state === "ok").length
    // Discord alerts off is a choice, not a problem.
    readonly property int servicesNeeding: services.filter(s => s.id !== "discord" && (s.state === "off" || s.state === "failed" || s.state === "auth")).length
    readonly property bool servicesChecking: connections.checking || services.some(s => s.state === "checking")
    readonly property string focusLeft: kit.status.focus || ""

    function money(x) { return "$" + (x >= 100 ? Math.round(x) : x.toFixed(2)) }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: theme.sp(12)
        anchors.rightMargin: theme.sp(8)
        spacing: 2

        // Claude: the one thing every chat needs.
        Chip {
            icon: "chat"
            dot: !backend.claudeFound || backend.authState === "signedOut" ? theme.danger
                 : backend.authState === "checking" ? theme.muted : theme.good
            text: !backend.claudeFound ? qsTr("Claude missing")
                  : backend.authState === "signedOut" ? qsTr("Signed out") : qsTr("Claude")
            tip: !backend.claudeFound ? qsTr("Claude Code isn't installed")
                 : backend.authState === "signedOut" ? qsTr("Claude is signed out: open a new chat to sign in")
                 : backend.account.length > 0 ? qsTr("Signed in as %1").arg(backend.account) : qsTr("Claude Code is ready")
            onClicked: root.viewRequested(backend.ready ? "connections" : "chat")
        }

        Chip {
            visible: activity.available
            icon: "zap"
            live: root.running > 0
            dot: root.running > 0 ? theme.accent : "transparent"
            text: root.running === 0 ? qsTr("Idle") : root.running === 1 ? qsTr("1 running") : qsTr("%1 running").arg(root.running)
            tip: root.running > 0 ? qsTr("Agent runs going now. Click for agents and jobs.") : qsTr("No agent runs going. Click for agents and jobs.")
            onClicked: root.viewRequested("agents")
        }

        // Today's runs: done and failed, like a quest tally.
        Chip {
            visible: activity.available && (root.done + root.failed) > 0
            icon: "check"
            text: root.failed > 0 ? qsTr("%1 done · %2 failed").arg(root.done).arg(root.failed) : qsTr("%1 done today").arg(root.done)
            accent: root.failed > 0 ? theme.danger : ""
            tip: qsTr("Agent runs finished today. Click for the timeline.")
            onClicked: root.timelineRequested("runs")
        }

        Chip {
            visible: kit.hasWork && kit.prs.length > 0
            icon: "git"
            text: kit.prs.length === 1 ? qsTr("1 PR to review") : qsTr("%1 PRs to review").arg(kit.prs.length)
            accent: theme.warn
            tip: qsTr("Pull requests waiting for you. Click for Work.")
            onClicked: root.viewRequested("work")
        }

        Chip {
            visible: kit.available && root.spend > 0 && !root.compact
            icon: "dollar"
            text: root.money(root.spend)
            tip: qsTr("Today's API-equivalent cost (on a subscription nothing is billed per call). Click for usage.")
            onClicked: root.viewRequested("usage")
        }

        // Antigravity's fullest limit, beside Claude's spend.
        Chip {
            visible: agyUsage.state === "ok" && !root.compact
            icon: "chart"
            text: qsTr("agy %1%").arg(Math.round(agyUsage.peak * 100))
            accent: agyUsage.peak >= 0.9 ? theme.danger : agyUsage.peak >= 0.75 ? theme.warn : ""
            tip: {
                const lines = []
                for (const g of agyUsage.groups)
                    lines.push(g.name + ": " + g.buckets.map(b => (b.window === "5h" ? qsTr("5-hour") : b.window === "weekly" ? qsTr("weekly") : b.window)
                                                                 + " " + Math.round(b.used * 100) + "%").join(" · "))
                return qsTr("Antigravity limits used. Click for usage.") + "\n" + lines.join("\n")
            }
            onClicked: root.viewRequested("usage")
        }

        Chip {
            visible: root.services.length > 0 && (!root.compact || root.servicesNeeding > 0)
            icon: "plug"
            dot: root.servicesNeeding > 0 ? theme.warn : root.servicesChecking ? theme.muted : theme.good
            text: root.servicesChecking && root.servicesNeeding === 0 ? qsTr("Checking links…")
                  : qsTr("%1/%2 linked").arg(root.servicesOk).arg(root.services.length)
            tip: root.servicesNeeding > 0 ? qsTr("Some connections need you. Click to fix them.") : qsTr("Connections. Click for details.")
            onClicked: root.viewRequested("connections")
        }

        Chip {
            visible: root.focusLeft.length > 0
            icon: "clock"
            text: root.focusLeft
            tip: qsTr("Focus mode. Click for Today.")
            onClicked: root.viewRequested("today")
        }

        Item { Layout.fillWidth: true }

        // The palette, with its key, so people learn it.
        Rectangle {
            id: paletteButton
            Layout.preferredHeight: theme.controlHeightSm
            Layout.preferredWidth: root.compact ? paletteRow.implicitWidth + theme.sp(14) : Math.max(200, paletteRow.implicitWidth + theme.sp(20))
            Layout.rightMargin: theme.sp(4)
            radius: theme.radius
            color: paletteHover.hovered ? theme.surface2 : theme.surface
            border.color: paletteHover.hovered ? theme.borderStrong : theme.border
            activeFocusOnTab: true
            FocusRing {}
            Keys.onReturnPressed: root.paletteRequested()
            Keys.onSpacePressed: root.paletteRequested()
            RowLayout {
                id: paletteRow
                anchors.fill: parent
                anchors.leftMargin: theme.sp(8)
                anchors.rightMargin: theme.sp(4)
                spacing: theme.sp(6)
                IconGlyph { name: "search"; size: 13; color: theme.subtle }
                Text { visible: !root.compact; Layout.fillWidth: true; text: qsTr("Do anything…"); color: theme.subtle; font.pixelSize: theme.textSm }
                Keycap { text: mod + "P" }
            }
            HoverHandler { id: paletteHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: root.paletteRequested() }
        }

        // The notification bell and its unread count.
        Rectangle {
            id: bell
            Layout.preferredWidth: theme.controlHeight
            Layout.preferredHeight: theme.controlHeightSm
            radius: theme.radiusSm
            color: root.notificationsOpen ? theme.selection : bellHover.hovered ? theme.hover : "transparent"
            activeFocusOnTab: true
            FocusRing {}
            Keys.onReturnPressed: root.notificationsRequested()
            Keys.onSpacePressed: root.notificationsRequested()
            IconGlyph {
                id: bellIcon
                anchors.centerIn: parent
                name: "bell"
                size: 15
                color: root.notificationsOpen || bellHover.hovered ? theme.strong : theme.muted
            }
            Rectangle {
                visible: activity.unread > 0
                x: parent.width - width + 1
                y: -1
                height: 15
                width: Math.max(15, unreadText.implicitWidth + theme.sp(6))
                radius: 7.5
                color: theme.accent
                border.color: theme.background
                border.width: 1.5
                Text {
                    id: unreadText
                    anchors.centerIn: parent
                    text: activity.unread > 99 ? "99+" : String(activity.unread)
                    color: theme.accentForeground
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
            }
            // A small ring-the-bell when something new arrives.
            SequentialAnimation {
                id: ring
                RotationAnimation { target: bellIcon; to: 14; duration: 60 }
                RotationAnimation { target: bellIcon; to: -12; duration: 80 }
                RotationAnimation { target: bellIcon; to: 0; duration: 70 }
            }
            Connections { target: activity; function onNotify() { ring.restart() } }
            HoverHandler { id: bellHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: root.notificationsRequested() }
            ToolTip.visible: bellHover.hovered
            ToolTip.delay: 400
            ToolTip.text: qsTr("Notifications (%1)").arg(mod + "J")
        }
    }

    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: theme.border }

    component Chip: Rectangle {
        id: chip
        property string icon
        property string text
        property string tip
        property color dot: "transparent"
        property string accent: ""
        property bool live: false
        signal clicked()
        Layout.preferredHeight: theme.controlHeightSm
        Layout.preferredWidth: chipRow.implicitWidth + theme.sp(16)
        radius: theme.radius
        color: hover.hovered ? theme.hover : "transparent"
        activeFocusOnTab: visible
        Behavior on color { ColorAnimation { duration: 90 } }
        FocusRing {}
        Keys.onReturnPressed: chip.clicked()
        Keys.onSpacePressed: chip.clicked()
        RowLayout {
            id: chipRow
            anchors.centerIn: parent
            spacing: theme.sp(4)
            Item {
                visible: chip.dot.a > 0
                Layout.preferredWidth: 7
                Layout.preferredHeight: 7
                Rectangle {
                    anchors.centerIn: parent
                    width: 6; height: 6; radius: 3
                    color: chip.dot
                }
                // A beacon while something runs.
                Rectangle {
                    id: pulse
                    anchors.centerIn: parent
                    width: 6; height: 6; radius: width / 2
                    color: "transparent"
                    border.color: chip.dot
                    border.width: 1
                    visible: chip.live
                    ParallelAnimation {
                        running: chip.live
                        loops: Animation.Infinite
                        NumberAnimation { target: pulse; property: "width"; from: 6; to: 16; duration: 1400; easing.type: Easing.OutCubic }
                        NumberAnimation { target: pulse; property: "height"; from: 6; to: 16; duration: 1400; easing.type: Easing.OutCubic }
                        NumberAnimation { target: pulse; property: "opacity"; from: 0.7; to: 0; duration: 1400 }
                    }
                }
            }
            IconGlyph {
                visible: chip.dot.a === 0
                name: chip.icon
                size: 13
                color: chip.accent.length > 0 ? chip.accent : theme.subtle
            }
            Text {
                text: chip.text
                color: hover.hovered ? theme.strong : theme.foreground
                font.pixelSize: theme.textSm
                font.weight: Font.Medium
                font.features: { "tnum": 1 }
            }
        }
        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: chip.clicked() }
        ToolTip.visible: hover.hovered
        ToolTip.delay: 400
        ToolTip.text: chip.tip
    }
}
