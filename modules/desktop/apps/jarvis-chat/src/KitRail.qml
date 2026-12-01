import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// The left rail: the chat, and the Jarvis views the bar panel has (shown only
// when the Jarvis kit is installed), and the commands list.
Rectangle {
    id: root
    property string current: "chat"
    signal chosen(string view)

    readonly property var items: [
        { id: "chat", icon: "chat", label: qsTr("Chat"), tip: qsTr("Chat with Jarvis"), show: true },
        { id: "today", icon: "sun", label: qsTr("Today"), tip: qsTr("Status, focus and the morning brief"), show: kit.available },
        { id: "work", icon: "git", label: qsTr("Work"), tip: qsTr("PRs to review and the backlog"), show: kit.hasWork,
          badge: kit.prs.length },
        { id: "agents", icon: "bot", label: qsTr("Agents"), tip: kit.hasAgentsView ? qsTr("Your scheduled agents, their reports and questions, sessions and jobs")
                                                                         : qsTr("Agent sessions and background jobs"), show: kit.available,
          badge: kit.status.agents || 0 },
        { id: "night", icon: "moon", label: qsTr("Night"), tip: qsTr("The night list: work for Jarvis overnight"), show: kit.hasNight },
        { id: "usage", icon: "chart", label: qsTr("Usage"), tip: qsTr("What Jarvis was used for, and tips"), show: kit.available },
        { id: "commands", icon: "slash", label: qsTr("Commands"), tip: qsTr("Slash commands, skills and things to ask"), show: true },
        { id: "controls", icon: "toggle", label: qsTr("Controls"), tip: qsTr("Voice, wake word, gestures, HUD, nudges"), show: kit.available },
        { id: "connections", icon: "plug", label: qsTr("Connect"), tip: qsTr("Connections: Gmail, Calendar, GitHub, Vercel, the Hub"), show: true },
        { id: "guide", icon: "help", label: qsTr("Guide"), tip: qsTr("How to use Jarvis"), show: true }
    ]
    readonly property var shown: items.filter(item => item.show)
    // Shorter entries (icons only) when the window is too short for all of them.
    readonly property real entryHeight: Math.max(36, Math.min(54, (height - 24 - 4 * (shown.length - 1)) / shown.length))

    implicitWidth: 68
    color: theme.sidebar

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: 12
        anchors.bottomMargin: 12
        spacing: 4

        Repeater {
            model: root.shown
            delegate: Item {
                id: entry
                required property var modelData
                readonly property bool selected: root.current === modelData.id
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 60
                Layout.preferredHeight: root.entryHeight

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 2
                    radius: theme.radius
                    color: entry.selected ? Qt.alpha(theme.accent, 0.16) : hover.hovered ? theme.selection : "transparent"
                }
                Column {
                    anchors.centerIn: parent
                    spacing: 4
                    IconGlyph {
                        anchors.horizontalCenter: parent.horizontalCenter
                        name: entry.modelData.icon
                        size: 19
                        color: entry.selected ? theme.accent : theme.foreground
                    }
                    Text {
                        visible: root.entryHeight >= 48
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 56
                        horizontalAlignment: Text.AlignHCenter
                        text: entry.modelData.label
                        color: entry.selected ? theme.strong : theme.muted
                        font.pixelSize: 10
                        font.weight: entry.selected ? Font.DemiBold : Font.Normal
                        elide: Text.ElideRight
                    }
                }
                Rectangle {
                    visible: (entry.modelData.badge || 0) > 0
                    x: parent.width / 2 + 4
                    y: 4
                    height: 16
                    width: Math.max(16, badgeText.implicitWidth + 8)
                    radius: 8
                    color: theme.accent
                    Text {
                        id: badgeText
                        anchors.centerIn: parent
                        text: String(entry.modelData.badge || 0)
                        color: theme.accentForeground
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                    }
                }
                HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: root.chosen(entry.modelData.id) }
                ToolTip.visible: hover.hovered
                ToolTip.delay: 500
                ToolTip.text: entry.modelData.tip
            }
        }
        Item { Layout.fillHeight: true }
    }
}
