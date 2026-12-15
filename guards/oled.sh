#!/usr/bin/env bash
# OLED guard. With Stay awake on, the display never blanks; this turns it off (DPMS only: no lock, no sleep) after
# IDLE_S seconds with no key, touchpad or USB input, read from /proc/interrupts, so an OLED doesn't hold a still
# picture for hours. Any key or mouse move turns it on again (Hyprland's key_press_enables_dpms and
# mouse_move_enables_dpms). Ends by itself after MAX_H hours.
set -u
. "$(dirname "$0")/common.sh"
count() {
  awk -v re="$INPUT_IRQ" '$NF ~ re || $(NF-1) ~ re {for (i = 2; i <= NF; i++) if ($i ~ /^[0-9]+$/) n += $i} END {print n + 0}' /proc/interrupts
}
end=$(( $(date +%s) + MAX_H * 3600 ))
last=$(count); still=0
[ "$last" = 0 ] && say "no input interrupts match INPUT_IRQ='$INPUT_IRQ': set it in $CONF"
say "display off after ${IDLE_S} s with no input, for at most ${MAX_H} h"
while [ "$(date +%s)" -lt "$end" ]; do
  sleep "$STEP"
  now=$(count)
  if [ "$now" != "$last" ]; then last=$now; still=0; continue; fi
  still=$((still + STEP))
  if [ "$still" -ge "$IDLE_S" ] && display_on; then
    dpms off
    if display_on; then say "display still on after the dispatch"; else say "display off after ${still} s with no input"; fi
    still=0
  fi
done
say "ended after ${MAX_H} h"
