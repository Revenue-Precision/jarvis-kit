import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "mac"
import "pages"

// What Jarvis is doing now, focus time, and the morning brief (the bar
// panel's hero, Focus row and Brief button). On a Mac: pages/MacToday.qml,
// with Focus, Where Was I? and Look at This Window in the toolbar.
KitPage {
    icon: "sun"
    id: page
    title: qsTr("Today")
    canRefresh: true
    onRefreshRequested: { kit.refresh(); kit.loadBriefs(); if (macLayout) macLoad() }

    // ---- on a Mac ----
    macContent: typeof isMac !== "undefined" && isMac ? macToday : null
    macSubtitle: new Date().toLocaleDateString(Qt.locale(translator.language), "dddd d MMMM")
    // The tiles and cards read the agents, work and night lists too.
    function macLoad() {
        if (kit.hasAgentsView) kit.loadAgentsView()
        if (kit.hasWork) kit.loadWork()
        if (kit.hasNight) kit.loadNight()
        kit.loadAgents()
    }
    Component { id: macToday; MacToday { Component.onCompleted: page.macLoad() } }
    macToolbar: Component {
        Row {
            id: tools
            spacing: 6
            readonly property bool focusOn: (page.s.focus || "") !== ""
            MacToolbarButton {
                visible: !!page.s.speaking
                icon: "stop"
                text: qsTr("Stop Talking")
                onClicked: kit.stopSpeaking()
            }
            MacToolbarButton {
                id: focusButton
                icon: "timer"
                text: qsTr("Focus")
                menu: true
                active: tools.focusOn
                toolTip: tools.focusOn ? page.s.focus : ""
                onClicked: focusMenu.popupBelow(focusButton)
            }
            MacToolbarButton { icon: "retry"; text: qsTr("Where Was I?"); onClicked: kit.whereWasI() }
            MacToolbarButton { icon: "eye"; toolTip: qsTr("Look at This Window"); shortcut: isWindows ? "" : "⌃⌥L"; onClicked: kit.look() }
            MacMenu {
                id: focusMenu
                model: tools.focusOn ? [{ text: qsTr("End Focus") }]
                                     : [{ text: qsTr("Focus for 25 Minutes") }, { text: qsTr("Focus for 60 Minutes") }]
                onTriggered: (index) => {
                    if (tools.focusOn) kit.stopFocus()
                    else kit.startFocus(index === 0 ? 25 : 60)
                }
            }
        }
    }

    readonly property var s: kit.status
    readonly property string statusLine: s.speaking ? qsTr("Speaking")
        : (s.focus || "") !== "" ? s.focus
        : !s.wake && !s.gestures ? qsTr("Camera and mic off")
        : s.wake && s.gestures ? qsTr("Listening and watching")
        : s.wake ? qsTr("Listening for “Hey Jarvis”")
        : qsTr("Watching for gestures")
    // The morning brief, as the panel's Brief button opens (a later day wrap is one up the list).
    property int briefIndex: Math.max(0, kit.briefs.findIndex(b => !b.eod))
    readonly property var brief: kit.briefs.length > 0 ? kit.briefs[Math.min(briefIndex, kit.briefs.length - 1)] : null
    readonly property string briefText: brief ? kit.readFile(brief.path) : ""

    function briefName(b) {
        const day = new Date(b.date + "T12:00:00").toLocaleDateString(Qt.locale(translator.language), "ddd d MMM")
        return b.eod ? qsTr("Day wrap · %1").arg(day) : qsTr("Morning brief · %1").arg(day)
    }

    Component.onCompleted: { kit.refresh(); kit.loadBriefs(); kit.loadTasks() }

    Card {
        RowLayout {
            Layout.fillWidth: true
            spacing: theme.sp(12)
            JarvisMark { size: 32; opacity: !page.s.wake && !page.s.gestures ? 0.6 : 1 }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3
                Text {
                    Layout.fillWidth: true
                    text: page.statusLine
                    color: theme.strong
                    font.pixelSize: theme.textLg
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    text: (page.s.agents || 0) === 0 ? qsTr("No jobs running")
                          : page.s.agents === 1 ? qsTr("1 job running") : qsTr("%1 jobs running").arg(page.s.agents)
                    color: theme.muted
                    font.pixelSize: theme.textSm
                }
            }
            ActionButton {
                visible: !!page.s.speaking
                primary: false
                icon: "stop"
                text: qsTr("Stop talking")
                onClicked: kit.stopSpeaking()
            }
        }
    }

    Flow {
        Layout.fillWidth: true
        spacing: theme.sp(6)
        ActionButton {
            visible: (page.s.focus || "") === ""
            primary: false; icon: "clock"; text: qsTr("Focus 25 min")
            onClicked: kit.startFocus(25)
        }
        ActionButton {
            visible: (page.s.focus || "") === ""
            primary: false; icon: "clock"; text: qsTr("Focus 60 min")
            onClicked: kit.startFocus(60)
        }
        ActionButton {
            visible: (page.s.focus || "") !== ""
            primary: false; icon: "stop"; text: qsTr("End focus")
            onClicked: kit.stopFocus()
        }
        ActionButton { primary: false; icon: "history"; text: qsTr("Where was I?"); onClicked: kit.whereWasI() }
        ActionButton { primary: false; icon: "eye"; text: qsTr("Look at the screen"); onClicked: kit.look() }
    }

    SectionTitle { text: qsTr("Brief") }

    EmptyState {
        visible: kit.briefs.length === 0
        icon: "sun"
        title: qsTr("No briefs yet.")
        body: qsTr("Jarvis writes one each morning.")
    }

    RowLayout {
        Layout.fillWidth: true
        visible: kit.briefs.length > 0
        spacing: theme.sp(6)
        Select {
            Layout.preferredWidth: 300
            font.pixelSize: theme.textMd
            model: kit.briefs.map(b => page.briefName(b))
            currentIndex: page.briefIndex
            onActivated: (index) => page.briefIndex = index
        }
        Item { Layout.fillWidth: true }
        ActionButton {
            visible: !!page.brief && !page.brief.eod && page.brief.date === Qt.formatDate(new Date(), "yyyy-MM-dd")
            primary: false; small: true; icon: "volume"; text: qsTr("Read it to me")
            onClicked: kit.readBriefAloud()
        }
    }

    Card {
        visible: page.briefText.length > 0
        // its "- [ ] #12" task lines are checkboxes that tick the task off (Kit::briefWithTasks)
        ReplyContent {
            Layout.fillWidth: true
            markdown: kit.markTasks(page.briefText, kit.tasks)
            onTaskClicked: (id) => kit.setTaskDone(id, !kit.tasks[String(id)])
        }
    }

    Timer { interval: 3000; running: page.visible; repeat: true; onTriggered: kit.refresh() }
}
