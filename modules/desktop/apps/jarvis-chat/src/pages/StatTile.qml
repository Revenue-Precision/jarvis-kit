import QtQuick
import ".."
import "../mac"

// One stat tile, shared by Today and Usage (SPEC 4.4, 4.9): a label row with
// a symbol, a 24 Bold tabular number (an optional unit after it, smaller),
// and one line of context. Today puts its symbol in a 20 pt filled circle
// (`tone`: warn, accent, grey, indigo), because the colour means something
// there; Usage gives no tone and the symbol sits in text3. `zero` greys it
// all (first run).
//     StatTile { icon: "hand"; tone: "warn"; label: qsTr("Needs you"); value: "2"; context: "…" }
MacCard {
    id: tile
    property string icon
    property string label
    property string value
    property string unit: ""
    property string context: ""
    property bool contextBad: false
    property string tone: ""
    property bool zero: false
    property bool clickable: false
    signal clicked()

    hoverable: clickable
    implicitHeight: 98

    Row {
        x: 14
        y: 12
        height: 20
        spacing: 7
        Rectangle {
            visible: tile.tone.length > 0
            anchors.verticalCenter: parent.verticalCenter
            width: 20
            height: 20
            radius: 10
            color: tile.zero ? theme.fillPressed
                 : tile.tone === "warn" ? theme.warning
                 : tile.tone === "accent" ? theme.accent
                 : tile.tone === "indigo" ? theme.indigo
                 : theme.idle
            IconGlyph {
                anchors.centerIn: parent
                name: tile.icon
                size: 12
                lineWidth: 2.4
                color: tile.zero ? theme.text2
                     : tile.tone === "warn" ? theme.onWarning
                     : tile.tone === "accent" ? theme.onAccent
                     : "#FFFFFF"
            }
        }
        IconGlyph {
            visible: tile.tone.length === 0 && tile.icon.length > 0
            anchors.verticalCenter: parent.verticalCenter
            name: tile.icon
            size: 14
            color: theme.text3
        }
        MacText {
            anchors.verticalCenter: parent.verticalCenter
            role: "calloutMedium"
            secondary: true
            text: tile.label
        }
    }
    Row {
        x: 14
        y: 38
        spacing: 2
        MacText {
            id: number
            role: "stat"
            text: tile.value
            color: tile.zero ? theme.text2 : theme.text
        }
        Text {
            visible: tile.unit.length > 0
            anchors.baseline: number.baseline
            text: tile.unit
            color: theme.text2
            font.pixelSize: 15
            font.weight: Font.DemiBold
        }
    }
    MacText {
        x: 14
        y: 70
        width: tile.width - 28
        role: "callout"
        secondary: !tile.contextBad
        color: tile.contextBad ? theme.dangerText : theme.text2
        text: tile.context
        elide: Text.ElideRight
    }
    TapHandler { enabled: tile.clickable; onTapped: tile.clicked() }
    Accessible.role: tile.clickable ? Accessible.Button : Accessible.StaticText
    Accessible.name: [tile.label, tile.value + (tile.unit ? " " + tile.unit : ""), tile.context].filter(function (x) { return !!x }).join(", ")
    Accessible.onPressAction: if (tile.clickable) tile.clicked()
}
