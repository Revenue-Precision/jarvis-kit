import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// SUPER+ALT+J: type to Jarvis. A small box in the middle of the focused screen.
// Enter asks (same brain as voice, via jarvis-ask); the answer shows under it; Esc or a click outside closes.
Scope {
  id: root
  property bool shown: false
  property bool busy: false
  property string answer: ""
  property string asked: ""
  readonly property string home: Quickshell.env("HOME")

  function open() { answer = ""; asked = ""; shown = true }
  function close() { shown = false }
  function toggle() { shown ? close() : open() }
  function ask(t) {
    t = (t || "").trim()
    if (t === "" || busy) return
    asked = t; answer = ""; busy = true
    askProc.command = [home + "/.local/bin/jarvis-ask", t]
    askProc.running = true
  }

  Process {
    id: askProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: { root.answer = text.trim() || "Done."; root.busy = false }
    }
    onExited: root.busy = false
  }

  ShellIpc {
    target: "jarvis-prompt"
    function open(): void { root.open() }
    function close(): void { root.close() }
    function toggle(): void { root.toggle() }
  }

  PanelWindow {
    id: win
    visible: root.shown
    screen: {
      var m = Hyprland.focusedMonitor
      for (var i = 0; i < Quickshell.screens.length; i++)
        if (m && Quickshell.screens[i].name === m.name) return Quickshell.screens[i]
      return Quickshell.screens[0]
    }
    color: "transparent"
    WlrLayershell.namespace: "jarvis-prompt"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }

    MouseArea { anchors.fill: parent; onClicked: root.close() }   // click outside closes

    Rectangle {
      id: box
      width: Math.min(640, win.width - 64)
      height: col.implicitHeight + 32
      anchors.horizontalCenter: parent.horizontalCenter
      y: Math.round(win.height * 0.28)
      radius: Style.cornerRadius
      color: Qt.rgba(0.02, 0.07, 0.11, 0.94)
      border.width: 1
      border.color: Qt.rgba(0.37, 0.85, 1.0, 0.45)
      opacity: root.shown ? 1 : 0
      scale: root.shown ? 1 : 0.97
      Behavior on opacity { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
      Behavior on scale { NumberAnimation { duration: Style.duration(160); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }
      MouseArea { anchors.fill: parent }   // clicks inside don't close

      Column {
        id: col
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
        spacing: 12

        Row {
          spacing: 10
          Text { textFormat: Text.PlainText; text: "󰚩"; color: "#5fd8ff"; font.family: Style.font.family; font.pixelSize: 22 }
          Text {
            textFormat: Text.PlainText
            text: root.busy ? "Thinking…" : "Ask Jarvis"
            color: "#e6faff"; opacity: 0.8
            font.family: Style.font.family; font.pixelSize: 14; font.letterSpacing: 2
            anchors.verticalCenter: parent.verticalCenter
          }
        }

        TextField {
          id: field
          width: parent.width
          placeholderText: "Quick command: open Spotify, volume up… (work: Jarvis terminal)"
          foreground: "#e6faff"
          font.family: Style.font.family
          font.pixelSize: 16
          enabled: !root.busy
          onAccepted: { root.ask(text); text = "" }
          Keys.onEscapePressed: root.close()
        }

        Text {
          visible: root.asked !== ""
          width: parent.width
          textFormat: Text.PlainText
          text: "“" + root.asked + "”"
          color: "#e6faff"; opacity: 0.55
          font.family: Style.font.family; font.pixelSize: 13
          wrapMode: Text.Wrap
        }
        Text {
          visible: root.answer !== ""
          width: parent.width
          textFormat: Text.PlainText
          text: root.answer
          color: "#7cf7d4"
          font.family: Style.font.family; font.pixelSize: 15
          wrapMode: Text.Wrap
        }
      }
    }

    onVisibleChanged: if (visible) Qt.callLater(function() { field.forceActiveFocus() })
    Shortcut { sequence: "Escape"; enabled: root.shown; onActivated: root.close() }
  }
}
