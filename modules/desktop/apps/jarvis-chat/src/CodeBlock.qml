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
    radius: theme.radius
    color: theme.sidebar
    border.color: theme.border

    ColumnLayout {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: theme.sp(8)
            Layout.rightMargin: theme.sp(4)
            Layout.preferredHeight: theme.controlHeight
            Text {
                Layout.fillWidth: true
                text: root.language.length > 0 ? root.language : qsTr("code")
                color: theme.muted
                font.pixelSize: theme.textXs
            }
            Rectangle {
                Layout.preferredHeight: theme.controlHeightSm - 2
                Layout.preferredWidth: copyRow.implicitWidth + theme.sp(12)
                radius: theme.radiusSm
                color: copyHover.hovered ? theme.hover : "transparent"
                RowLayout {
                    id: copyRow
                    anchors.centerIn: parent
                    spacing: theme.sp(4)
                    IconGlyph { name: root.copied ? "check" : "copy"; size: 13; color: root.copied ? theme.good : theme.muted }
                    Text {
                        text: root.copied ? qsTr("Copied") : qsTr("Copy")
                        color: root.copied ? theme.good : theme.muted
                        font.pixelSize: theme.textXs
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
                ToolTip.visible: copyHover.hovered && !root.copied
                ToolTip.delay: 500
                ToolTip.text: qsTr("Copy this code")
            }
        }
        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: theme.border }
        TextEdit {
            Layout.fillWidth: true
            Layout.margins: theme.sp(8)
            text: root.code
            readOnly: true
            selectByMouse: true
            wrapMode: TextEdit.WrapAnywhere
            color: theme.foreground
            selectionColor: Qt.alpha(theme.accent, 0.35)
            font.family: monoFont
            font.pixelSize: theme.textMd
        }
    }
}
