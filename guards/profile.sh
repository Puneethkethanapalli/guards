#!/usr/bin/env bash
# Power profile watcher. Balanced by default (cooler); performance while a timing-sensitive run is going (a process
# matching PERF_PATTERNS); balanced again a minute after it ends, so two runs back to back don't flap it.
# On battery, balanced whatever runs. Ends by itself after MAX_H hours; the profile stays as it is.
set -u
. "$(dirname "$0")/common.sh"
end=$(( $(date +%s) + MAX_H * 3600 ))
perf_running() {
  local p
  for p in "${PERF_PATTERNS[@]}"; do pgrep -f -- "$p" >/dev/null 2>&1 && return 0; done
  return 1
}
say "watching; profile now $(powerprofilesctl get 2>/dev/null)"
quiet=0
while [ "$(date +%s)" -lt "$end" ]; do
  now=$(powerprofilesctl get 2>/dev/null)
  if on_battery; then
    want=balanced; quiet=0
  elif perf_running; then
    want=performance; quiet=0
  else
    quiet=$((quiet + 1))
    if [ "$quiet" -ge 3 ]; then want=balanced; else want=$now; fi
  fi
  if [ -n "$want" ] && [ "$want" != "$now" ]; then
    powerprofilesctl set "$want" 2>/dev/null && say "$now -> $want"
  fi
  sleep 20
done
say "ended after ${MAX_H} h"
