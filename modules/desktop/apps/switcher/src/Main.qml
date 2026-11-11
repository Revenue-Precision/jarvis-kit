import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material

// One screen's overlay: the windows that live on this screen, as previews in
// rows that wrap, over a dimmed desktop. Overlays.cpp makes one per screen
// and gives the keyboard to the one on the focused screen.
ApplicationWindow {
    id: win

    property string screenName
    property bool keyboard: false
    property bool helpVisible: false

    title: qsTr("Switcher")
    color: "transparent"
    flags: Qt.FramelessWindowHint

    Material.theme: Material.Dark
    Material.accent: theme.accent
    Material.roundedScale: theme.radius

    readonly property var shown: backend.windows.filter(w => w.monitor === screenName)
    readonly property int gap: 14
    readonly property int padding: 20
    readonly property int labelHeight: 34
    readonly property real thumbRatio: 0.6

    // The largest tile that fits every window on this screen inside 85% of
    // it; past that the rows wrap rather than the tiles shrinking further.
    readonly property var grid: fit(shown.length, width * 0.85 - 2 * padding, height * 0.85 - 2 * padding - 40)
    function fit(count, room, height) {
        if (count === 0)
            return { columns: 1, tile: 0 }
        let best = null
        for (let tile = 340; tile >= 150; tile -= 10) {
            const columns = Math.max(1, Math.min(count, Math.floor((room + gap) / (tile + gap))))
            const rows = Math.ceil(count / columns)
            best = { columns: columns, tile: tile }
            if (rows * (tile * thumbRatio + labelHeight + 16) + (rows - 1) * gap <= height)
                return best
        }
        return best
    }
    onGridChanged: backend.setColumns(screenName, grid.columns)
    Component.onCompleted: backend.setColumns(screenName, grid.columns)

    onActiveChanged: if (active && backend.open) backend.activated()
    Connections {
        target: backend
        function onOpenChanged() { if (!backend.open) win.helpVisible = false }
    }

    // Keys rather than Shortcuts: Tab arrives with Alt still held, and the
    // switch happens on Alt's release, which Shortcut can't see.
    FocusScope {
        id: content
        anchors.fill: parent
        focus: true
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true

        Keys.onPressed: event => {
            const rtl = Qt.application.layoutDirection === Qt.RightToLeft
            switch (event.key) {
            case Qt.Key_Tab: backend.next(); break
            case Qt.Key_Backtab: backend.prev(); break
            case Qt.Key_Right: rtl ? backend.prev() : backend.next(); break
            case Qt.Key_Left: rtl ? backend.next() : backend.prev(); break
            case Qt.Key_Down: backend.moveRow(1); break
            case Qt.Key_Up: backend.moveRow(-1); break
            case Qt.Key_Return:
            case Qt.Key_Enter:
            case Qt.Key_Space: backend.commit(); break
            case Qt.Key_Escape:
            case Qt.Key_Q: backend.cancel(); break
            case Qt.Key_Question: win.helpVisible = !win.helpVisible; break
            default: return
            }
            event.accepted = true
        }
        Keys.onReleased: event => {
            if (event.key === Qt.Key_Alt || event.key === Qt.Key_AltGr)
                backend.altReleased()
        }

        Rectangle {
            anchors.fill: parent
            color: "#73000000"
            MouseArea {
                anchors.fill: parent
                onClicked: backend.cancel()
            }
        }

        Rectangle {
            id: panel
            anchors.centerIn: parent
            visible: win.shown.length > 0
            width: column.width + 2 * win.padding
            height: column.height + 2 * win.padding
            radius: theme.radius
            color: "#f00e0e10"
            border.color: "#26ffffff"
            border.width: 1

            // Clicks between the tiles shouldn't fall through and cancel.
            MouseArea { anchors.fill: parent }

            Column {
                id: column
                anchors.centerIn: parent
                spacing: 12

                Grid {
                    columns: win.grid.columns
                    spacing: win.gap

                    Repeater {
                        model: win.shown
                        delegate: WindowTile {
                            required property var modelData
                            info: modelData
                            tileWidth: win.grid.tile
                            thumbHeight: Math.round(win.grid.tile * win.thumbRatio)
                            labelHeight: win.labelHeight
                        }
                    }
                }

                Label {
                    visible: backend.problem !== ""
                    width: Math.min(implicitWidth, parent.width)
                    text: backend.problem
                    color: "#ff9f80"
                    wrapMode: Text.Wrap
                    font.pixelSize: 13
                }
            }
        }

        Rectangle {
            id: help
            visible: win.helpVisible && win.keyboard
            anchors.centerIn: parent
            width: helpColumn.width + 48
            height: helpColumn.height + 40
            radius: theme.radius
            color: "#16161a"
            border.color: theme.accent
            border.width: 1

            Column {
                id: helpColumn
                anchors.centerIn: parent
                spacing: 14

                Label {
                    text: qsTr("Keyboard shortcuts")
                    font.pixelSize: 17
                    font.bold: true
                    color: "white"
                }

                Grid {
                    columns: 2
                    columnSpacing: 28
                    rowSpacing: 9

                    Repeater {
                        // Keys and what they do alternate, filling the two columns.
                        model: [
                            "Alt + Tab", qsTr("Next window"),
                            "Alt + Shift + Tab", qsTr("Previous window"),
                            "← →", qsTr("Previous or next window"),
                            "↑ ↓", qsTr("Row above or below"),
                            qsTr("Release Alt"), qsTr("Switch to the selected window"),
                            "Enter / Space", qsTr("Switch to the selected window"),
                            "Esc / Q", qsTr("Close without switching"),
                            "?", qsTr("Show or hide these shortcuts")
                        ]
                        delegate: Label {
                            required property var modelData
                            required property int index
                            text: modelData
                            color: index % 2 === 0 ? theme.accent : "#e6e6ea"
                            font.pixelSize: 14
                            font.family: index % 2 === 0 ? "monospace" : font.family
                        }
                    }
                }
            }
        }
    }
}
