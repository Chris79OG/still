import QtQuick
import Quickshell
import Quickshell.Io

// Still: clean settings card — Display scale, Scenes, Volume, Brightness, Wi-Fi, Printer,
// plus direct access to Omarchy's full menu ("More").
Item {
  id: settings
  property var theme: null
  property bool open: false
  readonly property bool isDe: theme ? theme.isDe : false
  function t(en, de) { return isDe ? de : en }

  readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/still"
  readonly property var sizes: [
    { label: t("Normal", "Normal"), scale: "1" },
    { label: t("Large", "Größer"), scale: "1.25" },
    { label: t("Largest", "Am größten"), scale: "1.6" }
  ]
  property string size: "1"
  readonly property var worlds: [
    { label: t("Meadow", "Wiese"), key: "meadow" },
    { label: t("Lake", "See"), key: "lake" },
    { label: t("Winter", "Winter"), key: "winter" }
  ]
  property string world: "meadow"
  property bool worldKnown: false
  property int volume: -1
  property bool muted: false
  property int brightness: -1
  property string printer: ""

  readonly property string scanDesktop: {
    var entry = DesktopEntries.byId("org.gnome.SimpleScan") || DesktopEntries.byId("simple-scan")
    return entry ? entry.id : ""
  }

  function refresh() {
    volumeRead.running = true
    brightnessRead.running = true
    printerRead.running = true
  }
  onOpenChanged: if (open) refresh()

  function run(argv) { Quickshell.execDetached(argv) }
  function setSize(scale) {
    size = scale
    run(["omarchy-hyprland-monitor-scaling", scale])
    run(["bash", "-c", 'mkdir -p "$1" && printf "%s\\n" "$2" > "$1/scale"', "_", stateDir, scale])
  }
  function setWorld(key) {
    world = key
    run(["bash", "-c", 'mkdir -p "$1" && printf "%s\\n" "$2" > "$1/scene"', "_", stateDir, key])
  }
  function changeVolume(step) {
    volumeSet.command = ["wpctl", "set-volume", "-l", "1", "@DEFAULT_AUDIO_SINK@", step]
    volumeSet.running = true
  }
  function changeBrightness(step) {
    brightnessSet.command = ["brightnessctl", "-q", "set", step]
    brightnessSet.running = true
  }

  FileView {
    path: settings.stateDir + "/scale"
    printErrors: false
    onLoaded: {
      var value = text().trim()
      for (var i = 0; i < settings.sizes.length; i++) {
        if (settings.sizes[i].scale === value && value !== "1") {
          settings.size = value
          settings.run(["omarchy-hyprland-monitor-scaling", value])
        }
      }
    }
  }

  FileView {
    path: settings.stateDir + "/scene"
    printErrors: false
    onLoaded: {
      var value = text().trim()
      for (var i = 0; i < settings.worlds.length; i++) {
        if (settings.worlds[i].key === value) settings.world = value
      }
      settings.worldKnown = true
    }
    onLoadFailed: settings.worldKnown = true
  }

  Process {
    id: volumeRead
    command: ["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"]
    stdout: StdioCollector {
      onStreamFinished: {
        var m = /Volume:\s*([0-9.]+)/.exec(text)
        settings.volume = m ? Math.round(parseFloat(m[1]) * 100) : -1
        settings.muted = text.indexOf("MUTED") !== -1
      }
    }
  }
  Process { id: volumeSet; onExited: volumeRead.running = true }
  Process {
    id: brightnessRead
    command: ["bash", "-c", "brightnessctl -m -c backlight 2>/dev/null | head -1 | cut -d, -f4"]
    stdout: StdioCollector {
      onStreamFinished: { var v = parseInt(text); settings.brightness = isNaN(v) ? -1 : v }
    }
  }
  Process { id: brightnessSet; onExited: brightnessRead.running = true }
  Process {
    id: printerRead
    command: ["bash", "-c", "d=$(LANG=C lpstat -d 2>/dev/null | sed -n 's/^system default destination: //p'); [ -n \"$d\" ] || d=$(LANG=C lpstat -e 2>/dev/null | head -1); printf '%s' \"$d\""]
    stdout: StdioCollector { onStreamFinished: settings.printer = text.trim() }
  }

  component Line: Item {
    property alias label: name.text
    default property alias controls: box.data
    width: parent ? parent.width : 0
    height: 60
    Text {
      id: name
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      width: 170
      textFormat: Text.PlainText
      color: settings.theme.ink
      font.family: settings.theme.uiFont
      font.pixelSize: 22
      font.bold: true
    }
    Row {
      id: box
      anchors.left: name.right
      anchors.verticalCenter: parent.verticalCenter
      spacing: 12
    }
  }
  component Value: Text {
    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
    width: 90
    horizontalAlignment: Text.AlignHCenter
    textFormat: Text.PlainText
    color: settings.theme.ink
    font.family: settings.theme.uiFont
    font.pixelSize: 22
  }

  Card {
    theme: settings.theme
    namespaceName: "still-settings"
    shown: settings.open
    cardWidth: 700
    onDismissed: settings.open = false

    Text {
      text: settings.t("Settings", "Einstellungen")
      textFormat: Text.PlainText
      color: settings.theme.ink
      font.family: "Young Serif"
      font.pixelSize: 36
      bottomPadding: 6
    }
    Line {
      label: settings.t("Scale", "Größe")
      Repeater {
        model: settings.sizes
        delegate: BigButton {
          required property var modelData
          theme: settings.theme
          label: modelData.label
          primary: settings.size === modelData.scale
          onClicked: settings.setSize(modelData.scale)
        }
      }
    }
    Line {
      label: settings.t("Scenes", "Bilder")
      Repeater {
        model: settings.worlds
        delegate: BigButton {
          required property var modelData
          theme: settings.theme
          label: modelData.label
          primary: settings.world === modelData.key
          onClicked: settings.setWorld(modelData.key)
        }
      }
    }
    Line {
      label: settings.t("Volume", "Lautstärke")
      BigButton { theme: settings.theme; label: settings.t("Quieter", "Leiser"); onClicked: settings.changeVolume("10%-") }
      Value { text: settings.volume < 0 ? "–" : settings.muted ? settings.t("muted", "stumm") : settings.volume + " %" }
      BigButton { theme: settings.theme; label: settings.t("Louder", "Lauter"); onClicked: settings.changeVolume("10%+") }
    }
    Line {
      visible: settings.brightness >= 0
      label: settings.t("Brightness", "Helligkeit")
      BigButton { theme: settings.theme; label: settings.t("Dimmer", "Dunkler"); onClicked: settings.changeBrightness("10%-") }
      Value { text: settings.brightness + " %" }
      BigButton { theme: settings.theme; label: settings.t("Brighter", "Heller"); onClicked: settings.changeBrightness("10%+") }
    }
    Line {
      label: settings.t("Wi-Fi", "WLAN")
      BigButton {
        theme: settings.theme
        label: settings.t("Choose Wi-Fi", "WLAN wählen")
        onClicked: { settings.open = false; settings.run(["omarchy-shell", "omarchy.network", "open"]) }
      }
    }
    Line {
      label: settings.t("Printer", "Drucker")
      Text {
        anchors.verticalCenter: parent.verticalCenter
        width: scanButton.visible ? 300 : 460
        wrapMode: Text.WordWrap
        textFormat: Text.PlainText
        text: settings.printer
          ? settings.printer.replace(/_/g, " ") + settings.t(" is ready.", " ist bereit.")
          : settings.t("Network printers are discovered automatically.", "Drucker im WLAN werden von selbst gefunden.")
        color: settings.theme.ink
        font.family: settings.theme.uiFont
        font.pixelSize: 21
      }
      BigButton {
        id: scanButton
        visible: settings.scanDesktop !== ""
        theme: settings.theme
        label: settings.t("Scan", "Scannen")
        onClicked: { settings.open = false; settings.run(["uwsm-app", "--", "gtk-launch", settings.scanDesktop + ".desktop"]) }
      }
    }
    Item { width: 1; height: 4 }
    Row {
      spacing: 12
      BigButton {
        theme: settings.theme
        primary: true
        label: settings.t("Done", "Fertig")
        onClicked: settings.open = false
      }
      BigButton {
        theme: settings.theme
        label: settings.t("More", "Mehr")
        onClicked: { settings.open = false; settings.run(["omarchy-menu", "toggle", "root"]) }
      }
    }
  }
}
