import QtQuick
import QtQuick.Controls

// The purposes to pick from for one agent, in the agents view's look (the
// pop-up panel's Purpose button opens it): none, your purposes, a few to start
// from, and a box to name your own. On a Mac (Plain look) the inspector has
// its own menu for this.
Popup {
    id: picker
    property var agent: null
    readonly property var choices: tab.purposeChoices(agent).filter(function (c) { return !c.own })

    width: 220
    padding: 6
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    background: Rectangle { color: tab.plate; radius: tab.radius; border.color: tab.line }
    onOpened: own.text = ""
    function pick(name) {
        if (agent) tab.setPurpose(agent.id, name)
        close()
    }

    contentItem: Column {
        spacing: 2
        Repeater {
            model: picker.choices
            delegate: Rectangle {
                id: row
                required property var modelData
                width: picker.availableWidth
                height: modelData.separator ? 9 : 28
                radius: 3
                color: !modelData.separator && rowHover.hovered ? tab.tint(tab.accent, 0.14) : "transparent"
                Rectangle {
                    visible: !!row.modelData.separator
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: 1
                    color: tab.line
                }
                Text {
                    visible: !row.modelData.separator
                    anchors.verticalCenter: parent.verticalCenter
                    x: 8
                    width: parent.width - 16
                    text: (row.modelData.checked ? "✓ " : "") + (row.modelData.text || "")
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.family: tab.font
                    font.pixelSize: 13
                    font.bold: !!row.modelData.checked
                    color: row.modelData.checked ? tab.accent : tab.ink
                }
                HoverHandler { id: rowHover; enabled: !row.modelData.separator; cursorShape: Qt.PointingHandCursor }
                TapHandler { enabled: !row.modelData.separator; onTapped: picker.pick(row.modelData.name) }
            }
        }
        TextField {
            id: own
            width: picker.availableWidth
            implicitHeight: 30
            maximumLength: 40
            placeholderText: qsTr("Your own… (Enter)")
            placeholderTextColor: tab.tint(tab.ink, 0.45)
            color: tab.ink
            font.family: tab.font
            font.pixelSize: 13
            leftPadding: 8
            rightPadding: 8
            background: Rectangle { color: tab.field; radius: 3; border.color: own.activeFocus ? tab.accent : tab.line }
            onAccepted: if (text.trim().length > 0) picker.pick(text.trim())
        }
    }
}
