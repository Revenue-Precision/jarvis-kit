.pragma library
// Shortcut labels for the Mac look. On a Mac they keep the Mac glyphs (⌘K, ⌃⌘S); on Linux
// (JARVIS_CHAT_LOOK=mac) the same keys are Ctrl, Super, Alt and Shift, so they say so:
// "⌘K" → "Ctrl+K", "⌃⌘S" → "Super+Ctrl+S" (Qt's Ctrl is ⌘ on a Mac, its Meta is ⌃).
//     import "mac/Keys.js" as KeyNames  ...  text: KeyNames.label("⌘K")
function onMac() { return Qt.platform.os === "osx" || Qt.platform.os === "macos" }
function label(s) {
    s = String(s || "")
    if (s.length === 0 || onMac()) return s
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
    return ({ "⌃": "Super", "⌘": "Ctrl", "⌥": "Alt", "⇧": "Shift", "↩": "Enter" })[s] || s
}
