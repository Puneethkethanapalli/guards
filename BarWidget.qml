import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Guards: switches for unattended runs, each a user systemd unit run by bin/guards, and their settings.
// Guard settings live in ~/.config/omarchy/guards.conf (guards config); bar settings in the widget's own options:
//   omarchy bar set io.github.puneethkethanapalli.guards <key> <value>
//   rightClick: all | lid | oled | profile | popup | none   showCount: true | false   highlightWhenOn: true | false
//   guards: ["lid","oled","profile"] (--json; the guards shown)   refreshSeconds: 3-300
BarWidget {
  id: root
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  readonly property string cli: String(Qt.resolvedUrl("bin/guards")).replace(/^file:\/\//, "")
  readonly property var allGuards: ["lid", "oled", "profile"]

  // Bar options.
  readonly property string rightClick: String(setting("rightClick", "all"))
  readonly property bool showCount: String(setting("showCount", false)) === "true"
  readonly property bool highlightWhenOn: String(setting("highlightWhenOn", false)) === "true"
  readonly property int refreshSeconds: Math.max(3, Math.min(300, Number(setting("refreshSeconds", 10)) || 10))
  readonly property var shownGuards: {
    var list = setting("guards", [])
    var out = []
    if (list && list.length !== undefined) for (var i = 0; i < list.length; i++) if (allGuards.indexOf(String(list[i])) >= 0) out.push(String(list[i]))
    return out.length ? out : allGuards
  }

  property var status: ({})
  readonly property var cfg: status.config || ({})
  property bool popupOpen: false
  // Which settings drawers are open: a guard's name, or "general".
  property var expanded: ({})
  function isOpen(name) { return !!expanded[name] }
  function toggleOpen(name) { var e = Object.assign({}, expanded); e[name] = !e[name]; expanded = e }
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
  readonly property int onCount: {
    var n = 0
    for (var i = 0; i < shownGuards.length; i++) if (guardOn(shownGuards[i])) n++
    return n
  }
  function opt(value) { return strings.t("opt." + value) }
  function options(values) { return values.map(function(v) { return { value: v, label: root.opt(v) } }) }
  function cfgInt(key, fallback) { var n = parseInt(cfg[key]); return isNaN(n) ? fallback : n }
  function guardDescription(name) {
    if (guardOn(name) && lastLine(name).length > 0) return lastLine(name)
    if (name === "lid") return cfgInt("LOW_BATTERY", 10) > 0
      ? strings.t("lid.description").arg(Commons.I18n.formatNumber(cfgInt("LOW_BATTERY", 10))).arg(effectiveText())
      : strings.t("lid.description.never")
    if (name === "oled" && cfg.OLED_WHEN === "stay-awake") return strings.t("oled.description.stayAwake")
    if (name === "profile") return strings.t("profile.description")
      .arg(opt(cfg.PROFILE_BUSY || "performance")).arg(opt(cfg.PROFILE_IDLE || "balanced")).arg(opt(cfg.PROFILE_BATTERY || "balanced"))
    return strings.t(name + ".description")
  }

  readonly property var setupState: status.setup || ({})
  function shellQuote(text) { return "'" + String(text).replace(/'/g, "'\\''") + "'" }
  function runSetup(step) {
    root.bar.run("omarchy-launch-floating-terminal-with-presentation bash " + shellQuote(root.cli) + " setup" + (step ? " " + step : ""))
  }
  readonly property string hibernation: String(setupState.hibernation || "ready")
  // The low-battery choices, with the ones this machine can't do greyed out.
  readonly property var actionOptions: [
    { value: "hibernate", label: opt("hibernate"), disabled: hibernation !== "ready", note: strings.t("note." + hibernation) },
    { value: "suspend", label: opt("suspend"), disabled: hibernation === "disabled", note: strings.t("note.disabled") },
    { value: "poweroff", label: opt("poweroff") },
    { value: "notify", label: opt("notify") }
  ]
  function effectiveText() {
    var eff = String(setupState.effective || cfg.LOW_BATTERY_ACTION || "hibernate")
    var chosen = String(cfg.LOW_BATTERY_ACTION || "hibernate")
    var text = strings.t("eff." + eff)
    return eff === chosen ? text : strings.t("eff.instead").arg(text).arg(strings.t("eff." + chosen))
  }

  function refresh() { if (!statusProc.running) statusProc.running = true }
  function act(verb, name) {
    if (actionProc.running) return
    root.pending = name
    actionProc.command = ["bash", root.cli, verb, name]
    actionProc.running = true
  }

  // Settings are written together after a short pause, so stepping a number doesn't restart a guard per step.
  property var pendingConfig: ({})
  function setConfig(key, value) {
    var next = Object.assign({}, pendingConfig)
    next[key] = String(value)
    pendingConfig = next
    // Show the new value straight away.
    var c = Object.assign({}, cfg); c[key] = String(value)
    var s = Object.assign({}, status); s.config = c; status = s
    configTimer.restart()
  }
  function toggleStartAtLogin(name) {
    var list = String(cfg.START_AT_LOGIN || "").split(",").filter(function(g) { return g.length > 0 && g !== name })
    if (String(cfg.START_AT_LOGIN || "").split(",").indexOf(name) < 0) list.push(name)
    setConfig("START_AT_LOGIN", list.join(","))
  }
  function startsAtLogin(name) { return String(cfg.START_AT_LOGIN || "").split(",").indexOf(name) >= 0 }

  Timer {
    id: configTimer
    interval: 600
    onTriggered: {
      if (configProc.running) { restart(); return }
      var keys = Object.keys(root.pendingConfig)
      if (!keys.length) return
      var cmd = ["bash", root.cli, "config", "set"]
      for (var i = 0; i < keys.length; i++) cmd.push(keys[i], root.pendingConfig[keys[i]])
      root.pendingConfig = ({})
      configProc.command = cmd
      configProc.running = true
    }
  }

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  Process {
    id: statusProc
    command: ["bash", root.cli, "status"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        if (Object.keys(root.pendingConfig).length) return
        try { root.status = JSON.parse(text) } catch (e) { console.warn("guards: bad status: " + e) }
      }
    }
  }

  Process {
    id: actionProc
    onExited: function(exitCode) {
      if (exitCode !== 0) root.bar.run("omarchy-notification-send " + JSON.stringify(strings.t("notify.failed").arg(root.pending)))
      root.pending = ""
      root.refresh()
    }
  }

  Process {
    id: configProc
    stderr: StdioCollector { id: configErr; waitForEnd: true }
    onExited: function(exitCode) {
      if (exitCode !== 0) console.warn("guards: config set failed: " + String(configErr.text).slice(0, 300))
      root.refresh()
    }
  }

  // Start the guards set to start at login, once per login.
  Process { id: autostartProc; command: ["bash", root.cli, "autostart"]; onExited: root.refresh() }
  Component.onCompleted: autostartProc.running = true

  // One systemctl and journalctl round keeps the icon true to units started or ended elsewhere.
  Timer {
    interval: root.popupOpen ? 3000 : root.refreshSeconds * 1000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    active: root.highlightWhenOn && root.onCount > 0
    text: (root.onCount === 0 ? "󰒙" : root.onCount === root.shownGuards.length ? "󰕥" : "󰞀")
      + (root.showCount && root.onCount > 0 ? " " + Commons.I18n.formatNumber(root.onCount) : "")
    tooltipText: {
      var lines = []
      for (var i = 0; i < root.shownGuards.length; i++) {
        var g = root.shownGuards[i]
        lines.push(strings.t("tooltip.line").arg(strings.t(g + ".label")).arg(strings.t(root.guardOn(g) ? "state.on" : "state.off")))
      }
      var right = root.rightClick === "all" ? strings.t("right.all")
        : root.allGuards.indexOf(root.rightClick) >= 0 ? strings.t("right.one").arg(strings.t(root.rightClick + ".label"))
        : root.rightClick === "popup" ? strings.t("right.popup") : strings.t("right.none")
      return strings.t("tooltip").arg(root.onCount).arg(root.shownGuards.length).arg(lines.join("\n")).arg(right)
    }
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton && root.rightClick !== "popup") {
        if (root.rightClick === "all") {
          root.act(root.onCount > 0 ? "stop" : "start", "all")
        } else if (root.allGuards.indexOf(root.rightClick) >= 0) {
          root.act(root.guardOn(root.rightClick) ? "stop" : "start", root.rightClick)
        }
        return
      }
      root.popupOpen = !root.popupOpen
      if (root.popupOpen) root.refresh()
    }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(360))
    contentHeight: popup.fittedContentHeight(column.implicitHeight)

    Flickable {
      anchors.fill: parent
      contentWidth: width
      contentHeight: column.implicitHeight
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      interactive: contentHeight > height

      GuardsCard {
        id: column
        width: parent.width
        w: root
      }
    }
  }
}
