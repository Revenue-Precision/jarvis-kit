import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "mac"
import "pages"

// The bar panel's stats view: asks, tokens and API-equivalent cost, what
// Jarvis did, what it was used for, tips, and usage by feature
// (jarvis-stats and jarvis-insights). On a Mac: pages/MacUsage.qml, with
// Today | 7 Days | All Time in the toolbar.
KitPage {
    id: page
    title: qsTr("Usage")
    canRefresh: true
    onRefreshRequested: kit.loadStats()
    Component.onCompleted: kit.loadStats()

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
    function kfmt(n) { n = n || 0; return n >= 1e6 ? (n / 1e6).toFixed(1) + "M" : n >= 1e3 ? Math.round(n / 1e3) + "k" : String(n) }

    Row {
        spacing: 6
        Repeater {
            model: [{ value: "today", label: qsTr("Today") }, { value: "week", label: qsTr("7 days") }, { value: "all", label: qsTr("All time") }]
            delegate: ActionButton {
                required property var modelData
                small: true
                primary: kit.period === modelData.value
                text: modelData.label
                onClicked: kit.period = modelData.value
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 10
        Tile { big: String(page.st.asks || 0); small: qsTr("asks") }
        Tile { big: page.kfmt(page.st.tokens); small: qsTr("tokens") }
        Tile { big: page.money(page.st.cost); small: qsTr("API-equivalent") }
    }
    Text {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        color: theme.muted
        font.pixelSize: 12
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

    SectionTitle { text: qsTr("Jarvis did") }
    Text {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        color: theme.foreground
        font.pixelSize: 13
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
            spacing: 10
            Text {
                Layout.preferredWidth: 180
                text: modelData.name
                color: theme.foreground
                font.pixelSize: 13
                elide: Text.ElideRight
            }
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 8
                Rectangle {
                    height: parent.height
                    radius: 4
                    width: Math.max(4, parent.width * modelData.count / Math.max(1, page.ins.asks || 1))
                    color: modelData.name === "Unclear" ? theme.danger : theme.accent
                }
            }
            Text { text: String(modelData.count); color: theme.muted; font.pixelSize: 12 }
        }
    }
    Text {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        color: theme.muted
        font.pixelSize: 12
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
            Layout.topMargin: 10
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
            font.pixelSize: 13
            wrapMode: Text.Wrap
        }
    }

    SectionTitle { text: qsTr("By feature") }
    Repeater {
        model: page.st.features || []
        delegate: RowLayout {
            required property var modelData
            Layout.fillWidth: true
            Text { Layout.fillWidth: true; text: modelData.name; color: theme.foreground; font.pixelSize: 13; elide: Text.ElideRight }
            Text {
                text: qsTr("%1 calls · %2 tokens · %3").arg(modelData.calls).arg(page.kfmt(modelData.tokens)).arg(page.money(modelData.cost))
                color: theme.muted
                font.pixelSize: 12
            }
        }
    }

    component Tile: Rectangle {
        property string big
        property string small
        Layout.fillWidth: true
        implicitHeight: tileColumn.implicitHeight + 22
        radius: theme.radius
        color: theme.surface
        border.color: Qt.alpha(theme.selection, 0.9)
        Column {
            id: tileColumn
            anchors.centerIn: parent
            spacing: 2
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: big; color: theme.strong; font.pixelSize: 20; font.weight: Font.DemiBold }
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: small; color: theme.muted; font.pixelSize: 11 }
        }
    }
}
