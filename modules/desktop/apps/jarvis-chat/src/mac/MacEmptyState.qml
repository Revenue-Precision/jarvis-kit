import QtQuick
import ".."
import "."

// The one empty state (SPEC 4.12): a 32 symbol in text3, a title3 line, one
// callout line in text2 (max 300), at most one button. Centre it in a card,
// or put it about 35% of the way down a page.
//     MacEmptyState { icon: "agents"; title: "No agents yet"; text: "..."
//                     buttonText: "New Agent…"; onActivated: ... }
Column {
    id: root
    property string icon: "doc"
    property string title
    property string text
    property string buttonText: ""
    property int maximumWidth: 300
    signal activated()

    spacing: 0
    IconGlyph {
        anchors.horizontalCenter: parent.horizontalCenter
        name: root.icon
        size: 32
        lineWidth: 1.6
        color: theme.text3
    }
    Item { width: 1; height: 12 }
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        text: root.title
        color: theme.text
        font: Mac.font.title3
    }
    Item { width: 1; height: 4; visible: root.text.length > 0 }
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(implicitWidth, root.maximumWidth)
        visible: root.text.length > 0
        text: root.text
        color: theme.text2
        font: Mac.font.callout
        lineHeight: Mac.lineHeight.callout
        lineHeightMode: Text.FixedHeight
        wrapMode: Text.Wrap
        horizontalAlignment: Text.AlignHCenter
    }
    Item { width: 1; height: 14; visible: root.buttonText.length > 0 }
    MacButton {
        anchors.horizontalCenter: parent.horizontalCenter
        visible: root.buttonText.length > 0
        text: root.buttonText
        onClicked: root.activated()
    }
}
