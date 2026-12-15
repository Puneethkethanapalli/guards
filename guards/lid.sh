#!/usr/bin/env bash
# Lid and power guard. Holds a lid-switch lock (and, by LID_BLOCK, sleep and idle) so an unattended run goes on with
# the lid closed, and turns the display off under a closed lid. On battery it warns at LOW_BATTERY_WARN % and at
# LOW_BATTERY % lets the lock go and hibernates (or suspends, powers off, or only warns: LOW_BATTERY_ACTION), so a
# power cut pauses the run instead of the battery running flat under the lock.
. "$(dirname "$0")/common.sh"
lid=$(ls /proc/acpi/button/lid/*/state 2>/dev/null | head -n 1)
case "$LID_BLOCK" in
  lid) what=handle-lid-switch ;;
  lid-sleep-idle) what=handle-lid-switch:sleep:idle ;;
  *) what=handle-lid-switch:sleep ;;
esac
lock=""
take_lock() {
  systemd-inhibit --what="$what" --mode=block --who="Omarchy Guards" --why="$INHIBIT_REASON" sleep infinity &
  lock=$!
}
drop_lock() { [ -n "$lock" ] && kill "$lock" 2>/dev/null; wait "$lock" 2>/dev/null; lock=""; }
trap 'drop_lock' EXIT

act() {
  local cap=$1 verb
  verb=$(effective_action)
  [ "$verb" != "$LOW_BATTERY_ACTION" ] && say "hibernation is $(hibernate_state) here: $verb instead of $LOW_BATTERY_ACTION"
  [ "$verb" = notify ] && { notify critical "Battery at ${cap}%: plug in the charger"; return; }
  say "on battery at ${cap}%: letting the lock go and running $verb"
  notify critical "Battery at ${cap}%: $verb now"
  sleep 3
  drop_lock
  # Other programs may hold sleep blocks, and logind refuses under any. Ask past them first (hibernate: needs the
  # polkit rule in polkit/), then plainly.
  systemctl "$verb" --no-ask-password --check-inhibitors=no 2>/dev/null \
    || systemctl "$verb" --no-ask-password \
    || { say "$verb refused at ${cap}%"; notify critical "Battery at ${cap}%: $verb was refused"; }
  sleep 30
  say "back (battery $(battery_pct)%$(on_battery && echo ', on battery' || echo ', on the charger'))"
}

end=$(deadline)
say "holding: $what; at ${LOW_BATTERY}% on battery: $(effective_action)$([ "$LOW_BATTERY" = 0 ] && echo ' (off)')"
[ -n "$lid" ] || say "no lid switch found: the display stays as it is"
[ "$(effective_action)" != "$LOW_BATTERY_ACTION" ] && say "hibernation is $(hibernate_state) here: will $(effective_action) instead of $LOW_BATTERY_ACTION (guards setup)"
past_blocks_allowed || say "other programs' sleep blocks may stop the $(effective_action): guards setup allows it"
take_lock
last=""; warned=0; acted=0
while ! past "$end"; do
  if [ -n "$lid" ] && [ "$LID_DISPLAY_OFF" = yes ]; then
    state=$(awk '{print $2}' "$lid" 2>/dev/null)
    if [ "$state" != "$last" ]; then
      [ "$state" = closed ] && dpms off
      [ "$state" = open ] && [ -n "$last" ] && dpms on
      last=$state
    fi
  fi
  if on_battery; then
    cap=$(battery_pct)
    if [ "$LOW_BATTERY_WARN" -gt 0 ] && [ "$cap" -le "$LOW_BATTERY_WARN" ] && [ "$warned" = 0 ] && [ "$cap" -gt "$LOW_BATTERY" ]; then
      say "on battery at ${cap}%: warning"; notify normal "Battery at ${cap}%: $(effective_action) at ${LOW_BATTERY}%"; warned=1
    fi
    if [ "$LOW_BATTERY" -gt 0 ] && [ "$cap" -le "$LOW_BATTERY" ] && [ "$acted" = 0 ]; then
      act "$cap"
      # Only warn once per discharge; a hibernate or suspend comes back and may act again.
      [ "$(effective_action)" = notify ] && acted=1
    fi
  else
    warned=0; acted=0
  fi
  if [ -z "$lock" ] || ! kill -0 "$lock" 2>/dev/null; then take_lock; fi
  sleep 2
done
say "turned itself off after ${AUTO_OFF_HOURS} h"; notify normal "Lid and power guard turned itself off after ${AUTO_OFF_HOURS} h"
