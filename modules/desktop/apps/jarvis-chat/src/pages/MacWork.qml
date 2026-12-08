import QtQuick
import ".."
import "../mac"

// Work on a Mac (SPEC 4.8): pull requests to review and backlog an agent can
// start on, as two-line list rows. Made by WorkView.qml (`page`; its filter
// is page.macFilter: all, review or start).
Item {
    id: work
    implicitHeight: content.implicitHeight

    readonly property bool showReview: page.macFilter === "all" || page.macFilter === "review"
    readonly property bool showStart: page.macFilter === "all" || page.macFilter === "start"
    readonly property bool showApproved: page.macFilter === "all" || page.macFilter === "approved"
    // On All, the last few; the Approved filter shows them all.
    readonly property var approvedShown: page.macFilter === "approved" ? kit.approved : kit.approved.slice(0, 8)
    function timeOf(iso) {
        if (!iso) return ""
        return new Date(iso).toLocaleTimeString(Qt.locale(translator.language), "HH:mm")
    }
    // The backlog in its sections (Website, App), in the order they come.
    readonly property var sections: {
        const out = []
        for (const item of kit.backlog) {
            let s = out.find(function (x) { return x.name === item.section })
            if (!s) { s = { name: item.section, items: [] }; out.push(s) }
            s.items.push(item)
        }
        return out
    }
    function relativeDay(iso) {
        if (!iso) return ""
        void translator.language
        const day = new Date(iso.slice(0, 10) + "T12:00:00")
        const today = new Date(); today.setHours(12, 0, 0, 0)
        const days = Math.round((today - day) / 86400000)
        if (days <= 0) return qsTr("Today")
        if (days === 1) return qsTr("Yesterday")
        if (days < 7) return day.toLocaleDateString(Qt.locale(translator.language), "ddd")
        return day.toLocaleDateString(Qt.locale(translator.language), "d MMM")
    }
    function agentLabel(name) { return name ? qsTr("%1 agent").arg(name) : "" }
    // A narrow page (under 600 pt): the day slot shrinks and the check tag keeps
    // only its symbol, so a title keeps at least 240 pt.
    readonly property bool narrow: width < 600

    Column {
        id: content
        width: parent.width
        spacing: 0

        // ------------------------------------------------------ To review
        ListSection {
            visible: work.showReview
            width: parent.width
            title: qsTr("To review")
            count: kit.prs.length

            Item {
                visible: kit.prs.length === 0
                width: parent.width
                height: 200
                MacEmptyState {
                    anchors.centerIn: parent
                    icon: "work"
                    title: kit.workLoading ? qsTr("Loading…") : qsTr("Nothing to review")
                    text: kit.workLoading ? "" : qsTr("Pull requests your agents open show up here.")
                }
            }
            Repeater {
                id: prs
                model: kit.prs
                delegate: ListRow {
                    id: pr
                    required property var modelData
                    required property int index
                    width: parent.width
                    first: index === 0
                    previousHovered: index > 0 && prs.itemAt(index - 1) !== null && prs.itemAt(index - 1).hovered
                    clickable: true
                    onClicked: backend.openUrl(modelData.url)
                    title: modelData.title
                    meta: [modelData.repo + " #" + modelData.number, modelData.branch, work.agentLabel(modelData.agent)]
                          .filter(function (x) { return !!x }).join(" · ")
                    readonly property color checkColor: modelData.checks === "failing" ? theme.danger
                                                      : modelData.checks === "passing" ? theme.success : theme.text2
                    lead: [ IconGlyph { anchors.centerIn: parent; name: "work"; size: 16; color: pr.checkColor } ]
                    readonly property string checkWords: modelData.checks === "failing" ? qsTr("Checks failing")
                                                       : modelData.checks === "passing" ? qsTr("Checks passing") : qsTr("Checks running")
                    readonly property string checkKind: modelData.checks === "failing" ? "bad" : modelData.checks === "passing" ? "ok" : "neutral"
                    readonly property string checkIcon: modelData.checks === "failing" ? "x" : modelData.checks === "passing" ? "check" : ""
                    Accessible.role: Accessible.Button
                    Accessible.name: [modelData.title, meta, checkWords, work.relativeDay(modelData.created)].filter(function (x) { return !!x }).join(", ")
                    Accessible.description: qsTr("Open on GitHub")
                    Accessible.onPressAction: backend.openUrl(modelData.url)
                    trailing: [
                        MacTag {
                            visible: !work.narrow
                            anchors.verticalCenter: parent.verticalCenter
                            kind: pr.checkKind
                            icon: pr.checkIcon
                            busy: pr.checkIcon.length === 0
                            text: pr.checkWords
                        },
                        // Narrow: the tag's symbol only (its words in the tooltip and for VoiceOver).
                        Rectangle {
                            id: checkMark
                            visible: work.narrow
                            anchors.verticalCenter: parent.verticalCenter
                            width: Mac.size.tag
                            height: Mac.size.tag
                            radius: height / 2
                            color: pr.checkKind === "ok" ? theme.successBg : pr.checkKind === "bad" ? theme.dangerBg : theme.neutralBg
                            readonly property color ink: pr.checkKind === "ok" ? theme.successText : pr.checkKind === "bad" ? theme.dangerText : theme.text2
                            Accessible.role: Accessible.StaticText
                            Accessible.name: pr.checkWords
                            MacSpinner { visible: pr.checkIcon.length === 0; anchors.centerIn: parent; size: 10; color: checkMark.ink }
                            IconGlyph {
                                visible: pr.checkIcon.length > 0
                                anchors.centerIn: parent
                                name: pr.checkIcon
                                size: 12
                                lineWidth: 2.2
                                color: checkMark.ink
                            }
                            HoverHandler { id: tagHover }
                            MacToolTip { visible: tagHover.hovered; text: pr.checkWords }
                        },
                        // A fixed slot: the day, or Open on GitHub under the pointer (nothing else moves).
                        Item {
                            width: work.narrow ? 72 : 128
                            height: 28
                            anchors.verticalCenter: parent.verticalCenter
                            MacText {
                                visible: !pr.hovered
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                secondary: true
                                text: work.relativeDay(pr.modelData.created)
                            }
                            MacButton {
                                visible: pr.hovered && !work.narrow
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                text: qsTr("Open on GitHub")
                                icon: "external"
                                onClicked: backend.openUrl(pr.modelData.url)
                            }
                            MacIconButton {
                                visible: pr.hovered && work.narrow
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                icon: "external"
                                toolTip: qsTr("Open on GitHub")
                                onClicked: backend.openUrl(pr.modelData.url)
                            }
                        }
                    ]
                }
            }
        }

        Item { visible: work.showReview && work.showStart; width: 1; height: 32 }

        // ------------------------------------------------------ Ready to start
        ListSection {
            visible: work.showStart
            width: parent.width
            title: qsTr("Ready to start")
            count: kit.backlog.length
            hint: kit.backlog.length > 0 ? qsTr("Starting one runs in the background and ends in a pull request.") : ""

            Item {
                visible: kit.backlog.length === 0
                width: parent.width
                height: 200
                MacEmptyState {
                    anchors.centerIn: parent
                    icon: "list"
                    title: kit.workLoading ? qsTr("Loading…") : qsTr("Nothing to start")
                    text: kit.workLoading ? "" : qsTr("Backlog an agent can start on shows up here.")
                }
            }
            Repeater {
                model: work.sections
                delegate: Column {
                    id: sec
                    required property var modelData
                    width: parent.width
                    MacText {
                        height: 32
                        verticalAlignment: Text.AlignBottom
                        bottomPadding: 6
                        role: "sectionLabel"
                        text: sec.modelData.name
                    }
                    Repeater {
                        id: rows
                        model: sec.modelData.items
                        delegate: ListRow {
                            id: item
                            required property var modelData
                            required property int index
                            readonly property bool started: kit.started.indexOf(modelData.id) >= 0
                            width: sec.width
                            first: index === 0
                            previousHovered: index > 0 && rows.itemAt(index - 1) !== null && rows.itemAt(index - 1).hovered
                            title: modelData.title
                            meta: [String(modelData.owner || "").replace(/\s*→\s*/g, ", "), work.agentLabel(modelData.agent)]
                                  .filter(function (x) { return !!x }).join(" · ")
                            Accessible.role: Accessible.ListItem
                            Accessible.name: [modelData.title, meta, started ? qsTr("Started") : ""].filter(function (x) { return !!x }).join(", ")
                            // Not started yet: a grey ring (not a checkbox: ticking means nothing here).
                            lead: [ Rectangle {
                                anchors.centerIn: parent
                                width: 8; height: 8; radius: 4
                                color: "transparent"
                                border.width: 1.5
                                border.color: theme.idle
                            } ]
                            trailing: [
                                MacButton {
                                    visible: !item.started
                                    anchors.verticalCenter: parent.verticalCenter
                                    icon: "play"
                                    text: qsTr("Start")
                                    toolTip: qsTr("Hand this to the %1 agent (runs in the background, opens a PR)").arg(item.modelData.agent)
                                    onClicked: kit.startBacklogItem(item.modelData.id)
                                },
                                MacTag {
                                    visible: item.started
                                    anchors.verticalCenter: parent.verticalCenter
                                    kind: "accent"
                                    busy: true
                                    text: qsTr("Started")
                                }
                            ]
                        }
                    }
                }
            }
        }

        Item { visible: work.showApproved && (work.showReview || work.showStart); width: 1; height: 32 }

        // ------------------------------------------------------ Approved
        ListSection {
            visible: work.showApproved
            width: parent.width
            title: qsTr("Approved")
            count: kit.approved.length
            hint: page.macFilter !== "approved" && kit.approved.length > work.approvedShown.length
                  ? qsTr("The newest %1. Approved shows them all.").arg(work.approvedShown.length) : ""

            Item {
                visible: kit.approved.length === 0
                width: parent.width
                height: 200
                MacEmptyState {
                    anchors.centerIn: parent
                    icon: "check"
                    title: qsTr("Nothing approved yet")
                    text: qsTr("What you approve in Needs you, and pull requests merged for you, show up here.")
                }
            }
            Repeater {
                id: approvedRows
                model: work.approvedShown
                delegate: ListRow {
                    id: done
                    required property var modelData
                    required property int index
                    width: parent.width
                    first: index === 0
                    previousHovered: index > 0 && approvedRows.itemAt(index - 1) !== null && approvedRows.itemAt(index - 1).hovered
                    clickable: !!modelData.url
                    onClicked: if (modelData.url) backend.openUrl(modelData.url)
                    title: modelData.title
                    meta: modelData.kind === "merged" ? qsTr("Pull request merged") : qsTr("You approved")
                    lead: [ IconGlyph { anchors.centerIn: parent; name: "check"; size: 16; color: theme.success } ]
                    Accessible.role: clickable ? Accessible.Button : Accessible.ListItem
                    Accessible.name: [modelData.title, meta, work.relativeDay(modelData.ts), work.timeOf(modelData.ts)].filter(function (x) { return !!x }).join(", ")
                    trailing: [
                        MacText {
                            anchors.verticalCenter: parent.verticalCenter
                            secondary: true
                            text: [work.relativeDay(done.modelData.ts), work.timeOf(done.modelData.ts)].filter(function (x) { return !!x }).join(" ")
                        }
                    ]
                }
            }
        }
    }
}
