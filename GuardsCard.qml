import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The Guards card: power line, the switches, and the settings. `w` is the bar widget, which holds the state.
Column {
  id: column
  required property var w

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  component SectionTitle: Text {
    width: parent ? parent.width : 0
    textFormat: Text.PlainText
    color: Commons.Color.popups.text
    opacity: 0.7
    font.family: Style.font.family
    font.pixelSize: Style.font.caption
    font.bold: true
    topPadding: Style.space(6)
  }

  // A number setting: its label, and a number field on the right.
  component SettingNumber: Item {
    id: numberRow
    property var w: null
    property string key: ""
    property int fallback: 0
    property string label: ""
    property int from: 0
    property int to: 100
    property int stepSize: 1
    width: parent ? parent.width : 0
    implicitHeight: Math.max(numberLabel.implicitHeight, numberField.implicitHeight)

    Text {
      id: numberLabel
      anchors.left: parent.left
      anchors.right: numberField.left
      anchors.rightMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      wrapMode: Text.Wrap
      text: numberRow.label
      color: Commons.Color.popups.text
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
    }
    NumberField {
      id: numberField
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      foreground: Commons.Color.popups.text
      fontSize: Style.font.bodySmall
      from: numberRow.from
      to: numberRow.to
      stepSize: numberRow.stepSize
      value: numberRow.w ? numberRow.w.cfgInt(numberRow.key, numberRow.fallback) : numberRow.fallback
      onModified: function(v) { if (numberRow.w) numberRow.w.setConfig(numberRow.key, v) }
    }
  }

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

  Repeater {
    model: w.shownGuards
    Toggle {
      required property string modelData
      width: column.width
      foreground: Commons.Color.popups.text
      label: strings.t(modelData + ".label")
      description: w.guardDescription(modelData)
      checked: w.guardOn(modelData)
      opacity: w.pending === modelData || w.pending === "all" ? 0.6 : 1
      onClicked: w.act(checked ? "stop" : "start", modelData)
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
      text: w.settingsOpen ? strings.t("settings.hide") : strings.t("settings")
      iconText: "󰒓"
      bordered: true
      selected: w.settingsOpen
      foreground: Commons.Color.popups.text
      onClicked: w.settingsOpen = !w.settingsOpen
    }
  }

  Column {
    id: settingsColumn
    width: parent.width
    spacing: Style.space(8)
    visible: w.settingsOpen

    SectionTitle { text: strings.t("section.lid") }
    SettingNumber { w: column.w; key: "LOW_BATTERY"; fallback: 10; label: strings.t("set.lowBattery"); from: 0; to: 100 }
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
    SettingNumber { w: column.w; key: "LOW_BATTERY_WARN"; fallback: 15; label: strings.t("set.lowBatteryWarn"); from: 0; to: 100 }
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

    SectionTitle { text: strings.t("section.oled") }
    SettingNumber { w: column.w; key: "IDLE_SECONDS"; fallback: 120; label: strings.t("set.idleSeconds"); from: 10; to: 86400; stepSize: 10 }
    CycleRow {
      width: parent.width
      label: strings.t("set.oledWhen")
      value: w.cfg.OLED_WHEN || "always"
      options: w.options(["always", "stay-awake"])
      onPicked: function(v) { w.setConfig("OLED_WHEN", v) }
    }

    SectionTitle { text: strings.t("section.profile") }
    Repeater {
      model: [["PROFILE_BUSY", "set.profileBusy", "performance"], ["PROFILE_IDLE", "set.profileIdle", "balanced"], ["PROFILE_BATTERY", "set.profileBattery", "balanced"]]
      CycleRow {
        required property var modelData
        width: settingsColumn.width
        label: strings.t(modelData[1])
        value: w.cfg[modelData[0]] || modelData[2]
        options: w.options(["performance", "balanced", "power-saver"])
        onPicked: function(v) { w.setConfig(modelData[0], v) }
      }
    }
    SettingNumber { w: column.w; key: "PROFILE_COOLDOWN"; fallback: 60; label: strings.t("set.profileCooldown"); from: 0; to: 3600; stepSize: 10 }
    CycleRow {
      width: parent.width
      label: strings.t("set.notifyProfile")
      value: w.cfg.NOTIFY_PROFILE || "no"
      options: w.options(["yes", "no"])
      onPicked: function(v) { w.setConfig("NOTIFY_PROFILE", v) }
    }

    SectionTitle { text: strings.t("section.general") }
    SettingNumber { w: column.w; key: "AUTO_OFF_HOURS"; fallback: 0; label: strings.t("set.autoOff"); from: 0; to: 8760 }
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
      text: strings.t("set.startAtLogin")
      color: Commons.Color.popups.text
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
    }
    Row {
      spacing: Style.space(6)
      Repeater {
        model: w.allGuards
        Button {
          required property string modelData
          text: strings.t(modelData + ".label")
          bordered: true
          selected: w.startsAtLogin(modelData)
          foreground: Commons.Color.popups.text
          fontSize: Style.font.bodySmall
          onClicked: w.toggleStartAtLogin(modelData)
        }
      }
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
}
