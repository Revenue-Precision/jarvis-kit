import QtQuick
import "../mac"

// A group of settings, as in System Settings (SPEC 4.10): a sentence-case
// label, then the rows on a surface card, radius 10, with hairlines inset 12
// between them (each SettingsRow draws its own). An optional footnote under it.
//     SettingsGroup { title: qsTr("Chat"); SettingsRow { title: qsTr("Language"); MacPopUpButton { ... } } }
Column {
    id: root
    property string title
    property string footnote
    default property alias rows: list.data
    width: parent ? parent.width : Mac.size.settingsForm
    spacing: 6

    Text {
        visible: root.title.length > 0
        x: 12
        width: parent.width - 24
        text: root.title
        color: theme.text2
        font: Mac.font.sectionLabel
        elide: Text.ElideRight
    }
    Rectangle {
        width: parent.width
        height: list.implicitHeight
        visible: list.visibleChildren.length > 0
        radius: Mac.radius.card
        color: theme.surface
        border.width: 1
        border.color: theme.border
        Column {
            id: list
            width: parent.width
        }
    }
    Text {
        visible: root.footnote.length > 0
        x: 12
        width: parent.width - 24
        topPadding: 2
        text: root.footnote
        color: theme.text2
        font: Mac.font.callout
        lineHeight: Mac.lineHeight.callout
        lineHeightMode: Text.FixedHeight
        wrapMode: Text.Wrap
    }
}
