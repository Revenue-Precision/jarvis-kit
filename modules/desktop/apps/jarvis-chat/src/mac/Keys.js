.pragma library
// Shortcut labels for the Mac look. On a Mac they keep the Mac glyphs (⌘K, ⌃⌘S); on Linux
// (JARVIS_CHAT_LOOK=mac) the same keys are Ctrl, Super, Alt and Shift, so they say so:
// "⌘K" → "Ctrl+K", "⌃⌘S" → "Super+Ctrl+S" (Qt's Ctrl is ⌘ on a Mac, its Meta is ⌃). Windows writes them its own
// way, the same as Mac.keys() in MacTokens.qml: the sidebar is Ctrl+B and the Jarvis keys are Win+Alt.
//     import "mac/Keys.js" as KeyNames  ...  text: KeyNames.label("⌘K")
function onMac() { return Qt.platform.os === "osx" || Qt.platform.os === "macos" }
function onWindows() { return Qt.platform.os === "windows" }
function label(s) {
    s = String(s || "")
    if (s.length === 0 || onMac()) return s
    if (onWindows())
        return s.replace(/⌃⌘S/g, "Ctrl+B").replace(/⌃⌥/g, "Win+Alt+").replace(/⌘/g, "Ctrl+").replace(/⇧/g, "Shift+")
                .replace(/⌥/g, "Alt+").replace(/⌃/g, "Ctrl+").replace(/↩/g, "Enter").replace(/\besc\b/g, "Esc")
    const names = { "⌃": "Super", "⌘": "Ctrl", "⌥": "Alt", "⇧": "Shift" }
    let mods = [], rest = s, i = 0
    while (i < rest.length && names[rest[i]] !== undefined) { mods.push(names[rest[i]]); ++i }
    rest = rest.slice(i)
    if (mods.length === 0) return s
    if (rest === "↩") rest = "Enter"
    return mods.join("+") + "+" + rest
}
// One keycap's glyph ("⌘" → "Ctrl").
function cap(s) {
    if (onMac()) return s
    if (onWindows()) return ({ "⌘": "Ctrl", "⇧": "Shift", "⌥": "Alt", "⌃": "Ctrl", "↩": "Enter", "esc": "Esc" })[s] || s
    return ({ "⌃": "Super", "⌘": "Ctrl", "⌥": "Alt", "⇧": "Shift", "↩": "Enter" })[s] || s
}
