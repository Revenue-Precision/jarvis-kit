import QtQuick
import QtQuick.Layouts

// Jarvis's reply text: Markdown prose, with code in its own box.
ColumnLayout {
    id: root
    property string markdown
    spacing: theme.sp(8)

    Repeater {
        model: backend.segments(root.markdown)
        delegate: Loader {
            id: piece
            required property var modelData
            Layout.fillWidth: true
            sourceComponent: modelData.code ? codeBlock : prose
            Component {
                id: prose
                TextEdit {
                    text: backend.markdownHtml(piece.modelData.text, theme.accent, theme.surface)
                    textFormat: TextEdit.RichText
                    readOnly: true
                    selectByMouse: true
                    wrapMode: TextEdit.Wrap
                    color: theme.foreground
                    selectionColor: Qt.alpha(theme.accent, 0.35)
                    font.pixelSize: theme.textReading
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
