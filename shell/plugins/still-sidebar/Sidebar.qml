import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.Commons

// Still: calm single-focus navigation layer on top of stock Omarchy 4.6+.
// - Permanent left sidebar above every window (one app per named workspace).
// - Crossfading ambient home canvas underneath every empty screen.
// - Clear top bar with app title + single-click Close button over active windows.
Item {
  id: root

  property var shell: null
  property var manifest: null

  readonly property bool isDe: (Quickshell.env("LANG") || Qt.locale().name || "").toLowerCase().indexOf("de") === 0
  function t(en, de) { return isDe ? de : en }

  // Still editorial palette: warm limestone paper, deep pine ink, gentian accent.
  readonly property color paperBg: "#F6F5F0"
  readonly property color paper: "#FFFFFF"
  readonly property color ink: "#18261F"
  readonly property color inkSoft: "#4A5A52"
  readonly property color line: "#D9D6CC"
  readonly property color accent: "#2448A6"
  readonly property color accentSoft: "#E3E9F6"
  readonly property string uiFont: "Atkinson Hyperlegible Next"
  readonly property int sidebarWidth: 248
  readonly property int rowHeight: 60
  readonly property string bgDir: "file://" + Quickshell.env("HOME") + "/.config/omarchy/themes/still/backgrounds/"

  readonly property var slideSets: ({
    meadow: ["meadow-01.jpg", "meadow-02.jpg", "meadow-03.jpg", "meadow-04.jpg", "meadow-05.jpg"],
    lake:   ["lake-01.jpg",   "lake-02.jpg",   "lake-03.jpg",   "lake-04.jpg",   "lake-05.jpg"],
    winter: ["winter-01.jpg", "winter-02.jpg", "winter-03.jpg", "winter-04.jpg", "winter-05.jpg"]
  })
  readonly property var slides: slideSets[settings.world] || slideSets.meadow

  readonly property string filesFolder: isDe ? "Meine Sachen" : "My Files"

  readonly property var apps: [
    { key: "assistant", label: "ChatGPT", desktops: ["openai-codex-desktop", "codex", "chatgpt", "ChatGPT"], ws: "assistant" },
    { key: "web",       label: t("Web", "Internet"), desktops: ["firefox"], ws: "web" },
    { key: "messages",  label: "WhatsApp", desktops: ["WhatsApp"], ws: "messages" },
    { key: "write",     label: t("Write", "Schreiben"), desktops: ["libreoffice-writer"], ws: "write" },
    { key: "files",     label: filesFolder, desktops: ["folio", "org.gnome.Nautilus"], ws: "files", folder: filesFolder,
      firstFolders: isDe ? ["Briefe", "Dokumente", "Bilder"] : ["Letters", "Documents", "Photos"] }
  ]
  readonly property var otherScreens: ({
    view: t("View", "Ansehen"),
    scan: t("Scan", "Scannen")
  })

  function desktopOf(app) {
    for (var i = 0; i < app.desktops.length; i++) {
      var entry = DesktopEntries.byId(app.desktops[i])
      if (entry) return entry.id
    }
    return ""
  }

  property int entriesRevision: 0
  Connections {
    target: DesktopEntries.applications
    function onValuesChanged() { root.entriesRevision++ }
  }
  readonly property var shownApps: {
    entriesRevision
    var out = []
    for (var i = 0; i < apps.length; i++) if (desktopOf(apps[i]) !== "") out.push(apps[i])
    return out
  }

  property int revision: 0
  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (["openwindow", "closewindow", "movewindowv2", "workspacev2", "activewindowv2"].indexOf(event.name) !== -1)
        Hyprland.refreshToplevels()
      root.revision++
    }
  }
  readonly property string currentWs: {
    revision
    var ws = Hyprland.focusedWorkspace
    return ws ? String(ws.name || "") : ""
  }
  function windowsOn(wsName) {
    revision
    var out = []
    var list = Hyprland.toplevels.values
    for (var i = 0; i < list.length; i++) {
      var w = list[i].workspace
      if (w && String(w.name) === wsName) out.push(list[i])
    }
    return out
  }
  readonly property bool windowOpen: windowsOn(currentWs).length > 0
  readonly property string currentLabel: {
    for (var i = 0; i < apps.length; i++) if (apps[i].ws === currentWs) return apps[i].label
    if (otherScreens[currentWs]) return otherScreens[currentWs]
    return ""
  }

  function lua(expression) { Hyprland.dispatch(expression) }
  function goHome() { lua('hl.dsp.focus({ workspace = "name:home" })') }
  function open(app) {
    lua('hl.dsp.focus({ workspace = "name:' + app.ws + '" })')
    if (app.folder) { openFolder(app); return }
    if (windowsOn(app.ws).length > 0) return
    Quickshell.execDetached(["uwsm-app", "--", "gtk-launch", desktopOf(app) + ".desktop"])
  }
  function openFolder(app) {
    folderSwap.app = app
    folderSwap.older = windowsOn(app.ws).map(function(w) { return String(w.address) })
    if (folderSwap.older.length === 0) { launchFolder(app); return }
    for (var i = 0; i < folderSwap.older.length; i++)
      lua('hl.dsp.window.close({ window = hl.get_window("address:0x' + folderSwap.older[i].replace(/^0x/, "") + '") })')
    folderSwap.started = Date.now()
    folderSwap.restart()
  }
  function launchFolder(app) {
    Quickshell.execDetached(["bash", "-c",
      'd="$HOME/$1"; if [ ! -e "$d" ] || { [ -d "$d" ] && [ -z "$(ls -A -- "$d")" ]; }; then ' +
      'mkdir -p -- "$d" && for f in "${@:3}"; do mkdir -p -- "$d/$f"; done; fi; ' +
      'exec uwsm-app -- gtk-launch "$2" "$d"',
      "_", app.folder, desktopOf(app) + ".desktop"].concat(app.firstFolders || []))
  }
  Timer {
    id: folderSwap
    property var app: null
    property var older: []
    property real started: 0
    interval: 150
    repeat: true
    onTriggered: {
      Hyprland.refreshToplevels()
      var left = root.windowsOn(app.ws).filter(function(w) { return older.indexOf(String(w.address)) !== -1 })
      if (left.length === 0 || Date.now() - started > 4000) { stop(); root.launchFolder(app) }
    }
  }
  function closeWindow() { lua("hl.dsp.window.close()") }
  function askShutdown() { Quickshell.execDetached(["omarchy-shell", "still.shutdown", "ask"]) }
  function askSerious() { serious.check() }
  function openSettings() { settings.open = !settings.open }

  // Turn display off after 10 minutes idle; wakes cleanly on input.
  readonly property int displayOffSeconds: 600
  IdleMonitor {
    timeout: root.displayOffSeconds
    respectInhibitors: true
    onIsIdleChanged: if (isIdle) root.lua('hl.dsp.dpms({ action = "off" })')
  }

  Settings { id: settings; theme: root }
  Serious { id: serious; theme: root; sidebar: root }

  ShellIpc {
    target: "still.sidebar"
    function checkPage(): void { root.askSerious() }
    function settings(): void { root.openSettings() }
    function screen(): string { return root.windowOpen ? root.currentWs : "home" }
    function state(): string {
      return JSON.stringify({
        screen: root.windowOpen ? root.currentWs : "home",
        checkButton: root.seriousPoint,
        rows: root.rowPoints,
        card: {
          open: serious.open, verdict: serious.verdict, alarming: serious.alarming,
          headline: serious.headline, sentences: serious.sentences, note: serious.noteText,
          rules: serious.rulesText, hidden: !!serious.hidden, closing: serious.closing,
          closeFailed: serious.closeFailed, closeButton: serious.closePoint(), showButton: serious.showPoint()
        }
      })
    }
  }
  property var seriousPoint: [0, 0]
  property var rowPoints: ({})
  function placeRow(key, item) {
    var p = item.mapToItem(null, item.width / 2, item.height / 2)
    var next = Object.assign({}, rowPoints)
    next[key] = [Math.round(p.x), Math.round(p.y)]
    rowPoints = next
  }

  function iconFor(app) {
    var entry = DesktopEntries.byId(desktopOf(app))
    return entry && entry.icon ? Quickshell.iconPath(entry.icon, true) : ""
  }

  readonly property string greeting: {
    var hour = clock.date.getHours()
    if (isDe) return hour < 11 ? "Guten Morgen." : hour < 18 ? "Guten Tag." : "Guten Abend."
    return hour < 12 ? "Good morning." : hour < 18 ? "Good afternoon." : "Good evening."
  }
  SystemClock { id: clock; precision: SystemClock.Minutes }

  component SideRow: Rectangle {
    id: row
    property string label: ""
    property string iconSource: ""
    property string glyph: ""
    property bool current: false
    property bool strong: false
    property string key: ""
    signal clicked()
    onYChanged: if (key) Qt.callLater(function() { root.placeRow(row.key, row) })
    onHeightChanged: if (key) Qt.callLater(function() { root.placeRow(row.key, row) })
    Component.onCompleted: if (key) Qt.callLater(function() { root.placeRow(row.key, row) })
    Component.onDestruction: if (key && root.rowPoints[key]) { var next = Object.assign({}, root.rowPoints); delete next[key]; root.rowPoints = next }
    property int rowH: root.rowHeight
    width: parent ? parent.width : 0
    height: rowH
    radius: 12
    color: strong ? root.accent : current ? root.accentSoft : mouse.containsMouse ? "#ECEAE2" : "transparent"
    border.width: current && !strong ? 2 : 0
    border.color: root.accent

    Image {
      id: icon
      visible: row.iconSource !== ""
      source: row.iconSource
      sourceSize.width: 32
      sourceSize.height: 32
      width: 32
      height: 32
      anchors.left: parent.left
      anchors.leftMargin: 14
      anchors.verticalCenter: parent.verticalCenter
    }
    Text {
      visible: row.iconSource === ""
      text: row.glyph
      textFormat: Text.PlainText
      width: 32
      horizontalAlignment: Text.AlignHCenter
      anchors.left: parent.left
      anchors.leftMargin: 14
      anchors.verticalCenter: parent.verticalCenter
      color: row.strong ? "white" : root.ink
      font.family: root.uiFont
      font.pixelSize: 26
      font.bold: true
    }
    Text {
      text: row.label
      textFormat: Text.PlainText
      anchors.left: parent.left
      anchors.leftMargin: 60
      anchors.right: parent.right
      anchors.rightMargin: 8
      anchors.verticalCenter: parent.verticalCenter
      elide: Text.ElideRight
      color: row.strong ? "white" : root.ink
      font.family: root.uiFont
      font.pixelSize: 21
      font.bold: row.current || row.strong
    }
    MouseArea {
      id: mouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: row.clicked()
    }
  }

  Variants {
    model: Quickshell.screens

    Scope {
      id: perScreen
      required property var modelData

      PanelWindow {
        id: bar
        screen: perScreen.modelData
        readonly property int rows: root.shownApps.length + 4
        readonly property int rowH: Math.max(44, Math.min(root.rowHeight, Math.floor((height - 28 - 52 - 24 - 6 * (rows - 1)) / rows)))
        anchors { left: true; top: true; bottom: true }
        implicitWidth: root.sidebarWidth
        exclusiveZone: root.sidebarWidth
        color: root.paperBg
        WlrLayershell.namespace: "still-sidebar"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        Rectangle {
          anchors.right: parent.right
          width: 1
          height: parent.height
          color: root.line
        }

        Column {
          id: top
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.margins: 14
          spacing: 6

          Text {
            text: "Still"
            textFormat: Text.PlainText
            color: root.ink
            font.family: "Young Serif"
            font.pixelSize: 32
            bottomPadding: 10
            leftPadding: 6
          }
          SideRow {
            rowH: bar.rowH
            key: "home"
            label: root.t("Home", "Start")
            iconSource: Quickshell.iconPath("user-home", true)
            glyph: "⌂"
            current: !root.windowOpen
            onClicked: root.goHome()
          }
          Repeater {
            model: root.shownApps
            delegate: SideRow {
              rowH: bar.rowH
              required property var modelData
              key: modelData.key
              label: modelData.label
              iconSource: root.iconFor(modelData)
              current: root.windowOpen && root.currentWs === modelData.ws
              onClicked: root.open(modelData)
            }
          }
        }

        Column {
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          anchors.margins: 14
          spacing: 6

          SideRow {
            id: seriousRow
            rowH: bar.rowH
            function place() {
              var p = seriousRow.mapToItem(null, seriousRow.width / 2, seriousRow.height / 2)
              root.seriousPoint = [Math.round(p.x), Math.round(p.y)]
            }
            onHeightChanged: Qt.callLater(place)
            onYChanged: Qt.callLater(place)
            Component.onCompleted: Qt.callLater(place)
            label: root.t("Check Page", "Ist das seriös?")
            glyph: "?"
            strong: true
            onClicked: root.askSerious()
          }
          SideRow {
            rowH: bar.rowH
            key: "settings"
            label: root.t("Settings", "Einstellungen")
            iconSource: Quickshell.iconPath("preferences-system", true)
            glyph: "⚙"
            onClicked: root.openSettings()
          }
          SideRow {
            rowH: bar.rowH
            key: "power"
            label: root.t("Power", "Ausschalten")
            iconSource: Quickshell.iconPath("system-shutdown", true)
            glyph: "⏻"
            onClicked: root.askShutdown()
          }
        }
      }

      PanelWindow {
        screen: perScreen.modelData
        visible: root.windowOpen
        anchors { left: true; top: true; right: true }
        implicitHeight: 72
        exclusiveZone: 72
        color: root.paperBg
        WlrLayershell.namespace: "still-close"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        Rectangle {
          anchors.bottom: parent.bottom
          width: parent.width
          height: 1
          color: root.line
        }
        Text {
          anchors.left: parent.left
          anchors.leftMargin: 24
          anchors.right: closeButton.left
          anchors.verticalCenter: parent.verticalCenter
          text: root.currentLabel
          textFormat: Text.PlainText
          elide: Text.ElideRight
          color: root.ink
          font.family: root.uiFont
          font.pixelSize: 24
          font.bold: true
        }
        Rectangle {
          id: closeButton
          anchors.right: parent.right
          anchors.rightMargin: 16
          anchors.verticalCenter: parent.verticalCenter
          width: closeLabel.implicitWidth + 48
          height: 56
          radius: 12
          color: closeMouse.containsMouse ? Qt.darker(root.accent, 1.15) : root.accent
          Text {
            id: closeLabel
            anchors.centerIn: parent
            text: root.t("✕  Close", "✕  Schließen")
            textFormat: Text.PlainText
            color: "white"
            font.family: root.uiFont
            font.pixelSize: 22
            font.bold: true
          }
          MouseArea {
            id: closeMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.closeWindow()
          }
        }
      }

      PanelWindow {
        id: homeWin
        screen: perScreen.modelData
        anchors { left: true; top: true; right: true; bottom: true }
        color: root.ink
        WlrLayershell.namespace: "still-home"
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        property int slideIndex: 0
        property bool showB: false
        property int pending: -1
        property int queued: -1
        property string srcA: ""
        property string srcB: ""
        property bool started: false

        function start() {
          if (started) return
          started = true
          slideIndex = 0
          srcA = root.bgDir + root.slides[0]
          preloadTimer.restart()
        }
        Component.onCompleted: if (settings.worldKnown) start()
        Connections {
          target: settings
          function onWorldKnownChanged() { if (settings.worldKnown) homeWin.start() }
        }
        Timer { interval: 1500; running: !homeWin.started; onTriggered: homeWin.start() }

        function showWorld() {
          if (!started) return
          slideIndex = -1
          pending = -1
          queued = -1
          jumpTo(0)
        }
        Connections {
          target: root
          function onSlidesChanged() { homeWin.showWorld() }
        }

        function jumpTo(idx) {
          if (!started) return
          var target = ((idx % root.slides.length) + root.slides.length) % root.slides.length
          if (fade.running || pending >= 0) { queued = target; return }
          if (target === slideIndex) return
          preloadTimer.stop()
          pending = target
          if (showB) srcA = root.bgDir + root.slides[target]
          else srcB = root.bgDir + root.slides[target]
          flipWhenLoaded()
        }
        function flipWhenLoaded() {
          if (pending < 0) return
          if ((showB ? bgA : bgB).status === Image.Loading) return
          slideIndex = pending
          pending = -1
          showB = !showB
          preloadTimer.restart()
          slideTimer.restart()
        }

        Timer {
          id: slideTimer
          interval: 35000
          running: homeWin.started && !root.windowOpen && root.slides.length > 1
          repeat: true
          onTriggered: homeWin.jumpTo(homeWin.slideIndex + 1)
        }

        Timer {
          id: preloadTimer
          interval: 2800
          repeat: false
          onTriggered: {
            if (homeWin.pending >= 0 || fade.running) return
            var upcoming = (homeWin.slideIndex + 1) % root.slides.length
            if (homeWin.showB) homeWin.srcA = root.bgDir + root.slides[upcoming]
            else homeWin.srcB = root.bgDir + root.slides[upcoming]
          }
        }

        Image {
          id: bgA
          anchors.fill: parent
          source: homeWin.srcA
          fillMode: Image.PreserveAspectCrop
          smooth: true
          asynchronous: true
          cache: true
          z: 0
          onStatusChanged: homeWin.flipWhenLoaded()
        }
        Image {
          id: bgB
          anchors.fill: parent
          source: homeWin.srcB
          fillMode: Image.PreserveAspectCrop
          smooth: true
          asynchronous: true
          cache: true
          z: 1
          opacity: homeWin.showB ? 1.0 : 0.0
          onStatusChanged: homeWin.flipWhenLoaded()
          Behavior on opacity {
            NumberAnimation {
              id: fade
              duration: 2400
              easing.type: Easing.InOutSine
              onRunningChanged: {
                if (running || homeWin.queued < 0) return
                var next = homeWin.queued
                homeWin.queued = -1
                homeWin.jumpTo(next)
              }
            }
          }
        }

        Rectangle {
          z: 2
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          height: 260
          gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0.07, 0.09, 0.07, 0.0) }
            GradientStop { position: 0.50; color: Qt.rgba(0.07, 0.09, 0.07, 0.30) }
            GradientStop { position: 1.0; color: Qt.rgba(0.07, 0.09, 0.07, 0.62) }
          }
        }

        Shape {
          z: 2
          anchors.left: parent.left
          anchors.bottom: parent.bottom
          width: 480
          height: 460
          ShapePath {
            strokeWidth: -1
            fillGradient: RadialGradient {
              centerX: 150; centerY: 330
              focalX: 150; focalY: 330
              centerRadius: 330
              focalRadius: 0
              GradientStop { position: 0.0; color: Qt.rgba(0.05, 0.07, 0.05, 0.50) }
              GradientStop { position: 0.5; color: Qt.rgba(0.05, 0.07, 0.05, 0.36) }
              GradientStop { position: 1.0; color: Qt.rgba(0.05, 0.07, 0.05, 0.0) }
            }
            startX: 0; startY: 0
            PathLine { x: 480; y: 0 }
            PathLine { x: 480; y: 460 }
            PathLine { x: 0; y: 460 }
            PathLine { x: 0; y: 0 }
          }
        }

        Column {
          z: 3
          anchors.left: parent.left
          anchors.leftMargin: 44
          anchors.bottom: parent.bottom
          anchors.bottomMargin: 40
          spacing: 2

          Text {
            text: Qt.formatTime(clock.date, "HH:mm")
            textFormat: Text.PlainText
            color: "#FFFFFF"
            font.family: root.uiFont
            font.pixelSize: 64
            font.weight: Font.Light
            style: Text.Outline
            styleColor: Qt.rgba(0, 0, 0, 0.32)
          }
          Text {
            text: Qt.locale(root.isDe ? "de_DE" : "en_US").toString(clock.date, root.isDe ? "dddd, d. MMMM" : "dddd, MMMM d")
            textFormat: Text.PlainText
            color: Qt.rgba(0.965, 0.961, 0.941, 0.92)
            font.family: root.uiFont
            font.pixelSize: 21
            style: Text.Outline
            styleColor: Qt.rgba(0, 0, 0, 0.35)
          }
          Text {
            text: root.greeting
            textFormat: Text.PlainText
            color: "#FFFFFF"
            font.family: "Young Serif"
            font.pixelSize: 42
            topPadding: 4
            style: Text.Outline
            styleColor: Qt.rgba(0, 0, 0, 0.35)
          }
        }

        Row {
          z: 3
          anchors.right: parent.right
          anchors.rightMargin: 36
          anchors.bottom: parent.bottom
          anchors.bottomMargin: 48
          spacing: 10
          Repeater {
            model: root.slides.length
            delegate: Rectangle {
              id: slideDot
              required property int index
              width: homeWin.slideIndex === slideDot.index ? 26 : 9
              height: 9
              radius: 5
              color: homeWin.slideIndex === slideDot.index ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.45)
              Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.InOutQuad } }
              Behavior on color { ColorAnimation { duration: 260 } }
              MouseArea {
                anchors.fill: parent
                anchors.margins: -6
                cursorShape: Qt.PointingHandCursor
                onClicked: homeWin.jumpTo(slideDot.index)
              }
            }
          }
        }
      }
    }
  }
}
