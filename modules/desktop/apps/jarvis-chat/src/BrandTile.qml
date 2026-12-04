import QtQuick
import "mac"
import "Brands.js" as Brands

// A service's mark on a small tile (Gmail, Slack, GitHub, a model, an MCP server): what a
// connection or an agent's tool is, at a glance.
//     BrandTile { brand: "gmail" }                                  an id the kit or Connections gives
//     BrandTile { brand: "https://mcp.notion.com/mcp"; label: "notion" }   an MCP server
// `brand` is whatever names the thing; Brands.js finds its mark (src/logos, made from
// logos/brands.json). With no mark for it the tile shows a line icon (`glyph`, or the one a
// kind such as "web" or "folder" has) or the first letter of `label` on a tint of its own.
// A mark's tile is light in both appearances, as an app icon is: the marks are drawn for a
// white ground, and the black ones (GitHub, Notion, Vercel) would vanish on a dark one.
// A mark that is itself an app icon (Brands.fills) has no tile under it: it fills the square.
Item {
    id: root
    property string brand: ""
    property string label: ""
    property string glyph: ""
    property bool byLabel: true          // false: `brand` says it all (an MCP server, already looked up)
    property real size: 28
    property bool dimmed: false          // there, but not connected
    property bool ring: false            // picked out (the one a hover points at)
    property string toolTip: ""
    readonly property bool hovered: hover.hovered

    // kinds the kit names that are nobody's brand (a folder's name is never read for one)
    readonly property string kind: ({ web: "globe", browser: "globe", folder: "folder", hub: "plug", tasks: "check", jarvis: "sparkle" })[brand] || ""
    readonly property string brandId: {
        if (root.kind !== "") return ""
        const byBrand = Brands.find(root.brand)
        return byBrand !== "" || !root.byLabel ? byBrand : Brands.find(root.label)
    }
    readonly property bool known: brandId !== ""
    // A mark that is a whole app icon, with a ground and corners of its own (Apollo.io,
    // HeyReach): it is the tile, where any other mark sits on a white one.
    readonly property bool whole: known && Brands.fills(brandId)
    readonly property string name: label !== "" ? label : known ? Brands.name(brandId) : brand
    readonly property string kindGlyph: kind !== "" ? kind : glyph
    readonly property string letter: {
        const m = /[A-Za-z0-9À-ÿ]/.exec(root.name)
        return m ? m[0].toUpperCase() : "?"
    }
    // a tint of its own for a name with no mark: the same name, the same tint
    readonly property color tint: {
        const tints = ["#5E6AD2", "#0E9F6E", "#D9730D", "#C2255C", "#0B7285", "#7048E8", "#B7791F", "#3B82C4"]
        let sum = 0
        for (let i = 0; i < root.name.length; ++i) sum = (sum * 31 + root.name.charCodeAt(i)) % 9973
        return tints[sum % tints.length]
    }

    width: size
    height: size
    opacity: dimmed ? 0.42 : 1
    Accessible.role: Accessible.Graphic
    Accessible.name: root.name

    Rectangle {
        anchors.fill: parent
        radius: Math.round(root.size * 0.25)
        color: root.whole ? "transparent" : root.known ? (theme.dark ? "#F4F4F6" : "#FFFFFF")
             : root.kindGlyph !== "" ? theme.fillSubtle : root.tint
        border.width: root.ring ? 1.5 : root.known && !root.whole && !theme.dark ? 1 : 0
        border.color: root.ring ? theme.accent : Qt.rgba(0, 0, 0, 0.10)
    }
    Image {
        visible: root.known
        anchors.centerIn: parent
        width: root.whole ? root.size - (root.ring ? 4 : 0) : Math.round(root.size * 0.64)   // (the ring shows round a whole one)
        height: width
        source: root.known ? Brands.source(root.brandId) : ""
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
    }
    IconGlyph {
        visible: !root.known && root.kindGlyph !== ""
        anchors.centerIn: parent
        name: root.kindGlyph
        size: Math.round(root.size * 0.5)
        color: theme.text2
    }
    Text {
        visible: !root.known && root.kindGlyph === ""
        anchors.centerIn: parent
        text: root.letter
        color: "#FFFFFF"
        font.pixelSize: Math.max(8, Math.round(root.size * 0.46))
        font.weight: Font.DemiBold
        Accessible.ignored: true
    }
    HoverHandler { id: hover }
    Loader {
        active: root.toolTip !== "" && hover.hovered
        sourceComponent: Component { MacToolTip { parent: root; visible: true; text: root.toolTip } }
    }
}
