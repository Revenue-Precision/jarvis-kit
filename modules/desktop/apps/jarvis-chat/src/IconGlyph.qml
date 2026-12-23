import QtQuick
import QtQuick.Shapes
import "mac/MacIcons.js" as MacIcons

// A line icon drawn from SVG path data on a 24×24 grid, so it takes any theme
// color. Shapes in the style of Lucide (ISC). On a Mac it draws the Mac set
// instead (mac/MacIcons.js: SF Symbols stand-ins on a 20-unit grid, 1.6
// stroke), under the same names plus the Mac ones (compose, sidebar, gear,
// agents, work, bubble, ...).
Item {
    id: root
    property string name
    property color color: "white"
    property real size: 18
    property real lineWidth: 2

    readonly property var paths: ({
        "plus": "M12 5v14M5 12h14",
        "send": "M12 19V5M5 12l7-7 7 7",
        "stop": "M7 7h10v10H7z",
        "mic": "M12 3a3 3 0 0 0-3 3v6a3 3 0 0 0 6 0V6a3 3 0 0 0-3-3zM19 11a7 7 0 0 1-14 0M12 18v3",
        "clip": "M21 11.5l-8.6 8.6a5.5 5.5 0 0 1-7.8-7.8l8.6-8.6a3.7 3.7 0 0 1 5.2 5.2l-8.6 8.6a1.8 1.8 0 0 1-2.6-2.6l7.9-7.9",
        "sliders": "M4 21v-7M4 10V3M12 21v-9M12 8V3M20 21v-5M20 12V3M1 14h6M9 8h6M17 16h6",
        "volume": "M11 5L6 9H2v6h4l5 4zM15.5 8.5a5 5 0 0 1 0 7M19 5a10 10 0 0 1 0 14",
        "mute": "M11 5L6 9H2v6h4l5 4zM22 9l-6 6M16 9l6 6",
        "search": "M11 4a7 7 0 1 0 0 14a7 7 0 1 0 0-14zM21 21l-4.5-4.5",
        "copy": "M9 9h11v11H9zM5 15H4V4h11v1",
        "check": "M20 6L9 17l-5-5",
        "right": "M9 18l6-6-6-6",
        "down": "M6 9l6 6 6-6",
        "folder": "M3 6h6l2 2h10v11H3z",
        "trash": "M3 6h18M8 6V4h8v2M19 6l-1 14H6L5 6",
        "close": "M18 6L6 18M6 6l12 12",
        "edit": "M4 20h4L19 9l-4-4L4 16zM13.5 6.5l4 4",
        "chat": "M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z",
        "alert": "M12 3l10 18H2zM12 10v5M12 18v.5",
        "file": "M14 3H6v18h12V7zM14 3v4h4",
        "keyboard": "M3 6h18v12H3zM7 10h.01M11 10h.01M15 10h.01M7 14h10",
        "sun": "M12 8a4 4 0 1 0 0 8a4 4 0 1 0 0-8zM12 2v2M12 20v2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M2 12h2M20 12h2M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4",
        "git": "M6 3a3 3 0 1 0 0 6a3 3 0 1 0 0-6zM6 9v12M18 15a3 3 0 1 0 0 6a3 3 0 1 0 0-6zM18 15V8a2 2 0 0 0-2-2h-5M14 3l-3 3 3 3",
        "bot": "M5 8h14v12H5zM12 8V4M9 13v2M15 13v2M2 14h3M19 14h3",
        "moon": "M21 12.8A9 9 0 1 1 11.2 3a7 7 0 0 0 9.8 9.8z",
        "chart": "M3 3v18h18M8 17v-6M13 17V7M18 17v-3",
        "slash": "M4 4h16v16H4zM14 8l-4 8",
        "toggle": "M7 7h10a5 5 0 0 1 0 10H7a5 5 0 0 1 0-10zM16 10a2 2 0 1 0 0 4a2 2 0 1 0 0-4z",
        "terminal": "M4 17l6-6-6-6M12 19h8",
        "play": "M7 4l13 8-13 8z",
        "refresh": "M21 12a9 9 0 1 1-3-6.7L21 8M21 3v5h-5",
        "clock": "M12 3a9 9 0 1 0 0 18a9 9 0 1 0 0-18zM12 7v5l3 3",
        "external": "M14 3h7v7M21 3l-9 9M19 14v6H4V5h6",
        "eye": "M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12zM12 9a3 3 0 1 0 0 6a3 3 0 1 0 0-6z",
        "history": "M3 12a9 9 0 1 0 3-6.7L3 8M3 3v5h5M12 7v5l3 2",
        "plug": "M9 2v6M15 2v6M6 8h12v3a6 6 0 0 1-12 0zM12 17v5",
        "help": "M12 3a9 9 0 1 0 0 18a9 9 0 1 0 0-18zM9.1 9a3 3 0 0 1 5.8 1c0 2-3 3-3 3M12 17h.01",
        "bell": "M6 9a6 6 0 0 1 12 0c0 6 3 8 3 8H3s3-2 3-8M10.3 21a2 2 0 0 0 3.4 0",
        "zap": "M13 2L3 14h9l-1 8 10-12h-9l1-8z",
        "dollar": "M12 2v20M17 6H9.5a3.5 3.5 0 0 0 0 7h5a3.5 3.5 0 0 1 0 7H6",
        "timeline": "M6 3v18M6 6h.01M6 12h.01M6 18h.01M10 6h10M10 12h8M10 18h10",
        "command": "M9 6a3 3 0 1 0-3 3h12a3 3 0 1 0-3-3v12a3 3 0 1 0 3-3H6a3 3 0 1 0 3 3z",
        "inbox": "M3 13l3-8h12l3 8v6H3zM3 13h5l1 3h6l1-3h5",
        "image": "M4 5h16a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2zM8.5 10a1.5 1.5 0 1 0 0-3a1.5 1.5 0 1 0 0 3zM21 15l-5-5-11 11",
        "edit": "M4 20h4L19 9l-4-4L4 16zM14 6l4 4",
        "x": "M18 6L6 18M6 6l12 12",
        "pin": "M12 17v5M9 3h6v7l3 4v3H6v-3l3-4z",
        "pinned": "M12 17v5M9 3h6v7l3 4v3H6v-3l3-4z"
    })

    // The Mac drawing of this name, or null (then the line icon below).
    readonly property var macParts: isMac ? MacIcons.lookup(name) : null

    width: size
    height: size

    Repeater {
        model: root.macParts || []
        Shape {
            required property var modelData
            anchors.centerIn: parent
            width: 20
            height: 20
            scale: root.size / 20
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: modelData[1] ? "transparent" : root.color
                strokeWidth: modelData[2] * root.lineWidth / 2
                fillColor: modelData[1] ? root.color : "transparent"
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                PathSvg { path: modelData[0] }
            }
        }
    }

    Shape {
        visible: !root.macParts
        anchors.centerIn: parent
        width: 24
        height: 24
        scale: root.size / 24
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: root.color
            strokeWidth: root.lineWidth
            fillColor: root.name === "stop" || root.name === "pinned" ? root.color : "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: root.paths[root.name] || "" }
        }
    }
}
