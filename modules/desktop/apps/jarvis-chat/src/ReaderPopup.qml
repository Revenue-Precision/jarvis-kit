import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// Reads a Markdown file from the kit (a job's report, the night shift's
// results) inside the window.
Popup {
    id: root
    property string title
    property string markdown
    function show(title, markdown) {
        root.title = title
        root.markdown = markdown
        open()
    }

    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(820, parent.width - 48)
    height: Math.min(parent.height - 48, Math.max(240, body.implicitHeight + 110))
    modal: true
    focus: true
    padding: 24
    Material.roundedScale: theme.radius
    Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.55) }
    background: Rectangle { color: theme.background; radius: theme.radius; border.color: theme.selection }

    ColumnLayout {
        anchors.fill: parent
        spacing: 14
        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: root.title
                color: theme.strong
                font.pixelSize: 17
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            IconGlyph {
                name: "close"; size: 16
                color: closeHover.hovered ? theme.strong : theme.muted
                HoverHandler { id: closeHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: root.close() }
            }
        }
        Flickable {
            id: flick
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentHeight: body.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            ReplyContent {
                id: body
                width: flick.width - 12
                markdown: root.markdown.length > 0 ? root.markdown : qsTr("Nothing in this file yet.")
            }
        }
    }
}
