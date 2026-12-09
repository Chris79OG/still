import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Ui

// Still: centered overlay card drawn cleanly above everything (Settings, Check Page).
OverlayWindow {
  id: card

  property var theme: null
  property string namespaceName: "still-card"
  property int cardWidth: 620
  property color frame: theme ? theme.accent : "#2448A6"
  default property alias content: column.data
  signal dismissed()

  WlrLayershell.namespace: namespaceName

  Rectangle {
    anchors.fill: parent
    color: Qt.rgba(0.09, 0.15, 0.12, 0.55)
    MouseArea { anchors.fill: parent; onClicked: card.dismissed() }
  }

  Rectangle {
    anchors.centerIn: parent
    width: Math.min(parent.width - 64, card.cardWidth)
    height: column.implicitHeight + 64
    scale: Math.min(1, (parent.height - 32) / height)
    radius: 20
    color: card.theme ? card.theme.paperBg : "#F6F5F0"
    border.width: 3
    border.color: card.frame
    MouseArea { anchors.fill: parent }

    Column {
      id: column
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: 32
      spacing: 16
    }
  }

  Item {
    anchors.fill: parent
    focus: card.shown
    Keys.onEscapePressed: card.dismissed()
  }
}
