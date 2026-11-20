import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// A fenced code block from a reply, with a copy button.
Rectangle {
    id: root
    property string code
    property string language
    property bool copied: false

    implicitHeight: column.implicitHeight
    radius: Math.min(6, theme.radius)
    color: theme.sidebar
    border.color: theme.selection

    ColumnLayout {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 12
            Layout.rightMargin: 6
            Layout.preferredHeight: 32
            Text {
                Layout.fillWidth: true
                text: root.language.length > 0 ? root.language : qsTr("code")
                color: theme.muted
                font.pixelSize: 11
            }
            Rectangle {
                Layout.preferredHeight: 24
                Layout.preferredWidth: copyRow.implicitWidth + 14
                radius: Math.min(4, theme.radius)
                color: copyHover.hovered ? theme.selection : "transparent"
                RowLayout {
                    id: copyRow
                    anchors.centerIn: parent
                    spacing: 5
                    IconGlyph { name: root.copied ? "check" : "copy"; size: 13; color: root.copied ? theme.accent : theme.muted }
                    Text {
                        text: root.copied ? qsTr("Copied") : qsTr("Copy")
                        color: root.copied ? theme.accent : theme.muted
                        font.pixelSize: 11
                    }
                }
                HoverHandler { id: copyHover; cursorShape: Qt.PointingHandCursor }
                TapHandler {
                    onTapped: {
                        backend.copyText(root.code)
                        root.copied = true
                        copiedTimer.restart()
                    }
                }
                Timer { id: copiedTimer; interval: 1600; onTriggered: root.copied = false }
            }
        }
        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: theme.selection }
        TextEdit {
            Layout.fillWidth: true
            Layout.margins: 12
            text: root.code
            readOnly: true
            selectByMouse: true
            wrapMode: TextEdit.WrapAnywhere
            color: theme.strong
            selectionColor: Qt.alpha(theme.accent, 0.4)
            font.family: "monospace"
            font.pixelSize: 13
        }
    }
}
