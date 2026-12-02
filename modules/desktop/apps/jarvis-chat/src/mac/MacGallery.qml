import QtQuick
import ".."
import "."

// Every Mac component on one page, for the people building the views (and the
// renderer's pictures). Not shown in the app.
Rectangle {
    id: root
    anchors.fill: parent
    color: theme.canvas
    z: 1000

    component Label: Text {
        color: theme.text2
        font: Mac.font.sectionLabel
        width: 150
        height: 28
        verticalAlignment: Text.AlignVCenter
    }

    Column {
        x: 32
        y: 64
        spacing: 14

        MacText { role: "pageTitle"; text: "Mac components" }
        MacText { role: "body"; secondary: true; text: "src/mac: import \"mac\" from src/, then Mac.* for sizes and theme.* for colours." }

        Row {
            spacing: 10
            Label { text: "Buttons" }
            MacButton { kind: "primary"; text: "Run Now" }
            MacButton { text: "Talk to Agent" }
            MacButton { kind: "quiet"; text: "Skip" }
            MacButton { kind: "link"; text: "Add Task…" }
            MacButton { kind: "danger"; text: "Deny" }
            MacButton { kind: "destructive"; text: "Delete" }
            MacButton { size: "small"; icon: "plus"; text: "Add Server…" }
            MacButton { size: "large"; kind: "primary"; text: "Sign In" }
            MacButton { enabled: false; text: "Disabled" }
        }
        Row {
            spacing: 10
            Label { text: "Toolbar items" }
            MacToolbarButton { icon: "timer"; text: "Focus"; menu: true }
            MacToolbarButton { icon: "retry"; text: "Where Was I?" }
            MacToolbarButton { icon: "sparkle"; text: "Suggestions"; count: "4" }
            MacToolbarButton { icon: "eye"; toolTip: "Look at This Window"; shortcut: "⌃⌥L" }
            MacToolbarButton { icon: "sidebar"; active: true; toolTip: "Hide Sidebar" }
            MacToolbarDivider {}
            MacIconButton { icon: "search"; toolTip: "Search" }
            MacIconButton { icon: "copy"; small: true; toolTip: "Copy" }
        }
        Row {
            spacing: 10
            Label { text: "Fields" }
            MacTextField { width: 220; placeholderText: "Add a task for tonight…" }
            MacSearchField { width: 200 }
            MacTextField { width: 180; text: "~/Work/lumen-site"; placeholderText: "Working folder" }
        }
        Row {
            spacing: 14
            Label { text: "Switch, pop-ups" }
            MacSwitch { checked: true; accessibleName: "Wake word"; anchors.verticalCenter: parent.verticalCenter }
            MacSwitch { checked: false; accessibleName: "Read replies aloud"; anchors.verticalCenter: parent.verticalCenter }
            MacPopUpButton { model: ["English", "Português"]; anchors.verticalCenter: parent.verticalCenter }
            MacPopUpButton { plain: true; displayText: "Default · High"; model: ["Default"]; anchors.verticalCenter: parent.verticalCenter }
            MacSegmentedControl { model: ["Map", "Cards", "List"]; currentIndex: 0; anchors.verticalCenter: parent.verticalCenter }
            MacSegmentedControl { model: ["Today", "7 Days", "All Time"]; currentIndex: 1; anchors.verticalCenter: parent.verticalCenter }
        }
        Row {
            spacing: 10
            Label { text: "Tags, badges, dots" }
            MacTag { kind: "ok"; icon: "check"; text: "Checks passing"; anchors.verticalCenter: parent.verticalCenter }
            MacTag { kind: "neutral"; busy: true; text: "Checks running"; anchors.verticalCenter: parent.verticalCenter }
            MacTag { kind: "bad"; icon: "x"; text: "Checks failing"; anchors.verticalCenter: parent.verticalCenter }
            MacTag { kind: "warn"; text: "Sign in needed"; anchors.verticalCenter: parent.verticalCenter }
            MacTag { kind: "accent"; text: "Started"; anchors.verticalCenter: parent.verticalCenter }
            MacBadge { count: 2; anchors.verticalCenter: parent.verticalCenter }
            MacBadge { count: 12; kind: "grey"; anchors.verticalCenter: parent.verticalCenter }
            Repeater {
                model: ["working", "needs", "failed", "done", "idle", "off"]
                MacStatusDot { required property string modelData; status: modelData; anchors.verticalCenter: parent.verticalCenter }
            }
            MacSpinner { anchors.verticalCenter: parent.verticalCenter }
        }
        Row {
            spacing: 10
            Label { text: "Keycaps, mark" }
            Row { spacing: 3; anchors.verticalCenter: parent.verticalCenter; MacKeycap { text: "⌘" } MacKeycap { text: "K" } }
            Row { spacing: 3; anchors.verticalCenter: parent.verticalCenter; MacKeycap { text: "⇧" } MacKeycap { text: "↩" } }
            MacKeycap { text: "esc"; anchors.verticalCenter: parent.verticalCenter }
            JarvisMark { size: 28; anchors.verticalCenter: parent.verticalCenter }
            JarvisMark { size: 44; markColor: theme.text3; anchors.verticalCenter: parent.verticalCenter }
        }
        Row {
            spacing: 16
            Label { text: "Sidebar rows, card" }
            Rectangle {
                width: 240
                height: 150
                radius: 10
                color: theme.sidebar
                Column {
                    x: 10; y: 8; width: 220
                    MacSidebarRow { width: parent.width; icon: "compose"; text: "New Chat"; shortcut: "⌘N" }
                    MacSidebarRow { width: parent.width; icon: "sun"; text: "Today"; selected: true }
                    MacSidebarRow { width: parent.width; icon: "work"; text: "Work"; count: 3 }
                    MacSidebarRow { width: parent.width; icon: "agents"; text: "Agents"; badge: 2 }
                    MacSidebarRow { width: parent.width; text: "Why does the pricing table break on phones?" }
                }
            }
            MacCard {
                width: 300
                height: 150
                MacEmptyState {
                    anchors.centerIn: parent
                    icon: "agents"
                    title: "No agents yet"
                    text: "An agent runs on a schedule and reports back."
                    buttonText: "New Agent…"
                }
            }
        }
        Row {
            spacing: 10
            Label { text: "Type" }
            Column {
                spacing: 2
                MacText { role: "title2"; text: "Title 2 · 17 Semibold" }
                MacText { role: "title3"; text: "Title 3 · 15 Semibold" }
                MacText { role: "headline"; text: "Headline · 13 Semibold" }
                MacText { role: "body"; text: "Body · 13 Regular" }
                MacText { role: "callout"; secondary: true; text: "Callout · 12, text2" }
                MacText { role: "stat"; text: "1.84M" }
            }
        }
    }
}
