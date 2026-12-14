import QtQuick
import QtQuick.Controls
import "mac"
import "settings"

// Settings on a Mac (⌘, and the sidebar's gear; SPEC 4.10): a window of its
// own, 700 wide, titled after the current tab, with a row of tabs (a 20 pt
// symbol over an 11 pt label): General, Voice, Island, Connections, Models,
// Agents, Shortcuts, Advanced. Its height follows each pane's content, the top stays
// put and the height animates. Every control of the old Settings panel and of
// the Controls, Connections and Commands pages lives in one of the tabs (see
// src/settings/*Pane.qml); the Jarvis Guide opens from Advanced › Help and the
// palette. Linux keeps the SettingsPanel popup and the pages.
//
//   open(tab)   tab: general, voice, island, connections, models, agents, shortcuts, advanced
//               (the old names still work: controls → Voice, commands → Shortcuts,
//               guide → the Guide in the main window)
//   shell       the main window (Main.qml): shell.usePrompt(text), shell.showView(name),
//               shell.showShortcuts()
Window {
    id: root
    objectName: "settingsWindow"
    property var shell
    property string tab: "general"

    readonly property var tabs: [
        { id: "general", icon: "gear", label: qsTr("General") },
        { id: "voice", icon: "wave", label: qsTr("Voice") },
        // Windows has no island: the tab keeps what is left of it, the animation setting. Linux calls it the HUD.
        { id: "island", icon: "capsule", label: isWindows ? qsTr("Animation") : Qt.platform.os === "osx" ? qsTr("Island") : qsTr("HUD") },
        { id: "connections", icon: "plug", label: qsTr("Connections") },
        { id: "models", icon: "sparkle", label: qsTr("Models") },
        { id: "agents", icon: "agents", label: qsTr("Agents") },
        { id: "shortcuts", icon: "keyboard", label: qsTr("Shortcuts") },
        { id: "advanced", icon: "adv", label: qsTr("Advanced") },
    ]
    readonly property var aliases: ({ controls: "voice", commands: "shortcuts", hud: "island", keys: "shortcuts", routing: "models" })
    readonly property var currentTab: tabs.find(t => t.id === tab) || tabs[0]
    readonly property int headerHeight: header.height

    function open(name) {
        if (name === "guide") {   // the Guide is a page of the main window
            if (shell) shell.showView("guide")
            return
        }
        const id = aliases[name] || name
        if (id && tabs.some(t => t.id === id)) tab = id
        show()
        raise()
        requestActivate()
    }
    // Back to the main window, e.g. after a prompt went into the message box.
    function handBack() {
        close()
        if (shell) { shell.raise(); shell.requestActivate() }
    }
    // Esc (Main.qml's shortcut takes it in every window): an open pop-up first, then the window.
    function handleEscape() {
        if (!theme.closeTopPopup(Overlay.overlay) && !theme.modalPopupOpen(Overlay.overlay)) close()
    }
    function select(step) {
        const i = tabs.indexOf(currentTab)
        tab = tabs[(i + step + tabs.length) % tabs.length].id
    }

    width: 700
    minimumWidth: 640   // eight tabs, with the longer names another language gives them
    maximumWidth: 900
    minimumHeight: 240
    // The height follows the pane and stays inside the screen (96 short of it,
    // at least 240); the top stays put and a taller pane scrolls.
    readonly property int wantedHeight: Math.max(minimumHeight, Math.min(Screen.desktopAvailableHeight - 96,
                                                                         headerHeight + body.contentHeight))
    // Linux: one height for every tab. A window that grows and shrinks with each pane is
    // resized (and animated) by the compositor on every switch, which flashes on Hyprland;
    // a taller pane scrolls instead. A Mac keeps the native Settings behaviour.
    readonly property bool followsPane: Qt.platform.os === "osx" || Qt.platform.os === "macos"
    readonly property int steadyHeight: Math.max(minimumHeight, Math.min(Screen.desktopAvailableHeight - 96, 760))
    height: followsPane ? wantedHeight : steadyHeight
    Behavior on height {
        enabled: root.followsPane && root.visible && Mac.motion.move > 0
        NumberAnimation { duration: Mac.motion.base; easing.type: Mac.motion.baseEasing }
    }
    title: currentTab.label
    color: theme.dark ? theme.background : theme.canvas
    flags: Qt.Window | Qt.WindowTitleHint | Qt.WindowCloseButtonHint | Qt.WindowMinimizeButtonHint
    // the Basic style's controls take the theme's colours
    palette.window: theme.canvas
    palette.windowText: theme.text
    palette.base: theme.surface
    palette.text: theme.text
    palette.button: theme.dark ? "#3A3A3C" : "#FFFFFF"
    palette.buttonText: theme.text
    palette.highlight: theme.accent
    palette.highlightedText: theme.onAccent
    palette.placeholderText: theme.text3
    palette.mid: theme.dark ? "#48484A" : "#D1D1D6"

    Shortcut { sequence: "Ctrl+W"; onActivated: root.close() }
    // (Esc: Main.qml's application-wide Esc calls handleEscape(); a second Esc here would be ambiguous.)
    Shortcut { sequence: "Ctrl+Shift+]"; onActivated: root.select(1) }
    Shortcut { sequence: "Ctrl+Shift+["; onActivated: root.select(-1) }

    // ---- the tabs ----
    Rectangle {
        id: header
        z: 1
        width: parent.width
        height: tabRow.height + 6 + 8 + 1
        color: theme.dark ? theme.surface : theme.canvas
        Row {
            id: tabRow
            objectName: "settingsTabs"
            Accessible.role: Accessible.PageTabList
            y: 6
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 2
            Repeater {
                model: root.tabs
                Item {
                    id: tabItem
                    required property var modelData
                    readonly property bool selected: root.currentTab.id === modelData.id
                    // 84 wide while the window has room for all of them at that, narrower in a narrow one
                    width: Math.max(tabLabel.implicitWidth + 12,
                                    Math.min(84, Math.floor((root.width - 24) / root.tabs.length) - tabRow.spacing))
                    height: 50
                    Accessible.role: Accessible.PageTab
                    Accessible.name: modelData.label
                    Accessible.selected: selected
                    Accessible.onPressAction: root.tab = modelData.id
                    Rectangle {
                        anchors.fill: parent
                        radius: Mac.radius.button
                        color: tabItem.selected ? theme.fillSelected : tabHover.hovered ? theme.fillHover : "transparent"
                    }
                    Column {
                        anchors.centerIn: parent
                        spacing: 3
                        IconGlyph {
                            anchors.horizontalCenter: parent.horizontalCenter
                            name: tabItem.modelData.icon
                            size: 20
                            lineWidth: 1.45
                            color: tabItem.selected ? theme.accent : theme.text2
                        }
                        Text {
                            id: tabLabel
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: tabItem.modelData.label
                            color: tabItem.selected ? theme.text : theme.text2
                            font.pixelSize: 11
                        }
                    }
                    HoverHandler { id: tabHover }
                    TapHandler { onTapped: root.tab = tabItem.modelData.id }
                }
            }
        }
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: theme.separator }
    }

    // ---- the pane ----
    Flickable {
        id: body
        anchors.top: header.bottom
        anchors.bottom: parent.bottom
        width: parent.width
        contentHeight: paneLoader.height + 20 + 24
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        ScrollBar.vertical: ScrollBar { policy: body.contentHeight > body.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff }

        Loader {
            id: paneLoader
            objectName: "settingsPane"
            y: 20
            width: Math.min(Mac.size.settingsForm, root.width - 48)
            x: Math.round((root.width - width) / 2)
            height: item ? item.implicitHeight : 0
            active: root.visible
            sourceComponent: root.currentTab.id === "voice" ? voicePane
                           : root.currentTab.id === "island" ? islandPane
                           : root.currentTab.id === "connections" ? connectionsPane
                           : root.currentTab.id === "models" ? modelsPane
                           : root.currentTab.id === "agents" ? agentsPane
                           : root.currentTab.id === "shortcuts" ? shortcutsPane
                           : root.currentTab.id === "advanced" ? advancedPane
                           : generalPane
            onLoaded: body.contentY = 0
        }
    }

    Component { id: generalPane; GeneralPane {} }
    Component { id: voicePane; VoicePane {} }
    Component { id: islandPane; IslandPane {} }
    Component { id: connectionsPane; ConnectionsPane {} }
    Component { id: modelsPane; ModelsPane {} }
    Component { id: agentsPane; AgentsPane {} }
    Component {
        id: shortcutsPane
        ShortcutsPane {
            onPromptChosen: (text) => { root.shell.usePrompt(text); root.handBack() }
            onShortcutsRequested: { root.handBack(); root.shell.showShortcuts() }
        }
    }
    Component {
        id: advancedPane
        AdvancedPane {
            onPromptChosen: (text) => { root.shell.usePrompt(text); root.handBack() }
            onViewRequested: (view) => { root.shell.showView(view); root.handBack() }
            onShortcutsRequested: { root.handBack(); root.shell.showShortcuts() }
        }
    }
}
