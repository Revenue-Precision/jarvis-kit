import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "mac"
import "pages"

// The bar panel's stats view: asks, tokens and API-equivalent cost, what
// Jarvis did, what it was used for, tips, and usage by feature
// (jarvis-stats and jarvis-insights). Beside Claude, Antigravity's limits
// (agy usage --json): each model group's 5-hour and weekly meters. On a Mac:
// pages/MacUsage.qml, with Today | 7 Days | All Time in the toolbar.
KitPage {
    icon: "chart"
    id: page
    title: qsTr("Usage")
    canRefresh: true
    onRefreshRequested: { kit.loadStats(); agyUsage.refresh() }
    Component.onCompleted: { kit.loadStats(); agyUsage.refresh() }

    // ---- on a Mac ----
    macContent: typeof isMac !== "undefined" && isMac ? macUsage : null
    macSubtitle: kit.period === "week" ? qsTr("The last 7 days")
               : kit.period === "all" ? qsTr("All time")
               : qsTr("Today, %1").arg(new Date().toLocaleDateString(Qt.locale(translator.language), "dddd d MMMM"))
    Component { id: macUsage; MacUsage {} }
    macToolbar: Component {
        MacSegmentedControl {
            model: [qsTr("Today"), qsTr("7 Days"), qsTr("All Time")]
            currentIndex: Math.max(0, ["today", "week", "all"].indexOf(kit.period))
            onActivated: (index) => kit.period = ["today", "week", "all"][index]
        }
    }

    readonly property var st: kit.stats
    readonly property var ins: kit.insights
    function money(x) { x = x || 0; return "$" + (x > 0 && x < 1 ? x.toFixed(3) : x.toFixed(2)) }
    // The clock the reset countdowns count from, ticking while the view is open.
    property double now: Date.now()
    Timer { interval: 30000; running: page.visible; repeat: true; onTriggered: page.now = Date.now() }
    function until(ms) {
        const mins = Math.max(1, Math.ceil((ms - page.now) / 60000))
        const d = Math.floor(mins / 1440), h = Math.floor(mins % 1440 / 60), m = mins % 60
        return d > 0 ? qsTr("%1d %2h").arg(d).arg(h) : h > 0 ? qsTr("%1h %2m").arg(h).arg(m) : qsTr("%1 min").arg(m)
    }
    function kfmt(n) { n = n || 0; return n >= 1e6 ? (n / 1e6).toFixed(1) + "M" : n >= 1e3 ? Math.round(n / 1e3) + "k" : String(n) }

    SectionTitle { visible: kit.available; text: qsTr("Claude"); Layout.topMargin: 0 }
    ColumnLayout {
        Layout.fillWidth: true
        visible: kit.available
        spacing: theme.sp(8)
        Segmented {
            options: [{ value: "today", label: qsTr("Today") }, { value: "week", label: qsTr("7 days") }, { value: "all", label: qsTr("All time") }]
            current: kit.period
            onPicked: (value) => kit.period = value
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: theme.sp(8)
            Tile { big: String(page.st.asks || 0); small: qsTr("asks") }
            Tile { big: page.kfmt(page.st.tokens); small: qsTr("tokens") }
            Tile { big: page.money(page.st.cost); small: qsTr("API-equivalent") }
        }
        Text {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            color: theme.muted
            font.pixelSize: theme.textSm
            text: {
                const v = page.st.byVia || {}, parts = []
                if (v.wake) parts.push(qsTr("%1 wake word").arg(v.wake))
                if (v.key) parts.push(qsTr("%1 push-to-talk").arg(v.key))
                if (v.typed) parts.push(qsTr("%1 typed").arg(v.typed))
                if (v.voice) parts.push(qsTr("%1 voice (before tracking)").arg(v.voice))
                parts.push(qsTr("%1 instant (no Claude)").arg(page.st.instant || 0))
                return parts.join(" · ") + "\n" + qsTr("On a subscription nothing is billed per call; it counts toward your usage limits.")
            }
        }

    }

    // ---- Antigravity ----
    SectionTitle { text: qsTr("Antigravity") }
    Card {
        visible: agyUsage.state !== "ok"
        RowLayout {
            Layout.fillWidth: true
            spacing: theme.sp(10)
            IconGlyph { name: "plug"; size: 15; color: theme.subtle }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    Layout.fillWidth: true
                    text: agyUsage.state === "checking" ? qsTr("Checking Antigravity…") : qsTr("Antigravity isn't connected")
                    color: theme.foreground
                    font.pixelSize: theme.textMd
                }
                Text {
                    Layout.fillWidth: true
                    visible: agyUsage.state === "off"
                    wrapMode: Text.Wrap
                    text: agyUsage.installed ? qsTr("Sign in with agy to see your Gemini limits here.")
                                             : qsTr("Install the Antigravity CLI (agy) and sign in to see your Gemini limits here.")
                    color: theme.muted
                    font.pixelSize: theme.textSm
                }
            }
        }
    }
    GridLayout {
        Layout.fillWidth: true
        visible: agyUsage.state === "ok"
        columns: page.width > 620 ? 2 : 1
        columnSpacing: theme.sp(8)
        rowSpacing: theme.sp(8)
        Repeater {
            model: agyUsage.groups
            delegate: Card {
                id: groupCard
                required property var modelData
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                Text {
                    Layout.fillWidth: true
                    text: groupCard.modelData.name
                    color: theme.strong
                    font.pixelSize: theme.textMd
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: groupCard.modelData.models
                    color: theme.subtle
                    font.pixelSize: theme.textXs
                    elide: Text.ElideRight
                    HoverHandler { id: modelsHover }
                    ToolTip.visible: modelsHover.hovered && truncated
                    ToolTip.delay: 400
                    ToolTip.text: text
                }
                Repeater {
                    model: groupCard.modelData.buckets
                    delegate: Meter {
                        required property var modelData
                        Layout.topMargin: theme.sp(6)
                        label: modelData.window === "5h" ? qsTr("5-hour limit") : modelData.window === "weekly" ? qsTr("Weekly limit") : modelData.window
                        used: modelData.used
                        note: modelData.reset > 0 ? qsTr("resets in %1").arg(page.until(modelData.reset)) : qsTr("not used yet")
                    }
                }
            }
        }
    }

    // ---- the rest of Claude's ----
    ColumnLayout {
        Layout.fillWidth: true
        visible: kit.available
        spacing: theme.sp(8)
        SectionTitle { text: qsTr("Jarvis did") }
        Text {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            color: theme.foreground
            font.pixelSize: theme.textMd
            text: {
                const d = [], t = page.st
                if (t.repliesSent) d.push(qsTr("%1 Discord replies sent").arg(t.repliesSent))
                if (t.dmAlerts) d.push(qsTr("%1 DM alerts").arg(t.dmAlerts))
                if (t.gestures) d.push(qsTr("%1 gestures").arg(t.gestures))
                if (t.focusSessions) d.push(qsTr("%1 focus sessions (%2 min)").arg(t.focusSessions).arg(t.focusMinutes))
                if (t.crashFixes) d.push(qsTr("%1 crashes fixed").arg(t.crashFixes))
                if (t.usbFixes) d.push(qsTr("%1 USB revivals").arg(t.usbFixes))
                return d.length ? d.join("\n") : qsTr("Nothing tracked yet for this period.")
            }
        }

        SectionTitle { text: qsTr("Used for") }
        Repeater {
            model: (page.ins.intents || []).slice(0, 6)
            delegate: RowLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: theme.sp(8)
                Text {
                    Layout.preferredWidth: 180
                    text: modelData.name
                    color: theme.foreground
                    font.pixelSize: theme.textMd
                    elide: Text.ElideRight
                }
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 8
                    Rectangle {
                        height: parent.height
                        radius: 3
                        width: Math.max(4, parent.width * modelData.count / Math.max(1, page.ins.asks || 1))
                        color: Qt.alpha(modelData.name === "Unclear" ? theme.danger : theme.accent, 0.75)
                    }
                }
                Text { text: String(modelData.count); color: theme.muted; font.pixelSize: theme.textSm }
            }
        }
        Text {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            color: theme.muted
            font.pixelSize: theme.textSm
            visible: text.length > 0
            text: {
                const i = page.ins, out = []
                if ((i.topAsks || []).length)
                    out.push(qsTr("Most asked: %1").arg(i.topAsks.slice(0, 3).map(a => "“" + a.text + "”" + (a.count > 1 ? " ×" + a.count : "")).join(", ")))
                if ((i.busiest || []).length) out.push(qsTr("Busiest: %1").arg(i.busiest.join(", ")))
                if (i.misfires) out.push(qsTr("%1 misheard or noise (Unclear)").arg(i.misfires))
                if ((i.couldBeInstant || []).length)
                    out.push(qsTr("Could be instant: %1").arg(i.couldBeInstant.map(c => c.what + " ×" + c.count).join(", ")))
                if ((i.unused || []).length) out.push(qsTr("Never used: %1").arg(i.unused.join(", ")))
                return out.join("\n")
            }
        }

        RowLayout {
            Layout.fillWidth: true
            SectionTitle { text: qsTr("Tips") }
            ActionButton {
                Layout.topMargin: theme.sp(8)
                primary: false
                small: true
                icon: "refresh"
                enabled: !kit.tipsLoading
                text: kit.tipsLoading ? qsTr("Thinking…") : qsTr("New tips")
                onClicked: kit.newTips()
                ToolTip.visible: tipsHover.hovered
                ToolTip.delay: 500
                ToolTip.text: qsTr("Ask Claude for fresh tips (about $0.001)")
                HoverHandler { id: tipsHover }
            }
        }
        Repeater {
            model: page.ins.tips || []
            delegate: Text {
                required property var modelData
                Layout.fillWidth: true
                text: "•  " + modelData
                color: theme.foreground
                font.pixelSize: theme.textMd
                wrapMode: Text.Wrap
            }
        }

        SectionTitle { text: qsTr("By feature") }
        Repeater {
            model: page.st.features || []
            delegate: RowLayout {
                required property var modelData
                Layout.fillWidth: true
                Text { Layout.fillWidth: true; text: modelData.name; color: theme.foreground; font.pixelSize: theme.textMd; elide: Text.ElideRight }
                Text {
                    text: qsTr("%1 calls · %2 tokens · %3").arg(modelData.calls).arg(page.kfmt(modelData.tokens)).arg(page.money(modelData.cost))
                    color: theme.muted
                    font.pixelSize: theme.textSm
                }
            }
        }

    }

    component Tile: Rectangle {
        property string big
        property string small
        Layout.fillWidth: true
        implicitHeight: tileColumn.implicitHeight + theme.sp(24)
        radius: theme.radiusLg
        color: theme.surface
        border.color: theme.border
        Column {
            id: tileColumn
            anchors.left: parent.left
            anchors.leftMargin: theme.sp(12)
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            Text { text: small; color: theme.muted; font.pixelSize: theme.textSm }
            Text { text: big; color: theme.strong; font.pixelSize: theme.textXl + 2; font.weight: Font.DemiBold; font.letterSpacing: -0.4; font.features: { "tnum": 1 } }
        }
    }

    // A limit as a bar: how much is used, and when it fills up again.
    component Meter: ColumnLayout {
        property string label
        property real used: 0
        property string note
        Layout.fillWidth: true
        spacing: theme.sp(4)
        RowLayout {
            Layout.fillWidth: true
            Text { text: label; color: theme.foreground; font.pixelSize: theme.textSm }
            Item { Layout.fillWidth: true }
            Text {
                text: qsTr("%1% used").arg(Math.round(used * 100))
                color: used >= 0.9 ? theme.danger : used >= 0.75 ? theme.warn : theme.muted
                font.pixelSize: theme.textSm
                font.features: { "tnum": 1 }
            }
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 6
            radius: 3
            color: theme.surface3
            Rectangle {
                height: parent.height
                radius: 3
                width: used > 0 ? Math.max(height, parent.width * Math.min(1, used)) : 0
                color: used >= 0.9 ? theme.danger : used >= 0.75 ? theme.warn : theme.accent
                Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            }
        }
        Text { text: note; color: theme.subtle; font.pixelSize: theme.textXs; font.features: { "tnum": 1 } }
    }
}
