import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// A setting with a few choices: its label, and a button showing the current choice that steps to the next on click
// (right-click steps back). `options` is [{ value, label }]; the caller writes `picked(value)` to the setting.
Item {
  id: row
  property string label: ""
  property string value: ""
  property var options: []
  signal picked(string value)

  implicitHeight: Math.max(labelText.implicitHeight, choice.implicitHeight)

  function indexOfValue() {
    for (var i = 0; i < options.length; i++) if (String(options[i].value) === value) return i
    return 0
  }
  function step(by) {
    if (!options.length) return
    var i = (indexOfValue() + by + options.length) % options.length
    row.picked(String(options[i].value))
  }

  Text {
    id: labelText
    anchors.left: parent.left
    anchors.right: choice.left
    anchors.rightMargin: Style.space(8)
    anchors.verticalCenter: parent.verticalCenter
    textFormat: Text.PlainText
    elide: Text.ElideRight
    text: row.label
    color: Commons.Color.popups.text
    font.family: Style.font.family
    font.pixelSize: Style.font.bodySmall
  }

  Button {
    id: choice
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    bordered: true
    foreground: Commons.Color.popups.text
    fontSize: Style.font.bodySmall
    text: row.options.length ? String(row.options[row.indexOfValue()].label) : row.value
    onClicked: row.step(1)
    onRightClicked: row.step(-1)
  }
}
