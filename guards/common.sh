# shellcheck shell=bash
# Shared by the guards and bin/guards: settings, the power state, and DPMS.

CONF="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/guards.conf"

# Defaults; ~/.config/omarchy/guards.conf overrides any of them (see guards.conf.example).
LOW=10                 # lid guard: hibernate on battery at this % or less
WHY="Unattended run"   # lid guard: the reason shown by systemd-inhibit --list
IDLE_S=120             # OLED guard: display off after this many seconds with no input
STEP=5                 # OLED guard: seconds between checks
INPUT_IRQ='i8042|xhci_hcd|ELAN|SYNA|ALPS|i2c-hid|i2c_hid'  # OLED guard: /proc/interrupts lines that count as input
MAX_H=168              # OLED guard and profile watcher end by themselves after this many hours
PERF_PATTERNS=(        # profile watcher: performance while a process matches one of these (pgrep -f)
  'node.*vitest'
  '^node --import tsx scripts/ci-local\.ts'
  'playwright.*test'
  'supabase test db'
)
# shellcheck disable=SC1090
[ -r "$CONF" ] && . "$CONF"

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

# Hyprland 0.56+ (Lua config) refuses "hyprctl dispatch dpms off": the Lua form first, the old one for an older Hyprland.
dpms() {
  hyprctl dispatch "hl.dsp.dpms({ action = \"$1\" })" >/dev/null 2>&1
  hyprctl dispatch dpms "$1" >/dev/null 2>&1
}

display_on() { hyprctl monitors -j 2>/dev/null | jq -e 'any(.[]; .dpmsStatus)' >/dev/null 2>&1; }

say() { echo "$(date '+%F %T') $*"; }
