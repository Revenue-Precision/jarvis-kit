import QtQuick
import ".."
import "../mac"

// The model and effort the next message runs on, as quiet text in the
// composer's action row ("Default · High ⌄", SPEC 4.2). A menu above it picks
// the model and the effort; each chat remembers its own (Backend).
ChatQuietButton {
    id: root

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

    text: backend.effort === "" ? modelName : qsTr("%1 · %2").arg(modelName).arg(effortName(backend.effort))
    trailingIcon: "chevD"
    down: menu.opened
    toolTip: qsTr("Model and Effort for This Chat")
    onClicked: menu.opened ? menu.close() : menu.popupAt(root, 0, -menu.implicitHeight - 4)

    // [Model] the models, [Effort] the levels; the rows' values are what they set.
    readonly property var items: {
        const list = [{ text: qsTr("Model"), enabled: false }]
        for (const m of backend.models)
            list.push({ text: m.id === "" ? qsTr("Default (Claude Code's Setting)")
                                          : m.engine === "agy" ? qsTr("%1 (via Antigravity)").arg(m.label)
                                          : m.engine === "codex" ? qsTr("%1 (via Codex)").arg(m.label)
                                          : m.engine === "gemini" ? qsTr("%1 (via Gemini CLI)").arg(m.label)
                                          : m.engine === "auto" ? qsTr("Auto (Picks a Model per Message)")
                                          : m.engine === "local" && m.available === false
                                            ? qsTr("%1 (Not Answering)").arg(m.label) : m.label,
                        checked: backend.model === m.id, model: m.id })
        list.push({ separator: true })
        list.push({ text: qsTr("Effort"), enabled: false })
        for (const e of backend.efforts)
            list.push({ text: root.effortName(e), checked: backend.effort === e, effort: e })
        return list
    }

    MacMenu {
        id: menu
        minimumWidth: 240
        model: root.items
        onTriggered: (index, item) => {
            if (item.model !== undefined) backend.model = item.model
            else if (item.effort !== undefined) backend.effort = item.effort
        }
    }
}
