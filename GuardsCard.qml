import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The Guards card: power line, the switches, and the settings. `w` is the bar widget, which holds the state.
Column {
  id: column
  required property var w

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  // A guard's settings, shown under its switch: indented, with a thin line down the left.
  component Drawer: Item {
    id: drawer
    default property alias content: drawerColumn.data
    width: parent ? parent.width : 0
    implicitHeight: drawerColumn.implicitHeight + Style.space(8)
    height: implicitHeight
    Rectangle {
      x: Style.space(6)
      y: Style.space(2)
      width: Math.max(1, Style.normalBorderWidth)
      height: parent.height - Style.space(6)
      color: Commons.Color.popups.text
      opacity: 0.2
    }
    Column {
      id: drawerColumn
      x: Style.space(16)
      y: Style.space(2)
      width: parent.width - x
      spacing: Style.space(10)
    }
  }

  component StartAtLogin: CycleRow {
    property var w: null
    property string guard: ""
    width: parent ? parent.width : 0
    label: strings.t("set.startAtLogin")
    value: w && w.startsAtLogin(guard) ? "yes" : "no"
    options: w ? w.options(["yes", "no"]) : []
    onPicked: function(v) { if (w && (v === "yes") !== w.startsAtLogin(guard)) w.toggleStartAtLogin(guard) }
  }

  readonly property var percentStops: { var s = []; for (var i = 0; i <= 100; i++) s.push(i); return s }
  readonly property var idleStops: [10, 15, 20, 30, 45, 60, 90, 120, 180, 240, 300, 600, 900, 1200, 1800, 2700, 3600, 7200]
  readonly property var cooldownStops: [0, 5, 10, 15, 20, 30, 45, 60, 90, 120, 180, 300, 600, 900, 1800, 3600]
  readonly property var autoOffStops: [0, 1, 2, 3, 4, 5, 6, 8, 10, 12, 18, 24, 48, 72, 168]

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
    visible: w.status.battery !== undefined
    text: (w.status.onBattery ? strings.t("power.battery") : strings.t("power.charger"))
            .arg(Commons.I18n.formatNumber(w.status.battery || 0))
          + (w.status.profile ? " · " + strings.t("power.profile").arg(w.opt(String(w.status.profile).slice(0, 32))) : "")
          + (w.status.stayAwake ? " · " + strings.t("power.stayAwake") : "")
    color: w.status.onBattery ? Commons.Color.accent : Commons.Color.popups.text
    opacity: w.status.onBattery ? 1 : 0.7
    font.family: Style.font.family
    font.pixelSize: Style.font.caption
  }

  // One-time setup the low-battery action still needs on this machine.
  Rectangle {
    width: parent.width
    visible: !!w.setupState.needed || (w.setupState.action === "hibernate" && w.hibernation === "reboot")
    height: visible ? setupColumn.implicitHeight + Style.space(20) : 0
    radius: Style.cornerRadius
    color: "transparent"
    border.width: Math.max(1, Style.normalBorderWidth)
    border.color: Commons.Color.accent

    Column {
      id: setupColumn
      x: Style.space(10)
      y: Style.space(10)
      width: parent.width - Style.space(20)
      spacing: Style.space(6)

      Text {
        width: parent.width
        visible: w.setupState.action === "hibernate" && (w.hibernation === "missing" || w.hibernation === "reboot")
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        text: strings.t(w.hibernation === "reboot" ? "setup.reboot" : "setup.hibernation")
        color: Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
      }
      Text {
        width: parent.width
        visible: w.setupState.pastBlocks === false
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        text: strings.t("setup.pastBlocks").arg(strings.t("eff." + String(w.setupState.effective || "hibernate")))
        color: Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
      }
      Button {
        visible: !!w.setupState.needed
        text: strings.t("setup.button")
        bordered: true
        foreground: Commons.Color.popups.text
        onClicked: w.runSetup()
      }
      Text {
        width: parent.width
        visible: !!w.setupState.needed
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        text: strings.t("setup.hint")
        color: Commons.Color.popups.text
        opacity: 0.6
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }
    }
  }

  // Each guard: its switch, a button that opens its settings, and the settings under it.
  Repeater {
    model: w.shownGuards
    Column {
      id: guardBlock
      required property string modelData
      readonly property bool open: w.isOpen(modelData)
      width: column.width
      spacing: Style.space(6)

      Item {
        width: parent.width
        height: guardToggle.height
        Toggle {
          id: guardToggle
          anchors.left: parent.left
          anchors.right: expandButton.left
          anchors.rightMargin: Style.space(6)
          foreground: Commons.Color.popups.text
          label: strings.t(guardBlock.modelData + ".label")
          description: w.guardDescription(guardBlock.modelData)
          checked: w.guardOn(guardBlock.modelData)
          opacity: w.pending === guardBlock.modelData || w.pending === "all" ? 0.6 : 1
          onClicked: w.act(checked ? "stop" : "start", guardBlock.modelData)
        }
        Button {
          id: expandButton
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.bottom: parent.bottom
          iconText: guardBlock.open ? "󰅃" : "󰅀"
          tooltipText: strings.t(guardBlock.open ? "settings.hideFor" : "settings.for").arg(strings.t(guardBlock.modelData + ".label"))
          bordered: true
          selected: guardBlock.open
          foreground: Commons.Color.popups.text
          onClicked: w.toggleOpen(guardBlock.modelData)
        }
      }

      Loader {
        width: parent.width
        active: guardBlock.open
        visible: active
        sourceComponent: guardBlock.modelData === "lid" ? lidSettings
          : guardBlock.modelData === "oled" ? oledSettings : profileSettings
      }
    }
  }

  Row {
    spacing: Style.space(8)
    Button {
      text: strings.t("allOn")
      bordered: true
      foreground: Commons.Color.popups.text
      onClicked: w.act("start", "all")
    }
    Button {
      text: strings.t("allOff")
      bordered: true
      foreground: Commons.Color.popups.text
      onClicked: w.act("stop", "all")
    }
    Button {
      text: strings.t("settings.general")
      iconText: w.isOpen("general") ? "󰅃" : "󰅀"
      bordered: true
      selected: w.isOpen("general")
      foreground: Commons.Color.popups.text
      onClicked: w.toggleOpen("general")
    }
  }

  Drawer {
    visible: w.isOpen("general")
    SettingSlider { width: parent.width; w: column.w; tr: strings; key: "AUTO_OFF_HOURS"; fallback: 0; label: strings.t("set.autoOff"); stops: column.autoOffStops; unit: "hours"; zeroText: strings.t("unit.never") }
    CycleRow {
      width: parent.width
      label: strings.t("set.notify")
      value: w.cfg.NOTIFY || "yes"
      options: w.options(["yes", "no"])
      onPicked: function(v) { w.setConfig("NOTIFY", v) }
    }
    Text {
      width: parent.width
      textFormat: Text.PlainText
      wrapMode: Text.Wrap
      text: strings.t("set.more").arg(String(w.status.configFile || "~/.config/omarchy/guards.conf").replace(/^\/home\/[^\/]+/, "~").slice(0, 200))
      color: Commons.Color.popups.text
      opacity: 0.6
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
    }
  }

  Component {
    id: lidSettings
    Drawer {
      SettingSlider { width: parent.width; w: column.w; tr: strings; key: "LOW_BATTERY"; fallback: 10; label: strings.t("set.lowBattery"); stops: column.percentStops; unit: "percent"; zeroText: strings.t("unit.never") }
      CycleRow {
        width: parent.width
        label: strings.t("set.lowBatteryAction")
        value: w.cfg.LOW_BATTERY_ACTION || "hibernate"
        options: w.actionOptions
        onPicked: function(v) { w.setConfig("LOW_BATTERY_ACTION", v) }
      }

      // What hibernation needs on this machine, while it isn't ready.
      Rectangle {
        width: parent.width
        visible: w.hibernation !== "ready"
        height: visible ? hibColumn.implicitHeight + Style.space(20) : 0
        radius: Style.cornerRadius
        color: "transparent"
        border.width: Math.max(1, Style.normalBorderWidth)
        border.color: Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.25)

        Column {
          id: hibColumn
          x: Style.space(10)
          y: Style.space(10)
          width: parent.width - Style.space(20)
          spacing: Style.space(4)

          Text {
            width: parent.width
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            text: strings.t("hib." + w.hibernation + ".title")
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
            font.bold: true
          }
          Text {
            width: parent.width
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            text: strings.t("hib." + w.hibernation + ".body")
            color: Commons.Color.popups.text
            opacity: 0.75
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }
          Text {
            width: parent.width
            visible: w.hibernation === "missing"
            topPadding: Style.space(4)
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            text: strings.t("hib.missing.step1") + "\n" + strings.t("hib.missing.step2")
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }
          Item { width: 1; height: Style.space(4); visible: w.hibernation === "missing" }
          Button {
            visible: w.hibernation === "missing"
            text: strings.t("hib.missing.button")
            bordered: true
            foreground: Commons.Color.popups.text
            fontSize: Style.font.bodySmall
            onClicked: w.runSetup("hibernation")
          }
        }
      }
      SettingSlider { width: parent.width; w: column.w; tr: strings; key: "LOW_BATTERY_WARN"; fallback: 15; label: strings.t("set.lowBatteryWarn"); stops: column.percentStops; unit: "percent"; zeroText: strings.t("unit.never") }
      CycleRow {
        width: parent.width
        label: strings.t("set.lidBlock")
        value: w.cfg.LID_BLOCK || "lid-sleep"
        options: w.options(["lid", "lid-sleep", "lid-sleep-idle"])
        onPicked: function(v) { w.setConfig("LID_BLOCK", v) }
      }
      CycleRow {
        width: parent.width
        label: strings.t("set.lidDisplayOff")
        value: w.cfg.LID_DISPLAY_OFF || "yes"
        options: w.options(["yes", "no"])
        onPicked: function(v) { w.setConfig("LID_DISPLAY_OFF", v) }
      }
      StartAtLogin { w: column.w; guard: "lid" }
    }
  }

  Component {
    id: oledSettings
    Drawer {
      SettingSlider { width: parent.width; w: column.w; tr: strings; key: "IDLE_SECONDS"; fallback: 120; label: strings.t("set.idleSeconds"); stops: column.idleStops; unit: "seconds" }
      CycleRow {
        width: parent.width
        label: strings.t("set.oledWhen")
        value: w.cfg.OLED_WHEN || "always"
        options: w.options(["always", "stay-awake"])
        onPicked: function(v) { w.setConfig("OLED_WHEN", v) }
      }
      StartAtLogin { w: column.w; guard: "oled" }
    }
  }

  Component {
    id: profileSettings
    Drawer {
      Repeater {
        model: [["PROFILE_BUSY", "set.profileBusy", "performance"], ["PROFILE_IDLE", "set.profileIdle", "balanced"], ["PROFILE_BATTERY", "set.profileBattery", "balanced"]]
        CycleRow {
          required property var modelData
          width: parent ? parent.width : 0
          label: strings.t(modelData[1])
          value: w.cfg[modelData[0]] || modelData[2]
          options: w.options(["performance", "balanced", "power-saver"])
          onPicked: function(v) { w.setConfig(modelData[0], v) }
        }
      }
      SettingSlider { width: parent.width; w: column.w; tr: strings; key: "PROFILE_COOLDOWN"; fallback: 60; label: strings.t("set.profileCooldown"); stops: column.cooldownStops; unit: "seconds"; zeroText: strings.t("unit.now") }
      CycleRow {
        width: parent.width
        label: strings.t("set.notifyProfile")
        value: w.cfg.NOTIFY_PROFILE || "no"
        options: w.options(["yes", "no"])
        onPicked: function(v) { w.setConfig("NOTIFY_PROFILE", v) }
      }
      StartAtLogin { w: column.w; guard: "profile" }
    }
  }
}
