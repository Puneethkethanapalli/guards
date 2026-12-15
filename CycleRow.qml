import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// A setting with a few choices: its label, and a button showing the current choice that steps to the next on click
// (right-click steps back). `options` is [{ value, label, disabled, note }]; a disabled choice is skipped, and when it
// is the current one it shows greyed with its note. The caller writes `picked(value)` to the setting.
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
  readonly property var current: options.length ? options[indexOfValue()] : null
  readonly property bool currentDisabled: !!(current && current.disabled)
  function step(by) {
    if (!options.length) return
    var i = indexOfValue()
    for (var n = 0; n < options.length; n++) {
      i = (i + by + options.length) % options.length
      if (!options[i].disabled) { row.picked(String(options[i].value)); return }
    }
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
    text: row.current ? String(row.current.label) + (row.currentDisabled && row.current.note ? " · " + row.current.note : "") : row.value
    opacity: row.currentDisabled ? 0.45 : 1
    onClicked: row.step(1)
    onRightClicked: row.step(-1)
  }
}
