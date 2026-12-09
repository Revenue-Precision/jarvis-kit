import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import "mac"

// Reads a Markdown file from the kit (a job's report, the night shift's
// results) inside the window. On a Mac it is the reading window's look
// (SPEC 5.3, the `reader` picture): a 52 pt band with the title, a subtitle
// and Copy, a hairline only once the page scrolls, and 600 pt of text in
// reading type (15 / 24). Linux keeps the popup as it was.
Popup {
    id: root
    property string title
    property string markdown
    // The file the report is in, when there is one: Continue in Chat carries on from it.
    property string path
    signal continueRequested(string path)
    function show(title, markdown, path) {
        root.title = title
        root.markdown = markdown
        root.path = path || ""
        open()
    }

    parent: Overlay.overlay
    anchors.centerIn: parent
    width: isMac ? Math.min(760, parent.width - 64) : Math.min(820, parent.width - 48)
    height: isMac ? Math.min(parent.height - 64, Math.max(320, macBody.implicitHeight + Mac.size.toolbar + 28 + 40))
                  : Math.min(parent.height - 48, Math.max(240, body.implicitHeight + 110))
    modal: true
    focus: true
    padding: isMac ? 0 : 24
    Material.roundedScale: theme.radius
    Overlay.modal: Rectangle { color: isMac ? Qt.rgba(0, 0, 0, theme.dark ? 0.30 : 0.12) : Qt.rgba(0, 0, 0, 0.55) }
    background: Item {
        Loader {
            anchors.fill: parent
            active: isMac
            sourceComponent: MacShadow { radius: Mac.radius.popover; shadow: Mac.shadow.modal }
        }
        Rectangle {
            anchors.fill: parent
            color: theme.background
            radius: isMac ? Mac.radius.popover : theme.radius
            border.width: isMac ? 0.5 : 1
            border.color: isMac ? Mac.shadow.hairline : theme.selection
        }
    }

    ColumnLayout {
        anchors.fill: parent
        visible: !isMac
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
            ActionButton {
                visible: root.path.length > 0
                primary: false; small: true; icon: "chat"
                text: qsTr("Continue in chat")
                onClicked: { root.close(); root.continueRequested(root.path) }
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
                markdown: !isMac ? (root.markdown.length > 0 ? root.markdown : qsTr("Nothing in this file yet.")) : ""
            }
        }
    }

    // ---- the Mac reading look ----
    // Reading type: the prose at 15 / 24, headings at 26 and 18 (the HTML
    // Backend::markdownHtml writes is set at 14 / 135%).
    function readingHtml(text) {
        return backend.markdownHtml(text, theme.accentText, theme.codeBackground)
            .replace(/font-size:14px/g, "font-size:15px")
            .replace(/line-height:135%/g, "line-height:160%")
            .replace(/font-size:xx-large/g, "font-size:26px")
            .replace(/font-size:x-large/g, "font-size:18px")
    }
    readonly property int words: root.markdown.split(/\s+/).filter(w => w.length > 0).length
    readonly property string macSubtitle: words === 0 ? "" : words < 400 ? qsTr("A short read")
                                                           : qsTr("About %1 min to read").arg(Math.round(words / 230))

    Item {
        anchors.fill: parent
        visible: isMac
        clip: true

        Flickable {
            id: macFlick
            anchors.fill: parent
            anchors.topMargin: Mac.size.toolbar
            contentHeight: macBody.implicitHeight + 28 + 40
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            // (Linux: the Mac look's scroll bar stays out of the accessibility tree)
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; Accessible.ignored: !isMac }
            ColumnLayout {
                id: macBody
                y: 28
                width: Math.min(600, macFlick.width - 64)
                x: Math.round((macFlick.width - width) / 2)
                spacing: 14
                Repeater {
                    model: isMac && root.opened ? backend.segments(root.markdown.length > 0 ? root.markdown : qsTr("Nothing in this file yet.")) : []
                    delegate: Loader {
                        id: piece
                        required property var modelData
                        Layout.fillWidth: true
                        sourceComponent: modelData.code ? codeBlock : prose
                        Component {
                            id: prose
                            TextEdit {
                                text: root.readingHtml(piece.modelData.text)
                                textFormat: TextEdit.RichText
                                readOnly: true
                                selectByMouse: true
                                wrapMode: TextEdit.Wrap
                                color: theme.text
                                selectionColor: theme.accentSubtle
                                selectedTextColor: theme.text
                                font.pixelSize: 15
                                font.letterSpacing: -0.18
                                onLinkActivated: (link) => Qt.openUrlExternally(link)
                                HoverHandler { cursorShape: parent.hoveredLink ? Qt.PointingHandCursor : Qt.IBeamCursor }
                            }
                        }
                        Component {
                            id: codeBlock
                            CodeBlock { code: piece.modelData.text; language: piece.modelData.language }
                        }
                    }
                }
            }
        }

        // the 52 pt band: the title and a subtitle, then Copy and Close
        Rectangle {
            width: parent.width
            height: Mac.size.toolbar
            color: theme.background
            radius: Mac.radius.popover
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: Mac.radius.popover; color: theme.background }
            Column {
                x: 20
                anchors.verticalCenter: parent.verticalCenter
                width: tools.x - x - 12
                Text {
                    width: parent.width
                    text: root.title
                    color: theme.text
                    font: Mac.font.headline
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
                Text {
                    width: parent.width
                    visible: text.length > 0
                    text: root.macSubtitle
                    color: theme.text2
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }
            }
            Row {
                id: tools
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                MacButton {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.path.length > 0
                    size: "small"
                    icon: "chat"
                    text: qsTr("Continue in Chat")
                    toolTip: qsTr("A new chat with this report attached, to answer it or carry on")
                    onClicked: { root.close(); root.continueRequested(root.path) }
                }
                MacIconButton {
                    icon: "copy"
                    toolTip: qsTr("Copy")
                    shortcut: "⌘C"
                    onClicked: backend.copyText(root.markdown)
                }
                MacIconButton {
                    icon: "x"
                    toolTip: qsTr("Close")
                    shortcut: "esc"
                    onClicked: root.close()
                }
            }
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: theme.separator
                visible: macFlick.contentY > 2
            }
        }
    }
}
