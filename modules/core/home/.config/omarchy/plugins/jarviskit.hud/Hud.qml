import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons

// Jarvis HUD: a pill under the bar on the focused screen.
// State comes from ~/.local/state/jarvis/hud.json (written by `jarvis-hud <state> [text]`),
// ambient info from `jarvis-hud info` every few seconds. All text is shown as plain text.
Item {
  id: root
  property var shell: null
  property var manifest: null

  readonly property string home: Quickshell.env("HOME")

  // --- live state -------------------------------------------------------
  FileView {
    id: stateFile
    path: root.home + "/.local/state/jarvis/hud.json"
    watchChanges: true
    onFileChanged: reload()
  }
  readonly property var st: {
    try { return JSON.parse(stateFile.text()) } catch (e) { return ({ state: "idle", text: "" }) }
  }
  readonly property string mode: st && st.state ? st.state : "idle"
  readonly property string said: st && st.text ? st.text : ""
  // a state that was never cleared (crash, muted instant command) expires after 45 s
  property real nowSec: Date.now() / 1000          // ticks so "stale" re-checks over time (Date.now() alone never re-evaluates)
  Timer { interval: 5000; running: root.mode !== "idle"; repeat: true; onTriggered: root.nowSec = Date.now() / 1000 }
  readonly property bool stale: st && st.ts ? (nowSec - st.ts) > 45 && mode !== "speaking" : false
  readonly property bool active: mode !== "idle" && !stale

  // --- display mode: "overlay" (default) or "theme" (Jarvis is the desktop) ----
  FileView {
    id: modeFile
    path: root.home + "/.config/jarvis/hud-mode"
    watchChanges: true
    onFileChanged: reload()
  }
  readonly property bool themeMode: modeFile.text().trim() === "theme"

  // --- motion: "auto" (default: still while idle, animates while Jarvis listens/thinks/speaks),
  //     "off" (always still), "on" (always animated). Set with `jarvis-theme motion <x>`.
  FileView {
    id: motionFile
    path: root.home + "/.config/jarvis/hud-motion"
    watchChanges: true
    onFileChanged: reload()
  }
  readonly property string motionPref: { var t = motionFile.text().trim(); return t === "on" || t === "off" ? t : "auto" }

  // --- ambient info -----------------------------------------------------
  property var info: ({ agents: 0, focus: 0, meeting: "", inMeeting: false, tasks: 0, forYou: 0, loop: null })
  Process {
    id: infoProc
    command: [root.home + "/.local/bin/jarvis-hud", "info"]
    stdout: StdioCollector {
      onStreamFinished: { try { root.info = JSON.parse(this.text) } catch (e) {} }
    }
  }
  Timer { interval: root.full ? 2000 : 5000; running: true; repeat: true; triggeredOnStart: true; onTriggered: infoProc.running = true }
  readonly property bool ambient: info.agents > 0 || info.focus > 0 || info.meeting !== ""
                                  || !!(info.loop && info.loop.building > 0)   // the loop building is like an agent running; For you alone does not wake the HUD

  // linger briefly after Jarvis goes idle so the last line can be read
  property bool lingering: false
  onActiveChanged: if (!active) { lingering = true; lingerTimer.restart() }
  Timer { id: lingerTimer; interval: 3500; onTriggered: root.lingering = false }

  readonly property bool shown: active || lingering || ambient
  readonly property bool full: active || lingering

  readonly property color orbColor: mode === "listening" ? "#58c4ff"
                                  : mode === "thinking"  ? "#f2b84b"
                                  : mode === "speaking"  ? "#6ee09a"
                                  : info.agents > 0      ? "#f2b84b" : Commons.Color.accent

  Variants {
    model: Quickshell.screens

    PanelWindow {
      id: win
      required property var modelData
      screen: modelData
      readonly property bool onFocused: Hyprland.focusedMonitor && Hyprland.monitorFor(modelData)
                                        && Hyprland.focusedMonitor.name === Hyprland.monitorFor(modelData).name
      // The window is exactly the pill (no input mask needed), and only exists while the pill shows.
      visible: pill.on
      color: "transparent"
      WlrLayershell.namespace: "jarvis-hud"
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
      exclusionMode: ExclusionMode.Normal
      exclusiveZone: 0
      anchors { top: true }
      implicitWidth: pill.width
      implicitHeight: pill.height + pill.y

      Rectangle {
        id: pill
        // the pill is now just the ambient strip; the full overlay takes over while Jarvis is active
        // overlay mode: pill = ambient strip only; theme mode: pill also carries the live state (the HUD is behind windows)
        readonly property bool on: (root.themeMode ? (root.full || root.ambient) : (root.ambient && !root.full)) && win.onFocused
        anchors.horizontalCenter: parent.horizontalCenter
        y: Style.spacing.sm
        width: Math.min(row.implicitWidth + Style.spacing.md * 2, (win.screen ? win.screen.width : 1920) - 80)
        height: row.implicitHeight + Style.spacing.sm * 2
        radius: height / 2
        color: Qt.rgba(Commons.Color.popups.background.r, Commons.Color.popups.background.g, Commons.Color.popups.background.b, 0.88)
        border.width: Style.normalBorderWidth
        border.color: Qt.rgba(root.orbColor.r, root.orbColor.g, root.orbColor.b, root.full ? 0.7 : 0.3)
        opacity: on ? 1 : 0
        scale: on ? 1 : 0.96
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Style.duration(pill.on ? 180 : 260); easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: Style.duration(180); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }
        Behavior on width { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
        Behavior on border.color { ColorAnimation { duration: Style.duration(200) } }

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          // click: read what Jarvis said (full text); right-click: stop it talking
          acceptedButtons: Qt.LeftButton | Qt.RightButton
          onClicked: function (m) {
            if (m.button === Qt.RightButton) Quickshell.execDetached([root.home + "/.local/bin/say-stop"])
            else Quickshell.execDetached([root.home + "/.local/bin/jarvis-said"])
          }
        }

        Row {
          id: row
          anchors.centerIn: parent
          spacing: Style.spacing.sm

          // the orb
          Item {
            width: 22; height: 22
            anchors.verticalCenter: parent.verticalCenter
            Rectangle {   // glow
              anchors.centerIn: parent
              width: 22; height: 22; radius: 11
              color: root.orbColor
              opacity: 0.25
              SequentialAnimation on scale {
                running: root.active && !Style.reduceMotion; loops: Animation.Infinite
                NumberAnimation { from: 0.8; to: 1.35; duration: root.mode === "listening" ? 700 : 1100; easing.type: Easing.InOutSine }
                NumberAnimation { from: 1.35; to: 0.8; duration: root.mode === "listening" ? 700 : 1100; easing.type: Easing.InOutSine }
              }
            }
            Rectangle {   // core
              anchors.centerIn: parent
              width: 12; height: 12; radius: 6
              color: root.orbColor
              Behavior on color { ColorAnimation { duration: Style.duration(200) } }
            }
            Rectangle {   // thinking: a dot circling the core
              visible: root.mode === "thinking" && root.active
              width: 4; height: 4; radius: 2; color: root.orbColor
              x: 9 + 9 * Math.cos(angle); y: 9 + 9 * Math.sin(angle)
              property real angle: 0
              NumberAnimation on angle { from: 0; to: Math.PI * 2; duration: 900; loops: Animation.Infinite; running: root.mode === "thinking" && !Style.reduceMotion }
            }
          }

          Text {
            visible: root.full
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: root.mode === "listening" ? (root.said || "Listening…")
                : root.mode === "thinking"  ? (root.said ? "“" + root.said + "”" : "Thinking…")
                : root.said
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Math.round(14 * Style.fontScale)
            elide: Text.ElideRight
            width: Math.min(implicitWidth, 560)
          }

          // ambient chips (clickable: agents -> job list, meeting -> calendar, for you and the loop -> Jarvis Chat)
          Repeater {
            model: [
              root.info.agents > 0 ? "⏳ " + root.info.agents + (root.info.agents === 1 ? " agent" : " agents") : "",
              root.info.meeting ? "📅 " + root.info.meeting : "",
              root.info.focus > 0 ? "🎯 " + root.info.focus + "m" : "",
              root.info.forYou > 0 ? "🙋 " + root.info.forYou + " for you" : "",
              root.info.loop && root.info.loop.building > 0 ? "🔁 building " + root.info.loop.building
                : root.info.loop && root.info.loop.waiting > 0 ? "🔁 " + root.info.loop.waiting + " waiting" : ""
            ].filter(function (s) { return s !== "" })
            Rectangle {
              id: chip
              required property string modelData
              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                hoverEnabled: true
                onEntered: chip.opacity = 0.75
                onExited: chip.opacity = 1
                onClicked: {
                  if (chip.modelData.indexOf("⏳") === 0)
                    Quickshell.execDetached(["omarchy", "launch", "floating", "terminal", "with", "presentation", "sh", "-c", "jarvis-jobs | less -R"])
                  else if (chip.modelData.indexOf("🙋") === 0)
                    Quickshell.execDetached(["jarvis-chat", "--view", "foryou"])
                  else if (chip.modelData.indexOf("🔁") === 0)
                    Quickshell.execDetached(["jarvis-chat", "--view", "timeline"])
                  else if (chip.modelData.indexOf("📅") === 0)
                    Quickshell.execDetached(["omarchy-launch-webapp", "https://calendar.google.com"])
                }
              }
              anchors.verticalCenter: parent ? parent.verticalCenter : undefined
              height: chipText.implicitHeight + 6
              width: chipText.implicitWidth + 14
              radius: height / 2
              color: Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.08)
              Text {
                id: chipText
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: parent.modelData
                color: Commons.Color.popups.text
                opacity: 0.85
                font.family: Style.font.family
                font.pixelSize: Math.round(12 * Style.fontScale)
              }
            }
          }
        }
      }
    }
  }

  // full-screen overlay (one per screen; only the focused one shows)
  Variants {
    model: root.themeMode ? [] : Quickshell.screens
    Overlay { hud: root; themeMode: false }
  }
  Variants {
    model: root.themeMode ? Quickshell.screens : []
    Overlay { hud: root; themeMode: true }
  }

  // SUPER+ALT+J: type to Jarvis (omarchy-shell jarvis-prompt toggle)
  Prompt {}
}
