#!/usr/bin/env bash
# Lid and power guard. Holds a lid-switch and sleep lock so an unattended run goes on with the lid closed, and
# turns the display off under a closed lid. On battery at LOW % or less it lets the lock go and hibernates, so a
# power cut pauses the run (everything in RAM saved to swap) instead of the battery running flat under the lock.
. "$(dirname "$0")/common.sh"
lid=$(ls /proc/acpi/button/lid/*/state 2>/dev/null | head -n 1)
lock=""

take_lock() {
  systemd-inhibit --what=handle-lid-switch:sleep --mode=block --who="Omarchy Guards" \
    --why="$WHY" sleep infinity &
  lock=$!
}
trap '[ -n "$lock" ] && kill "$lock" 2>/dev/null' EXIT

say "holding the lid and sleep lock; hibernate on battery at ${LOW}% or less"
[ -n "$lid" ] || say "no lid switch found: the display stays as it is"
take_lock
last=""
while true; do
  if [ -n "$lid" ]; then
    state=$(awk '{print $2}' "$lid" 2>/dev/null)
    if [ "$state" != "$last" ]; then
      [ "$state" = closed ] && dpms off
      [ "$state" = open ] && dpms on
      last=$state
    fi
  fi
  cap=$(battery_pct)
  if on_battery && [ "$cap" -le "$LOW" ]; then
    say "on battery at ${cap}%: letting the lock go and hibernating"
    kill "$lock" 2>/dev/null; wait "$lock" 2>/dev/null; lock=""
    # Other programs may hold sleep blocks, and logind refuses a plain hibernate under any. Ask past them first
    # (needs the polkit rule in polkit/), then a plain hibernate.
    systemctl hibernate --no-ask-password --check-inhibitors=no \
      || systemctl hibernate --no-ask-password \
      || say "hibernate refused at ${cap}%"
    sleep 30
    say "back (battery $(battery_pct)%$(on_battery && echo ', on battery' || echo ', on the charger'))"
  fi
  if [ -z "$lock" ] || ! kill -0 "$lock" 2>/dev/null; then take_lock; fi
  sleep 2
done
