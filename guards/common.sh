# shellcheck shell=bash
# Shared by the guards and bin/guards: settings, the power state, DPMS and notifications.

CONF="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/guards.conf"
STAY_AWAKE_FILE="$HOME/.local/state/omarchy/indicators/stay-awake"

# Every setting: key, kind, default, and the guards that read it (restarted when it changes).
# Kinds: int:MIN:MAX, enum:a|b|c, text, list (a key given on several lines).
SETTINGS=(
  "LOW_BATTERY        int:0:100                                 10                         lid"
  "LOW_BATTERY_ACTION enum:hibernate|suspend|poweroff|notify    hibernate                  lid"
  "LOW_BATTERY_WARN   int:0:100                                 15                         lid"
  "LID_BLOCK          enum:lid|lid-sleep|lid-sleep-idle         lid-sleep                  lid"
  "LID_DISPLAY_OFF    enum:yes|no                               yes                        lid"
  "INHIBIT_REASON     text                                      Unattended_run             lid"
  "IDLE_SECONDS       int:10:86400                              120                        oled"
  "OLED_WHEN          enum:always|stay-awake                    always                     oled"
  "INPUT_IRQ          text                                      i8042|xhci_hcd|ELAN|SYNA|ALPS|i2c-hid|i2c_hid  oled"
  "PROFILE_BUSY       enum:performance|balanced|power-saver     performance                profile"
  "PROFILE_IDLE       enum:performance|balanced|power-saver     balanced                   profile"
  "PROFILE_BATTERY    enum:performance|balanced|power-saver     balanced                   profile"
  "PROFILE_COOLDOWN   int:0:3600                                60                         profile"
  "PERF_PATTERN       list                                      -                          profile"
  "AUTO_OFF_HOURS     int:0:8760                                0                          lid,oled,profile"
  "NOTIFY             enum:yes|no                               yes                        lid,oled,profile"
  "NOTIFY_PROFILE     enum:yes|no                               no                         profile"
  "START_AT_LOGIN     text                                      -                          -"
)
DEFAULT_PERF_PATTERNS=(
  'node.*vitest'
  '^node --import tsx scripts/ci-local\.ts'
  'playwright.*test'
  'supabase test db'
)

setting_spec() { local s; for s in "${SETTINGS[@]}"; do [ "${s%% *}" = "$1" ] && { echo "$s"; return 0; }; done; return 1; }

# Checks a value against its key's kind. Prints the reason and fails when it doesn't fit.
setting_valid() {
  local key=$1 val=$2 spec kind
  spec=$(setting_spec "$key") || { echo "no setting $key"; return 1; }
  kind=$(awk '{print $2}' <<<"$spec")
  case "$val" in *$'\n'* | *$'\r'*) echo "$key: one line only"; return 1 ;; esac
  [ ${#val} -le 300 ] || { echo "$key: 300 characters at most"; return 1; }
  case "$kind" in
    int:*)
      local min max; IFS=: read -r _ min max <<<"$kind"
      [[ "$val" =~ ^[0-9]+$ ]] && [ "$val" -ge "$min" ] && [ "$val" -le "$max" ] || { echo "$key: a whole number from $min to $max"; return 1; } ;;
    enum:*)
      local opts="|${kind#enum:}|"
      [[ "$opts" == *"|$val|"* ]] || { echo "$key: one of ${kind#enum:}"; return 1; } ;;
    text | list) [ -n "$val" ] || [ "$key" = START_AT_LOGIN ] || { echo "$key: not empty"; return 1; } ;;
  esac
}

