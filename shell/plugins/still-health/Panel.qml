import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Still: quiet status dot. Silent unless something genuinely needs attention:
// - disk space nearly full (checked via df every 10 minutes), or
// - disk SMART reports failing (written by still-smart.timer to /run/still/smart).
// Also owns the clean shutdown confirmation prompt triggered by the power button.
Panel {
  id: root
  moduleName: "still.health"
  ipcTarget: "still.health"

  readonly property bool isDe: (Quickshell.env("LANG") || Qt.locale().name || "").toLowerCase().indexOf("de") === 0
  function t(en, de) { return isDe ? de : en }

  readonly property int fullAttention: 90
  readonly property int fullUrgent: 97

  property real diskSize: 0
  property real diskFree: 0
  property string smart: ""
  property bool asking: false

  readonly property int usedPercent: diskSize > 0 ? Math.round(100 * (diskSize - diskFree) / diskSize) : 0
  readonly property string freeText: {
    var gb = diskFree / 1e9
    if (gb >= 10) return Math.round(gb) + " GB"
    if (gb >= 1) return (isDe ? gb.toFixed(1).replace(".", ",") : gb.toFixed(1)) + " GB"
    return Math.round(diskFree / 1e6) + " MB"
  }

  readonly property string level: smart === "failing" || usedPercent >= fullUrgent ? "urgent"
    : usedPercent >= fullAttention ? "attention"
    : "ok"
  readonly property var sentences: {
    var out = []
    if (smart === "failing")
      out.push(t(
        "Your drive is reporting hardware errors. Copy your important files to another drive soon.",
        "Die Festplatte meldet, dass sie Fehler hat. Deine Sachen sollten bald auf einen anderen Speicher kopiert werden."
      ))
    if (usedPercent >= fullAttention)
      out.push(t(
        "Storage is nearly full: " + freeText + " left. New photos, documents, and updates need room. Old files in Downloads can often be cleared.",
        "Der Speicher ist fast voll: noch " + freeText + " frei. Neue Bilder, Briefe und Updates brauchen Platz. Was im Ordner Downloads liegt, kann oft weg."
      ))
    return out
  }
  readonly property color dotColor: level === "ok" ? "#3f9b6b" : level === "attention" ? "#d9a23b" : "#c8553d"
  readonly property string title: level === "ok" ? t("All good", "Alles in Ordnung")
    : level === "attention" ? t("Storage is getting low", "Der Speicher wird knapp")
    : t("Something needs attention", "Der Computer meldet etwas Wichtiges")
  readonly property string word: level === "ok" ? "" : level === "attention" ? t("Notice", "Hinweis") : t("Important", "Wichtig")

  Process {
    id: df
    command: ["df", "-B1", "--output=size,avail", "/"]
    stdout: StdioCollector {
      onStreamFinished: {
        var m = /(\d+)\s+(\d+)\s*$/.exec(text.trim())
        if (m) { root.diskSize = parseFloat(m[1]); root.diskFree = parseFloat(m[2]) }
      }
    }
  }
  FileView {
    id: smartFile
    path: "/run/still/smart"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: { var v = text().trim(); root.smart = v === "failing" ? "failing" : v === "ok" ? "ok" : "" }
    onLoadFailed: root.smart = ""
  }
  Timer {
    interval: 600000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: { df.running = true; smartFile.reload() }
  }

  TextMetrics { id: labelWidth; text: root.word; font.family: root.bar ? root.bar.fontFamily : ""; font.pixelSize: Style.bar.iconFont }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    tooltipText: root.level === "ok" ? root.t("All good", "Alles in Ordnung") : ""
    labelText: root.word
    slotSize: Style.bar.iconSlot + (root.word ? labelWidth.advanceWidth + Style.space(8) : 0)
    iconComponent: Component {
      Item {
        Rectangle {
          readonly property real size: Math.round(button.iconSize * (root.level === "ok" ? 0.6 : 0.9))
          width: size
          height: size
          radius: size / 2
          x: (parent.width - width) / 2
          y: (parent.height - height) / 2
          color: root.dotColor
          Behavior on color { ColorAnimation { duration: Style.duration(200) } }
        }
      }
    }
    onPressed: function(b) { root.toggle() }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(360))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    content: PanelKeyCatcher {
      anchors.fill: parent
      implicitHeight: column.implicitHeight
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Column {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Style.space(14)

        Item {
          width: parent.width
          implicitHeight: Math.max(bigDot.height, heading.implicitHeight)

          Rectangle {
            id: bigDot
            width: Style.space(28)
            height: width
            radius: width / 2
            color: root.dotColor
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
          }
          Text {
            id: heading
            anchors.left: bigDot.right
            anchors.leftMargin: Style.space(14)
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: root.title
            color: root.bar.foreground
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.title
            font.bold: true
            wrapMode: Text.WordWrap
          }
        }

        Repeater {
          model: root.sentences
          delegate: Text {
            required property var modelData
            width: column.width
            textFormat: Text.PlainText
            text: modelData
            color: root.bar.foreground
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.body
            wrapMode: Text.WordWrap
          }
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: root.level === "ok"
            ? root.t("Plenty of free space, and the drive looks healthy.", "Der Speicher hat genug Platz, die Festplatte ist gesund.")
            : root.t("You can keep working normally.", "Du kannst ganz normal weiterarbeiten.")
          color: Qt.darker(root.bar.foreground, 1.4)
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
        }
      }
    }
  }

  ShellIpc {
    target: "still.dot"
    function level(): string { return root.level }
    function words(): string { return JSON.stringify({ word: root.word, title: root.title, sentences: root.sentences, used: root.usedPercent, smart: root.smart }) }
  }

  ShellIpc {
    target: "still.shutdown"
    function ask(): void { root.asking = true }
  }

  Process {
    id: shutdown
    command: ["omarchy-system", "shutdown"]
  }

  OverlayWindow {
    shown: root.asking
    WlrLayershell.namespace: "still-shutdown"

    FocusScope {
      anchors.fill: parent
      focus: true

      ConfirmDialog {
        id: confirm
        anchors.fill: parent
        opened: root.asking
        focus: true
        message: root.t("Shut down computer?", "Computer ausschalten?")
        cancelText: root.t("Cancel", "Abbrechen")
        confirmText: root.t("Shut down", "Ausschalten")
        selectedIndex: 0
        background: Commons.Color.menu.background
        foreground: Commons.Color.menu.text
        scrim: Commons.Color.menu.scrim
        selectedBackground: Commons.Color.menu.selectedBackground
        selectedText: Commons.Color.menu.selectedText
        onCanceled: root.asking = false
        onConfirmed: { root.asking = false; shutdown.running = true }
        Keys.priority: Keys.BeforeItem
        Keys.onPressed: function(event) { if (confirm.handleKey(event)) event.accepted = true }
      }
    }
  }
}
