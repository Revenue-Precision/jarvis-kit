import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// Ctrl+P: type a few letters of anything (a view, a chat, a model, a switch,
// an agent) and press Enter. Entries come from the window when it opens:
// [{label, hint, icon, section, group, home, run}].
// With nothing typed it's a start page: the entries marked `home`, under
// their group's header (suggested, recent activity, recent chats, go to…).
// Typing ranks everything; the last row always offers to ask Jarvis the text.
Popup {
    id: root
    objectName: isMac ? "" : "palette"   // the Mac look has its own (MacCommandPalette.qml)
    property var entries: []
    property alias shownCount: shownModel.count
    readonly property bool browsing: field.text.trim().length === 0
    signal askRequested(string text)
    signal addStepRequested(string text)

    function openWith(list) {
        entries = list.map((e, i) => Object.assign({}, e, { index: i }))
        field.text = ""
        refresh()
        open()
    }
    function refresh() {
        // C++ ranks (fuzzy); the functions stay here, found again by ref.
        const query = field.text.trim()
        const plain = entries.filter(e => query.length > 0 || e.home)
                             .map(e => ({ label: e.label, hint: e.hint || "", icon: e.icon || "", section: e.section || "",
                                          group: e.group || "", ref: e.index }))
        const ranked = activity.rank(plain, query, 40)
        shownModel.clear()
        for (const r of ranked) shownModel.append(r)
        if (query.length > 0)
            shownModel.append({ label: qsTr("Ask Jarvis: “%1”").arg(query), hint: mod + "Enter", icon: "chat",
                                section: "", group: "", ref: -1 })
        if (query.length > 0 && kit.hasHuman)
            shownModel.append({ label: qsTr("Add to For you: “%1”").arg(query), hint: "", icon: "inbox",
                                section: "", group: "", ref: -2 })
        results.currentIndex = shownModel.count > 0 ? 0 : -1
        results.positionViewAtBeginning()
    }
    function ask() {
        const text = field.text.trim()
        if (text.length === 0) return
        close()
        Qt.callLater(() => root.askRequested(text))
    }
    function runCurrent() {
        if (results.currentIndex < 0 || results.currentIndex >= shownModel.count) return
        const ref = shownModel.get(results.currentIndex).ref
        if (ref === -2) {
            const text = field.text.trim()
            close()
            Qt.callLater(() => root.addStepRequested(text))
            return
        }
        if (ref < 0) { ask(); return }
        const entry = entries[ref]
        close()
        if (entry && entry.run) Qt.callLater(entry.run)
    }
    ListModel { id: shownModel }

    parent: Overlay.overlay
    x: (parent.width - width) / 2
    y: Math.max(48, parent.height * 0.12)
    width: Math.min(560, parent.width - 48)
    height: Math.min(Math.max(150, header.implicitHeight + results.contentHeight + theme.sp(40)), parent.height * 0.7)
    padding: 0
    modal: true
    focus: true
    closePolicy: Popup.CloseOnPressOutside
    Material.roundedScale: theme.radius
    Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, theme.dark ? 0.45 : 0.18) }
    onOpened: field.forceActiveFocus()

    enter: Transition {
        ParallelAnimation {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 90 }
            NumberAnimation { property: "scale"; from: 0.97; to: 1; duration: 110; easing.type: Easing.OutCubic }
        }
    }
    exit: Transition { NumberAnimation { property: "opacity"; to: 0; duration: 70 } }

    background: Rectangle {
        color: theme.elevated
        radius: theme.radiusLg
        border.color: theme.borderStrong
        Shadow { radius: parent.radius; spread: 24; offset: 12 }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        RowLayout {
            id: header
            Layout.fillWidth: true
            Layout.margins: theme.sp(12)
            Layout.topMargin: theme.sp(12)
            Layout.bottomMargin: theme.sp(12)
            spacing: theme.sp(8)
            IconGlyph { name: "search"; size: 14; color: theme.subtle }
            TextInput {
                id: field
                Layout.fillWidth: true
                color: theme.strong
                font.pixelSize: theme.textReading
                clip: true
                selectionColor: Qt.alpha(theme.accent, 0.35)
                onTextChanged: root.refresh()
                Keys.onDownPressed: results.currentIndex = Math.min(results.currentIndex + 1, shownModel.count - 1)
                Keys.onUpPressed: results.currentIndex = Math.max(results.currentIndex - 1, 0)
                Keys.onTabPressed: results.currentIndex = (results.currentIndex + 1) % Math.max(1, shownModel.count)
                Keys.onReturnPressed: (event) => event.modifiers & Qt.ControlModifier ? root.ask() : root.runCurrent()
                Keys.onEnterPressed: (event) => event.modifiers & Qt.ControlModifier ? root.ask() : root.runCurrent()
                Keys.onPressed: (event) => {
                    if (event.key === Qt.Key_PageDown) { results.currentIndex = Math.min(results.currentIndex + 8, shownModel.count - 1); event.accepted = true }
                    else if (event.key === Qt.Key_PageUp) { results.currentIndex = Math.max(results.currentIndex - 8, 0); event.accepted = true }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: field.text.length === 0
                    text: qsTr("Search, jump anywhere, or ask Jarvis…")
                    color: theme.subtle
                    font.pixelSize: theme.textReading
                }
            }
            Keycap { text: "Esc" }
        }
        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: theme.border }

        ListView {
            id: results
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: theme.sp(4)
            Layout.bottomMargin: theme.sp(4)
            clip: true
            model: shownModel
            highlightMoveDuration: 0
            section.property: root.browsing ? "group" : ""
            section.delegate: Item {
                required property string section
                width: ListView.view.width
                height: section.length > 0 ? theme.sp(26) : 0
                Text {
                    x: theme.sp(14)
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: theme.sp(4)
                    text: parent.section
                    color: theme.subtle
                    font.pixelSize: theme.textXs
                    font.weight: Font.Medium
                }
            }
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: QuietScrollBar {}

            delegate: Rectangle {
                id: row
                required property string label
                required property string hint
                required property string icon
                required property string section
                required property int ref
                required property int index
                readonly property bool current: ListView.isCurrentItem
                width: ListView.view.width - 12
                x: 6
                height: theme.rowHeight
                radius: theme.radius
                color: current ? theme.selection : hover.hovered ? theme.hover : "transparent"
                readonly property bool isKey: hint.indexOf("+") > 0 || hint.indexOf("⌘") === 0
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: theme.sp(8)
                    anchors.rightMargin: theme.sp(8)
                    spacing: theme.sp(8)
                    IconGlyph {
                        name: row.icon || "right"
                        size: 15
                        color: row.current ? theme.strong : theme.muted
                    }
                    Text {
                        Layout.fillWidth: true
                        text: row.label
                        color: row.ref < 0 ? (row.current ? theme.accent : theme.foreground) : row.current ? theme.strong : theme.foreground
                        font.pixelSize: theme.textMd + 1
                        elide: Text.ElideRight
                    }
                    Keycap { visible: row.isKey; text: row.hint }
                    Text {
                        visible: !row.isKey
                        text: row.hint || row.section
                        color: theme.subtle
                        font.pixelSize: theme.textSm
                    }
                }
                HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: { results.currentIndex = row.index; root.runCurrent() } }
            }

            Text {
                anchors.centerIn: parent
                visible: results.count === 0
                text: qsTr("Nothing matches. Press Esc to close.")
                color: theme.muted
                font.pixelSize: theme.textMd
            }
        }
    }
}
