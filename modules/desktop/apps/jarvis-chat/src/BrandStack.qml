import QtQuick
import "mac"

// The services an agent works with, as a row of small marks: at most `max`, then "+2".
//     BrandStack { tools: agent.tools; max: 3 }
// `tools` is the kit's list ([{id, name, used}]); `stateOf(id)` says whether a tool's
// connection works ("ok", "off", or "" when nobody knows): one that is off is faded.
Row {
    id: stack
    property var tools: []
    property int max: 3
    property real size: 18
    property var stateOf: null
    property string picked: ""           // a tool to pick out (the one a hover elsewhere points at)
    readonly property int shown: stack.tools.length > stack.max ? Math.max(1, stack.max - 1) : stack.tools.length
    spacing: 3
    visible: stack.tools.length > 0

    function tip(t) {
        const off = stack.stateOf && stack.stateOf(t.id) === "off"
        return off ? qsTr("%1 · not connected").arg(t.name)
             : t.used ? qsTr("%1 · used in its last run").arg(t.name) : t.name
    }

    Repeater {
        model: stack.tools.slice(0, stack.shown)
        delegate: BrandTile {
            required property var modelData
            anchors.verticalCenter: parent.verticalCenter
            size: stack.size
            brand: modelData.id
            label: modelData.name
            dimmed: !!stack.stateOf && stack.stateOf(modelData.id) === "off"
            ring: stack.picked !== "" && stack.picked === modelData.id
            toolTip: stack.tip(modelData)
        }
    }
    Text {
        visible: stack.tools.length > stack.shown
        anchors.verticalCenter: parent.verticalCenter
        leftPadding: 1
        text: "+" + (stack.tools.length - stack.shown)
        color: theme.text3
        font: Mac.font.callout
        Accessible.name: qsTr("and %n more", "", stack.tools.length - stack.shown)
    }
}
