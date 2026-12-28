import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Running now, at the top of the Agents tab: one line per agent at work
// (background agents of your Claude Code sessions, jarvis-agent jobs, loop
// jobs), from jarvis-progress. Each has what it is doing, a thin bar and
// "~8–25 min left": a time about 4 in 5 jobs like it finish within, measured
// from past jobs, never guessed; the line under the bar says which ("like 14
// past app builds, median 23 min"). The bar stops at 95% until the job ends;
// past the time first expected it turns amber, says "longer than usual" and
// how much longer such jobs went on for ("~5–30 min more"). The label's right side says how often
// recent jobs did finish within the time shown (from 10 finished jobs on).
// Three lines show; the rest open with "+N more". Reads the tab's look (`tab`).
Rectangle {
    id: band
    readonly property var items: (kit.progress.running || [])
    property bool expanded: false
    // false inside a page that has its own margins and background (the Mac page): no inset, no fill, no rule
    property bool framed: true
    readonly property int shown: expanded ? items.length : Math.min(items.length, 3)
    readonly property bool narrow: width < 680
    // Too narrow for the time beside the name: the name gets the line, the time goes under the bar.
    readonly property bool tight: width < 300
    readonly property int scored: kit.progress.scored || 0
    readonly property string basis: scored >= 10
        ? qsTr("%1% of the last %2 jobs finished within the time shown").arg(kit.progress.withinPct).arg(scored)
        : qsTr("Estimates from how long past jobs of the same kind took")
    readonly property string figures: tab.hud ? tab.font : (typeof monoFont !== "undefined" && monoFont ? monoFont : tab.font)
    implicitHeight: visible ? column.implicitHeight + (framed ? 24 : 0) : 0
    color: !framed ? "transparent" : tab.hud ? tab.tint(tab.accent, 0.03) : tab.bg

    function leftText(r) {
        if (r.state === "long")
            return r.leftMin < 0 ? qsTr("longer than usual") : qsTr("~%1 more").arg(range(r))
        if (r.state !== "running" || r.leftMin < 0) return qsTr("no estimate yet")
        return r.leftMin < 1 ? qsTr("under a minute") : qsTr("~%1 left").arg(range(r))
    }
    // "8–25 min", "45 min – 2 h", or one time when the two ends are the same
    function range(r) {
        const low = r.leftLowMin, high = r.leftMin
        if (low === undefined || low < 0 || low >= high) return minutes(high)
        if (high < 90) return Math.round(low) + "–" + minutes(high)
        return low < 90 ? minutes(low) + " – " + minutes(high) : hours(low) + "–" + minutes(high)
    }
    function hours(m) { return (m / 60).toFixed(1).replace(/\.0$/, "") }
    function minutes(m) {
        if (m < 90) return qsTr("%n min", "", Math.round(m))
        return qsTr("%1 h").arg(hours(m))
    }
    function detail(r) {
        const parts = [r.kindLabel, qsTr("%1 in").arg(minutes(r.elapsedMin))]
        if (r.state === "long" && r.leftMin >= 0) parts.push(qsTr("longer than usual"))
        if (r.toolCalls >= 0) parts.push(qsTr("%n tool calls", "", r.toolCalls))
        return parts.join("  ·  ")
    }

    ColumnLayout {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: !band.framed ? 0 : band.narrow ? 14 : 20
        anchors.rightMargin: !band.framed ? 0 : band.narrow ? 14 : 20
        anchors.topMargin: band.framed ? 12 : 0
        spacing: 12

        // The label: how many, and the nearest finish.
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Text {
                text: tab.hud ? qsTr("Running now").toUpperCase() : qsTr("Running now")
                font.family: tab.font
                font.pixelSize: 11
                font.weight: Font.DemiBold
                font.letterSpacing: tab.hud ? 2 : 0.3
                color: tab.hud ? tab.accent : tab.ink
                opacity: tab.hud ? 0.9 : 0.55
            }
            Text {
                text: band.items.length
                font.family: band.figures
                font.pixelSize: 11
                font.features: { "tnum": 1 }
                color: tab.ink
                opacity: 0.45
            }
            Item { Layout.fillWidth: true }
            Text {
                visible: !band.narrow
                text: band.basis
                font.family: tab.font
                font.pixelSize: 11
                color: tab.ink
                opacity: 0.35
            }
        }

        // On a narrow window the label has no room beside it: how often the times held goes under it.
        Text {
            visible: band.narrow && band.scored >= 10
            Layout.fillWidth: true
            Layout.topMargin: -6
            text: band.basis
            wrapMode: Text.Wrap
            font.family: tab.font
            font.pixelSize: 11
            color: tab.ink
            opacity: 0.45
        }

        // Side by side, about 360 px each (three on a wide window, one on a phone).
        GridLayout {
            Layout.fillWidth: true
            columns: Math.max(1, Math.floor((band.width + columnSpacing) / (360 + columnSpacing)))
            columnSpacing: 28
            rowSpacing: 14
        Repeater {
            model: band.shown
            delegate: ColumnLayout {
                id: row
                required property int index
                readonly property var r: band.items[index]
                readonly property bool isLong: r.state === "long"
                readonly property bool known: r.state === "running"
                readonly property color tone: isLong ? tab.askColor : tab.accent
                Layout.fillWidth: true
                spacing: 5

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    Text {
                        Layout.fillWidth: true
                        text: row.r.description
                        textFormat: Text.PlainText
                        wrapMode: band.tight ? Text.Wrap : Text.NoWrap
                        maximumLineCount: band.tight ? 2 : 1
                        elide: Text.ElideRight
                        font.family: tab.font
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: tab.strong
                    }
                    Text {
                        visible: !band.tight
                        text: band.leftText(row.r)
                        font.family: band.figures
                        font.pixelSize: 12
                        font.features: { "tnum": 1 }
                        color: row.known ? tab.ink : row.tone
                        opacity: row.known ? 0.9 : 1
                    }
                }

                // The bar: a hairline track, the measured part in the accent (amber once it runs long),
                // a soft head where it is now. No estimate: a short dash that drifts along the track.
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 4
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: 2
                        radius: 1
                        color: tab.hud ? tab.tint(tab.accent, 0.14) : tab.line
                    }
                    Rectangle {
                        id: fill
                        visible: row.r.state !== "unknown"
                        anchors.verticalCenter: parent.verticalCenter
                        height: 4
                        radius: 2
                        width: Math.max(height, parent.width * row.r.progress)
                        color: row.tone
                        Behavior on width { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }
                    }
                    Rectangle {
                        visible: fill.visible && !row.isLong
                        anchors.verticalCenter: parent.verticalCenter
                        x: fill.width - width / 2
                        width: 10; height: 10; radius: 5
                        color: tab.tint(row.tone, 0.22)
                        SequentialAnimation on opacity {
                            running: tab.visible && fill.visible && !row.isLong
                            loops: Animation.Infinite
                            NumberAnimation { from: 1; to: 0.25; duration: 1100; easing.type: Easing.InOutSine }
                            NumberAnimation { from: 0.25; to: 1; duration: 1100; easing.type: Easing.InOutSine }
                        }
                    }
                    Rectangle {
                        id: drift
                        visible: row.r.state === "unknown"
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(60, parent.width / 5); height: 2; radius: 1
                        color: tab.dim
                        NumberAnimation on x {
                            running: drift.visible && tab.visible
                            loops: Animation.Infinite
                            from: 0; to: Math.max(0, drift.parent.width - drift.width); duration: 2400
                            easing.type: Easing.InOutSine
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    Layout.topMargin: 1
                    text: (band.tight ? band.leftText(row.r) + "  ·  " : "") + band.detail(row.r)
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.family: tab.font
                    font.pixelSize: 11
                    font.features: { "tnum": 1 }
                    color: tab.ink
                    opacity: 0.55
                }
                // Its newest tool call, and the history the estimate comes from.
                Text {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: row.r.lastAction
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.family: band.figures
                    font.pixelSize: 10
                    color: tab.ink
                    opacity: 0.55
                }
                Text {
                    Layout.fillWidth: true
                    text: row.r.history
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.family: tab.font
                    font.pixelSize: 11
                    font.italic: true
                    color: tab.ink
                    opacity: 0.5
                    ToolTip.visible: historyHover.hovered && truncated
                    ToolTip.text: row.r.history
                    HoverHandler { id: historyHover }
                }
            }
        }
        }

        Text {
            visible: band.items.length > 3
            text: band.expanded ? qsTr("Show fewer") : qsTr("+%n more", "", band.items.length - 3)
            font.family: tab.font
            font.pixelSize: 11
            color: tab.accent
            opacity: moreHover.hovered ? 1 : 0.75
            HoverHandler { id: moreHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: band.expanded = !band.expanded }
        }
    }

    Rectangle {
        visible: band.framed
        anchors.bottom: parent.bottom
        width: parent.width
        height: 1
        color: tab.hud ? tab.tint(tab.accent, 0.12) : tab.line
    }

    // Every 15 seconds while the tab shows.
    Timer {
        interval: 15000
        running: tab.visible && kit.hasProgress
        repeat: true
        triggeredOnStart: true
        onTriggered: kit.loadProgress()
    }
}
