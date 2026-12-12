import QtQuick
import ".."
import "../mac"
import "."
import "ChatText.js" as ChatText

// A reply on a Mac, read like a document (SPEC 4.2): 14 / 22 text,
// paragraphs 12 apart, list markers in text3 with a 20 indent, inline code in
// SF Mono on fillSubtle, links in accentText, and fenced code in its own
// block (MacCodeBlock). Each paragraph, heading, quote and list item is its
// own selectable text.
Column {
    id: root
    property string markdown

    // the inline style, as rich text understands it
    readonly property var inlineStyle: ({
        mono: typeof monoFont !== "undefined" ? monoFont : "Menlo",
        codeSize: 12.5,
        // fillSubtle laid over the canvas: rich text wants an opaque colour
        codeBackground: Qt.tint(theme.background, theme.fillSubtle).toString(),
        link: Qt.color(theme.accentText).toString(),
        // a table's hairlines and its header's fill, laid over the canvas (rich text wants opaque colours)
        line: Qt.tint(theme.background, theme.separator).toString(),
        headFill: Qt.tint(theme.background, theme.fillSubtle).toString()
    })

    // [{type: p|h|li|quote|rule|code, text, ..., gap}]: the blocks with the space above each.
    // Every piece has every key (`shown` is a ListModel).
    readonly property var pieces: {
        const list = []
        const space = {
            p: [0, 12], h: [20, 8], li: [4, 4], quote: [0, 12], rule: [8, 8], code: [4, 14], table: [4, 14]
        }
        let after = 0
        const add = (block) => {
            const s = space[block.type]
            list.push({ type: block.type, text: block.text || "", gap: list.length === 0 ? 0 : Math.max(after, s[0]),
                        language: block.language || "", level: block.level || 0, indent: block.indent || 0,
                        marker: block.marker || "", task: block.task || "" })
            after = s[1]
        }
        for (const segment of backend.segments(root.markdown)) {
            if (segment.code) { add({ type: "code", text: segment.text, language: segment.language }); continue }
            const blocks = ChatText.blocks(segment.text)
            for (let i = 0; i < blocks.length; ++i) {
                add(blocks[i])
                // a list ends with the paragraph space
                if (blocks[i].type === "li" && (i + 1 >= blocks.length || blocks[i + 1].type !== "li")) after = 12
            }
        }
        return list
    }

    function rich(text) {
        return "<p style=\"margin:0; line-height:22px\">" + ChatText.inline(text, inlineStyle) + "</p>"
    }

    // The pieces on screen follow `pieces` one change at a time. While a reply is being
    // written only its last piece changes, or a new one comes: the ones above keep their
    // text, their selection and their coloured code, and writing a long reply costs the same
    // per word at its end as at its start (rebuilding every piece for every word made the
    // window stop responding on long replies).
    ListModel { id: shown }
    readonly property var pieceKeys: ["type", "text", "gap", "language", "level", "indent", "marker", "task"]
    onPiecesChanged: follow()
    Component.onCompleted: follow()
    function follow() {
        const want = root.pieces
        for (let i = 0; i < want.length; ++i) {
            if (i >= shown.count) { shown.append(want[i]); continue }
            const have = shown.get(i)
            for (const key of pieceKeys)
                if (have[key] !== want[i][key]) shown.setProperty(i, key, want[i][key])
        }
        if (shown.count > want.length) shown.remove(want.length, shown.count - want.length)
    }

    Repeater {
        model: shown
        delegate: Item {
            id: piece
            // the piece's fields (model.type, model.text ...), which follow the list
            required property var model
            readonly property var modelData: model
            width: root.width
            height: modelData.gap + (body.item ? body.item.implicitHeight : 0)
            Loader {
                id: body
                y: piece.modelData.gap
                width: parent.width
                sourceComponent: piece.modelData.type === "code" ? codeBlock
                               : piece.modelData.type === "li" ? listItem
                               : piece.modelData.type === "quote" ? quote
                               : piece.modelData.type === "rule" ? rule
                               : piece.modelData.type === "table" ? tableBlock
                               : prose
            }

            Component {
                id: prose
                Prose {
                    width: parent ? parent.width : 0
                    text: root.rich(piece.modelData.text)
                    font.pixelSize: piece.modelData.type === "h" ? (piece.modelData.level === 1 ? 17 : piece.modelData.level === 2 ? 15 : 14) : 14
                    font.weight: piece.modelData.type === "h" ? Font.DemiBold : Font.Normal
                }
            }
            Component {
                id: listItem
                Item {
                    implicitHeight: itemText.implicitHeight
                    readonly property real indent: piece.modelData.indent * 20
                    // the marker: a text3 bullet or number, or a round check for a task
                    Rectangle {
                        visible: !piece.modelData.task && piece.modelData.marker === "•"
                        x: parent.indent + 5
                        y: 11 - 2.5
                        width: 5
                        height: 5
                        radius: 2.5
                        color: theme.text3
                    }
                    Text {
                        visible: !piece.modelData.task && piece.modelData.marker !== "•"
                        x: parent.indent
                        width: piece.modelData.marker === "•" ? 14 : 18
                        height: 22
                        horizontalAlignment: piece.modelData.marker === "•" ? Text.AlignHCenter : Text.AlignRight
                        verticalAlignment: Text.AlignVCenter
                        text: piece.modelData.marker
                        color: theme.text3
                        font: Mac.font.message
                    }
                    Rectangle {
                        visible: !!piece.modelData.task
                        x: parent.indent + 1
                        y: 4
                        width: 14
                        height: 14
                        radius: 7
                        color: piece.modelData.task === "done" ? theme.accent : "transparent"
                        border.width: piece.modelData.task === "done" ? 0 : 1.5
                        border.color: theme.text4
                        IconGlyph {
                            visible: piece.modelData.task === "done"
                            anchors.centerIn: parent
                            name: "check"
                            size: 10
                            lineWidth: 2.6
                            color: theme.onAccent
                        }
                    }
                    Prose {
                        id: itemText
                        x: parent.indent + 22
                        width: parent.width - x
                        text: root.rich(piece.modelData.text)
                    }
                }
            }
            Component {
                id: quote
                Item {
                    implicitHeight: quoteText.implicitHeight
                    Rectangle { width: 3; height: parent.height; radius: 1.5; color: theme.borderStrong }
                    Prose {
                        id: quoteText
                        x: 15
                        width: parent.width - x
                        color: theme.text2
                        text: root.rich(piece.modelData.text)
                    }
                }
            }
            Component {
                id: rule
                Item {
                    implicitHeight: 9
                    Rectangle { y: 4; width: parent.width; height: 1; color: theme.separator }
                }
            }
            Component {
                id: tableBlock
                Prose {
                    width: parent ? parent.width : 0
                    text: ChatText.tableHtml(piece.modelData.text, root.inlineStyle)
                }
            }
            Component {
                id: codeBlock
                MacCodeBlock { code: piece.modelData.text; language: piece.modelData.language }
            }
        }
    }

    component Prose: TextEdit {
        textFormat: TextEdit.RichText
        readOnly: true
        selectByMouse: true
        wrapMode: TextEdit.Wrap
        color: theme.text
        selectionColor: Qt.alpha(theme.accent, 0.3)
        selectedTextColor: theme.text
        font: Mac.font.message
        onLinkActivated: (link) => Qt.openUrlExternally(link)
    }
}
