import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Jarvis control panel in the bar. All state comes from `jarvis-ctl status` (JSON);
// every switch runs `jarvis-ctl ...` with a fixed argument list (no shell strings).
Panel {
  id: root
  moduleName: "jarviskit.panel"
  ipcTarget: "jarviskit.jarvis"

  readonly property string home: Quickshell.env("HOME")
  readonly property string ctl: home + "/.local/bin/jarvis-ctl"
  property var s: ({ voice: true, wake: false, gestures: false, saver: false, saverHolding: false, onBattery: false,
                     theme: false, motion: "auto", nudges: true, speaking: false, focus: "", agents: 0, antigravity: false })

  readonly property bool privacy: !s.wake && !s.gestures
  readonly property string statusLine: s.speaking ? "Speaking"
                                     : s.focus !== "" ? s.focus
                                     : privacy ? "Camera and mic off"
                                     : s.wake && s.gestures ? "Listening and watching"
                                     : s.wake ? "Listening for “Hey Jarvis”"
                                     : "Watching for gestures"

  // view: "controls", "stats" (graph button), "work" or "help" (? button); typed questions go through jarvis-ask
  property string view: "controls"
  property string period: "today"
  property var st: ({})
  property bool askBusy: false
  property string asked: ""
  property string answer: ""
  property var ins: ({})
  // Work view: open Jarvis PRs to review + backlog items startable with one click (jarvis-backlog)
  property var prs: []
  property var backlog: []
  property string startedId: ""
  function loadWork() {
    if (!prsProc.running) prsProc.running = true
    if (!backlogProc.running) backlogProc.running = true
  }
  // Agent sessions for the Sessions row: [{name, label, tip}] from agents.json ("short" is the button label)
  property var agents: []
  Process {
    id: agentsProc
    command: ["jq", "-c", "[to_entries[] | select(.key != \"jarvis\") | {name: .key, label: (.value.short // .value.title // .key), tip: ((.value.title // .key) + \" session\")}]", root.home + "/.config/jarvis/agents.json"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: { try { root.agents = JSON.parse(text) } catch (e) { root.agents = [] } } }
  }
  Process {
    id: prsProc
    command: [root.home + "/.local/bin/jarvis-backlog", "prs", "--json"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: { try { root.prs = JSON.parse(text) } catch (e) {} } }
  }
  Process {
    id: backlogProc
    command: [root.home + "/.local/bin/jarvis-backlog", "list", "--json", "--sync"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: { try { root.backlog = JSON.parse(text).filter(function (i) { return i.startable }) } catch (e) {} } }
  }
  function startItem(id) {
    root.startedId = id
    Quickshell.execDetached([root.home + "/.local/bin/jarvis-backlog", "start", id])
    settle.restart()
  }
  function openUrl(u) { Quickshell.execDetached(["omarchy-launch-browser", u]); root.close() }
  function loadStats() {
    statsProc.command = [root.home + "/.local/bin/jarvis-stats", "--json", root.period]; if (!statsProc.running) statsProc.running = true
    insProc.command = [root.home + "/.local/bin/jarvis-insights", "--json", root.period === "today" ? "today" : root.period]; if (!insProc.running) insProc.running = true
  }
  Process {
    id: insProc
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: { try { root.ins = JSON.parse(text) } catch (e) {} } }
  }
  Process {
    id: tipsProc
    command: [root.home + "/.local/bin/jarvis-insights", "--json", "--refresh", "all"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: { try { root.ins = JSON.parse(text) } catch (e) {} } }
  }
  function ask(t) {
    t = (t || "").trim(); if (t === "" || askBusy) return
    asked = t; answer = ""; askBusy = true
    askProc.command = [root.home + "/.local/bin/jarvis-ask", t]; askProc.running = true
  }
  function money(x) { x = x || 0; return "$" + (x > 0 && x < 1 ? x.toFixed(3) : x.toFixed(2)) }
  function kfmt(n) { n = n || 0; return n >= 1e6 ? (n / 1e6).toFixed(1) + "M" : n >= 1e3 ? Math.round(n / 1e3) + "k" : String(n) }
  Process {
    id: statsProc
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: { try { root.st = JSON.parse(text) } catch (e) {} } }
  }
  Process {
    id: askProc
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: { root.answer = text.trim() || "Done."; root.askBusy = false; root.refresh() } }
    onExited: root.askBusy = false
  }
  onViewChanged: { if (view === "stats") loadStats(); if (view === "work") loadWork() }
  // omarchy-shell jarviskit.jarvis-stats open  → panel straight on the stats view
  ShellIpc {
    target: "jarviskit.jarvis-stats"
    function open(): void { root.view = "stats"; root.loadStats(); root.open() }
    function work(): void { root.view = "work"; root.loadWork(); root.open() }
    function help(): void { root.view = "help"; root.open() }
  }
  onPeriodChanged: loadStats()

  function refresh() { if (!statusProc.running) statusProc.running = true }
  function run(args, patch) {
    if (patch) s = Object.assign({}, s, patch)          // flip the switch now, confirm on refresh
    Quickshell.execDetached([root.ctl].concat(args))
    settle.restart()
  }
  function runBin(name, args) { Quickshell.execDetached([root.home + "/.local/bin/" + name].concat(args || [])); settle.restart() }
  function flip(key) { var v = !s[key]; var p = {}; p[key] = v; run(["set", key, v ? "on" : "off"], p) }

  Process {
    id: statusProc
    command: [root.ctl, "status"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: { try { var o = JSON.parse(text); if (o && typeof o === "object") root.s = o } catch (e) {} }
    }
  }
  Timer { id: settle; interval: 900; onTriggered: root.refresh() }
  Timer { interval: root.opened ? 2000 : 15000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.refresh() }
  // Agents at work and the nearest finish, measured from past jobs of the same kind (jarvis-progress bar):
  // {count, nearestMin, nearest, text}. Without jarvis-progress (an older kit) it stays empty.
  property var prog: ({ count: 0, text: "" })
  Process {
    id: progProc
    command: [root.home + "/.local/bin/jarvis-progress", "bar", "--json"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: { try { var o = JSON.parse(text); if (o && typeof o === "object") root.prog = o } catch (e) {} } }
  }
  Timer { interval: root.opened ? 10000 : 30000; running: true; repeat: true; triggeredOnStart: true; onTriggered: if (!progProc.running) progProc.running = true }
  readonly property string jobsLine: root.prog.count > 0
      ? root.prog.count + (root.prog.count === 1 ? " agent running" : " agents running")
        + (root.prog.nearestMin !== null && root.prog.nearestMin !== undefined ? " · next done ~" + (root.prog.nearestMin < 1 ? "<1" : Math.round(root.prog.nearestMin)) + " min" : "")
      : root.s.agents > 0 ? root.s.agents + (root.s.agents === 1 ? " job running" : " jobs running") : ""
  onOpenedChanged: if (opened) { refresh(); if (!agentsProc.running) agentsProc.running = true; if (view === "work") loadWork(); if (view === "stats") loadStats() }
  Timer { interval: 30000; running: root.opened && root.view === "work"; repeat: true; onTriggered: root.loadWork() }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰚩"
    opacity: root.privacy && !root.s.speaking ? 0.45 : 1
    tooltipText: "Jarvis: " + root.statusLine + (root.jobsLine !== "" ? "\n" + root.jobsLine : "")
    onPressed: function(b) {
      if (b === Qt.RightButton) root.runBin("jarvis-privacy")   // right-click: camera + mic on/off
      else root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(400))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight, Style.space(860))

    content: PanelKeyCatcher {
      anchors.fill: parent
      implicitHeight: column.implicitHeight
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      // Scrolls when the panel is shorter than its content (the card is capped at the screen height).
      Flickable {
        id: panelFlick
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height
        ScrollBar.vertical: ScrollBar { id: scrollBar; policy: ScrollBar.AsNeeded }

      Column {
        id: column
        width: panelFlick.width - (panelFlick.interactive ? scrollBar.width + Style.space(6) : 0)
        spacing: Style.space(12)

        // ---------- hero ----------
        Item {
          width: parent.width
          implicitHeight: Math.max(heroIcon.implicitHeight, heroLabels.implicitHeight)
          Plain {
            id: heroIcon
            text: "󰚩"
            font.pixelSize: Style.font.display
            anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
            opacity: root.privacy ? 0.5 : 1
          }
          Column {
            id: heroLabels
            anchors.left: heroIcon.right; anchors.leftMargin: Style.space(14)
            anchors.right: stopBtn.visible ? stopBtn.left : helpBtn.left; anchors.rightMargin: Style.space(8)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(2)
            Plain { text: "Jarvis"; font.pixelSize: Style.font.title; font.bold: true }
            Plain {
              text: root.statusLine.toUpperCase()
              color: Qt.darker(root.bar.foreground, 1.4)
              font.pixelSize: Style.font.caption; font.bold: true; font.letterSpacing: 1.2
              elide: Text.ElideRight; width: parent.width
            }
            // Agents at work and the nearest finish (jarvis-progress), on a line of its own so it isn't cut short.
            Plain {
              visible: root.jobsLine !== ""
              text: root.jobsLine
              color: root.bar.foreground
              opacity: 0.8
              font.pixelSize: Style.font.caption
              elide: Text.ElideRight; width: parent.width
            }
          }
          Button {
            id: stopBtn
            visible: root.s.speaking
            anchors.right: helpBtn.left; anchors.rightMargin: Style.space(6); anchors.verticalCenter: parent.verticalCenter
            iconText: "󰓛"; text: "Stop"
            bordered: true; foreground: root.bar.foreground; fontFamily: root.bar.fontFamily; fontSize: Style.font.bodySmall
            onClicked: root.runBin("jarvis-dismiss")
          }
          Button {
            id: helpBtn
            anchors.right: workBtn.left; anchors.rightMargin: Style.space(6); anchors.verticalCenter: parent.verticalCenter
            iconText: root.view === "help" ? "󰒓" : "󰋗"
            tooltipText: root.view === "help" ? "Back to controls" : "How to talk to Jarvis"
            bordered: true; selected: root.view === "help"
            foreground: root.bar.foreground; fontFamily: root.bar.fontFamily; fontSize: Style.font.bodySmall
            onClicked: root.view = root.view === "help" ? "controls" : "help"
          }
          Button {
            id: workBtn
            anchors.right: statsBtn.left; anchors.rightMargin: Style.space(6); anchors.verticalCenter: parent.verticalCenter
            iconText: root.view === "work" ? "󰒓" : "󰊢"
            tooltipText: root.view === "work" ? "Back to controls" : "Work: PRs to review, backlog"
            bordered: true; selected: root.view === "work"
            foreground: root.bar.foreground; fontFamily: root.bar.fontFamily; fontSize: Style.font.bodySmall
            onClicked: root.view = root.view === "work" ? "controls" : "work"
          }
          Button {
            id: statsBtn
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            iconText: root.view === "stats" ? "󰒓" : "󰄨"
            tooltipText: root.view === "stats" ? "Back to controls" : "Usage stats"
            bordered: true; selected: root.view === "stats"
            foreground: root.bar.foreground; fontFamily: root.bar.fontFamily; fontSize: Style.font.bodySmall
            onClicked: root.view = root.view === "stats" ? "controls" : "stats"
          }
        }

        // ---------- type to Jarvis ----------
        TextField {
          id: askField
          width: parent.width
          placeholderText: root.askBusy ? "Thinking…" : "Quick command: open Spotify, volume up…"
          enabled: !root.askBusy
          foreground: root.bar.foreground
          font.family: root.bar.fontFamily
          onAccepted: { root.ask(text); text = "" }
        }
        Plain {
          visible: root.asked === ""
          width: parent.width; wrapMode: Text.Wrap; opacity: 0.6
          text: "For real work, use the Jarvis terminal (Chat). Each line here starts fresh."
          font.pixelSize: Style.font.caption
        }
        Plain {
          visible: root.asked !== ""
          width: parent.width; wrapMode: Text.Wrap
          text: root.askBusy ? "“" + root.asked + "”  …" : root.answer
          opacity: root.askBusy ? 0.55 : 1
          font.pixelSize: Style.font.bodySmall
        }

        // ---------- stats ----------
        Column {
          id: statsCol
          visible: root.view === "stats"
          width: parent.width
          spacing: Style.space(10)
          PanelSeparator { foreground: root.bar.foreground }
          ButtonGroup {
            width: parent.width
            options: [{ value: "today", label: "Today" }, { value: "week", label: "7 days" }, { value: "all", label: "All time" }]
            value: root.period
            foreground: root.bar.foreground; fontFamily: root.bar.fontFamily; fontSize: Style.font.bodySmall
            focusable: false
            onChanged: function(v) { root.period = v }
          }
          Row {
            width: parent.width
            spacing: Style.space(8)
            readonly property real cell: (width - spacing * 2) / 3
            Tile { width: parent.cell; big: String(root.st.asks || 0); small: "asks" }
            Tile { width: parent.cell; big: root.kfmt(root.st.tokens); small: "tokens" }
            Tile { width: parent.cell; big: root.money(root.st.cost); small: "API-equivalent" }
          }
          Plain {
            width: parent.width; wrapMode: Text.Wrap; opacity: 0.7; font.pixelSize: Style.font.caption
            text: {
              var v = root.st.byVia || {}; var parts = []
              if (v.wake) parts.push(v.wake + " wake word"); if (v.key) parts.push(v.key + " push-to-talk")
              if (v.typed) parts.push(v.typed + " typed"); if (v.voice) parts.push(v.voice + " voice (before tracking)")
              return (parts.length ? parts.join(" · ") + "  ·  " : "") + (root.st.instant || 0) + " instant (no Claude)"
                + (root.st.costPartial ? "\nCost is only recorded from tonight; older calls show tokens only." : "")
                + "\nOn your subscription nothing is billed per call; it counts toward your usage limits."
            }
          }
          PanelSectionHeader { text: "Jarvis did"; foreground: root.bar.foreground; fontFamily: root.bar.fontFamily }
          Plain {
            width: parent.width; wrapMode: Text.Wrap; font.pixelSize: Style.font.bodySmall
            text: {
              var d = [], t = root.st
              if (t.repliesSent) d.push(t.repliesSent + " Discord replies sent")
              if (t.dmAlerts) d.push(t.dmAlerts + " DM alerts")
              if (t.gestures) d.push(t.gestures + " gestures")
              if (t.focusSessions) d.push(t.focusSessions + " focus sessions (" + t.focusMinutes + " min)")
              if (t.crashFixes) d.push(t.crashFixes + " crashes fixed")
              if (t.usbFixes) d.push(t.usbFixes + " USB revivals")
              return d.length ? d.join("\n") : "Nothing tracked yet for this period."
            }
          }
          // ---------- insights ----------
          PanelSectionHeader { text: "Used for"; foreground: root.bar.foreground; fontFamily: root.bar.fontFamily }
          Repeater {
            model: (root.ins.intents || []).slice(0, 6)
            Item {
              required property var modelData
              width: parent ? parent.width : 0
              implicitHeight: Style.space(20)
              readonly property real frac: modelData.count / Math.max(1, root.ins.asks || 1)
              Plain { id: iName; text: modelData.name; font.pixelSize: Style.font.bodySmall; width: parent.width * 0.38; elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter }
              Rectangle {
                anchors.left: iName.right; anchors.verticalCenter: parent.verticalCenter
                width: (parent.width * 0.5) * parent.frac; height: Style.space(6); radius: height / 2
                color: modelData.name === "Unclear" ? Qt.rgba(1, 0.42, 0.42, 0.8) : Commons.Color.accent
              }
              Plain { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: String(modelData.count); font.pixelSize: Style.font.bodySmall; opacity: 0.7 }
            }
          }
          Plain {
            width: parent.width; wrapMode: Text.Wrap; font.pixelSize: Style.font.caption; opacity: 0.75
            text: {
              var i = root.ins, out = []
              if ((i.topAsks || []).length) out.push("Most asked: " + i.topAsks.slice(0, 3).map(function (a) { return "“" + a.text + "”" + (a.count > 1 ? " ×" + a.count : "") }).join(", "))
              if ((i.busiest || []).length) out.push("Busiest: " + i.busiest.join(", "))
              if (i.misfires) out.push(i.misfires + " misheard or noise (Unclear)")
              if ((i.couldBeInstant || []).length) out.push("Could be instant: " + i.couldBeInstant.map(function (c) { return c.what + " ×" + c.count }).join(", "))
              if ((i.unused || []).length) out.push("Never used: " + i.unused.join(", "))
              return out.join("\n")
            }
          }
          Item {
            width: parent.width; implicitHeight: tipsHead.implicitHeight
            PanelSectionHeader { id: tipsHead; text: "Tips"; foreground: root.bar.foreground; fontFamily: root.bar.fontFamily }
            Button {
              anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
              iconText: "󰑐"; text: tipsProc.running ? "…" : "New tips"
              tooltipText: "Ask Claude for fresh tips (about $0.001)"
              foreground: root.bar.foreground; fontFamily: root.bar.fontFamily; fontSize: Style.font.caption
              onClicked: if (!tipsProc.running) tipsProc.running = true
            }
          }
          Repeater {
            model: root.ins.tips || []
            Plain { required property var modelData; width: parent ? parent.width : 0; wrapMode: Text.Wrap; font.pixelSize: Style.font.bodySmall; text: "•  " + modelData }
          }

          PanelSectionHeader { text: "By feature"; foreground: root.bar.foreground; fontFamily: root.bar.fontFamily }
          Repeater {
            model: root.st.features || []
            Item {
              required property var modelData
              width: parent ? parent.width : 0
              implicitHeight: fName.implicitHeight
              Plain { id: fName; text: modelData.name; font.pixelSize: Style.font.bodySmall; width: parent.width * 0.5; elide: Text.ElideRight }
              Plain {
                anchors.right: parent.right
                text: modelData.calls + " · " + root.kfmt(modelData.tokens) + " · " + root.money(modelData.cost)
                font.pixelSize: Style.font.bodySmall; opacity: 0.7
              }
            }
          }
        }


        // ---------- help: how to talk to Jarvis ----------
          Column {
            id: helpCol
            visible: root.view === "help"
            width: parent.width
            spacing: Style.space(8)
            PanelSeparator { foreground: root.bar.foreground }
            Plain {
              width: parent.width; wrapMode: Text.Wrap; font.pixelSize: Style.font.caption; opacity: 0.75
              text: "Hold SUPER+ALT+V and talk, say “Hey Jarvis”, or type above. Talk normally; no exact wording needed. “Mute” / “talk to me” toggle the voice. These are quick one-shot commands: anything that needs back-and-forth goes to the Jarvis terminal (Chat)."
            }
            Repeater {
              model: root.helpTips
              Column {
                required property var modelData
                width: parent ? parent.width : 0
                spacing: Style.space(2)
                Plain { text: modelData.title; font.pixelSize: Style.font.bodySmall; font.bold: true }
                Plain { visible: !!modelData.note; width: parent.width; wrapMode: Text.Wrap; text: modelData.note || ""; font.pixelSize: Style.font.caption; opacity: 0.6 }
                Plain { width: parent.width; wrapMode: Text.Wrap; text: modelData.say.map(function (x) { return "“" + x + "”" }).join("\n"); font.pixelSize: Style.font.bodySmall; opacity: 0.9 }
              }
            }
          }

        // ---------- work: PRs + backlog ----------
          Column {
            id: workCol
            visible: root.view === "work"
            width: parent.width
            spacing: Style.space(8)
            PanelSeparator { foreground: root.bar.foreground }
            PanelSectionHeader { text: "To review (" + root.prs.length + ")"; foreground: root.bar.foreground; fontFamily: root.bar.fontFamily }
            Plain { visible: root.prs.length === 0; text: prsProc.running ? "Loading…" : "Nothing waiting."; opacity: 0.6; font.pixelSize: Style.font.bodySmall }
            Repeater {
              model: root.prs
              Button {
                required property var modelData
                width: parent ? parent.width : 0
                leftAlign: true; bordered: true
                iconText: modelData.checks === "failing" ? "󰅙" : modelData.checks === "passing" ? "󰄬" : "󰔟"
                text: (modelData.agent || modelData.repo) + " #" + modelData.number + "  " + modelData.title
                tooltipText: modelData.checks + " · opened " + modelData.created + " · " + modelData.branch
                foreground: root.bar.foreground; fontFamily: root.bar.fontFamily; fontSize: Style.font.bodySmall
                onClicked: root.openUrl(modelData.url)
              }
            }
            PanelSeparator { foreground: root.bar.foreground }
            PanelSectionHeader { text: "Backlog: start with one click"; foreground: root.bar.foreground; fontFamily: root.bar.fontFamily }
            Repeater {
              model: root.backlog
              Item {
                required property var modelData
                width: parent ? parent.width : 0
                implicitHeight: Math.max(bText.implicitHeight, goBtn.implicitHeight)
                Column {
                  id: bText
                  anchors.left: parent.left; anchors.right: goBtn.left; anchors.rightMargin: Style.space(8)
                  anchors.verticalCenter: parent.verticalCenter
                  Plain { text: modelData.title; width: parent.width; wrapMode: Text.Wrap; font.pixelSize: Style.font.bodySmall }
                  Plain { text: modelData.section + " · " + modelData.owner; opacity: 0.55; font.pixelSize: Style.font.caption; width: parent.width; elide: Text.ElideRight }
                }
                Button {
                  id: goBtn
                  anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                  iconText: root.startedId === modelData.id ? "󰄬" : "󰐊"
                  text: root.startedId === modelData.id ? "Started" : "Start"
                  tooltipText: "Hand this to the " + modelData.agent + " agent (runs in the background, opens a PR)"
                  bordered: true
                  foreground: root.bar.foreground; fontFamily: root.bar.fontFamily; fontSize: Style.font.caption
                  onClicked: root.startItem(modelData.id)
                }
              }
            }
          }

        // ---------- controls ----------
        Column {
          width: parent.width
          spacing: Style.space(12)
          visible: root.view === "controls"

        // ---------- listening ----------
        PanelSeparator { foreground: root.bar.foreground }
        PanelSectionHeader { text: "Listening"; foreground: root.bar.foreground; fontFamily: root.bar.fontFamily }
        Sw { label: "Voice replies"; description: "Jarvis talks back (SUPER+. stops it; SUPER+SHIFT+H mutes)"; checked: root.s.voice; onClicked: root.flip("voice") }
        Sw { label: "Wake word"; description: "Listen for “Hey Jarvis” on the mic"; checked: root.s.wake; onClicked: root.flip("wake") }
        Sw {
          label: "Hand gestures"
          description: root.s.saverHolding ? "Paused by battery saver until you plug in" : "Camera watches for swipes, palm, thumbs"
          checked: root.s.gestures; onClicked: root.flip("gestures")
        }
        Sw {
          label: "Battery saver"
          description: "Pause gestures while unplugged" + (root.s.onBattery ? " (on battery now)" : "")
          checked: root.s.saver; onClicked: root.flip("saver")
        }

        // ---------- look ----------
        PanelSeparator { foreground: root.bar.foreground }
        PanelSectionHeader { text: "HUD"; foreground: root.bar.foreground; fontFamily: root.bar.fontFamily }
        Sw { label: "Theme mode"; description: "Jarvis behind see-through windows"; checked: root.s.theme; onClicked: root.flip("theme") }
        Column {
          width: parent.width
          spacing: Style.space(6)
          Plain { text: "Animation"; font.pixelSize: Style.font.bodySmall; opacity: 0.6 }
          ButtonGroup {
            id: motionGroup
            width: parent.width
            options: [
              { value: "auto", label: "Auto", tooltip: "Still while idle, moves when Jarvis is active" },
              { value: "off", label: "Still", tooltip: "Never animates (lowest power)" },
              { value: "on", label: "Always", tooltip: "Always animated (uses about 10 W more)" }
            ]
            value: root.s.motion
            foreground: root.bar.foreground; fontFamily: root.bar.fontFamily; fontSize: Style.font.bodySmall
            focusable: false
            onChanged: function(v) { root.run(["motion", v], { motion: v }) }
          }
        }

        // ---------- quiet ----------
        PanelSeparator { foreground: root.bar.foreground }
        PanelSectionHeader { text: "Work"; foreground: root.bar.foreground; fontFamily: root.bar.fontFamily }
        Sw { label: "Task nudges"; description: "Reminders when you drift onto other windows"; checked: root.s.nudges; onClicked: root.flip("nudges") }
        Row {
          width: parent.width
          spacing: Style.space(6)
          readonly property real cell: (width - spacing * 2) / 3
          Act { width: parent.cell; visible: root.s.focus === ""; iconText: "󰔛"; text: "Focus 25m"; onClicked: root.runBin("jarvis-focus", ["start", "25"]) }
          Act { width: parent.cell; visible: root.s.focus === ""; iconText: "󰔛"; text: "Focus 60m"; onClicked: root.runBin("jarvis-focus", ["start", "60"]) }
          Act { width: parent.cell * 2 + parent.spacing; visible: root.s.focus !== ""; iconText: "󰓛"; text: "End focus"; onClicked: root.runBin("jarvis-focus", ["stop"]) }
          Act { width: parent.cell; iconText: "󰋚"; text: "Where was I?"; onClicked: { root.close(); root.runBin("jarvis-whereami") } }
        }
        Row {
          width: parent.width
          spacing: Style.space(6)
          readonly property real cell: (width - spacing * 3) / 4
          Act { width: parent.cell; iconText: "󰭹"; text: "Chat"; tooltipText: "Open the main Jarvis Claude session"; onClicked: { root.close(); root.runBin("jarvis-session") } }
          Act { width: parent.cell; iconText: "󰈙"; text: "Brief"; tooltipText: "Today's morning brief (latest if none today)"; onClicked: { root.close(); root.runBin("jarvis-brief", ["today"]) } }
          Act { width: parent.cell; iconText: "󰄀"; text: "Look"; tooltipText: "Look at the screen"; onClicked: { root.close(); root.runBin("jarvis-look") } }
          Act { width: parent.cell; iconText: "󰒓"; text: "Jobs"; onClicked: { root.close(); Quickshell.execDetached(["omarchy", "launch", "floating", "terminal", "with", "presentation", root.home + "/.local/bin/jarvis-jobs"]) } }
        }
        // Opt-in: JARVIS_PANEL_ANTIGRAVITY=1 in kit.env and the agy CLI on PATH (jarvis-ctl status reports both as "antigravity").
        Act {
          width: parent.width; visible: root.s.antigravity === true
          iconText: "󰚩"; text: "Antigravity"; tooltipText: "Open the Antigravity CLI (agy), or focus it if it's already open"
          onClicked: { root.close(); Quickshell.execDetached(["omarchy-launch-or-focus-tui", "agy"]) }
        }
        // One button per agent in ~/.config/jarvis/agents.json (agents module); hidden when there are none.
        PanelSectionHeader { visible: root.agents.length > 0; text: "Sessions"; foreground: root.bar.foreground; fontFamily: root.bar.fontFamily }
        Flow {
          id: sessionsFlow
          width: parent.width
          visible: root.agents.length > 0
          spacing: Style.space(6)
          readonly property real cell: (width - spacing * 4) / 5
          Repeater {
            model: root.agents
            Act { width: sessionsFlow.cell; text: modelData.label; tooltipText: modelData.tip; onClicked: { root.close(); root.runBin("jarvis-agent", ["open", modelData.name]) } }
          }
        }
        }
      }
      }
    }
  }

  // Example phrases for the help view (keep in step with voice-command/shortcuts.md and fast.tsv)
  readonly property var helpTips: [
    { title: "Desktop", say: ["Open Discord", "Go to workspace 2", "Look at this", "Set me up for work", "Lock the screen"] },
    { title: "Jobs", note: "Go and · look into · research · find out · can you. Runs in the background and reports back.",
      say: ["Go and find three CRM tools under £50 a month", "Look into why the build fails in jarvis-kit", "Can you compare Supabase and Neon pricing", "Any jobs running?"] },
    { title: "Night list", note: "Worked through overnight; results land in the morning brief.",
      say: ["Add tidy up the README to the night list", "Tonight, work on the pricing page in jarvis-kit"] },
    { title: "Focus", say: ["Focus for 45 minutes on the proposal", "How long left?", "Stop focus", "Where was I?"] },
    { title: "Spotify and YouTube", say: ["Play my liked songs", "Play Mr Brightside on Spotify", "Put something chill on YouTube", "Play lofi in the background", "Pause · Next song"] },
    { title: "Discord", note: "Sends straight away, in your style. Asking is the confirmation.",
      say: ["Reply to Sam on Discord saying I'm in", "What did Sam say?", "Any Discord messages?"] },
    { title: "Documents", say: ["Write a one-page brief on our Q1 plan and put it in a doc"] }
  ]

  component Plain: Text {
    textFormat: Text.PlainText
    color: root.bar.foreground
    font.family: root.bar.fontFamily
  }
  component Sw: Toggle {
    width: parent ? parent.width : 0
    foreground: root.bar.foreground
    fontFamily: root.bar.fontFamily
    titleSize: Style.font.bodySmall
  }
  component Tile: Rectangle {
    property string big: ""
    property string small: ""
    height: tileCol.implicitHeight + Style.space(16)
    radius: Style.cornerRadius
    color: Qt.rgba(root.bar.foreground.r, root.bar.foreground.g, root.bar.foreground.b, 0.06)
    Column {
      id: tileCol
      anchors.centerIn: parent
      spacing: Style.space(2)
      Plain { anchors.horizontalCenter: parent.horizontalCenter; text: big; font.pixelSize: Style.font.title; font.bold: true }
      Plain { anchors.horizontalCenter: parent.horizontalCenter; text: small; font.pixelSize: Style.font.caption; opacity: 0.6 }
    }
  }
  component Act: Button {
    bordered: true
    foreground: root.bar.foreground
    fontFamily: root.bar.fontFamily
    fontSize: Style.font.bodySmall
    horizontalPadding: Style.spacing.controlPaddingX
    verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
  }
}
