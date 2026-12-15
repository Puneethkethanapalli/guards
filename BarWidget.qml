import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Guards: three switches for unattended runs, each a user systemd unit run by bin/guards.
// Click opens the card; right-click turns all on, or all off when any is on.
BarWidget {
  id: root
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  readonly property string cli: String(Qt.resolvedUrl("bin/guards")).replace(/^file:\/\//, "")
  readonly property var guardNames: ["lid", "oled", "profile"]

  property var status: ({})
  property bool popupOpen: false
  property string pending: ""
  function close() { popupOpen = false }

  function guardOn(name) {
    var g = status.guards && status.guards[name]
    return !!g && (g.state === "active" || g.state === "activating")
  }
  function lastLine(name) {
    var g = status.guards && status.guards[name]
    return g && typeof g.last === "string" ? g.last.slice(0, 160) : ""
  }
  readonly property int onCount: (guardOn("lid") ? 1 : 0) + (guardOn("oled") ? 1 : 0) + (guardOn("profile") ? 1 : 0)

  function refresh() { if (!statusProc.running) statusProc.running = true }
  function act(verb, name) {
    if (actionProc.running) return
    root.pending = name
    actionProc.command = ["bash", root.cli, verb, name]
    actionProc.running = true
  }

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  Process {
    id: statusProc
    command: ["bash", root.cli, "status"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try { root.status = JSON.parse(text) } catch (e) { console.warn("guards: bad status: " + e) }
      }
    }
  }

  Process {
    id: actionProc
    onExited: function(exitCode) {
      if (exitCode !== 0) root.bar.run("omarchy-notification-send 'Guards' " + JSON.stringify(strings.t("notify.failed").arg(root.pending)))
      root.pending = ""
      root.refresh()
    }
  }

  // One systemctl and journalctl round every 10 s keeps the icon true to units started or ended elsewhere.
  Timer {
    interval: root.popupOpen ? 3000 : 10000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.onCount === 0 ? "󰒙" : root.onCount === 3 ? "󰕥" : "󰞀"
    tooltipText: strings.t("tooltip").arg(root.onCount)
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) root.act(root.onCount > 0 ? "stop" : "start", "all")
      else { root.popupOpen = !root.popupOpen; if (root.popupOpen) root.refresh() }
    }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(340))
    contentHeight: popup.fittedContentHeight(column.implicitHeight)

    Column {
      id: column
      width: parent.width
      spacing: Style.space(8)

      Text {
        textFormat: Text.PlainText
        text: strings.t("title")
        color: Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.subtitle
        font.bold: true
      }

      Text {
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        visible: root.status.battery !== undefined
        text: (root.status.onBattery ? strings.t("power.battery") : strings.t("power.charger"))
                .arg(Commons.I18n.formatNumber(root.status.battery || 0))
              + (root.status.profile ? " · " + strings.t("power.profile").arg(String(root.status.profile).slice(0, 32)) : "")
        color: root.status.onBattery ? Commons.Color.accent : Commons.Color.popups.text
        opacity: root.status.onBattery ? 1 : 0.7
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      Repeater {
        model: root.guardNames
        Toggle {
          required property string modelData
          width: column.width
          foreground: Commons.Color.popups.text
          label: strings.t(modelData + ".label")
          description: root.guardOn(modelData) && root.lastLine(modelData).length > 0
            ? root.lastLine(modelData) : strings.t(modelData + ".description")
          checked: root.guardOn(modelData)
          opacity: root.pending === modelData || root.pending === "all" ? 0.6 : 1
          onClicked: root.act(checked ? "stop" : "start", modelData)
        }
      }

      Row {
        spacing: Style.space(8)
        Button {
          text: strings.t("allOn")
          bordered: true
          foreground: Commons.Color.popups.text
          onClicked: root.act("start", "all")
        }
        Button {
          text: strings.t("allOff")
          bordered: true
          foreground: Commons.Color.popups.text
          onClicked: root.act("stop", "all")
        }
      }
    }
  }
}
