import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "mac"
import "pages"

// The bar panel's Work view: Jarvis's open PRs to review, and backlog items
// an agent can start on with one click (jarvis-backlog). On a Mac:
// pages/MacWork.qml, with All | To Review | Ready to Start in the toolbar.
KitPage {
    icon: "git"
    id: page
    title: qsTr("Work")
    subtitle: qsTr("Pull requests Jarvis's agents opened for you to review, and backlog items an agent can start on. Starting one runs in the background and ends in a pull request.")
    canRefresh: true
    loading: kit.workLoading
    onRefreshRequested: kit.loadWork()
    Component.onCompleted: kit.loadWork()

    // ---- on a Mac ----
    macContent: typeof isMac !== "undefined" && isMac ? macWork : null
    macDashboard: false
    macWidth: 880
    macSubtitle: qsTr("Pull requests your agents opened, backlog an agent can start on, and what you approved.")
    property string macFilter: "all"
    Component { id: macWork; MacWork {} }
    macToolbar: Component {
        MacSegmentedControl {
            model: [qsTr("All"), qsTr("To Review"), qsTr("Ready to Start"), qsTr("Approved")]
            currentIndex: ["all", "review", "start", "approved"].indexOf(page.macFilter)
            onActivated: (index) => page.macFilter = ["all", "review", "start", "approved"][index]
        }
    }

    SectionTitle { text: qsTr("To review (%1)").arg(kit.prs.length) }
    EmptyState {
        visible: kit.prs.length === 0
        loading: kit.workLoading
        icon: "check"
        title: qsTr("Nothing waiting.")
        body: qsTr("Pull requests from agents land here for your review.")
    }
    Repeater {
        model: kit.prs
        delegate: Card {
            id: pr
            required property var modelData
            clickable: true
            onClicked: backend.openUrl(modelData.url)
            RowLayout {
                Layout.fillWidth: true
                spacing: theme.sp(8)
                IconGlyph {
                    Layout.alignment: Qt.AlignTop
                    name: pr.modelData.checks === "failing" ? "alert" : pr.modelData.checks === "passing" ? "check" : "clock"
                    color: pr.modelData.checks === "failing" ? theme.danger : pr.modelData.checks === "passing" ? theme.good : theme.subtle
                    size: 16
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3
                    Text {
                        Layout.fillWidth: true
                        text: (pr.modelData.agent || pr.modelData.repo) + " #" + pr.modelData.number + "  " + pr.modelData.title
                        color: theme.strong
                        font.pixelSize: theme.textMd
                        wrapMode: Text.Wrap
                    }
                    Text {
                        Layout.fillWidth: true
                        text: qsTr("Checks: %1 · opened %2 · %3").arg(pr.modelData.checks).arg(pr.modelData.created).arg(pr.modelData.branch)
                        color: theme.muted
                        font.pixelSize: theme.textXs
                        elide: Text.ElideRight
                    }
                }
                IconGlyph { name: "external"; size: 14; color: theme.muted }
            }
        }
    }

    SectionTitle { text: qsTr("Backlog: start with one click") }
    EmptyState {
        visible: kit.backlog.length === 0
        loading: kit.workLoading
        skeletonRows: 3
        icon: "git"
        title: qsTr("Nothing an agent can start on right now.")
        body: qsTr("Items marked for Jarvis in BACKLOG.md show up here.")
    }
    Repeater {
        model: kit.backlog
        delegate: Card {
            id: item
            required property var modelData
            readonly property bool started: kit.started.indexOf(modelData.id) >= 0
            RowLayout {
                Layout.fillWidth: true
                spacing: theme.sp(8)
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3
                    Text {
                        Layout.fillWidth: true
                        text: item.modelData.title
                        color: theme.strong
                        font.pixelSize: theme.textMd
                        wrapMode: Text.Wrap
                    }
                    Text {
                        Layout.fillWidth: true
                        text: item.modelData.section + " · " + item.modelData.owner
                        color: theme.muted
                        font.pixelSize: theme.textXs
                        elide: Text.ElideRight
                    }
                }
                ActionButton {
                    primary: false
                    small: true
                    enabled: !item.started
                    icon: item.started ? "check" : "play"
                    text: item.started ? qsTr("Started") : qsTr("Start")
                    onClicked: kit.startBacklogItem(item.modelData.id)
                    ToolTip.visible: startHover.hovered
                    ToolTip.delay: 500
                    ToolTip.text: qsTr("Hand this to the %1 agent (runs in the background, opens a PR)").arg(item.modelData.agent)
                    HoverHandler { id: startHover }
                }
            }
        }
    }

    Timer { interval: 30000; running: page.visible; repeat: true; onTriggered: kit.loadWork() }
}
