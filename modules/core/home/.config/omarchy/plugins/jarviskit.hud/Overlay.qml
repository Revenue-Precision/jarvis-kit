import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons

// Full-screen Jarvis overlay for one screen. Click-through, shown only while Jarvis is active.
PanelWindow {
  id: win
  required property var modelData
  property var hud: null          // the Hud.qml root (state, text, info)
  property bool themeMode: false  // true: Jarvis is the desktop (behind windows, always on); false: overlay while active

  screen: modelData
  readonly property bool onFocused: Hyprland.focusedMonitor && Hyprland.monitorFor(modelData)
                                    && Hyprland.focusedMonitor.name === Hyprland.monitorFor(modelData).name
  readonly property bool on: !!hud && (themeMode ? true : (hud.full && onFocused))
  visible: on || fader.opacity > 0
  color: "transparent"
  WlrLayershell.namespace: themeMode ? "jarvis-desktop" : "jarvis-overlay"
  WlrLayershell.layer: themeMode ? WlrLayer.Bottom : WlrLayer.Overlay
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
  exclusionMode: ExclusionMode.Ignore
  anchors { top: true; bottom: true; left: true; right: true }
  // Clicks go straight through, except on the captions while Jarvis is talking: click them to read it all
  // (jarvis-said), right-click to stop it talking.
  mask: Region {
    x: wordsPlate.x; y: wordsPlate.y
    width: wordsPlate.visible && !win.themeMode && win.on ? wordsPlate.width : 0
    height: wordsPlate.visible && !win.themeMode && win.on ? wordsPlate.height : 0
  }

  // palette
  readonly property string mode: hud && hud.active ? hud.mode : "idle"   // a stuck state (stale) shows as idle
  readonly property color cyan: "#5fd8ff"
  readonly property color accent: mode === "thinking" ? "#ffb547" : mode === "speaking" ? "#7cf7d4" : cyan
  readonly property color dim: Qt.rgba(cyan.r, cyan.g, cyan.b, 0.35)
  readonly property bool motion: on && !Style.reduceMotion && !!hud
                                 && (hud.motionPref === "on" || (hud.motionPref === "auto" && hud.full))
  readonly property string mono: Style.font.family
  readonly property var info: hud ? hud.info : ({})

  function tint(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }

  component Arc: Shape {
    property real r: 100
    property real start: 0
    property real sweep: 90
    property real w: 2
    property color c: win.cyan
    width: 2 * (r + w); height: width
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
      strokeColor: c; strokeWidth: w; fillColor: "transparent"; capStyle: ShapePath.FlatCap
      PathAngleArc { centerX: r + w; centerY: r + w; radiusX: r; radiusY: r; startAngle: start; sweepAngle: sweep }
    }
  }

  component Bracket: Item {
    // a corner-bracketed panel frame on a dark glass plate
    property color c: win.dim
    property real len: 18
    Rectangle { anchors.fill: parent; color: Qt.rgba(0.02, 0.07, 0.11, 0.72); border.width: 1; border.color: win.tint(win.cyan, 0.10) }
    Repeater {
      model: 4
      Shape {
        required property int index
        readonly property bool isRight: index % 2 === 1
        readonly property bool isBottom: index >= 2
        x: isRight ? parent.width - width : 0; y: isBottom ? parent.height - height : 0
        width: len; height: len
        ShapePath {
          strokeColor: c; strokeWidth: 1.5; fillColor: "transparent"
          startX: isRight ? 0 : len; startY: isBottom ? len : 0
          PathLine { x: isRight ? len : 0; y: isBottom ? len : 0 }
          PathLine { x: isRight ? len : 0; y: isBottom ? 0 : len }
        }
      }
    }
  }

  component Label: Text {
    textFormat: Text.PlainText
    color: win.cyan
    font.family: win.mono
    font.pixelSize: 12
    font.letterSpacing: 2
  }

  component Meter: Item {
    property string name: ""
    property real value: 0        // 0..100
    property string suffix: "%"
    property bool lowIsBad: false   // battery: red when LOW, not when high
    width: 220; height: 30
    Label { text: name; opacity: 0.7; font.pixelSize: 11 }
    Label { anchors.right: parent.right; text: Math.round(value) + suffix; font.pixelSize: 11 }
    Rectangle { y: 18; width: parent.width; height: 4; color: win.tint(win.cyan, 0.12) }
    Rectangle {
      y: 18; height: 4; width: parent.width * Math.max(0, Math.min(1, value / 100))
      color: (lowIsBad ? value < 20 : value > 85) ? "#ff6b6b" : win.cyan
      Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
    }
  }

  Item {
    id: fader
    anchors.fill: parent
    opacity: win.on ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Style.duration(win.on ? 220 : 380); easing.type: Easing.OutCubic } }

    // vignette: clear centre, dark edges, so whatever is underneath stays readable
    Shape {
      anchors.fill: parent
      ShapePath {
        strokeColor: "transparent"
        fillGradient: RadialGradient {
          centerX: fader.width / 2; centerY: fader.height / 2
          centerRadius: Math.max(fader.width, fader.height) * 0.75
          focalX: centerX; focalY: centerY
          GradientStop { position: 0.0; color: Qt.rgba(0.01, 0.04, 0.07, win.themeMode ? 0.88 : 0.62) }
          GradientStop { position: 0.6; color: Qt.rgba(0.01, 0.04, 0.07, win.themeMode ? 0.94 : 0.78) }
          GradientStop { position: 1.0; color: Qt.rgba(0.0, 0.02, 0.05, win.themeMode ? 0.98 : 0.92) }
        }
        startX: 0; startY: 0
        PathLine { x: fader.width; y: 0 }
        PathLine { x: fader.width; y: fader.height }
        PathLine { x: 0; y: fader.height }
        PathLine { x: 0; y: 0 }
      }
    }

    // faint grid
    Repeater {
      model: Math.ceil(fader.width / 80)
      Rectangle { required property int index; x: index * 80; width: 1; height: fader.height; color: win.tint(win.cyan, 0.035) }
    }
    Repeater {
      model: Math.ceil(fader.height / 80)
      Rectangle { required property int index; y: index * 80; height: 1; width: fader.width; color: win.tint(win.cyan, 0.035) }
    }

    // scan line
    Rectangle {
      width: parent.width; height: 120
      gradient: Gradient {
        GradientStop { position: 0.0; color: "transparent" }
        GradientStop { position: 0.92; color: win.tint(win.accent, 0.06) }
        GradientStop { position: 1.0; color: win.tint(win.accent, 0.22) }
      }
      NumberAnimation on y { from: -120; to: fader.height; duration: 5200; loops: Animation.Infinite; running: win.motion }
    }

    // ---------------- the reactor ----------------
    Item {
      id: reactor
      width: 460; height: 460
      anchors.horizontalCenter: parent.horizontalCenter
      // sits in the space between the top panels and the words, scaled to the screen
      readonly property real fit: Math.min(1, (fader.height - 230 - 200) / 470)
      y: 150 + ((fader.height - 230 - 150) - height * fit) / 2 - height * (1 - fit) / 2 - 40
      scale: (win.on ? 1 : 0.92) * fit
      Behavior on scale { NumberAnimation { duration: Style.duration(320); easing.type: Easing.OutCubic } }
      readonly property real cx: width / 2
      readonly property real speed: win.mode === "thinking" ? 0.35 : (win.mode === "idle" ? 2.2 : 1.0)   // thinking spins up, idle drifts
      layer.enabled: win.on
      layer.effect: MultiEffect {
        shadowEnabled: true
        shadowColor: win.accent
        shadowBlur: 1.0
        shadowOpacity: 0.9
        shadowHorizontalOffset: 0
        shadowVerticalOffset: 0
        blurMax: 48
      }

      // outer hairline + glow
      Arc { anchors.centerIn: parent; r: 220; sweep: 360; w: 1; c: win.tint(win.cyan, 0.25) }
      Arc { anchors.centerIn: parent; r: 214; sweep: 360; w: 6; c: win.tint(win.accent, 0.06) }

      // segmented outer ring
      Item {
        anchors.fill: parent
        RotationAnimation on rotation { from: 0; to: 360; duration: 26000 * reactor.speed; loops: Animation.Infinite; running: win.motion }
        Repeater {
          model: 3
          Arc { required property int index; anchors.centerIn: parent; r: 200; start: index * 120; sweep: 86; w: 3; c: win.accent }
        }
        Repeater {
          model: 3
          Arc { required property int index; anchors.centerIn: parent; r: 200; start: index * 120 + 92; sweep: 6; w: 3; c: win.tint(win.accent, 0.5) }
        }
      }

      // tick ring
      Item {
        anchors.fill: parent
        RotationAnimation on rotation { from: 360; to: 0; duration: 60000 * reactor.speed; loops: Animation.Infinite; running: win.motion }
        Repeater {
          model: 90
          Rectangle {
            required property int index
            x: reactor.cx - width / 2; y: reactor.cx - 182
            width: index % 5 === 0 ? 2 : 1; height: index % 5 === 0 ? 12 : 6
            color: win.tint(win.cyan, index % 5 === 0 ? 0.7 : 0.35)
            transform: Rotation { origin.x: width / 2; origin.y: 182; angle: index * 4 }
          }
        }
      }

      // heavy inner arcs
      Item {
        anchors.fill: parent
        RotationAnimation on rotation { from: 0; to: 360; duration: 9000 * reactor.speed; loops: Animation.Infinite; running: win.motion }
        Arc { anchors.centerIn: parent; r: 150; start: 10; sweep: 130; w: 7; c: win.tint(win.accent, 0.75) }
        Arc { anchors.centerIn: parent; r: 150; start: 190; sweep: 130; w: 7; c: win.tint(win.accent, 0.75) }
      }
      Item {
        anchors.fill: parent
        RotationAnimation on rotation { from: 360; to: 0; duration: 14000 * reactor.speed; loops: Animation.Infinite; running: win.motion }
        Repeater {
          model: 24
          Arc { required property int index; anchors.centerIn: parent; r: 132; start: index * 15; sweep: 9; w: 2; c: win.tint(win.cyan, 0.55) }
        }
      }

      // speaking: audio ring of bars
      Item {
        id: bars
        anchors.fill: parent
        visible: win.mode === "speaking"
        property var levels: []
        Timer {
          interval: 80; repeat: true; running: bars.visible && win.motion
          onTriggered: {
            var l = []
            for (var i = 0; i < 64; i++) l.push(0.15 + Math.random() * Math.random() * 0.85)
            bars.levels = l
          }
        }
        Repeater {
          model: 64
          Rectangle {
            required property int index
            readonly property real lv: bars.levels.length ? bars.levels[index] : 0.2
            x: reactor.cx - 1.5; y: reactor.cx - 118 - height
            width: 3; height: 4 + lv * 26; radius: 1.5
            color: win.tint(win.accent, 0.4 + lv * 0.6)
            Behavior on height { NumberAnimation { duration: 80 } }
            transform: Rotation { origin.x: 1.5; origin.y: 118 + height; angle: index * 360 / 64 }
          }
        }
      }

      // listening: ripples from the core
      Repeater {
        model: 3
        Rectangle {
          required property int index
          anchors.centerIn: parent
          width: 120; height: 120; radius: 60
          color: "transparent"; border.width: 2; border.color: win.accent
          visible: win.mode === "listening"
          opacity: 0
          SequentialAnimation on scale {
            running: win.mode === "listening" && win.motion; loops: Animation.Infinite
            PauseAnimation { duration: index * 600 }
            NumberAnimation { from: 1; to: 3.2; duration: 1800; easing.type: Easing.OutCubic }
          }
          SequentialAnimation on opacity {
            running: win.mode === "listening" && win.motion; loops: Animation.Infinite
            PauseAnimation { duration: index * 600 }
            NumberAnimation { from: 0.7; to: 0; duration: 1800; easing.type: Easing.OutCubic }
          }
        }
      }

      // core
      Rectangle {
        anchors.centerIn: parent
        width: 120; height: 120; radius: 60
        color: win.tint(win.accent, 0.10)
        border.width: 2; border.color: win.tint(win.accent, 0.8)
        SequentialAnimation on scale {
          running: win.motion; loops: Animation.Infinite
          NumberAnimation { from: 0.96; to: 1.04; duration: win.mode === "listening" ? 600 : 1400; easing.type: Easing.InOutSine }
          NumberAnimation { from: 1.04; to: 0.96; duration: win.mode === "listening" ? 600 : 1400; easing.type: Easing.InOutSine }
        }
        Rectangle { anchors.centerIn: parent; width: 70; height: 70; radius: 35; color: win.tint(win.accent, 0.18) }
        Rectangle { anchors.centerIn: parent; width: 26; height: 26; radius: 13; color: win.accent; opacity: 0.9 }
        // the triangle
        Shape {
          anchors.centerIn: parent
          width: 84; height: 76
          RotationAnimation on rotation { from: 0; to: 360; duration: 20000 * reactor.speed; loops: Animation.Infinite; running: win.motion }
          ShapePath {
            strokeColor: win.accent; strokeWidth: 2.5; fillColor: "transparent"; joinStyle: ShapePath.MiterJoin
            startX: 42; startY: 2
            PathLine { x: 82; y: 72 }
            PathLine { x: 2; y: 72 }
            PathLine { x: 42; y: 2 }
          }
        }
      }
    }

    // ---------------- words ----------------
    Rectangle {   // glass plate behind the words: captions only while Jarvis is actually talking
      id: wordsPlate
      visible: win.mode === "speaking"
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: function (m) {
          Quickshell.execDetached([win.hud.home + (m.button === Qt.RightButton ? "/.local/bin/say-stop" : "/.local/bin/jarvis-said")])
        }
      }
      anchors.horizontalCenter: wordsCol.horizontalCenter
      y: wordsCol.y - 14; width: wordsCol.width + 40; height: wordsCol.height + 28
      color: Qt.rgba(0.02, 0.07, 0.11, 0.72); radius: 4
      border.width: 1; border.color: win.tint(win.accent, 0.25)
    }
    Column {
      id: wordsCol
      // between the bottom panels, never over them
      anchors.bottom: parent.bottom
      anchors.bottomMargin: 56 + 26
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: 10
      width: Math.max(320, Math.min(900, fader.width - 2 * (380 + 48 + 40)))

      Label {
        anchors.horizontalCenter: parent.horizontalCenter
        text: "J . A . R . V . I . S ."
        font.pixelSize: 13; font.letterSpacing: 6; opacity: 0.8
      }
      Label {
        anchors.horizontalCenter: parent.horizontalCenter
        text: win.mode === "listening" ? "◉ LISTENING" : win.mode === "thinking" ? "◌ PROCESSING" : win.mode === "speaking" ? "▶ RESPONDING" : "· STANDING BY ·"
        color: win.accent; font.pixelSize: 12; font.letterSpacing: 4
      }
      Item { width: 1; height: 2 }
      Text {
        id: words
        visible: win.mode === "speaking"
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        maximumLineCount: 4
        elide: Text.ElideRight
        textFormat: Text.PlainText
        color: "#e6faff"
        font.family: win.mono
        font.pixelSize: 22
        style: Text.Raised; styleColor: win.tint(win.accent, 0.35)
        // typewriter
        property string full: win.hud ? (win.mode === "thinking" && win.hud.said ? "“" + win.hud.said + "”" : win.hud.said) : ""
        property int shown: 0
        onFullChanged: shown = 0
        text: full.substring(0, shown) + (shown < full.length ? "▌" : "")
        Timer {
          interval: 18; repeat: true
          running: words.shown < words.full.length && win.on
          onTriggered: words.shown = Math.min(words.full.length, words.shown + 2)
        }
      }
    }

    // ---------------- corner panels ----------------
    // top-left: time
    Item {
      x: 48; y: 64; width: 280; height: 96
      Bracket { anchors.fill: parent }
      Column {
        anchors.fill: parent; anchors.margins: 16; spacing: 4
        Label { id: clock; font.pixelSize: 30; font.letterSpacing: 3; color: "#e6faff"; text: Qt.formatTime(new Date(), win.motion ? "HH:mm:ss" : "HH:mm") }
        Label { id: dateL; text: Qt.formatDate(new Date(), "ddd dd MMM yyyy").toUpperCase(); opacity: 0.75 }
        Timer { interval: 1000; repeat: true; running: win.on; triggeredOnStart: true
          onTriggered: { var d = new Date(); clock.text = Qt.formatTime(d, win.motion ? "HH:mm:ss" : "HH:mm"); dateL.text = Qt.formatDate(d, "ddd dd MMM yyyy").toUpperCase() } }
      }
    }
    // top-right: system
    Item {
      x: fader.width - width - 48; y: 64; width: 280; height: 232
      Bracket { anchors.fill: parent }
      Column {
        anchors.fill: parent; anchors.margins: 16; spacing: 8
        Label { text: "SYSTEM"; opacity: 0.8; font.letterSpacing: 4 }
        Meter { name: "CPU"; value: win.info.cpu || 0; width: 248 }
        Meter { name: "MEMORY"; value: win.info.mem || 0; width: 248 }
        Meter { name: win.info.charging ? "BATTERY ⚡" : "BATTERY"; value: win.info.bat || 0; lowIsBad: true; width: 248 }
        Meter { name: "CLAUDE 5H" + (win.info.claude5hReset ? "  ↻ " + win.info.claude5hReset : ""); value: win.info.claude5h || 0; width: 248 }
        Meter { name: "CLAUDE WEEK" + (win.info.claudeWeekReset ? "  ↻ " + win.info.claudeWeekReset : ""); value: win.info.claudeWeek || 0; width: 248 }
      }
    }
    // bottom-left: agenda
    Item {
      x: 48; y: fader.height - height - 56; width: 380; height: 120
      Bracket { anchors.fill: parent }
      Column {
        anchors.fill: parent; anchors.margins: 16; spacing: 6
        Label { text: "AGENDA"; opacity: 0.8; font.letterSpacing: 4 }
        Label { text: "NEXT  " + (win.info.meeting ? win.info.meeting : "nothing in the next hour"); font.letterSpacing: 1; width: 348; elide: Text.ElideRight }
        Label { text: "TASKS " + (win.info.tasks || 0) + (win.info.nextTask ? "  ·  " + win.info.nextTask : ""); font.letterSpacing: 1; width: 348; elide: Text.ElideRight }
        Label { text: "FOCUS " + (win.info.focus > 0 ? win.info.focus + " min left" : "off"); font.letterSpacing: 1 }
      }
    }
    // bottom-right: agents
    Item {
      x: fader.width - width - 48; y: fader.height - height - 56; width: 380; height: 120
      Bracket { anchors.fill: parent }
      Column {
        anchors.fill: parent; anchors.margins: 16; spacing: 6
        Label { text: "AGENTS"; opacity: 0.8; font.letterSpacing: 4 }
        Label { text: (win.info.agents || 0) + " RUNNING"; color: (win.info.agents || 0) > 0 ? "#ffb547" : win.cyan; font.letterSpacing: 2 }
        Text {
          width: 348; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
          textFormat: Text.PlainText; color: win.cyan; opacity: 0.75
          font.family: win.mono; font.pixelSize: 11
          text: win.info.lastJob ? "LAST  " + win.info.lastJob : "LAST  —"
        }
      }
    }
  }
}
