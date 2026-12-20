import QtQuick
import QtQuick.Layouts

// Jarvis's reply text: Markdown prose, with code in its own box.
ColumnLayout {
    id: root
    property string markdown
    // A brief's task checkbox was clicked (a "jtask:<id>" link, Kit::briefWithTasks).
    signal taskClicked(int id)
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
                    font.pixelSize: isMac ? 14 : theme.textReading
                    onLinkActivated: (link) => {
                        if (link.startsWith("jtask:")) { root.taskClicked(parseInt(link.slice(6))); return }
                        // A bare path such as /Users/me/report.pdf has no scheme, so Qt
                        // resolves it against the app's resources ("qrc:/Users/...") and
                        // macOS finds nothing to open it with. Open it as the local file it is.
                        const path = link.startsWith("qrc:/") ? link.slice(4) : (link.startsWith("/") ? link : "")
                        if (path.length > 0) {
                            let decoded = path
                            try { decoded = decodeURIComponent(path) } catch (e) {}
                            backend.openFile(decoded)
                        } else Qt.openUrlExternally(link)
                    }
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
