import QtQuick
import ".."
import "../mac"

// One row of a SettingsGroup (SPEC 4.10): 40 pt or more, the label on the
// left with an optional line under it in callout text2, the control on the
// right (the row's children), and an optional 28 pt tile with a symbol in
// front (or, with `brand`, the service's own mark: Gmail, Slack, an MCP
// server). A hairline inset 12 sits above every row but the first.
//     SettingsRow { title: qsTr("Working folder"); MacButton { size: "small"; text: qsTr("Change…") } }
Item {
    id: root
    property string title
    property string description
    property string icon: ""                 // a tile in front
    property string brand: ""                // or the mark of the service this row is (BrandTile finds it)
    property string brandLabel: ""           // its name, for a letter when it has no mark
    property bool brandDimmed: false         // not connected
    property bool brandByLabel: true         // false: only `brand` names the mark
    property string status: ""               // or a status mark in the tile (SPEC 2.4)
    property bool monoDescription: false     // a path or a command
    property bool singleLine: monoDescription // the description on one line, elided in the middle
    property color descriptionColor: theme.text2
    property color titleColor: theme.text
    property font titleFont: Mac.font.body
    property bool monoTitle: false
    // something of its own under the description (a keycap sentence, a form)
    property alias extra: extraHolder.data
    readonly property bool hovered: hover.hovered
    // the hairline above it: every row but a group's first. A row inside a block of its own
    // (ModelsPane) says for itself whether something is over it.
    property bool hairline: y > 0
    // the whole row is a button (a prompt to use): a fill on hover
    property bool clickable: false
    signal clicked()
    default property alias trailing: trail.data

    width: parent ? parent.width : Mac.size.settingsForm
    implicitHeight: Math.max(40, Math.max(labels.implicitHeight, tile.visible || mark.visible ? 28 : 0, trail.implicitHeight) + 16)

    HoverHandler { id: hover }
    Rectangle {
        anchors.fill: parent
        anchors.margins: 3
        radius: Mac.radius.row
        visible: root.clickable && root.hovered
        color: tap.pressed ? theme.fillPressed : theme.fillHover
    }
    TapHandler { id: tap; enabled: root.clickable; onTapped: root.clicked() }
    // VoiceOver: a clickable row is a button; any other row is a group named by its words (its controls inside)
    Accessible.role: root.clickable ? Accessible.Button : Accessible.Grouping
    Accessible.name: root.title.length > 0 ? root.title : root.description
    Accessible.description: root.title.length > 0 ? root.description : ""
    Accessible.onPressAction: if (root.clickable) root.clicked()
    // the hairline above (not above the first row of a group)
    Rectangle {
        visible: root.hairline
        x: 12
        width: parent.width - 24
        height: 1
        color: theme.separator
    }
    Rectangle {
        id: tile
        visible: !mark.visible && (root.icon.length > 0 || root.status.length > 0)
        x: 12
        anchors.verticalCenter: parent.verticalCenter
        width: 28
        height: 28
        radius: Mac.radius.button
        color: theme.fillSubtle
        IconGlyph { visible: root.icon.length > 0; anchors.centerIn: parent; name: root.icon; size: 14; color: theme.text2 }
        MacStatusDot { visible: root.status.length > 0; anchors.centerIn: parent; status: root.status || "idle" }
    }
    BrandTile {
        id: mark
        objectName: "brandTile"
        visible: root.brand.length > 0 || root.brandLabel.length > 0
        byLabel: root.brandByLabel
        x: 12
        anchors.verticalCenter: parent.verticalCenter
        size: 28
        brand: root.brand
        label: root.brandLabel
        glyph: root.icon
        dimmed: root.brandDimmed
    }
    Column {
        id: labels
        x: tile.visible || mark.visible ? 52 : 12
        width: Math.max(80, trail.x - x - 12)
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
        Text {
            width: parent.width
            visible: text.length > 0
            text: root.title
            color: root.titleColor
            font: root.monoTitle ? Mac.font.code : root.titleFont
            lineHeight: Mac.lineHeight.body
            lineHeightMode: Text.FixedHeight
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            textFormat: Text.PlainText
        }
        Text {
            width: parent.width
            visible: text.length > 0
            text: root.description
            color: root.descriptionColor
            font: root.monoDescription ? Mac.font.codeSmall : Mac.font.callout
            lineHeight: Mac.lineHeight.callout
            lineHeightMode: Text.FixedHeight
            wrapMode: root.singleLine ? Text.NoWrap : Text.Wrap
            elide: root.singleLine ? Text.ElideMiddle : Text.ElideNone
            textFormat: Text.PlainText
        }
        Item {
            id: extraHolder
            width: parent.width
            // As tall as what is showing in it; with nothing showing it has no height and the
            // Column leaves it out. It is never hidden itself: hidden, it would hide what is in
            // it, and something that wanted to show later (in a row that started hidden) never could.
            height: {
                let tall = 0
                for (let i = 0; i < children.length; i++)
                    if (children[i].visible)
                        tall = Math.max(tall, children[i].y + children[i].height)
                return tall
            }
        }
    }
    Row {
        id: trail
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
    }
}
