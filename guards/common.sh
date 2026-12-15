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
