import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// The model and effort the next message runs on, as a small pill in the
// composer. Each chat remembers its own; a new chat starts with the last pick.
Rectangle {
    id: root
    implicitWidth: pillRow.implicitWidth + theme.sp(12)
    implicitHeight: theme.controlHeightSm
    radius: theme.radius
    color: menu.opened ? theme.selection : hover.hovered ? theme.hover : "transparent"

    // The picked model's entry, for its group and effort levels.
    readonly property var current: {
        for (const m of backend.models)
            if (m.id === backend.model) return m
        return null
    }
    readonly property bool hasEfforts: !current || (current.efforts || []).length > 0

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
        spacing: theme.sp(4)
        Text {
            text: backend.modelLabel
            color: hover.hovered || menu.opened ? theme.strong : theme.muted
            font.pixelSize: theme.textSm
            font.weight: Font.Medium
        }
        IconGlyph { name: "down"; size: 11; color: theme.subtle }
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
        width: 260
        padding: theme.sp(4)
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
        // Material's corner scale (Qt 6.5+); a Qt without it just skips the binding.
        Binding { target: menu.Material; property: "roundedScale"; value: theme.radius }
        background: Rectangle {
            color: theme.elevated
            radius: theme.radiusLg
            border.color: theme.borderStrong
            Shadow { radius: parent.radius }
        }
        enter: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 90 }
                NumberAnimation { property: "scale"; from: 0.97; to: 1; duration: 100; easing.type: Easing.OutCubic }
            }
        }
        exit: Transition { NumberAnimation { property: "opacity"; to: 0; duration: 70 } }

        ColumnLayout {
            anchors.left: parent.left
            anchors.right: parent.right
            spacing: 2

            // Claude's models, then the ones Antigravity (agy) lists, each under
            // its group. Scrolls when the window is too short for all of them.
            ScrollView {
                id: modelScroll
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(modelList.implicitHeight, Math.max(160, root.Window.height - 300))
                contentWidth: availableWidth
                clip: true
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                ScrollBar.vertical: QuietScrollBar {
                    parent: modelScroll
                    x: modelScroll.width - width
                    y: modelScroll.topPadding
                    height: modelScroll.availableHeight
                }
                ColumnLayout {
                    id: modelList
                    width: modelScroll.availableWidth
                    spacing: 2
                    Repeater {
                        model: backend.models
                        ColumnLayout {
                            required property var modelData
                            required property int index
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                visible: index === 0 || backend.models[index - 1].group !== modelData.group
                                Layout.leftMargin: theme.sp(6)
                                Layout.topMargin: index === 0 ? 2 : 6
                                Layout.bottomMargin: 2
                                text: modelData.group === "Antigravity" ? qsTr("Antigravity")
                                    : modelData.group === "Jarvis" ? qsTr("Your models (jarvis-models)")
                                    : modelData.group === "Tools" ? qsTr("Other tools") : qsTr("Claude")
                                color: theme.subtle
                                font.pixelSize: theme.textXs
                                font.weight: Font.DemiBold
                            }
                            Choice {
                                Layout.fillWidth: true
                                label: modelData.id === "" ? qsTr("Default (Claude Code's setting)") : modelData.label
                                note: modelData.engine === "agy" && (modelData.efforts || []).length === 0 ? qsTr("no effort levels")
                                    : modelData.engine === "codex" ? qsTr("via Codex")
                                    : modelData.engine === "gemini" ? qsTr("via Gemini CLI")
                                    : modelData.engine === "auto" ? qsTr("picks per message")
                                    : modelData.engine === "local" && modelData.available === false ? qsTr("not answering") : ""
                                chosen: backend.model === modelData.id
                                onPicked: backend.model = modelData.id
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.topMargin: theme.sp(4)
                Layout.bottomMargin: theme.sp(4)
                height: 1
                color: theme.border
            }
            Text {
                Layout.leftMargin: theme.sp(6)
                Layout.bottomMargin: 2
                text: qsTr("Effort")
                color: theme.subtle
                font.pixelSize: theme.textXs
                font.weight: Font.DemiBold
            }
            Text {
                visible: !root.hasEfforts
                Layout.leftMargin: theme.sp(6)
                Layout.rightMargin: theme.sp(6)
                Layout.bottomMargin: theme.sp(4)
                Layout.fillWidth: true
                text: qsTr("This model has no effort levels.")
                color: theme.muted
                font.pixelSize: theme.textSm
                wrapMode: Text.Wrap
            }
            Flow {
                visible: root.hasEfforts
                Layout.fillWidth: true
                Layout.leftMargin: theme.sp(4)
                Layout.rightMargin: theme.sp(4)
                Layout.bottomMargin: theme.sp(4)
                spacing: theme.sp(4)
                Repeater {
                    model: backend.efforts
                    Rectangle {
                        id: chip
                        required property string modelData
                        readonly property bool chosen: backend.effort === modelData
                        // A Gemini family without this level runs at the nearest one instead.
                        readonly property string runsAt: backend.effortFor(backend.model, modelData)
                        readonly property bool exact: modelData === "" || runsAt === modelData
                        opacity: exact ? 1 : 0.55
                        width: effortText.implicitWidth + theme.sp(12)
                        height: theme.controlHeightSm - 2
                        radius: theme.radius
                        color: chosen ? theme.surface3 : effortHover.hovered ? theme.hover : "transparent"
                        border.color: chosen ? theme.borderStrong : theme.border
                        Text {
                            id: effortText
                            anchors.centerIn: parent
                            text: root.effortName(modelData)
                            color: chosen ? theme.strong : theme.foreground
                            font.weight: chosen ? Font.Medium : Font.Normal
                            font.pixelSize: theme.textSm
                        }
                        HoverHandler { id: effortHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: backend.effort = modelData }
                        ToolTip.visible: effortHover.hovered && !chip.exact
                        ToolTip.delay: 300
                        ToolTip.text: qsTr("This model has no %1 level; it runs at %2.")
                                          .arg(root.effortName(chip.modelData).toLowerCase(), root.effortName(chip.runsAt).toLowerCase())
                    }
                }
            }

            // Settings › Models: connect ChatGPT, Gemini, a local model or a paid
            // service (the kit's jarvis-models), the same screen on both looks.
            Rectangle {
                visible: connectModels.visible
                Layout.fillWidth: true
                Layout.bottomMargin: theme.sp(2)
                height: 1
                color: theme.border
            }
            Choice {
                id: connectModels
                objectName: "connectModels"
                visible: typeof models !== "undefined" && models.installed
                Layout.fillWidth: true
                label: qsTr("Connect other models…")
                onPicked: {
                    menu.close()
                    const w = root.Window.window
                    if (w && w.openSettings) w.openSettings("models")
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
        implicitHeight: theme.rowHeight - 2
        radius: theme.radiusSm + 1
        color: chosen ? theme.selection : choiceHover.hovered ? theme.hover : "transparent"
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: theme.sp(6)
            anchors.rightMargin: theme.sp(6)
            spacing: theme.sp(4)
            Text {
                Layout.fillWidth: true
                text: choice.label
                color: choice.chosen ? theme.strong : theme.foreground
                font.pixelSize: theme.textMd
                font.weight: choice.chosen ? Font.Medium : Font.Normal
                elide: Text.ElideRight
            }
            Text {
                visible: choice.note.length > 0
                text: choice.note
                color: theme.subtle
                font.pixelSize: theme.textXs
            }
            IconGlyph { visible: choice.chosen; name: "check"; size: 14; color: theme.accent }
        }
        HoverHandler { id: choiceHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: { choice.picked(); menu.close() } }
    }
}