# Defaults, then the config file. The file is read as KEY=value lines, never run, so a value can't run code.
load_settings() {
  local s key def line val
  for s in "${SETTINGS[@]}"; do
    read -r key _ def _ <<<"$s"
    [ "$def" = - ] && def=""
    [ "$key" = INHIBIT_REASON ] && def="Unattended run"
    printf -v "$key" '%s' "$def"
  done
  PERF_PATTERNS=("${DEFAULT_PERF_PATTERNS[@]}")
  local own_patterns=()
  if [ -r "$CONF" ]; then
    while IFS= read -r line || [ -n "$line" ]; do
      line="${line#"${line%%[![:space:]]*}"}"
      case "$line" in '' | '#'*) continue ;; esac
      [[ "$line" == *=* ]] || continue
      key="${line%%=*}"; key="${key%"${key##*[![:space:]]}"}"; val="${line#*=}"
      val="${val#"${val%%[![:space:]]*}"}"
      if [[ "$val" == \"*\" || "$val" == \'*\' ]] && [ ${#val} -ge 2 ]; then val="${val:1:${#val}-2}"; fi
      if ! msg=$(setting_valid "$key" "$val"); then echo "guards: $CONF: $msg; using the default" >&2; continue; fi
      if [ "$key" = PERF_PATTERN ]; then own_patterns+=("$val"); else printf -v "$key" '%s' "$val"; fi
    done <"$CONF"
  fi
  [ ${#own_patterns[@]} -gt 0 ] && PERF_PATTERNS=("${own_patterns[@]}")
  return 0
}
load_settings

# On battery: a system battery, and no mains or USB-C supply online. A machine with no battery never is.
on_battery() {
  local s bat=0 ext=0
  for s in /sys/class/power_supply/*; do
    [ -e "$s/type" ] || continue
    case "$(cat "$s/type" 2>/dev/null)" in
      Battery) [ "$(cat "$s/scope" 2>/dev/null)" = Device ] || bat=1 ;;
      Mains | USB*) [ "$(cat "$s/online" 2>/dev/null)" = 1 ] && ext=1 ;;
    esac
  done
  [ "$bat" = 1 ] && [ "$ext" = 0 ]
}

# The system battery's charge in %, or 100 with none.
battery_pct() {
  local s
  for s in /sys/class/power_supply/*; do
    [ "$(cat "$s/type" 2>/dev/null)" = Battery ] || continue
    [ "$(cat "$s/scope" 2>/dev/null)" = Device ] && continue
    cat "$s/capacity" 2>/dev/null && return
  done
  echo 100
}

stay_awake() { [ -f "$STAY_AWAKE_FILE" ]; }

RULE_FILE=/etc/polkit-1/rules.d/49-omarchy-guards.rules

# Hibernation: ready; missing (Omarchy can set it up); reboot (set up, but the running kernel has no resume= yet, so
# a hibernate now couldn't be resumed); disabled (Omarchy turned sleep off); or unsupported.
hibernate_state() {
  if command -v omarchy-sleep-disabled >/dev/null && omarchy-sleep-disabled; then echo disabled; return; fi
  if command -v omarchy-hibernation-available >/dev/null; then
    if omarchy-hibernation-available; then
      grep -q 'resume=' "${GUARDS_PROC_CMDLINE:-/proc/cmdline}" 2>/dev/null && echo ready || echo reboot
      return
    fi
    [ -r /sys/power/image_size ] && grep -qw disk /sys/power/state 2>/dev/null && { echo missing; return; }
    echo unsupported; return
  fi
  # Not Omarchy: ask logind.
  case "$(busctl call org.freedesktop.login1 /org/freedesktop/login1 org.freedesktop.login1.Manager CanHibernate 2>/dev/null)" in
    *'"yes"'* | *'"challenge"'* | *'"inhibited"'*) echo ready ;;
    *) echo unsupported ;;
  esac
}

# What the lid guard really does at low battery: LOW_BATTERY_ACTION, or the nearest one this machine can do.
effective_action() {
  local hib
  case "$LOW_BATTERY_ACTION" in
    notify | poweroff) echo "$LOW_BATTERY_ACTION"; return ;;
  esac
  hib=$(hibernate_state)
  [ "$hib" = disabled ] && { echo notify; return; }
  if [ "$LOW_BATTERY_ACTION" = hibernate ] && [ "$hib" != ready ]; then echo suspend; else echo "$LOW_BATTERY_ACTION"; fi
}

# The logind action that acting past other programs' sleep blocks needs, for LOW_BATTERY_ACTION.
past_blocks_action() {
  case "$(effective_action)" in
    hibernate) echo org.freedesktop.login1.hibernate-ignore-inhibit ;;
    suspend) echo org.freedesktop.login1.suspend-ignore-inhibit ;;
    poweroff) echo org.freedesktop.login1.power-off-ignore-inhibit ;;
  esac
}

# Whether this user may do LOW_BATTERY_ACTION past sleep blocks without a password (true for notify).
past_blocks_allowed() {
  local a; a=$(past_blocks_action)
  [ -z "$a" ] && return 0
  pkcheck --action-id "$a" --process $$ >/dev/null 2>&1
}

# Hyprland 0.56+ (Lua config) refuses "hyprctl dispatch dpms off": the Lua form first, the old one for an older Hyprland.
dpms() {
  hyprctl dispatch "hl.dsp.dpms({ action = \"$1\" })" >/dev/null 2>&1
  hyprctl dispatch dpms "$1" >/dev/null 2>&1
}

display_on() { hyprctl monitors -j 2>/dev/null | jq -e 'any(.[]; .dpmsStatus)' >/dev/null 2>&1; }

say() { echo "$(date '+%F %T') $*"; }

# notify <urgency> <message>: a desktop notification, when NOTIFY=yes.
notify() {
  [ "$NOTIFY" = yes ] || return 0
  if command -v omarchy-notification-send >/dev/null; then
    omarchy-notification-send --app-name Guards -g "󰒘" -u "$1" "Guards" "$2" >/dev/null 2>&1 &
  else
    notify-send -a Guards -u "$1" "Guards" "$2" >/dev/null 2>&1 &
  fi
}

# The time a guard ends by itself (AUTO_OFF_HOURS), or 0 for never; and whether it has come.
deadline() { [ "$AUTO_OFF_HOURS" -gt 0 ] && echo $(( $(date +%s) + AUTO_OFF_HOURS * 3600 )) || echo 0; }
past() { [ "$1" -gt 0 ] && [ "$(date +%s)" -ge "$1" ]; }
