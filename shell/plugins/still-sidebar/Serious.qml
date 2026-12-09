import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Still: one-click "Check Page" shield.
// Instantly hides the active window onto a hidden workspace and mutes audio before evaluating the
// window title offline via page-check. Restores prior mute state cleanly once closed or returned.
Item {
  id: serious
  property var theme: null
  property var sidebar: null
  readonly property bool isDe: theme ? theme.isDe : false
  function t(en, de) { return isDe ? de : en }
  readonly property string engine: decodeURIComponent(String(Qt.resolvedUrl("page-check")).replace(/^file:\/\//, ""))

  property bool open: false
  property var hidden: null
  property string verdict: ""
  readonly property bool alarming: verdict === "warn"
  property string headline: ""
  property var sentences: []
  property bool priorMuted: false
  property bool closing: false
  property bool closeFailed: false
  readonly property int closeSeconds: 6

  readonly property string noteText: !hidden ? ""
    : closeFailed ? t(
        "The window did not close right away. It remains hidden and muted — try closing it once more.",
        "Die Seite geht gerade nicht zu. Sie bleibt versteckt und stumm. Versuch es noch einmal."
      )
    : closing ? t("Closing the page…", "Ich schließe die Seite …")
    : alarming ? t("The page has been hidden and muted.", "Ich habe die Seite versteckt und stumm geschaltet.")
    : t("The page is paused for a moment. You decide what happens next.", "Die Seite ist kurz pausiert. Du entscheidest, wie es weitergeht.")

  readonly property string rulesText: t(
    "Never call a phone number shown on a pop-up. Never share a code. Never install unexpected remote software.",
    "Ruf keine Nummer an, die eine Seite dir zeigt. Gib niemandem einen Code. Installier nichts."
  ) + (alarming ? t(" Real tech support never calls you out of the blue.", " Echte Hilfe ruft dich nie aus dem Nichts an.") : "")

  function lua(expression) { if (sidebar) sidebar.lua(expression) }
  function bare(address) { var a = String(address || ""); return a.indexOf("0x") === 0 ? a.slice(2) : a }
  function selector(address) { return 'hl.get_window("address:0x' + bare(address) + '")' }
  function present(address) {
    var want = bare(address)
    var list = Hyprland.toplevels.values
    for (var i = 0; i < list.length; i++) if (bare(list[i].address) === want) return true
    return false
  }

  function check() {
    if (open) return
    var windows = sidebar ? sidebar.windowsOn(sidebar.currentWs) : []
    if (windows.length === 0) {
      hidden = null
      show("none",
        t("No page is open right now.", "Gerade ist keine Seite offen."),
        [t("If someone is pressuring you over the phone, hang up calmly and verify independently.",
           "Wenn dich jemand am Telefon drängt: Leg in Ruhe auf und prüf es unabhängig.")]
      )
      return
    }
    var w = windows[windows.length - 1]
    hidden = {
      address: w.address,
      ws: sidebar.currentWs,
      title: String(w.title || ""),
      appClass: w.wayland ? String(w.wayland.appId || "") : ""
    }
    closing = false
    closeFailed = false
    lua('hl.dsp.window.move({ workspace = "special:hidden", follow = false, window = ' + selector(hidden.address) + ' })')
    mute.running = true
    show("wait", t("One moment…", "Einen Moment …"), [])
    ask.command = ["bash", "-c", 'printf "%s" "$1" | timeout 3 python3 -I "$2"', "_", hidden.title, engine]
    ask.running = true
  }

  function show(kind, head, lines) {
    verdict = kind
    headline = head
    sentences = lines
    open = true
  }

  function calm(head, advice) {
    show("calm",
      head || t("Nothing suspicious stands out.", "Hier fällt nichts Verdächtiges auf."),
      advice ? [advice] : [t("If something still feels off, check the address bar or ask your assistant.",
                             "Wenn dir trotzdem etwas komisch vorkommt, schau kurz in die Adresszeile oder frag deinen Assistenten.")]
    )
  }
  function unchecked() {
    show("unchecked",
      t("Could not inspect this page right now.", "Ich kann diese Seite gerade nicht prüfen."),
      [t("The three rules below always apply.", "Die drei Regeln unten gelten immer.")]
    )
  }

  function read(text) {
    try {
      var answer = JSON.parse(text)
      var clean = function(s, n) { return String(s || "").replace(/[\u0000-\u001f<>]/g, "").slice(0, n) }
      var advice = clean(answer.advice, 600)
      if (answer.status === "warn") show("warn", clean(answer.title, 80) || t("Pause — take a closer look", "Vorsicht – halte kurz an"), advice ? [advice] : [])
      else if (answer.status === "calm") calm(clean(answer.title, 80), advice)
      else if (typeof answer.status === "string" && answer.status !== "") calm("", "")
      else unchecked()
    } catch (e) {
      unchecked()
    }
  }

  function pointOf(button) {
    if (!open || !button.visible) return [0, 0]
    var p = button.mapToItem(null, button.width / 2, button.height / 2)
    return [Math.round(p.x), Math.round(p.y)]
  }
  function closePoint() { return pointOf(closePage) }
  function showPoint() { return pointOf(showPage) }

  function giveSoundBack() {
    Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", priorMuted ? "1" : "0"])
  }
  function done() {
    hidden = null
    closing = false
    closeFailed = false
    open = false
  }

  function closeIt() {
    if (!hidden || closing) return
    closing = true
    closeFailed = false
    lua("hl.dsp.window.close({ window = " + selector(hidden.address) + " })")
    closeWatch.started = Date.now()
    closeWatch.start()
  }
  Timer {
    id: closeWatch
    property real started: 0
    interval: 300
    repeat: true
    onTriggered: {
      Hyprland.refreshToplevels()
      if (!serious.hidden || !serious.present(serious.hidden.address)) {
        stop()
        serious.giveSoundBack()
        serious.done()
      } else if (Date.now() - started > serious.closeSeconds * 1000) {
        stop()
        serious.closing = false
        serious.closeFailed = true
      }
    }
  }

  function showAgain() {
    if (closing) return
    if (hidden) {
      lua('hl.dsp.window.move({ workspace = "name:' + hidden.ws + '", follow = true, window = ' + selector(hidden.address) + ' })')
      giveSoundBack()
    }
    done()
  }

  Process {
    id: mute
    command: ["bash", "-c", "wpctl get-volume @DEFAULT_AUDIO_SINK@; wpctl set-mute @DEFAULT_AUDIO_SINK@ 1"]
    stdout: StdioCollector { onStreamFinished: serious.priorMuted = text.indexOf("MUTED") !== -1 }
  }

  Process {
    id: ask
    stdout: StdioCollector { onStreamFinished: serious.read(text) }
    onExited: function(code) { if (serious.verdict === "wait") serious.unchecked() }
  }

  Card {
    theme: serious.theme
    namespaceName: "still-check"
    shown: serious.open
    cardWidth: 680
    frame: serious.alarming ? "#A32720" : serious.theme.accent
    onDismissed: if (!serious.hidden) serious.showAgain()

    Text {
      text: serious.t("Check Page", "Ist das seriös?")
      textFormat: Text.PlainText
      color: serious.theme.inkSoft
      font.family: serious.theme.uiFont
      font.pixelSize: 20
      font.bold: true
    }
    Text {
      width: parent.width
      wrapMode: Text.WordWrap
      text: serious.headline
      textFormat: Text.PlainText
      color: serious.alarming ? "#A32720" : serious.theme.ink
      font.family: "Young Serif"
      font.pixelSize: 38
    }
    Repeater {
      model: serious.sentences
      delegate: Text {
        required property var modelData
        width: parent ? parent.width : 0
        wrapMode: Text.WordWrap
        text: modelData
        textFormat: Text.PlainText
        color: serious.theme.ink
        font.family: serious.theme.uiFont
        font.pixelSize: 22
      }
    }
    Text {
      visible: !!serious.hidden
      width: parent.width
      wrapMode: Text.WordWrap
      text: serious.noteText
      textFormat: Text.PlainText
      color: serious.theme.ink
      font.family: serious.theme.uiFont
      font.pixelSize: 22
      font.bold: true
    }
    Rectangle {
      visible: serious.alarming || serious.verdict === "unchecked"
      width: parent.width
      height: rules.implicitHeight + 32
      radius: 12
      color: "#FFFFFF"
      border.width: 1
      border.color: serious.theme.line
      Text {
        id: rules
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.margins: 16
        wrapMode: Text.WordWrap
        text: serious.rulesText
        textFormat: Text.PlainText
        color: serious.theme.ink
        font.family: serious.theme.uiFont
        font.pixelSize: 21
      }
    }
    Row {
      spacing: 16
      visible: !serious.closing && serious.verdict !== "wait"
      layoutDirection: serious.alarming || serious.closeFailed ? Qt.LeftToRight : Qt.RightToLeft
      BigButton {
        id: closePage
        visible: !!serious.hidden
        theme: serious.theme
        primary: serious.alarming || serious.closeFailed
        label: serious.closeFailed
          ? serious.t("Try again", "Noch einmal versuchen")
          : serious.t("Close page", "Seite schließen")
        onClicked: serious.closeIt()
      }
      BigButton {
        id: showPage
        visible: !!serious.hidden
        theme: serious.theme
        primary: !serious.alarming && !serious.closeFailed
        label: serious.t("Show page again", "Seite wieder zeigen")
        onClicked: serious.showAgain()
      }
      BigButton {
        visible: !serious.hidden
        theme: serious.theme
        primary: true
        label: serious.t("OK", "Gut")
        onClicked: serious.showAgain()
      }
    }
  }
}
