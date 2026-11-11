import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

ApplicationWindow {
    id: win
    width: 620
    height: 780
    minimumWidth: 520
    minimumHeight: 700
    visible: true
    title: "Swipes"
    color: "#0e0e10"

    Material.theme: Material.Dark
    Material.accent: theme.accent
    Material.roundedScale: theme.radius

    property bool helpVisible: false
    property int current: 0
    property int openPopups: 0
    readonly property bool navigating: !helpVisible && openPopups === 0
    readonly property var slots: backend.slotNames

    function actionLabel(action) {
        switch (action) {
        case "none": return qsTr("Nothing")
        case "desktops": return qsTr("Switch workspaces")
        case "apps": return qsTr("Go back to the last app")
        case "windows": return qsTr("Show all windows")
        case "desktop": return qsTr("Show the desktop")
        case "maximise": return qsTr("Maximise or restore")
        case "launcher": return qsTr("Open apps")
        case "menu": return qsTr("Open the Omarchy menu")
        }
        return action
    }

    function swipeLabel(direction) {
        if (direction === "horizontal") return qsTr("Swipe left or right")
        if (direction === "up") return qsTr("Swipe up")
        return qsTr("Swipe down")
    }

    Shortcut { sequence: "?"; context: Qt.ApplicationShortcut; onActivated: win.helpVisible = !win.helpVisible }
    Shortcut { sequence: "Esc"; context: Qt.ApplicationShortcut; enabled: win.helpVisible; onActivated: win.helpVisible = false }
    Shortcut { sequence: "Q"; context: Qt.ApplicationShortcut; enabled: win.openPopups === 0; onActivated: Qt.quit() }
    Shortcut { sequence: "Up"; context: Qt.ApplicationShortcut; enabled: win.navigating; onActivated: win.current = Math.max(0, win.current - 1) }
    Shortcut { sequence: "Down"; context: Qt.ApplicationShortcut; enabled: win.navigating; onActivated: win.current = Math.min(win.slots.length - 1, win.current + 1) }
    Shortcut { sequence: "Left"; context: Qt.ApplicationShortcut; enabled: win.navigating; onActivated: backend.cycle(win.slots[win.current], -1) }
    Shortcut { sequence: "Right"; context: Qt.ApplicationShortcut; enabled: win.navigating; onActivated: backend.cycle(win.slots[win.current], 1) }
    Shortcut { sequence: "Space"; context: Qt.ApplicationShortcut; enabled: win.navigating; onActivated: rows.itemAt(win.current).openMenu() }
    Shortcut { sequence: "W"; context: Qt.ApplicationShortcut; enabled: win.navigating; onActivated: backend.usePreset("windows") }
    Shortcut { sequence: "M"; context: Qt.ApplicationShortcut; enabled: win.navigating; onActivated: backend.usePreset("mac") }
    Shortcut { sequence: "O"; context: Qt.ApplicationShortcut; enabled: win.navigating; onActivated: backend.usePreset("off") }
    Shortcut { sequences: [StandardKey.Undo]; context: Qt.ApplicationShortcut; onActivated: backend.undo() }
    Shortcut { sequences: [StandardKey.Redo, "Ctrl+Shift+Z"]; context: Qt.ApplicationShortcut; onActivated: backend.redo() }

    // Right-to-left languages mirror the window; the Translator sets the
    // application's layout direction.
    Item {
        anchors.fill: parent
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 28
            spacing: 14

            Label {
                text: qsTr("Touchpad gestures")
                font.pixelSize: 24
                font.bold: true
            }
            Label {
                Layout.fillWidth: true
                text: qsTr("Swipe with three or four fingers to get around, like on Windows or a Mac.")
                opacity: 0.7
                wrapMode: Text.WordWrap
            }

            RowLayout {
                spacing: 8
                Label { text: qsTr("Work like"); opacity: 0.7; Layout.rightMargin: 4 }
                Repeater {
                    model: [
                        { name: "windows", text: qsTr("Windows") },
                        { name: "mac", text: qsTr("Mac") },
                        { name: "off", text: qsTr("Off") }
                    ]
                    Pill {
                        required property var modelData
                        text: modelData.text
                        selected: backend.preset === modelData.name
                        onClicked: backend.usePreset(modelData.name)
                    }
                }
                Label {
                    visible: backend.preset === ""
                    text: qsTr("Your own mix")
                    opacity: 0.6
                }
            }

            // Hyprland only runs the gestures once hyprland.lua loads them.
            Banner {
                visible: !backend.enabled
                text: qsTr("Hyprland isn't using these gestures yet.")
                action: qsTr("Turn on")
                onTriggered: backend.enable()
            }
            Banner {
                visible: backend.problem !== ""
                text: backend.problem
                warning: true
            }

            Repeater {
                id: rows
                model: win.slots

                ColumnLayout {
                    id: row
                    required property string modelData
                    required property int index
                    readonly property string fingers: modelData.split("-")[0]
                    readonly property string direction: modelData.split("-")[1]
                    readonly property string action: backend.gestures[modelData] || "none"
                    function openMenu() { combo.popup.open() }

                    Layout.fillWidth: true
                    spacing: 6

                    Label {
                        visible: row.direction === "horizontal"
                        Layout.topMargin: row.index === 0 ? 4 : 12
                        text: row.fingers === "3" ? qsTr("Three fingers") : qsTr("Four fingers")
                        font.pixelSize: 13
                        font.bold: true
                        font.capitalization: Font.AllUppercase
                        opacity: 0.55
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 58
                        radius: theme.radius
                        color: win.current === row.index ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.03)
                        border.width: win.current === row.index ? 1 : 0
                        border.color: theme.accent

                        MouseArea {
                            anchors.fill: parent
                            onPressed: mouse => { win.current = row.index; mouse.accepted = false }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 10
                            spacing: 14

                            GestureGlyph {
                                fingers: Number(row.fingers)
                                direction: row.direction
                                tint: row.action === "none" ? Qt.rgba(1, 1, 1, 0.45) : theme.accent
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0
                                Label {
                                    Layout.fillWidth: true
                                    text: win.swipeLabel(row.direction)
                                    elide: Text.ElideRight
                                }
                                Label {
                                    Layout.fillWidth: true
                                    visible: row.action === "windows" && !backend.hasSwitcher
                                    text: qsTr("Needs the Switcher app, which isn't installed.")
                                    color: "#ff8a80"
                                    font.pixelSize: 12
                                    wrapMode: Text.WordWrap
                                }
                            }
                            ComboBox {
                                id: combo
                                Layout.preferredWidth: 250
                                focusPolicy: Qt.NoFocus
                                Material.roundedScale: Math.min(4, theme.radius)
                                font.pixelSize: 14
                                textRole: "text"
                                valueRole: "value"
                                model: {
                                    translator.language
                                    return backend.actionsFor(row.modelData).map(a => ({ value: a, text: win.actionLabel(a) }))
                                }
                                onActivated: backend.setAction(row.modelData, currentValue)
                                popup.background: Rectangle {
                                    color: "#1d1d22"
                                    radius: Math.min(6, theme.radius)
                                    border.color: Qt.rgba(1, 1, 1, 0.14)
                                }
                                // Picking an item sets currentIndex itself, which would end a
                                // plain binding; this one keeps following the backend (undo,
                                // presets, the CLI) after every pick.
                                Binding on currentIndex {
                                    value: backend.actionsFor(row.modelData).indexOf(row.action)
                                }
                                Connections {
                                    target: combo.popup
                                    function onVisibleChanged() {
                                        win.openPopups += combo.popup.visible ? 1 : -1
                                        if (combo.popup.visible) win.current = row.index
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Item { Layout.fillHeight: true }

            Label {
                Layout.fillWidth: true
                text: qsTr("Press ? for keyboard shortcuts")
                opacity: 0.45
                font.pixelSize: 12
                horizontalAlignment: Text.AlignHCenter
            }
        }

        // Every shortcut, over the window.
        Rectangle {
            anchors.fill: parent
            visible: win.helpVisible
            color: Qt.rgba(0, 0, 0, 0.8)

            MouseArea { anchors.fill: parent; onClicked: win.helpVisible = false }

            Rectangle {
                anchors.centerIn: parent
                width: Math.min(parent.width - 48, 440)
                height: help.implicitHeight + 48
                radius: theme.radius
                color: "#1a1a1e"
                border.color: Qt.rgba(1, 1, 1, 0.12)

                GridLayout {
                    id: help
                    anchors.fill: parent
                    anchors.margins: 24
                    columns: 2
                    columnSpacing: 24
                    rowSpacing: 10

                    Repeater {
                        model: [
                            ["↑ ↓", qsTr("Pick a swipe")],
                            ["← →", qsTr("Change what it does")],
                            ["Space", qsTr("Show every choice")],
                            ["W", qsTr("Work like Windows")],
                            ["M", qsTr("Work like a Mac")],
                            ["O", qsTr("Turn every swipe off")],
                            ["Ctrl+Z", qsTr("Undo")],
                            ["Ctrl+Shift+Z", qsTr("Redo")],
                            ["?", qsTr("Show or hide shortcuts")],
                            ["Q", qsTr("Quit")]
                        ]
                        delegate: Repeater {
                            required property var modelData
                            model: 2
                            Label {
                                required property int index
                                text: modelData[index]
                                font.bold: index === 0
                                color: index === 0 ? theme.accent : "white"
                                Layout.fillWidth: index === 1
                                wrapMode: Text.WordWrap
                            }
                        }
                    }
                }
            }
        }
    }
}
