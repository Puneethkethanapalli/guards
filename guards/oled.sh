#!/usr/bin/env bash
# OLED guard. Turns the display off (DPMS only: no lock, no sleep) after IDLE_SECONDS with no key, touchpad or USB
# input, read from /proc/interrupts, so an OLED doesn't hold a still picture for hours. OLED_WHEN=stay-awake does
# this only while Omarchy's Stay awake is on (otherwise the screensaver and idle lock already do). Any key or mouse
# move turns the display on again (Hyprland's key_press_enables_dpms and mouse_move_enables_dpms).
set -u
. "$(dirname "$0")/common.sh"
STEP=5
count() {
  awk -v re="$INPUT_IRQ" '$NF ~ re || $(NF-1) ~ re {for (i = 2; i <= NF; i++) if ($i ~ /^[0-9]+$/) n += $i} END {print n + 0}' /proc/interrupts
}
end=$(deadline)
last=$(count); still=0
[ "$last" = 0 ] && say "no input interrupts match INPUT_IRQ='$INPUT_IRQ': set it with guards config set INPUT_IRQ"
say "display off after ${IDLE_SECONDS} s with no input ($OLED_WHEN)"
while ! past "$end"; do
  sleep "$STEP"
  now=$(count)
  if [ "$now" != "$last" ]; then last=$now; still=0; continue; fi
  still=$((still + STEP))
  if [ "$OLED_WHEN" = stay-awake ] && ! stay_awake; then still=0; continue; fi
  if [ "$still" -ge "$IDLE_SECONDS" ] && display_on; then
    dpms off
    if display_on; then say "display still on after the dispatch"; else say "display off after ${still} s with no input"; fi
    still=0
  fi
done
say "turned itself off after ${AUTO_OFF_HOURS} h"; notify normal "OLED guard turned itself off after ${AUTO_OFF_HOURS} h"
