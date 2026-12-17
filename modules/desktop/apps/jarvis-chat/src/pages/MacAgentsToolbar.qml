import QtQuick
import ".."
import "../mac"

// The Agents tab's toolbar items on a Mac, Plain look (SPEC 4.5): Map | Cards |
// List | Templates (the last where the kit has templates), Suggestions with its count, New Agent, ⋯ (Get Suggestions, Plain or
// HUD look, Refresh, Keyboard Shortcuts) and the inspector toggle. Made by
// AgentsView.qml (`tab`).
Row {
    id: agentTools
    // Inside the Agents tab `theme` is the tab's look; the Mac controls read the window's.
    readonly property var theme: tab.appTheme
    spacing: 6
    MacSpinner {
        visible: kit.reviewRunning
        anchors.verticalCenter: parent.verticalCenter
        size: 14
    }
    MacSegmentedControl {
        objectName: "agentsModes"
        anchors.verticalCenter: parent.verticalCenter
        readonly property var modes: kit.hasAgentTemplates ? ["map", "cards", "list", "templates"] : ["map", "cards", "list"]
        model: kit.hasAgentTemplates ? [qsTr("Map"), qsTr("Cards"), qsTr("List"), qsTr("Templates")]
                                     : [qsTr("Map"), qsTr("Cards"), qsTr("List")]
        currentIndex: Math.max(0, modes.indexOf(tab.mode))
        onActivated: (index) => { tab.mode = modes[index]; tab.refresh(); tab.forceActiveFocus() }
    }
    // What the Map's and the Cards' blocks are: the groups, or your purposes (Marketing, Sales…).
    MacSegmentedControl {
        objectName: "agentsGroupBy"
        anchors.verticalCenter: parent.verticalCenter
        visible: tab.viewMode
        model: [qsTr("Groups"), qsTr("Purpose")]
        currentIndex: tab.byPurpose ? 1 : 0
        onActivated: (index) => { tab.setGroupBy(index === 1 ? "purpose" : "groups"); tab.forceActiveFocus() }
    }
    MacToolbarButton {
        anchors.verticalCenter: parent.verticalCenter
        visible: tab.viewMode
        icon: "bulb"
        text: qsTr("Suggestions")
        count: tab.waitingItems.length > 0 ? String(tab.waitingItems.length) : ""
        active: tab.macInspector === "suggestions"
        toolTip: qsTr("Improvements, notes between agents and questions for you")
        onClicked: tab.toggleSuggestions()
    }
    MacToolbarButton {
        anchors.verticalCenter: parent.verticalCenter
        icon: "plus"
        toolTip: qsTr("New Agent")
        onClicked: tab.newAgent()
    }
    MacToolbarButton {
        id: moreButton
        anchors.verticalCenter: parent.verticalCenter
        icon: "dots"
        toolTip: qsTr("More")
        onClicked: moreMenu.popupBelow(moreButton)
    }
    MacToolbarButton {
        anchors.verticalCenter: parent.verticalCenter
        visible: tab.viewMode
        icon: "sidebar"
        active: tab.macInspector !== ""
        toolTip: tab.macInspector !== "" ? qsTr("Hide Inspector") : qsTr("Show Inspector")
        transform: Scale { xScale: -1; origin.x: Mac.size.toolbarItem / 2 }
        onClicked: tab.toggleInspector()
    }
    MacMenu {
        id: moreMenu
        minimumWidth: 220
        model: [
            { text: kit.reviewRunning ? qsTr("Reviewing Your Agents…") : qsTr("Get Suggestions"), shortcut: "S", enabled: !kit.reviewRunning },
            { separator: true },
            { text: qsTr("Sort by Group"), checked: !tab.byPurpose },
            { text: qsTr("Sort by Purpose"), shortcut: "G", checked: tab.byPurpose },
            { separator: true },
            { text: qsTr("Plain Look"), checked: !tab.hud },
            { text: qsTr("HUD Look"), shortcut: "H", checked: tab.hud },
            { separator: true },
            { text: qsTr("Refresh"), shortcut: "⌘R" },
            { text: qsTr("Keyboard Shortcuts"), shortcut: "?" }
        ]
        onTriggered: (index) => {
            if (index === 0) kit.agentsReview("")
            else if (index === 2) tab.setGroupBy("groups")
            else if (index === 3) tab.setGroupBy("purpose")
            else if (index === 5) tab.setTheme("plain")
            else if (index === 6) tab.setTheme("hud")
            else if (index === 8) tab.refresh()
            else if (index === 9) tab.toggleKeys()
            tab.forceActiveFocus()
        }
    }
}
