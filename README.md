# Guards

An Omarchy bar widget for leaving a laptop on an unattended run. Three guards, each a user systemd unit:

| Guard | Unit | What it does |
|---|---|---|
| Lid and power | `guard-lid` | Holds a lid-switch and sleep lock, so the run goes on with the lid closed; turns the display off under a closed lid. On battery at `LOW`% or less, lets the lock go and hibernates. |
| OLED | `guard-oled` | Turns the display off (DPMS only: no lock, no sleep) after `IDLE_S` s with no keyboard, touchpad or USB input, read from `/proc/interrupts`. For when Stay awake is on. Ends after `MAX_H` h. |
| Power profile | `guard-profile` | Balanced by default; performance while a process matches `PERF_PATTERNS`; balanced on battery. Ends after `MAX_H` h. |

## Install

```
omarchy plugin add https://github.com/puneethkethanapalli/guards --enable --yes
```

That puts the shield on the right of the bar. Update with `omarchy plugin update io.github.puneethkethanapalli.guards`,
remove with `omarchy plugin remove io.github.puneethkethanapalli.guards` (stop the guards first: `guards stop all`).

Needs `jq`, `powerprofilesctl` and Hyprland, all part of Omarchy.

## Use

Click the shield for the switches; right-click turns all on, or all off when any is on.
The icon is an outline with none on, half-filled with some, and checked with all three.

## Command line

`bin/guards` in the plugin folder. To have it as `guards`:
`ln -s ~/.config/omarchy/plugins/io.github.puneethkethanapalli.guards/bin/guards ~/.local/bin/guards`

```
guards status              # JSON: each guard's state and last log line, and the power state
guards start <lid|oled|profile|all>
guards stop <lid|oled|profile|all>
guards log <guard>         # follow its journal
guards on-ac <cmd...>      # the charger guard: wait while on battery, then run cmd
```

`on-ac` replaces the old `power.sh` charger guard: prefix a heavy command (CI, browser tests, model checks)
with it and it waits for the charger. `GUARDS_BATTERY_OK=1` runs it anyway.

## Settings

Copy `guards.conf.example` to `~/.config/omarchy/guards.conf` and edit it. A guard reads it when it starts,
so turn it off and on again after a change.

## Hibernate past other programs' sleep blocks

Programs such as T3 Code hold a sleep block while agents work, and logind refuses a plain hibernate under it.
The lid guard first asks to hibernate past blocks, which needs a polkit rule (hibernate only, this user only):

```
sed "s/USER/$USER/" ~/.config/omarchy/plugins/io.github.puneethkethanapalli.guards/polkit/49-omarchy-guards-hibernate.rules.in | sudo tee /etc/polkit-1/rules.d/49-omarchy-guards-hibernate.rules
```

Hibernate also needs free swap of about half the RAM in use, or it fails with ENOSPC.
