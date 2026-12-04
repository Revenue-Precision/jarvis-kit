import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// The model and effort the next message runs on, as a small pill in the
// composer. Each chat remembers its own; a new chat starts with the last pick.
Rectangle {
    id: root
    implicitWidth: pillRow.implicitWidth + 18
    implicitHeight: 30
    radius: Math.min(15, Math.max(theme.radius, 4))
    color: hover.hovered || menu.opened ? theme.selection : "transparent"
    border.color: theme.selection

    function effortName(level) {
        return level === "" ? qsTr("Default")
             : level === "xhigh" ? qsTr("Extra high")
             : level === "low" ? qsTr("Low")
             : level === "medium" ? qsTr("Medium")
             : level === "high" ? qsTr("High")
             : qsTr("Max")
    }

    RowLayout {
        id: pillRow
        anchors.centerIn: parent
        spacing: 4
        Text {
            text: backend.modelLabel
            color: hover.hovered ? theme.strong : theme.muted
            font.pixelSize: 12
        }
        IconGlyph { name: "down"; size: 12; color: theme.muted }
    }

    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    TapHandler { onTapped: menu.opened ? menu.close() : menu.open() }
    ToolTip.visible: hover.hovered && !menu.opened
    ToolTip.delay: 500
    ToolTip.text: qsTr("Model and effort for this chat")

    Popup {
        id: menu
        y: -height - 6
        x: root.width - width
        width: 270
        padding: 8
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
        // Material's corner scale (Qt 6.5+); a Qt without it just skips the binding.
        Binding { target: menu.Material; property: "roundedScale"; value: theme.radius }
        background: Rectangle {
            color: theme.surface
            radius: Math.max(theme.radius, 0)
            border.color: theme.selection
        }

        ColumnLayout {
            anchors.left: parent.left
            anchors.right: parent.right
            spacing: 2

            Text {
                Layout.leftMargin: 8
                Layout.topMargin: 2
                Layout.bottomMargin: 2
                text: qsTr("Model")
                color: theme.muted
                font.pixelSize: 11
                font.weight: Font.DemiBold
            }
            Repeater {
                model: backend.models
                Choice {
                    required property var modelData
                    Layout.fillWidth: true
                    label: modelData.id === "" ? qsTr("Default (Claude Code's setting)") : modelData.label
                    note: modelData.engine === "agy" ? qsTr("via Antigravity")
                        : modelData.engine === "codex" ? qsTr("via Codex")
                        : modelData.engine === "gemini" ? qsTr("via Gemini CLI")
                        : modelData.engine === "auto" ? qsTr("picks per message")
                        : modelData.engine === "local" && modelData.available === false ? qsTr("not answering") : ""
                    chosen: backend.model === modelData.id
                    onPicked: backend.model = modelData.id
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.topMargin: 4
                Layout.bottomMargin: 4
                height: 1
                color: theme.selection
            }
            Text {
                Layout.leftMargin: 8
                Layout.bottomMargin: 2
                text: qsTr("Effort")
                color: theme.muted
                font.pixelSize: 11
                font.weight: Font.DemiBold
            }
            Flow {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                Layout.rightMargin: 4
                Layout.bottomMargin: 4
                spacing: 4
                Repeater {
                    model: backend.efforts
                    Rectangle {
                        required property string modelData
                        readonly property bool chosen: backend.effort === modelData
                        width: effortText.implicitWidth + 16
                        height: 26
                        radius: Math.min(13, Math.max(theme.radius, 4))
                        color: chosen ? Qt.alpha(theme.accent, 0.18) : effortHover.hovered ? theme.selection : "transparent"
                        border.color: chosen ? Qt.alpha(theme.accent, 0.6) : theme.selection
                        Text {
                            id: effortText
                            anchors.centerIn: parent
                            text: root.effortName(modelData)
                            color: chosen ? theme.accent : theme.foreground
                            font.pixelSize: 12
                        }
                        HoverHandler { id: effortHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: backend.effort = modelData }
                    }
                }
            }
        }
    }

    component Choice: Rectangle {
        id: choice
        property string label
        property string note
        property bool chosen: false
        signal picked()
        implicitHeight: 30
        radius: Math.min(6, Math.max(theme.radius, 0))
        color: choiceHover.hovered ? theme.selection : "transparent"
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            spacing: 6
            Text {
                Layout.fillWidth: true
                text: choice.label
                color: choice.chosen ? theme.accent : theme.foreground
                font.pixelSize: 13
                font.weight: choice.chosen ? Font.DemiBold : Font.Normal
                elide: Text.ElideRight
            }
            Text {
                visible: choice.note.length > 0
                text: choice.note
                color: theme.muted
                font.pixelSize: 11
            }
            IconGlyph { visible: choice.chosen; name: "check"; size: 14; color: theme.accent }
        }
        HoverHandler { id: choiceHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: { choice.picked(); menu.close() } }
    }
}
