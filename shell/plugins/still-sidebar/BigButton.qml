import QtQuick

// Calm, legible action button: 60 px tall, clear label, one click.
Rectangle {
  id: button
  property var theme: null
  property string label: ""
  property bool primary: false
  property bool danger: false
  signal clicked()

  implicitWidth: text.implicitWidth + 56
  implicitHeight: 60
  radius: 12
  readonly property color base: danger ? "#A32720" : primary ? (theme ? theme.accent : "#2448A6") : "#FFFFFF"
  color: mouse.containsMouse ? Qt.darker(base, primary || danger ? 1.15 : 1.04) : base
  border.width: primary || danger ? 0 : 2
  border.color: theme ? theme.accent : "#2448A6"

  Text {
    id: text
    anchors.centerIn: parent
    text: button.label
    textFormat: Text.PlainText
    color: button.primary || button.danger ? "white" : (button.theme ? button.theme.accent : "#2448A6")
    font.family: button.theme ? button.theme.uiFont : ""
    font.pixelSize: 21
    font.bold: true
  }
  MouseArea {
    id: mouse
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: button.clicked()
  }
}
