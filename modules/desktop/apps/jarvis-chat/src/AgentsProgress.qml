import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Running now, at the top of the Agents tab: one line per agent at work
// (background agents of your Claude Code sessions, jarvis-agent jobs, loop
// jobs), from jarvis-progress. Each has what it is doing, a thin bar and
// "~12 min left". The estimate is measured, never guessed: the median of past
// jobs of the same kind, said under the bar ("like 14 past app builds,
// median 23 min"). The bar stops at 95% until the job ends; past the 90th
// percentile of its kind it says "running long" in amber instead of a time.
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
    readonly property string figures: tab.hud ? tab.font : (typeof monoFont !== "undefined" && monoFont ? monoFont : tab.font)
    implicitHeight: visible ? column.implicitHeight + (framed ? 24 : 0) : 0
    color: !framed ? "transparent" : tab.hud ? tab.tint(tab.accent, 0.03) : tab.bg

    function leftText(r) {
        if (r.state === "long") return qsTr("running long")
        if (r.state !== "running" || r.leftMin < 0) return qsTr("no estimate yet")
        return r.leftMin < 1 ? qsTr("under a minute") : qsTr("~%1 left").arg(minutes(r.leftMin))
    }
    function minutes(m) {
        if (m < 90) return qsTr("%n min", "", Math.round(m))
        return qsTr("%1 h").arg((m / 60).toFixed(1).replace(/\.0$/, ""))
    }
    function detail(r) {
        const parts = [r.kindLabel, qsTr("%1 in").arg(minutes(r.elapsedMin))]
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
                text: qsTr("Estimates from how long past jobs of the same kind took")
                font.family: tab.font
                font.pixelSize: 11
                color: tab.ink
                opacity: 0.35
            }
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
