import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// The left rail: the chat, the timeline, the Jarvis views the bar panel has
// (shown only when the Jarvis kit is installed), the commands list, and help.
// Each entry shows its number: Ctrl+1…9 (or 1…9 when not typing) jumps there.
// A marker slides to the current one; Tab reaches every entry. The places
// you work in sit at the top; the utilities (usage, commands, controls,
// connections, the guide) are pinned to the bottom, like Linear's sidebar.
Rectangle {
    id: root
    property string current: "chat"
    signal chosen(string view)

    readonly property var items: [
        { id: "chat", icon: "chat", label: qsTr("Chat"), tip: qsTr("Chat with Jarvis"), show: true },
        { id: "timeline", icon: "timeline", label: qsTr("Timeline"), tip: qsTr("Everything that happened, newest first"),
          show: true, badge: activity.failedToday, badgeColor: theme.danger },
        { id: "foryou", icon: "inbox", label: qsTr("For you"), tip: qsTr("Steps only you can do: from agent reports, the Hub and your own list"),
          show: kit.hasHuman || kit.hasInterview, badge: kit.humanOpen, badgeColor: theme.accent, dot: !!kit.question.waiting },
        { id: "today", icon: "sun", label: qsTr("Today"), tip: qsTr("Status, focus and the morning brief"), show: kit.available },
        { id: "work", icon: "git", label: qsTr("Work"), tip: qsTr("PRs to review and the backlog"), show: kit.hasWork,
          badge: kit.prs.length },
        { id: "agents", icon: "bot", label: qsTr("Agents"), tip: kit.hasAgentsView ? qsTr("Your scheduled agents, their reports and questions, sessions and jobs")
                                                                         : qsTr("Agent sessions and background jobs"), show: kit.available,
          badge: activity.running || kit.status.agents || 0 },
        { id: "night", icon: "moon", label: qsTr("Night"), tip: qsTr("The night list: work for Jarvis overnight"), show: kit.hasNight },
        { id: "pictures", icon: "image", label: qsTr("Pictures"), tip: qsTr("Nano Banana picture studio"), show: backend.showPictures },
        { id: "usage", util: true, icon: "chart", label: qsTr("Usage"), tip: qsTr("What Jarvis was used for, and tips"), show: kit.available || agyUsage.installed },
        { id: "commands", util: true, icon: "slash", label: qsTr("Commands"), tip: qsTr("Slash commands, skills and things to ask"), show: true },
        { id: "controls", util: true, icon: "toggle", label: qsTr("Controls"), tip: qsTr("Voice, wake word, gestures, HUD, nudges"), show: kit.available },
        { id: "connections", util: true, icon: "plug", label: qsTr("Connect"), tip: qsTr("Connections: Gmail, Calendar, GitHub, Vercel, the Hub"), show: true },
        { id: "guide", util: true, icon: "help", label: qsTr("Guide"), tip: qsTr("How to use Jarvis"), show: true }
    ]
    readonly property var shown: items.filter(item => item.show)
    readonly property var order: shown.map(item => item.id)
    readonly property var mainItems: shown.filter(item => !item.util)
    readonly property var utilItems: shown.filter(item => item.util)
    readonly property int currentIndex: order.indexOf(current)
    readonly property int spacing: theme.sp(2)
    readonly property int topMargin: 12
    readonly property int bottomMargin: 10
    readonly property int groupGap: theme.sp(16)
    // Shorter entries (icons only) when the window is too short for all of them.
    readonly property real entryHeight: Math.max(theme.sp(32), Math.min(theme.sp(46),
        (height - topMargin - bottomMargin - groupGap - spacing * (shown.length - 1)) / shown.length))
    // Where the current entry is, for the marker: counted from the top for
    // the main group, from the bottom for the utilities.
    readonly property real currentY: {
        const m = mainItems.findIndex(item => item.id === current)
        if (m >= 0) return topMargin + m * (entryHeight + spacing)
        const u = utilItems.findIndex(item => item.id === current)
        if (u >= 0) return height - bottomMargin - (utilItems.length - u) * (entryHeight + spacing) + spacing
        return -1
    }

    function keyFor(index) { return index < 9 ? String(index + 1) : index === 9 ? "0" : "" }

    implicitWidth: theme.sp(60)
    color: theme.sidebar

    // The selection marker: slides between entries.
    Rectangle {
        id: marker
        visible: root.currentY >= 0
        x: 0
        width: 2
        height: root.entryHeight - 18
        y: root.currentY + 9
        radius: 1
        color: theme.accent
        Behavior on y { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
    }

    Column {
        anchors.top: parent.top
        anchors.topMargin: root.topMargin
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: root.spacing
        Repeater { model: root.mainItems; delegate: railEntry }
    }

    Column {
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.bottomMargin
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: root.spacing
        Repeater { model: root.utilItems; delegate: railEntry }
    }

    Component {
        id: railEntry
        Item {
                id: entry
                required property var modelData
                required property int index
                readonly property bool selected: root.current === modelData.id
                readonly property int pos: root.order.indexOf(modelData.id)
                anchors.horizontalCenter: parent.horizontalCenter
                width: theme.sp(56)
                height: root.entryHeight
                activeFocusOnTab: true
                Keys.onReturnPressed: root.chosen(modelData.id)
                Keys.onSpacePressed: root.chosen(modelData.id)

                Rectangle {
                    id: entryFill
                    anchors.fill: parent
                    anchors.margins: 3
                    radius: theme.radius
                    color: entry.selected ? theme.selection : hover.hovered ? theme.hover : "transparent"
                    Behavior on color { ColorAnimation { duration: 90 } }
                    FocusRing { target: entry; radius: entryFill.radius + 3 }
                }
                Column {
                    anchors.centerIn: parent
                    spacing: theme.sp(4)
                    IconGlyph {
                        anchors.horizontalCenter: parent.horizontalCenter
                        name: entry.modelData.icon
                        size: 16
                        color: entry.selected ? theme.strong : hover.hovered ? theme.foreground : theme.muted
                        Behavior on color { ColorAnimation { duration: 90 } }
                    }
                    Text {
                        visible: root.entryHeight >= 42
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: theme.sp(56)
                        horizontalAlignment: Text.AlignHCenter
                        text: entry.modelData.label
                        color: entry.selected ? theme.strong : theme.muted
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                    }
                }
                // The number key for this entry, small, in the corner.
                Text {
                    visible: root.keyFor(entry.pos).length > 0 && root.entryHeight >= 40
                    x: 7
                    y: 5
                    text: root.keyFor(entry.pos)
                    color: theme.subtle
                    opacity: entry.selected || hover.hovered || entry.activeFocus ? 1 : 0.5
                    font.pixelSize: 9
                    font.family: monoFont
                }
                Rectangle {
                    visible: (entry.modelData.badge || 0) > 0
                    x: parent.width / 2 + 3
                    y: 5
                    height: 15
                    width: Math.max(15, badgeText.implicitWidth + theme.sp(6))
                    radius: 7.5
                    color: entry.modelData.badgeColor || theme.surface3
                    border.color: theme.sidebar
                    border.width: 1.5
                    Text {
                        id: badgeText
                        anchors.centerIn: parent
                        text: String(entry.modelData.badge || 0)
                        color: entry.modelData.badgeColor ? (theme.dark ? "#16161a" : "white") : theme.strong
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.features: { "tnum": 1 }
                    }
                }
                // A small dot: something to answer (For you's daily question).
                Rectangle {
                    visible: !!entry.modelData.dot
                    x: parent.width / 2 - theme.sp(13)
                    y: 17
                    width: 8
                    height: 8
                    radius: 4
                    color: theme.accent
                    border.color: theme.sidebar
                    border.width: 1.5
                }
                HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: root.chosen(entry.modelData.id) }
                ToolTip.visible: hover.hovered
                ToolTip.delay: 400
                ToolTip.text: (entry.modelData.dot ? qsTr("Today's question is waiting") + "\n" : "")
                              + (root.keyFor(entry.pos).length > 0
                                 ? entry.modelData.tip + "  (" + mod + root.keyFor(entry.pos) + ")"
                                 : entry.modelData.tip)
            }
    }
}
