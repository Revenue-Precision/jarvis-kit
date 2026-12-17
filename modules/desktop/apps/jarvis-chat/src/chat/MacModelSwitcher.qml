import QtQuick
import QtQuick.Window
import ".."
import "../mac"

// The model and effort the next message runs on, as quiet text in the
// composer's action row ("Default · High ⌄", SPEC 4.2). A menu above it picks
// the model and the effort; each chat remembers its own (Backend).
ChatQuietButton {
    id: root
    objectName: "modelSwitcher"
    // Opens the menu above the button (MacMenu flips it below or scrolls it when the
    // window has no room); the screenshot helper calls it too.
    function openMenu() { menu.popupAt(root, 0, -menu.implicitHeight - 4) }
    function closeMenu() { menu.close() }

    function effortName(level) {
        return level === "" ? qsTr("Default")
             : level === "xhigh" ? qsTr("Extra high")
             : level === "low" ? qsTr("Low")
             : level === "medium" ? qsTr("Medium")
             : level === "high" ? qsTr("High")
             : qsTr("Max")
    }
    readonly property string modelName: {
        for (const m of backend.models)
            if (m.id === backend.model) return m.id === "" ? qsTr("Default") : m.label
        return qsTr("Default")
    }
    readonly property var current: {
        for (const m of backend.models)
            if (m.id === backend.model) return m
        return null
    }
    readonly property bool hasEfforts: !current || (current.efforts || []).length > 0

    text: !hasEfforts || backend.effort === "" ? modelName : qsTr("%1 · %2").arg(modelName).arg(effortName(backend.effort))
    trailingIcon: "chevD"
    down: menu.opened
    toolTip: qsTr("Model and Effort for This Chat")
    onClicked: menu.opened ? menu.close() : openMenu()

    // The models under a heading per kind (Claude, Antigravity, your own models), then
    // Connect Other Models… (Settings › Models), then [Effort] the levels. The rows'
    // values are what they set. The heading says where a model runs, so the rows are
    // just its name. Too tall for the window, the menu flips below or scrolls (MacMenu).
    function groupName(g) {
        return g === "Antigravity" ? qsTr("Antigravity") : g === "Jarvis" ? qsTr("Jarvis")
             : g === "Tools" ? qsTr("Other Tools") : qsTr("Claude")
    }
    readonly property var items: {
        const list = []
        let last = null
        for (const m of backend.models) {
            const g = m.group || "Claude"
            if (g !== last) {
                if (last !== null) list.push({ separator: true })
                list.push({ header: true, text: root.groupName(g) })
                last = g
            }
            list.push({ text: m.id === "" ? qsTr("Default (Claude Code's Setting)")
                                          : m.engine === "agy" ? qsTr("%1 (via Antigravity)").arg(m.label)
                                          : m.engine === "codex" ? qsTr("%1 (via Codex)").arg(m.label)
                                          : m.engine === "gemini" ? qsTr("%1 (via Gemini CLI)").arg(m.label)
                                          : m.engine === "auto" ? qsTr("Auto (Picks a Model per Message)")
                                          : m.engine === "local" && m.available === false
                                            ? qsTr("%1 (Not Answering)").arg(m.label) : m.label,
                        checked: backend.model === m.id, model: m.id })
        }
        list.push({ separator: true })
        list.push({ text: qsTr("Connect Other Models…"), connect: true })
        list.push({ separator: true })
        list.push({ header: true, text: qsTr("Effort") })
        if (!root.hasEfforts) {
            list.push({ text: qsTr("No effort levels for this model"), enabled: false })
        } else {
            for (const e of backend.efforts) {
                const runsAt = backend.effortFor(backend.model, e)
                const exact = e === "" || runsAt === e
                list.push({
                    text: exact ? root.effortName(e)
                                : qsTr("%1 (runs at %2)").arg(root.effortName(e), root.effortName(runsAt).toLowerCase()),
                    checked: backend.effort === e,
                    effort: e
                })
            }
        }
        return list
    }

    MacMenu {
        id: menu
        minimumWidth: 240
        model: root.items
        onTriggered: (index, item) => {
            if (item.connect) {
                const w = root.Window.window
                if (w && w.openSettings) w.openSettings("models")
            } else if (item.model !== undefined) backend.model = item.model
            else if (item.effort !== undefined) backend.effort = item.effort
        }
    }
}
