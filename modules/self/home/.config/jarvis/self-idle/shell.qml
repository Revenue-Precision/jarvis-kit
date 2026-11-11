// Jarvis self-tracking: idle listener (ext-idle-notify via Quickshell). Run by jarvis-self-timeline,
// which logs these lines. Measures raw input idle (ignores inhibitors such as video playback).
// Changes nothing: Omarchy's own idle/lock settings are untouched.
import QtQuick
import Quickshell
import Quickshell.Wayland
ShellRoot {
  IdleMonitor {
    timeout: 120
    respectInhibitors: false
    onIsIdleChanged: console.log("JSELF " + (isIdle ? "idle_start" : "idle_end"))
  }
}
