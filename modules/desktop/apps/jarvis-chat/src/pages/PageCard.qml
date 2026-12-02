import QtQuick
import ".."
import "../mac"

// A dashboard card on a Mac page (Today, Usage): radius 10, a hairline border,
// padding 14 × 16; a header with an optional symbol, the title (headline) and
// trailing items (a count, a link, a pop-up), then the content in a column.
//     PageCard { icon: "calendar"; title: qsTr("Schedule"); Repeater { ... } }
//     PageCard { title: qsTr("Tips"); trailing: [ MacButton { kind: "link"; ... } ] }
MacCard {
    id: card
    property string icon: ""
    property string title
    property bool showHeader: true
    default property alias content: body.data
    property alias trailing: trail.data
    property alias spacing: body.spacing

    implicitHeight: body.y + body.implicitHeight + (body.implicitHeight > 0 ? 16 : 6)

    Row {
        id: head
        visible: card.showHeader
        x: 16
        y: 14
        height: 24
        spacing: 8
        IconGlyph {
            visible: card.icon.length > 0
            anchors.verticalCenter: parent.verticalCenter
            name: card.icon
            size: 16
            color: theme.text2
        }
        MacText {
            anchors.verticalCenter: parent.verticalCenter
            role: card.icon.length > 0 ? "headline" : "headline"
            text: card.title
        }
    }
    Row {
        id: trail
        visible: card.showHeader
        anchors.right: parent.right
        anchors.rightMargin: 12
        y: 14
        height: 24
        spacing: 4
    }
    Column {
        id: body
        x: 16
        y: card.showHeader ? 46 : 16
        width: card.width - 32
    }
}
