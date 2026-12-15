# Guards

An Omarchy bar widget for leaving a laptop on an unattended run. Three guards, each a user systemd unit:

| Guard | Unit | What it does |
|---|---|---|
| Lid and power | `guard-lid` | Holds a lid-switch lock (and sleep, and idle if you like), so the run goes on with the lid closed; turns the display off under a closed lid. On battery it warns, then hibernates (or suspends, powers off, or only warns) at a low charge. |
| OLED | `guard-oled` | Turns the display off (DPMS only: no lock, no sleep) after a while with no keyboard, touchpad or USB input, read from `/proc/interrupts`. Always, or only while Stay awake is on. |
| Power profile | `guard-profile` | One profile while tests run, another otherwise, a third on battery. |

## Install

```
omarchy plugin add https://github.com/puneethkethanapalli/guards --enable --yes
```

That puts the shield on the right of the bar. Update with `omarchy plugin update io.github.puneethkethanapalli.guards`,
remove with `omarchy plugin remove io.github.puneethkethanapalli.guards` (stop the guards first: `guards stop all`).
After an update, `omarchy restart shell` loads the new widget; the bar keeps the old one until then.

Needs `jq`, `powerprofilesctl` and Hyprland, all part of Omarchy.

## Use

Click the shield for the switches. The arrow beside each switch opens that guard's settings, with sliders for the numbers;
**All guards** holds the ones they share. Right-click turns all on, or all off when any is on.
The icon is an outline with none on, half-filled with some, and checked with all of them.

## Settings

Every setting in the card is also a line in `~/.config/omarchy/guards.conf`, which `guards config` reads and
writes. A change restarts the running guards it affects.

| Setting | Default | |
|---|---|---|
| `LOW_BATTERY` | `10` | On battery at this % or less, do `LOW_BATTERY_ACTION` (0: never) |
| `LOW_BATTERY_ACTION` | `hibernate` | `hibernate`, `suspend`, `poweroff` or `notify` (only warn) |
| `LOW_BATTERY_WARN` | `15` | Warn once per discharge at this % (0: never) |
| `LID_BLOCK` | `lid-sleep` | What the lid guard blocks: `lid`, `lid-sleep` or `lid-sleep-idle` |
| `LID_DISPLAY_OFF` | `yes` | Turn the display off when the lid closes |
| `INHIBIT_REASON` | `Unattended run` | The reason `systemd-inhibit --list` shows |
| `IDLE_SECONDS` | `120` | OLED guard: display off after this long with no input |
| `OLED_WHEN` | `always` | `always`, or `stay-awake`: only while Omarchy's Stay awake is on |
| `INPUT_IRQ` | `i8042\|xhci_hcd\|ELAN\|SYNA\|ALPS\|i2c-hid\|i2c_hid` | `/proc/interrupts` lines that count as input (a regex) |
| `PROFILE_BUSY` | `performance` | Profile while tests run |
| `PROFILE_IDLE` | `balanced` | Profile otherwise |
| `PROFILE_BATTERY` | `balanced` | Profile on battery, whatever runs |
| `PROFILE_COOLDOWN` | `60` | Seconds after the last test run before going back |
| `PERF_PATTERN` | vitest, Playwright, ci-local, `supabase test db` | A process that counts as a test run (`pgrep -f` pattern); one line each |
| `AUTO_OFF_HOURS` | `0` | Every guard turns itself off after this many hours (0: never) |
| `NOTIFY` | `yes` | Notifications: low battery, the action, a guard turning itself off |
| `NOTIFY_PROFILE` | `no` | Also a notification on each profile change |
| `START_AT_LOGIN` | none | Guards to start when you log in, comma-separated: `lid,oled` |

```
guards config                                  # every setting: now, default, allowed
guards config set LOW_BATTERY 8 LOW_BATTERY_ACTION suspend
guards config add PERF_PATTERN 'cargo test'
guards config remove PERF_PATTERN 'supabase test db'
guards config reset IDLE_SECONDS               # or reset everything: guards config reset
guards config edit
```

The file is read as `KEY=value` lines, never run as a script, and a value that doesn't fit is ignored with a warning.

The bar widget's own options, set with `omarchy bar set io.github.puneethkethanapalli.guards <key> <value>`:

| Option | Default | |
|---|---|---|
| `rightClick` | `all` | `all`, `lid`, `oled`, `profile` (toggle that one), `popup`, or `none` |
| `showCount` | `false` | Show how many guards are on beside the shield |
| `highlightWhenOn` | `false` | Draw the shield in the alert colour while any guard is on |
| `guards` | all | The guards shown, e.g. `'["lid","oled"]' --json` |
| `refreshSeconds` | `10` | How often the widget checks the guards (3 to 300) |

## Command line

`bin/guards` in the plugin folder. To have it as `guards`:
`ln -s ~/.config/omarchy/plugins/io.github.puneethkethanapalli.guards/bin/guards ~/.local/bin/guards`

```
guards status              # JSON: each guard's state and last log line, the power state and the settings
guards start <lid|oled|profile|all>
guards stop <lid|oled|profile|all>
guards restart <guard|all> # only those running
guards log <guard>         # follow its journal
guards autostart           # start the START_AT_LOGIN guards, once per login (the widget runs it)
guards on-ac <cmd...>      # the charger guard: wait while on battery, then run cmd
```

`on-ac` is the charger guard: put it in front of a heavy command (CI, browser tests, model checks) and it waits for
the charger. `GUARDS_BATTERY_OK=1` runs it anyway.

## One-time setup for the low-battery action

The lid guard's low-battery action can need two things a fresh Omarchy doesn't have yet. The card shows a
**Finish setup** button while either is missing (it opens a terminal and asks for your password once), or run
`guards setup`:

- **Hibernation.** Omarchy leaves it off until `omarchy-hibernation-setup` makes a swapfile and turns on resume;
  `guards setup hibernation` runs that, and it works only after you restart the laptop. Until then **Hibernate** is
  greyed out in the card with what it needs ("set up first", "restart first"), the steps are shown under it, and the
  guard suspends instead, which keeps the run in RAM for days at a low charge. If Omarchy has sleep turned off, both
  Hibernate and Suspend are greyed out and the guard only warns.
- **Acting past other programs' sleep blocks.** Programs such as T3 Code or a video player can block sleep, and
  logind then refuses the hibernate, suspend or power off without an admin password. `guards setup` installs a polkit
  rule (`guards setup rule`), `/etc/polkit-1/rules.d/49-omarchy-guards.rules`, that allows those three for your user
  in your own active local session, and nothing else. `guards setup remove` takes it out; `guards setup check` shows
  what's missing.
