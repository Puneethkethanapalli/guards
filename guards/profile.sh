#!/usr/bin/env bash
# Power profile watcher. PROFILE_IDLE by default; PROFILE_BUSY while a process matches a PERF_PATTERN; back to
# PROFILE_IDLE PROFILE_COOLDOWN seconds after the last one ends, so two runs back to back don't flap it.
# On battery, PROFILE_BATTERY whatever runs. When it stops, the profile stays as it is.
set -u
. "$(dirname "$0")/common.sh"
STEP=10
perf_running() {
  local p
  for p in "${PERF_PATTERNS[@]}"; do pgrep -f -- "$p" >/dev/null 2>&1 && return 0; done
  return 1
}
end=$(deadline)
say "watching: $PROFILE_BUSY while busy, $PROFILE_IDLE otherwise, $PROFILE_BATTERY on battery; ${#PERF_PATTERNS[@]} patterns"
quiet=0
while ! past "$end"; do
  now=$(powerprofilesctl get 2>/dev/null)
  if on_battery; then
    want=$PROFILE_BATTERY; why="on battery"; quiet=0
  elif perf_running; then
    want=$PROFILE_BUSY; why="a test run"; quiet=0
  else
    quiet=$((quiet + STEP))
    if [ "$quiet" -ge "$PROFILE_COOLDOWN" ]; then want=$PROFILE_IDLE; why="nothing running"; else want=$now; fi
  fi
  if [ -n "$want" ] && [ "$want" != "$now" ]; then
    if powerprofilesctl set "$want" 2>/dev/null; then
      say "$now -> $want ($why)"
      [ "$NOTIFY_PROFILE" = yes ] && notify low "Power profile: $want ($why)"
    fi
  fi
  sleep "$STEP"
done
say "turned itself off after ${AUTO_OFF_HOURS} h"; notify normal "Power profile watcher turned itself off after ${AUTO_OFF_HOURS} h"
