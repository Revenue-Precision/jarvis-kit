import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "mac"

// Settings on a Mac (⌘, and the sidebar's gear; SPEC 4.10): a window of its
// own with a row of tabs. A first version that hosts the pages as they are:
// General (the chat settings), Controls, Connections, Commands and the Guide.
// The settings builder turns these into the grouped Mac forms.
//
//   open(tab)   tab: "general", "controls", "connections", "commands", "guide"
//   shell       the main window (Main.qml): shell.usePrompt(text), shell.showView(name),
//               shell.showShortcuts()
Window {
    id: root
    objectName: "settingsWindow"
    property var shell
    property string tab: "general"

    readonly property var tabs: [
        { id: "general", icon: "gear", label: qsTr("General"), show: true },
        { id: "controls", icon: "sliders", label: qsTr("Controls"), show: kit.available },
        { id: "connections", icon: "plug", label: qsTr("Connections"), show: true },
        { id: "commands", icon: "slash", label: qsTr("Commands"), show: true },
        { id: "guide", icon: "book", label: qsTr("Guide"), show: true },
    ].filter(t => t.show)
    readonly property var currentTab: tabs.find(t => t.id === tab) || tabs[0]

    function open(name) {
        if (name && tabs.some(t => t.id === name)) tab = name
        show()
        raise()
        requestActivate()
    }
    // Back to the main window, e.g. after a prompt went into the message box.
    function handBack() {
        close()
        if (shell) { shell.raise(); shell.requestActivate() }
    }

    width: 700
    height: 600
    minimumWidth: 600
    minimumHeight: 420
    title: currentTab.label
    color: theme.canvas
    flags: Qt.Window | Qt.WindowTitleHint | Qt.WindowCloseButtonHint | Qt.WindowMinimizeButtonHint
    // the Basic style's controls on the pages it hosts take the theme's colours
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
    Shortcut { sequence: "Esc"; onActivated: root.close() }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // the tabs: a 20 pt symbol over an 11 pt label; the selected one gets
        // a fill and an accent symbol
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 64
            Row {
                anchors.centerIn: parent
                spacing: 2
                Repeater {
                    model: root.tabs
                    Item {
                        id: tabItem
                        required property var modelData
                        readonly property bool selected: root.currentTab.id === modelData.id
                        width: Math.max(64, tabLabel.implicitWidth + 20)
                        height: 52
                        Rectangle {
                            anchors.fill: parent
                            radius: Mac.radius.row
                            color: tabItem.selected ? theme.fillSelected : tabHover.hovered ? theme.fillHover : "transparent"
                        }
                        Column {
                            anchors.centerIn: parent
                            spacing: 3
                            IconGlyph {
                                anchors.horizontalCenter: parent.horizontalCenter
                                name: tabItem.modelData.icon
                                size: 20
                                color: tabItem.selected ? theme.accent : theme.text2
                            }
                            Text {
                                id: tabLabel
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: tabItem.modelData.label
                                color: tabItem.selected ? theme.text : theme.text2
                                font.pixelSize: 11
                                font.weight: tabItem.selected ? Font.Medium : Font.Normal
                            }
                        }
                        HoverHandler { id: tabHover }
                        TapHandler { onTapped: root.tab = tabItem.modelData.id }
                    }
                }
            }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: theme.separator }
        }

        StackLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: Math.max(0, root.tabs.indexOf(root.currentTab))

            Repeater {
                model: root.tabs
                Loader {
                    required property var modelData
                    active: root.visible && root.currentTab.id === modelData.id
                    sourceComponent: modelData.id === "general" ? generalPane
                                   : modelData.id === "controls" ? controlsPane
                                   : modelData.id === "connections" ? connectionsPane
                                   : modelData.id === "commands" ? commandsPane : guidePane
                }
            }
        }
    }

    // General: the chat settings, held open in this window until the
    // settings builder makes it a form of its own.
    Component {
        id: generalPane
        Item {
            SettingsPanel {
                id: panel
                parent: Overlay.overlay
                anchors.centerIn: undefined
                x: Math.round((root.width - width) / 2)
                y: 64 + 20
                modal: false
                dim: false
                closePolicy: Popup.NoAutoClose
                Component.onCompleted: open()
                onClosed: root.close()
            }
            Component.onDestruction: panel.close()
        }
    }
    Component { id: controlsPane; ControlsView {} }
    Component { id: connectionsPane; ConnectionsView {} }
    Component {
        id: commandsPane
        CommandsView { onPromptChosen: (text) => { root.shell.usePrompt(text); root.handBack() } }
    }
    Component {
        id: guidePane
        GuideView {
            onPromptChosen: (text) => { root.shell.usePrompt(text); root.handBack() }
            onViewRequested: (view) => { root.shell.showView(view); root.handBack() }
            onShortcutsRequested: { root.handBack(); root.shell.showShortcuts() }
        }
    }
}
