import QtQuick
import ".."
import "../mac"

// Usage on a Mac (SPEC 4.9): four stat tiles (the same as Today's), then How
// you asked, Used for and By feature on the left; What stands out, Tips and
// Jarvis did on the right. Made by UsageView.qml (`page`: st, ins, money, kfmt).
Item {
    id: usage
    implicitHeight: content.implicitHeight

    readonly property var st: page.st
    readonly property var ins: page.ins
    readonly property var via: st.byVia || {}
    readonly property bool empty: (st.asks || 0) === 0
    readonly property bool narrow: width < 720
    readonly property real colWidth: narrow ? width : (width - 24) / 2

    // How you asked: wake word, push to talk, typed (and voice from before tracking).
    readonly property var asked: [
        { label: qsTr("Wake word"), count: via.wake || 0, color: theme.chart1 },
        { label: qsTr("Push to talk"), count: via.key || 0, color: theme.chart2 },
        { label: qsTr("Typed"), count: via.typed || 0, color: theme.chart3 },
        { label: qsTr("Voice (before tracking)"), count: via.voice || 0, color: theme.idle }
    ].filter(function (x) { return x.count > 0 })
    readonly property int askedTotal: asked.reduce(function (n, x) { return n + x.count }, 0)
    readonly property var intents: (ins.intents || []).slice(0, 6)
    readonly property int intentMax: intents.reduce(function (n, x) { return Math.max(n, x.count) }, 1)
    // "Unclear" is a mishearing, not an error: it reads Misheard, in grey.
    function intentName(n) { return n === "Unclear" ? qsTr("Misheard") : n }
    readonly property var standsOut: {
        const i = ins, out = []
        if ((i.topAsks || []).length)
            out.push([qsTr("Most asked"), i.topAsks.slice(0, 1).map(function (a) { return "“" + a.text.charAt(0).toUpperCase() + a.text.slice(1) + "”" + (a.count > 1 ? " <font color=\"" + theme.text2 + "\">×" + a.count + "</font>" : "") }).join(", ")])
        if ((i.busiest || []).length) out.push([qsTr("Busiest"), i.busiest.join(qsTr(" and "))])
        if (i.misfires && !(i.intents || []).some(function (x) { return x.name === "Unclear" }))
            out.push([qsTr("Misheard"), qsTr("%1 misheard or noise").arg(i.misfires)])
        if ((i.couldBeInstant || []).length)
            out.push([qsTr("Could be instant"), i.couldBeInstant.map(function (c, k) { const w = k === 0 ? c.what.charAt(0).toUpperCase() + c.what.slice(1) : c.what; return w + " <font color=\"" + theme.text2 + "\">×" + c.count + "</font>" }).join(", ")])
        if ((i.unused || []).length)
            out.push([qsTr("Never used"), i.unused.map(function (u) { return u === "gestures" ? qsTr("Hand gestures") : u }).join(", ")])
        return out
    }
    readonly property var did: {
        const t = st, d = []
        if (t.repliesSent) d.push([t.repliesSent, qsTr("Discord replies")])
        if (t.dmAlerts) d.push([t.dmAlerts, qsTr("DM alerts")])
        if (t.instant) d.push([t.instant, qsTr("Instant answers")])
        if (t.gestures) d.push([t.gestures, qsTr("Gestures")])
        if (t.crashFixes) d.push([t.crashFixes, qsTr("Crashes fixed")])
        if (t.usbFixes) d.push([t.usbFixes, qsTr("USB revivals")])
        return d
    }
    function esc(t) { return String(t).replace(/&/g, "&amp;").replace(/</g, "&lt;") }
    function money(x) { return "$" + (x || 0).toFixed(2) }

    Column {
        id: content
        width: parent.width
        spacing: 16

        Grid {
            id: tiles
            width: parent.width
            columns: usage.width < 560 ? 2 : 4
            spacing: 12
            readonly property real tileWidth: (width - (columns - 1) * spacing) / columns
            readonly property string tokens: {
                const n = usage.st.tokens || 0
                return n >= 1e6 ? (n / 1e6).toFixed(n >= 1e7 ? 1 : 2) + "M" : n >= 1e3 ? Math.round(n / 1e3) + "k" : String(n)
            }
            StatTile {
                width: tiles.tileWidth
                icon: "bubble"
                label: qsTr("Asks")
                value: String(usage.st.asks || 0)
                zero: usage.empty
                context: qsTr("%1 answered instantly").arg(usage.st.instant || 0)
            }
            StatTile {
                width: tiles.tileWidth
                icon: "chart"
                label: qsTr("Tokens")
                value: /[kM]$/.test(tiles.tokens) ? tiles.tokens.slice(0, -1) : tiles.tokens
                unit: /[kM]$/.test(tiles.tokens) ? tiles.tokens.slice(-1) : ""
                zero: usage.empty
                context: {
                    const f = usage.st.features || []
                    if (!f.length) return qsTr("Nothing used yet")
                    const top = f.slice().sort(function (a, b) { return b.tokens - a.tokens })[0]
                    return qsTr("Mostly the %1").arg(top.name.charAt(0).toLowerCase() + top.name.slice(1))
                }
            }
            StatTile {
                width: tiles.tileWidth
                icon: "key"
                label: qsTr("API-equivalent")
                value: usage.money(usage.st.cost)
                zero: usage.empty
                context: qsTr("Not billed on a subscription")
            }
            StatTile {
                width: tiles.tileWidth
                icon: "timer"
                label: qsTr("Focus")
                value: String(usage.st.focusMinutes || 0)
                unit: qsTr("min")
                zero: !usage.st.focusMinutes
                context: qsTr("%n sessions", "", usage.st.focusSessions || 0)
            }
        }

        // Nothing yet: one card with the shared empty state.
        MacCard {
            visible: usage.empty
            width: parent.width
            height: 300
            MacEmptyState {
                anchors.centerIn: parent
                icon: "chart"
                maximumWidth: 360
                title: kit.period === "today" ? qsTr("No usage yet today") : qsTr("No usage yet")
                text: qsTr("Ask Jarvis something, by voice or here, and it’s counted here.")
            }
        }

        // Claude's own limits: the 5-hour and the weekly window, as Claude Code reports them to its status line
        // (jarvis-limits). Off until switched on here: it sets Claude Code's status line, keeping the person's own.
        PageCard {
            id: claudeLimits
            objectName: "claudeLimitsCard"
            readonly property var l: kit.status.claudeLimits || ({})
            readonly property bool on: l.on === true
            readonly property var windows: [[qsTr("5-hour limit"), l.five_hour], [qsTr("Weekly limit"), l.seven_day]].filter(w => !!w[1])
            visible: kit.available && kit.status.claudeLimits !== undefined && kit.status.claudeLimits !== null
            width: parent.width
            title: qsTr("Claude limits")
            MacText {
                visible: !claudeLimits.on || claudeLimits.windows.length === 0
                width: parent.width
                role: "callout"
                secondary: true
                wrapMode: Text.Wrap
                text: !claudeLimits.on ? qsTr("See how much of your Claude plan is used: the 5-hour limit and the weekly limit. Jarvis reads them from Claude Code's status line; the one you have keeps working.")
                                       : qsTr("No numbers yet. They arrive after your next Claude Code reply in a terminal.")
            }
            Item {
                visible: !claudeLimits.on
                width: parent.width
                height: limitsOn.height + 8
                MacButton {
                    id: limitsOn
                    objectName: "claudeLimitsOn"
                    anchors.bottom: parent.bottom
                    size: "small"
                    text: qsTr("Show My Claude Limits")
                    onClicked: { kit.setSwitch("limits", true); kit.refresh() }
                }
            }
            Repeater {
                model: claudeLimits.on ? claudeLimits.windows : []
                delegate: Item {
                    id: limitRow
                    required property var modelData
                    readonly property real used: Math.max(0, Math.min(1, Number(modelData[1].used) || 0))
                    width: parent ? parent.width : 0
                    height: 30
                    MacText { role: "callout"; text: limitRow.modelData[0] }
                    MacText {
                        anchors.right: parent.right
                        role: "callout"
                        secondary: true
                        tabular: true
                        text: Math.round(limitRow.used * 100) + "%  ·  " + qsTr("resets %1").arg(Qt.formatDateTime(new Date(limitRow.modelData[1].resets * 1000), "ddd HH:mm"))
                    }
                    Rectangle {
                        y: 20
                        width: parent.width
                        height: 4
                        radius: 2
                        color: theme.fillSubtle
                        Rectangle {
                            width: parent.width * limitRow.used
                            height: parent.height
                            radius: 2
                            color: limitRow.used > 0.85 ? theme.dangerText : limitRow.used > 0.6 ? theme.warning : theme.accent
                        }
                    }
                }
            }
            MacText {
                visible: claudeLimits.on && claudeLimits.windows.length > 0 && (claudeLimits.l.at || 0) > 0
                width: parent.width
                role: "caption"
                secondary: true
                text: qsTr("As of %1, your last Claude Code reply in a terminal.").arg(Qt.formatDateTime(new Date((claudeLimits.l.at || 0) * 1000), "ddd HH:mm"))
            }
        }

        // Antigravity's limits beside Claude's (the default look's Usage has them), when agy is installed.
        PageCard {
            objectName: "agyUsageCard"
            visible: agyUsage.installed
            width: parent.width
            title: qsTr("Antigravity")
            MacText {
                visible: agyUsage.state !== "ok"
                width: parent.width
                role: "callout"
                secondary: true
                wrapMode: Text.Wrap
                text: agyUsage.state === "checking" ? qsTr("Checking Antigravity…")
                                                    : qsTr("Antigravity isn't connected. Sign in with agy to see your Gemini limits here.")
            }
            Repeater {
                model: agyUsage.state === "ok" ? agyUsage.groups : []
                delegate: Column {
                    id: agyGroup
                    required property var modelData
                    width: parent.width
                    spacing: 4
                    MacText { width: parent.width; role: "headline"; text: agyGroup.modelData.name; elide: Text.ElideRight }
                    MacText {
                        visible: text.length > 0
                        width: parent.width
                        role: "callout"
                        secondary: true
                        elide: Text.ElideRight
                        text: agyGroup.modelData.models || ""
                    }
                    Repeater {
                        model: agyGroup.modelData.buckets
                        delegate: Item {
                            id: bucket
                            required property var modelData
                            readonly property real used: Math.max(0, Math.min(1, Number(modelData.used) || 0))
                            width: agyGroup.width
                            height: 30
                            MacText {
                                id: bucketLabel
                                role: "callout"
                                text: bucket.modelData.window === "5h" ? qsTr("5-hour limit")
                                    : bucket.modelData.window === "weekly" ? qsTr("Weekly limit") : bucket.modelData.window
                            }
                            MacText {
                                anchors.right: parent.right
                                role: "callout"
                                secondary: true
                                tabular: true
                                text: Math.round(bucket.used * 100) + "%" + (bucket.modelData.reset > 0
                                      ? "  ·  " + qsTr("resets %1").arg(Qt.formatDateTime(new Date(bucket.modelData.reset), "ddd HH:mm"))
                                      : "  ·  " + qsTr("not used yet"))
                            }
                            Rectangle {
                                y: 20
                                width: parent.width
                                height: 4
                                radius: 2
                                color: theme.fillSubtle
                                Rectangle {
                                    width: parent.width * bucket.used
                                    height: parent.height
                                    radius: 2
                                    color: bucket.used > 0.85 ? theme.dangerText : bucket.used > 0.6 ? theme.warning : theme.accent
                                }
                            }
                        }
                    }
                }
            }
        }

        Item {
            visible: !usage.empty
            width: parent.width
            height: usage.narrow ? left.height + 16 + right.height : Math.max(left.height, right.height)

            Column {
                id: left
                width: usage.colWidth
                spacing: 16

                PageCard {
                    visible: usage.askedTotal > 0
                    width: parent.width
                    title: qsTr("How you asked")
                    spacing: 12
                    // One stacked bar, 2 pt gaps, rounded ends.
                    Item {
                        width: parent.width
                        height: 10
                        Row {
                            id: stack
                            anchors.fill: parent
                            spacing: 2
                            Repeater {
                                model: usage.asked
                                Rectangle {
                                    required property var modelData
                                    required property int index
                                    width: Math.max(4, (stack.width - (usage.asked.length - 1) * 2) * modelData.count / usage.askedTotal)
                                    height: 10
                                    radius: index === 0 || index === usage.asked.length - 1 ? 5 : 0
                                    color: modelData.color
                                    // Square inside corners where two segments meet.
                                    Rectangle {
                                        visible: usage.asked.length > 1 && (parent.index === 0 || parent.index === usage.asked.length - 1)
                                        width: parent.width / 2
                                        height: parent.height
                                        x: parent.index === 0 ? parent.width / 2 : 0
                                        color: parent.color
                                    }
                                }
                            }
                        }
                    }
                    Flow {
                        width: parent.width
                        spacing: 20
                        Repeater {
                            model: usage.asked
                            Row {
                                required property var modelData
                                spacing: 6
                                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 10; height: 10; radius: 2; color: modelData.color }
                                MacText { secondary: true; text: modelData.label }
                                MacText { text: String(modelData.count); font.weight: Font.DemiBold; tabular: true }
                            }
                        }
                    }
                }

                PageCard {
                    visible: usage.intents.length > 0
                    width: parent.width
                    title: qsTr("Used for")
                    Repeater {
                        model: usage.intents
                        delegate: Item {
                            required property var modelData
                            readonly property bool misheard: modelData.name === "Unclear"
                            width: parent.width
                            height: 26
                            MacText {
                                width: 136
                                anchors.verticalCenter: parent.verticalCenter
                                color: parent.misheard ? theme.text2 : theme.text
                                text: usage.intentName(modelData.name)
                                elide: Text.ElideRight
                            }
                            Rectangle {
                                id: track
                                x: 144
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 144 - 44
                                height: 8
                                radius: 4
                                color: theme.fillSubtle
                                Rectangle {
                                    width: Math.max(8, track.width * modelData.count / usage.intentMax)
                                    height: parent.height
                                    radius: 4
                                    color: parent.parent.misheard ? theme.idle : theme.chart1
                                    opacity: parent.parent.misheard ? 0.6 : 1
                                }
                            }
                            MacText {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                secondary: true
                                tabular: true
                                text: String(modelData.count)
                            }
                        }
                    }
                }

                PageCard {
                    visible: (usage.st.features || []).length > 0
                    width: parent.width
                    title: qsTr("By feature")
                    // A table: header in sectionLabel, hairline rows, numbers right-aligned.
                    Item {
                        width: parent.width
                        height: 26
                        MacText { anchors.bottom: parent.bottom; bottomPadding: 6; role: "sectionLabel"; text: qsTr("Feature") }
                        Repeater {
                            model: [[qsTr("Calls"), 160], [qsTr("Tokens"), 80], [qsTr("Cost"), 0]]
                            MacText {
                                required property var modelData
                                anchors.right: parent.right
                                anchors.rightMargin: modelData[1]
                                anchors.bottom: parent.bottom
                                bottomPadding: 6
                                role: "sectionLabel"
                                text: modelData[0]
                            }
                        }
                    }
                    Repeater {
                        model: usage.st.features || []
                        delegate: Item {
                            required property var modelData
                            width: parent.width
                            height: 33
                            Rectangle { width: parent.width; height: 1; color: theme.separator }
                            MacText { anchors.verticalCenter: parent.verticalCenter; width: parent.width - 260; text: modelData.name; elide: Text.ElideRight }
                            Repeater {
                                model: [[String(modelData.calls), 160], [page.kfmt(modelData.tokens), 80], [usage.money(modelData.cost), 0]]
                                MacText {
                                    required property var modelData
                                    anchors.right: parent.right
                                    anchors.rightMargin: modelData[1]
                                    anchors.verticalCenter: parent.verticalCenter
                                    tabular: true
                                    text: modelData[0]
                                }
                            }
                        }
                    }
                }
            }

            Column {
                id: right
                x: usage.narrow ? 0 : parent.width - width
                y: usage.narrow ? left.height + 16 : 0
                width: usage.colWidth
                spacing: 16

                PageCard {
                    visible: usage.standsOut.length > 0
                    width: parent.width
                    title: qsTr("What stands out")
                    spacing: 8
                    Repeater {
                        model: usage.standsOut
                        delegate: Item {
                            required property var modelData
                            width: parent.width
                            height: Math.max(18, value.implicitHeight)
                            MacText { width: 112; secondary: true; text: modelData[0] }
                            Text {
                                id: value
                                x: 124
                                width: parent.width - 124
                                text: modelData[1].replace(/&(?!amp;)/g, "&amp;")
                                textFormat: Text.StyledText
                                wrapMode: Text.Wrap
                                color: theme.text
                                font: Mac.font.body
                                lineHeight: 18
                                lineHeightMode: Text.FixedHeight
                            }
                        }
                    }
                }

                PageCard {
                    width: parent.width
                    title: qsTr("Tips")
                    trailing: [ MacButton {
                        anchors.verticalCenter: parent.verticalCenter
                        kind: "link"
                        size: "small"
                        icon: "sparkle"
                        enabled: !kit.tipsLoading
                        text: kit.tipsLoading ? qsTr("Thinking…") : qsTr("New Tips")
                        toolTip: qsTr("Ask Claude for fresh tips (about $0.001)")
                        onClicked: kit.newTips()
                    } ]
                    MacText {
                        visible: (usage.ins.tips || []).length === 0
                        width: parent.width
                        role: "callout"
                        secondary: true
                        wrapMode: Text.Wrap
                        text: qsTr("No tips yet. Ask for new ones.")
                    }
                    Repeater {
                        model: usage.ins.tips || []
                        delegate: Item {
                            required property var modelData
                            required property int index
                            width: parent.width
                            height: tip.implicitHeight + 20
                            Rectangle { visible: index > 0; x: 28; width: parent.width - 28; height: 1; color: theme.separator }
                            IconGlyph { y: 11; name: "bulb"; size: 16; color: theme.text2 }
                            MacText {
                                id: tip
                                x: 28
                                y: 10
                                width: parent.width - 28
                                wrapMode: Text.Wrap
                                text: modelData
                            }
                        }
                    }
                }

                PageCard {
                    visible: usage.did.length > 0
                    width: parent.width
                    title: qsTr("Jarvis did")
                    Flow {
                        width: parent.width
                        spacing: 32
                        Repeater {
                            model: usage.did
                            Column {
                                required property var modelData
                                MacText { text: String(modelData[0]); font.pixelSize: 17; font.weight: Font.DemiBold; tabular: true }
                                MacText { role: "callout"; secondary: true; text: modelData[1] }
                            }
                        }
                    }
                }
            }
        }
    }
}
