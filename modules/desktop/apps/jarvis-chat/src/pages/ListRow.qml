import QtQuick
import ".."
import "../mac"

// A two-line row of a Mac list page (SPEC 4.8): a leading mark in a 24 pt
// slot, a title (13 Medium) and a meta line in text2, trailing items. Hover
// fills it (radius 6); the hairline between two rows is inset to the text and
// hides around the hovered row. A row that does something on click says so
// with `clickable`.
//     ListRow { title: pr.title; meta: "…"; lead: [ IconGlyph {...} ]; trailing: [ MacTag {...} ] }
Item {
    id: row
    property string title
    property string meta
    property bool first: false
    property bool clickable: false
    // The row above is hovered: its hairline hides too.
    property bool previousHovered: false
    readonly property bool hovered: hover.hovered
    property alias lead: leadSlot.data
    property alias trailing: trail.data
    signal clicked()

    // (Compact density: 44 instead of 52, with less room around the two lines)
    height: Math.max(Mac.size.rowTwoLines, text.implicitHeight + (theme.compact ? 8 : 16))

    Rectangle {
        anchors.fill: parent
        anchors.leftMargin: -12
        anchors.rightMargin: -12
        radius: Mac.radius.row
        color: theme.fillHover
        visible: row.hovered
    }
    Rectangle {
        visible: !row.first && !row.hovered && !row.previousHovered
        x: 34
        width: parent.width - 34
        height: 1
        color: theme.separator
    }
    Item {
        id: leadSlot
        width: 24
        height: 24
        anchors.verticalCenter: parent.verticalCenter
    }
    Column {
        id: text
        x: 34
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width - 34 - trail.width - 16
        MacText { width: parent.width; role: "bodyMedium"; text: row.title; elide: Text.ElideRight }
        MacText { visible: row.meta.length > 0; width: parent.width; role: "callout"; secondary: true; text: row.meta; elide: Text.ElideRight }
    }
    Row {
        id: trail
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12
    }
    HoverHandler { id: hover }
    TapHandler { enabled: row.clickable; onTapped: row.clicked() }
}
