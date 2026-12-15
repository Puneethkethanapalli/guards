import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// A number setting as a slider: its label and value on one line, the slider under them. The slider steps through
// `stops` (ascending), so long ranges like seconds stay easy to set; a value set elsewhere that isn't a stop still
// shows as itself, with the knob at the nearest stop. Writes only when the drag ends.
Item {
  id: row
  property var w: null
  property string key: ""
  property int fallback: 0
  property string label: ""
  property var stops: []
  // How to show a value: "percent", "seconds" or "hours". `zeroText` replaces 0 when set.
  property string unit: "seconds"
  property string zeroText: ""
  property var tr: null

  readonly property int current: w ? w.cfgInt(key, fallback) : fallback
  readonly property int shown: slider.dragging ? stops[Math.round(slider.liveValue)] : current

  function nearest(v) {
    var best = 0
    for (var i = 1; i < stops.length; i++) if (Math.abs(stops[i] - v) < Math.abs(stops[best] - v)) best = i
    return best
  }
  function t(k, n) { return tr ? tr.t(k).arg(Commons.I18n.formatNumber(n)) : String(n) }
  function format(v) {
    if (v === 0 && zeroText !== "") return zeroText
    if (unit === "percent") return t("unit.pct", v)
    if (unit === "hours") return v >= 24 && v % 24 === 0 ? t("unit.d", v / 24) : t("unit.h", v)
    if (v < 60) return t("unit.s", v)
    if (v < 3600 || v % 3600 !== 0) return v % 60 === 0 ? t("unit.min", v / 60) : t("unit.min", Math.round(v / 6) / 10)
    return t("unit.h", v / 3600)
  }

  implicitHeight: head.implicitHeight + slider.implicitHeight

  Item {
    id: head
    width: parent.width
    implicitHeight: Math.max(labelText.implicitHeight, valueText.implicitHeight)
    Text {
      id: labelText
      anchors.left: parent.left
      anchors.right: valueText.left
      anchors.rightMargin: Style.space(8)
      textFormat: Text.PlainText
      elide: Text.ElideRight
      text: row.label
      color: Commons.Color.popups.text
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
    }
    Text {
      id: valueText
      anchors.right: parent.right
      textFormat: Text.PlainText
      text: row.format(row.shown)
      color: slider.dragging ? Commons.Color.accent : Commons.Color.popups.text
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
      font.bold: true
    }
  }

  PanelSlider {
    id: slider
    anchors.top: head.bottom
    width: parent.width
    minimum: 0
    maximum: Math.max(1, row.stops.length - 1)
    step: 1
    integer: true
    value: row.nearest(row.current)
    trackColor: Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.18)
    fillColor: Commons.Color.accent
    knobColor: Commons.Color.popups.text
    tickColor: Commons.Color.popups.background
    onReleased: function(v) {
      var next = row.stops[Math.round(v)]
      if (row.w && next !== row.current) row.w.setConfig(row.key, next)
    }
  }
}
