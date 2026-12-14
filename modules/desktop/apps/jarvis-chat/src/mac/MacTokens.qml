pragma Singleton
import QtQuick

// The Mac design tokens that aren't colours (SPEC section 2.2 and 2.3): the
// type scale, spacing, sizes, radii, shadows and motion. Colours live on
// `theme` (theme.text2, theme.separator, theme.accentText, ...), which follows
// the system's light or dark mode, accent and Increase Contrast.
//
// Use it from any QML file:   import "mac"   (from src/; "." inside src/mac)
//     Text { font: Mac.font.headline; color: theme.text }
//     Rectangle { radius: Mac.radius.card; border.color: theme.border }
//     Behavior on opacity { NumberAnimation { duration: Mac.motion.base; easing.type: Mac.motion.baseEasing } }
// Only Mac code reads this; Linux keeps its own sizes.
QtObject {
    id: mac

    // ---- keys: a Mac writes them as glyphs (⌘N), Windows as names (Ctrl+N) ----
    // Windows draws this design too (isWindows); everything that shows a key passes it through keys().
    readonly property bool windows: typeof isWindows !== "undefined" && isWindows
    // A shortcut, or a sentence with shortcuts in it, as this system writes them. On Windows the sidebar is
    // Ctrl+B (Win+Ctrl+S is Windows' own) and the Jarvis keys are Win+Alt.
    function keys(text) {
        if (!windows || !text) return text
        return text.replace(/⌃⌘S/g, "Ctrl+B").replace(/⌃⌥/g, "Win+Alt+").replace(/⌘/g, "Ctrl+").replace(/⇧/g, "Shift+")
                   .replace(/⌥/g, "Alt+").replace(/⌃/g, "Ctrl+").replace(/↩/g, "Enter").replace(/\besc\b/g, "Esc")
    }
    // Wording that names the computer: "Off on this Mac" is "Off on this PC" on Windows, in any language.
    function pc(text) { return windows && text ? text.replace(/\bMac\b/g, "PC") : text }
    // One keycap's label: "⌘" is "Ctrl" on Windows.
    function keycap(glyph) {
        if (!windows) return glyph
        const names = { "⌘": "Ctrl", "⇧": "Shift", "⌥": "Alt", "⌃": "Ctrl", "↩": "Enter", "esc": "Esc" }
        return names[glyph] || glyph
    }
    // The keycaps of one shortcut: ["⌃", "⌘", "S"] is ["Ctrl", "B"] on Windows.
    function keycaps(glyphs) {
        if (!windows) return glyphs
        if (glyphs.join("") === "⌃⌘S") return ["Ctrl", "B"]
        return glyphs.map(keycap)
    }
    // ---- density (Settings › General › Density) ----
    // Compact (the default on Linux) sets the type a step smaller and tightens rows,
    // paddings and the toolbar, like a compact native app (Linear, Raycast). Comfortable
    // is the Mac spec's sizes. On a Mac the default stays Comfortable.
    readonly property bool compact: theme.compact === true
    readonly property real textScale: compact ? 0.9 : 1.0
    // A type size at the current density, in whole pixels.
    function t(px) { return Math.round(px * textScale) }
    // A spacing or control size at the current density.
    function d(comfortable, tight) { return compact ? tight : comfortable }
    // A real Mac (traffic lights, the unified title bar), not the Mac look on Linux.
    readonly property bool macOS: Qt.platform.os === "osx"

    // ---- type (SF Pro by itself on a Mac: no family is named) ----
    // Each role: a font, and its line height in lineHeight (pixels).
    readonly property QtObject font: QtObject {
        readonly property font pageTitle: Qt.font({ pixelSize: mac.t(22), weight: Font.Bold, letterSpacing: -0.44 })
        readonly property font toolbarTitle: Qt.font({ pixelSize: mac.t(15), weight: Font.DemiBold, letterSpacing: -0.18 })
        readonly property font title2: Qt.font({ pixelSize: mac.t(17), weight: Font.DemiBold, letterSpacing: -0.29 })
        readonly property font title3: Qt.font({ pixelSize: mac.t(15), weight: Font.DemiBold, letterSpacing: -0.18 })
        readonly property font headline: Qt.font({ pixelSize: mac.t(13), weight: Font.DemiBold })
        readonly property font body: Qt.font({ pixelSize: mac.t(13), weight: Font.Normal })
        readonly property font bodyMedium: Qt.font({ pixelSize: mac.t(13), weight: Font.Medium })
        readonly property font message: Qt.font({ pixelSize: mac.t(14), weight: Font.Normal })
        readonly property font reading: Qt.font({ pixelSize: mac.t(15), weight: Font.Normal })
        readonly property font callout: Qt.font({ pixelSize: mac.t(12), weight: Font.Normal })
        readonly property font calloutMedium: Qt.font({ pixelSize: mac.t(12), weight: Font.Medium })
        readonly property font sectionLabel: Qt.font({ pixelSize: mac.t(11), weight: Font.DemiBold })
        readonly property font caption: Qt.font({ pixelSize: mac.t(10), weight: Font.DemiBold })
        readonly property font stat: Qt.font({ pixelSize: mac.t(24), weight: Font.Bold, letterSpacing: -0.48 })
        readonly property font paletteInput: Qt.font({ pixelSize: mac.t(17), weight: Font.Normal })
        // Code: SF Mono (or Menlo); 12.5 in the spec, 13 in whole pixels.
        readonly property font code: Qt.font({ family: typeof monoFont !== "undefined" ? monoFont : "Menlo", pixelSize: mac.t(13) })
        readonly property font codeSmall: Qt.font({ family: typeof monoFont !== "undefined" ? monoFont : "Menlo", pixelSize: mac.t(11) })
    }
    readonly property QtObject lineHeight: QtObject {
        readonly property int pageTitle: mac.t(28)
        readonly property int toolbarTitle: mac.t(20)
        readonly property int title2: mac.t(22)
        readonly property int title3: mac.t(20)
        readonly property int headline: mac.t(18)
        readonly property int body: mac.t(18)
        readonly property int message: mac.t(22)
        readonly property int reading: mac.t(24)
        readonly property int callout: mac.t(16)
        readonly property int sectionLabel: mac.t(14)
        readonly property int caption: mac.t(13)
        readonly property int code: mac.t(19)
        readonly property int codeSmall: mac.t(14)
        readonly property int stat: mac.t(30)
        readonly property int paletteInput: mac.t(22)
    }

    // ---- spacing: 2, 4, 6, 8, 12, 16, 20, 24, 32, 40, 48, 64 ----
    readonly property QtObject space: QtObject {
        readonly property int xxs: 2
        readonly property int xs: 4
        readonly property int s6: 6
        readonly property int s: 8
        readonly property int m: mac.d(12, 10)
        readonly property int l: mac.d(16, 12)
        readonly property int l20: mac.d(20, 16)
        readonly property int xl: mac.d(24, 20)
        readonly property int xxl: mac.d(32, 24)
        readonly property int x40: mac.d(40, 32)
        readonly property int x48: mac.d(48, 40)
        readonly property int x64: mac.d(64, 48)
    }

    // ---- sizes ----
    readonly property QtObject size: QtObject {
        readonly property int toolbar: typeof macUnifiedTitleBar !== "undefined" && macUnifiedTitleBar ? 52 : mac.d(48, 40)  // level with the traffic lights on a Mac
        readonly property int trafficLightsInset: 84 // where the toolbar starts when the sidebar is hidden
        readonly property int sidebar: mac.d(240, 220)  // 200 to 320
        readonly property int sidebarMin: 200
        readonly property int sidebarMax: 320
        // Settings › General › Density: Compact fits more rows in lists and the sidebar.
        readonly property int sidebarRow: theme.compact ? 24 : 28
        // menu rows (MacMenu): a row, a heading over a group of rows, a separator
        readonly property int menuRow: mac.d(22, 20)
        readonly property int menuHeader: mac.d(22, 20)
        readonly property int menuSeparator: mac.d(11, 9)
        readonly property int sidebarFooter: mac.d(44, 36)
        readonly property int row: theme.compact ? 30 : 36   // list row, one line with an icon
        readonly property int rowTwoLines: theme.compact ? 44 : 52
        readonly property int button: mac.d(28, 26)
        readonly property int buttonSmall: mac.d(24, 22)
        readonly property int buttonLarge: mac.d(34, 30)
        readonly property int field: mac.d(28, 26)
        readonly property int popUp: mac.d(24, 22)
        readonly property int segmented: mac.d(24, 22)
        readonly property int toolbarItem: mac.d(28, 26)
        readonly property int iconButton: mac.d(28, 26)
        readonly property int iconButtonSmall: mac.d(24, 22)
        readonly property int keycap: mac.d(20, 18)
        readonly property int tag: mac.d(20, 18)
        readonly property int badge: 16
        readonly property int dot: 8
        readonly property int icon: 16
        readonly property int chatColumn: 680
        readonly property int dashboard: 1040
        readonly property int listPage: 880
        readonly property int settingsForm: 560
        readonly property int pageInset: mac.d(32, 24)  // every kit page starts at the sidebar edge + this
    }

    // ---- radii ----
    readonly property QtObject radius: QtObject {
        readonly property int keycap: 4
        readonly property int row: 6
        readonly property int button: 7
        readonly property int field: 7
        readonly property int code: 8
        readonly property int card: 10
        readonly property int popover: 12
        readonly property int sheet: 14
        readonly property int composer: 14
        readonly property int bubble: 16
    }

    // ---- shadows (y offset, blur, colour); dark mode is deeper. Cards get none. ----
    readonly property QtObject shadow: QtObject {
        readonly property var control: ({ y: 0.5, blur: 1, color: theme.dark ? "transparent" : Qt.rgba(0, 0, 0, 0.10) })
        readonly property var composer: ({ y: 2, blur: theme.dark ? 10 : 8, color: Qt.rgba(0, 0, 0, theme.dark ? 0.35 : 0.06) })
        readonly property var popover: ({ y: 8, blur: 24, color: Qt.rgba(0, 0, 0, theme.dark ? 0.50 : 0.16) })
        readonly property var palette: ({ y: 12, blur: 32, color: Qt.rgba(0, 0, 0, theme.dark ? 0.55 : 0.18) })
        readonly property var modal: ({ y: 20, blur: 48, color: Qt.rgba(0, 0, 0, theme.dark ? 0.60 : 0.22) })
        // the 0.5 hairline around popovers, the palette and sheets
        readonly property color hairline: theme.dark ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(0, 0, 0, 0.12)
    }

    // ---- motion: Reduce Motion turns moves into short cross-fades ----
    readonly property QtObject motion: QtObject {
        readonly property bool reduced: !!theme.reduceMotion
        readonly property int fast: 100              // hover, press
        readonly property int base: 200              // fades, popovers, toasts
        readonly property int slow: reduced ? 150 : 300  // sidebar, inspector, palette
        readonly property int exit: 150
        readonly property int move: reduced ? 0 : 300    // anything that slides or scales
        readonly property int fastEasing: Easing.OutCubic
        readonly property int baseEasing: Easing.OutQuint
        readonly property int exitEasing: Easing.InCubic
    }

    // Tooltips wait a second, as on a Mac.
    readonly property int tooltipDelay: 1000
}
