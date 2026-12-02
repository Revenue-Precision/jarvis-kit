import QtQuick
import ".."
import "../mac"

// A section of a Mac list page (Work, Night; SPEC 4.8): a title3 heading with
// a grey count, an optional hint on the trailing side, then its rows.
//     ListSection { title: qsTr("To review"); count: 3; Repeater { ... } }
Column {
    id: section
    property string title
    property int count: -1
    property string hint: ""
    default property alias rows: body.data

    spacing: 0
    Item {
        width: section.width
        height: 22
        Row {
            id: titleRow
            x: 0
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            MacText { anchors.verticalCenter: parent.verticalCenter; role: "title3"; text: section.title }
            MacText {
                visible: section.count >= 0
                anchors.verticalCenter: parent.verticalCenter
                secondary: true
                tabular: true
                text: String(section.count)
            }
        }
        // The hint takes only the room left of the title (right-aligned, elided)
        // and steps aside when that is too little to read.
        MacText {
            visible: section.hint.length > 0 && width > 160
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, section.width - titleRow.width - 16)
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideRight
            role: "callout"
            secondary: true
            text: section.hint
        }
    }
    Item { width: 1; height: 8 }
    Column {
        id: body
        width: section.width
    }
}
