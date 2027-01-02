# hyprphone

Phone-adapted Hyprland shell + one-command installer for Arch Linux ARM phones.

Built on [nandoroid-shell](https://github.com/na-ive/nandoroid-shell) (pinned commit `7794f3699ea9068e7a062c9eedcdd829d9c2de90`, AGPL-3.0). The whole shell is vendored under `config/shell/` and patched for portrait, touch-first use; upstream IPC targets, config path `~/.config/nandoroid/config.json`, and start command `quickshell -c nandoroid` are kept.

## Install

```bash
./install.sh            # minimal: Hyprland + shell + keyboard + gestures + rescue picker + wtype
./install.sh --full     # also utilities, theming packages, JetBrains Mono/Noto CJK, Google Sans Flex
./install.sh --dry-run  # print everything, change nothing
./install.sh --yes      # fully non-interactive (default when stdin is not a TTY)
```

Useful flags: `--scale N` (default: auto from `/sys/class/drm/*/modes`, `clamp(round_half(width/480, 0.25), 1, 3)`), `--keyboard PKG|none`, `--no-packages`, `--shell-only`, `--no-autologin`, `--force-arch`, `--uninstall`, `--purge`. See `./install.sh --help`.

After install: reboot, or run `quickshell -c nandoroid` in an existing Hyprland session. tty1 autostart is written to `~/.bash_profile` plus a getty autologin drop-in (skip the system-wide part with `--no-autologin`).

The installer also builds `plugin/hpnav`, a Hyprland plugin that lets the app window itself follow the finger in a swipe. `hyprphone-plugin` loads it at the start of a session and builds it again after a Hyprland update (needs g++, pkgconf and Hyprland's headers); without it Recents moves pictures of the windows.

## Gestures

| Gesture | Action |
|---|---|
| Swipe up from the bottom edge, quickly | Home: an empty desktop right of the others |
| The same swipe, resting on the way | Recents: the desktop has shrunk under the finger from the first pixel and settles as a card, its neighbours beside it |
| ... and back down, or let go slowly below about a fifth of the screen | The app returns to its place |
| Sideways along the bottom edge (lowest 24 px) | The neighbouring desktop |
| In Recents | Tap opens, a long press puts that window next to the app you came from, throwing a window up closes it (one of several on a card, or the whole card when there is only one), "Add an app" under the card opens the drawer to put another app beside its windows, sideways scrolls, a tap beside the cards goes home |
| Swipe up on the home screen, above the bottom edge | App drawer, moving with the finger |
| Swipe up from the bottom edge on the home screen | Recents come in under the finger; let go past the tick (or flick) to keep them |
| Swipe down on the open drawer, list at its top | Closes it |
| Long press on an app in the dock, the drawer or its search | What can be done with it: its own shortcuts, a new window, pin, move, close, app info |
| Swipe up from the bottom edge over an open panel | Closes the panel |
| Swipe in from the left or right edge | [Back](#back); the arrow fills when lifting will go back, returning to the edge calls it off, a flick fires early |
| Swipe down from the status bar | Notifications from the left half, Quick Settings from the right (or "Two swipes", see below); the sheet follows the finger |
| Swipe from a bottom corner, diagonally inward | Recents |
| Hold both bottom corners for a second | Rescue app picker (works without the shell) |
| 1 finger rests, a 2nd swipes left/right; or 3 fingers swipe | Next / previous desktop |
| 3 fingers rest, then drag | One window floats and follows the fingers; dragged to a side edge it moves to the neighbouring desktop |
| 3 fingers down / up | Quick Settings / app drawer |

**Desktops.** Every app opens on a desktop of its own, and the swipes move whole desktops with all
their windows; two apps stand side by side only where you put them, from Recents, and are one card there.
Dialogs and further windows of the same app stay with it. `"phone": { "newApps": "beside" }` in
`~/.config/nandoroid/config.json` puts new apps next to the open windows instead
(`config/hypr/nandoroid/desktops.lua`).

### Back

One swipe, from either side edge, wherever you are. It takes the nearest of these:

| What is open | What Back does | The arrow shows |
|---|---|---|
| The on-screen keyboard (any of the three) | Hides it | a keyboard |
| A panel, dialog or menu of the shell, Recents | Closes it, the front one first | an arrow |
| An Android app | Android's own Back; on the app's first screen Android closes its window | an arrow |
| An app with pages (Firefox, Chromium, Files...) | Its own Back, Alt+Left | an arrow |
| A dialog of an app, a fullscreen video | Escape: closes it, leaves fullscreen | an arrow |
| Any other app | Escape | an arrow |
| An app that did nothing about the last Back | Puts it away, as the swipe home does; it stays in Recents as it was | a house |
| A terminal | What the program in it takes for Back, see below; at the prompt it is put away | an arrow, or a house |
| A calculator, a video player | Put away at once: they have nothing to go back to | a house |
| The home screen, the lock screen | Nothing; the edges are not taken | |

With two apps on the screen it goes to the one used last. Where the arrow is a house the app gives way
under the finger, so you see beforehand that it is about to leave. Returning to the edge calls any Back off.

**The app's end.** Linux apps do not say whether they have somewhere to go back to, and a key they have no
use for is lost without a sign. So touch-shell looks at the screen as the swipe begins and
0.6 s after the key, and twice more for a slow app (`touch/src/echo.rs`; the pictures are compared and dropped). If nothing changed, the
next Back within 5 s leads home. Touching the app, or swiping again sooner, starts anew, so several quick
Backs in a row only ever go back. An app that moves all the time (an animation) is never found at its end.

**In a terminal** Back goes by the program in front there, which the kernel knows (`touch/src/running.rs`: the
window's process, its pty, the pty's foreground group in `/proc`), also behind `sudo` and at the end of a pipe:

| Program | Back |
|---|---|
| `less`, `more`, `man`, and what shows its output in them (`git log`, `journalctl`); `top`, `htop`, `btop` | `q`, leaves it |
| `vi`, `vim`, `nvim`, `hx`, `fzf`, `nmtui` | Escape; if that changes nothing, the next Back puts the terminal away with the program in it |
| `ranger`, `lf`, `nnn`, `yazi` | Left, the folder above |
| The prompt, a command at work, anything else | The terminal is put away. The command goes on, and what you typed stays |

Nothing that could end a command is ever sent, Ctrl+C least of all, and no key goes out if another program has
come to the front during the swipe. With several tabs, or several `footclient` windows, it is not known which one you see: unless
all of them call for the same key, the terminal is put away. The same holds for `tmux` and `ssh`, where the program is out of sight.

**What counts as the swipe.** The finger lands within 28 px of the edge (Android's 24dp), goes inwards
at up to 60 degrees to the horizontal, and lifts after 32 px, or after 14 px if it is still moving. The direction is
read over the first 24 px, so a thumb's arc may begin steeply, while a scroll along the edge goes to the
app after 10 px as before. A finger may rest at the edge for 0.45 s first. Over the keyboard the strip is
20 px and the rest 0.3 s, for the keys there. A hand resting on the other side of the phone does not stop
it. The numbers are together at the top of `touch/src/nav.rs`, and the strip's width is `stripWidth` below.

`journalctl --user -u hyprphone-touch` has a line for each Back with where it went, and for each swipe
near an edge that was not one, with the reason. `cargo test --test back` in `touch/` plays the swipes that have to
work and those that must not; `-- --ignored --nocapture` adds how many of 20000 random ones do.

Your own rules go in front of `touch/data/back.json` in `~/.config/nandoroid/back.json`, read when
touch-shell starts:

```json
{
  "stripWidth": 28,
  "apps": [ { "app": "org.gimp.*", "back": "Escape", "appKeepsEdges": ["left"] } ],
  "programs": [ { "program": "mc", "back": "F10" }, { "program": "htop", "back": "home" } ]
}
```

`back` is a key for wtype (`Alt+Left`), `home`, `nothing`, or for a terminal `program`: as `programs` say; `fullscreen` is another answer for the fullscreen
window; `appKeepsEdges` leaves an edge to the app, for a game or a drawing app.

### In a terminal

Taps and scrolls are the terminal's own. A finger that rests on its text belongs to the shell
(`services/TerminalMenu.qml`, drawn by `panels/Gestures/TerminalRing.qml`):

| The finger | What happens |
|---|---|
| Rests 0.3 s and moves on | Selects, word by word; held above or below the text it scrolls on through the history |
| Rests 0.6 s | The ring opens around it with a tick |
| Swipes onto a button of the ring and lifts | That button. Back in the middle calls it off |
| Lifts without having moved | The ring stays, to be tapped or swiped; a touch beside it, or Back, closes it |
| Lifts after selecting | The ring comes beside the selection; the two handles move its ends |

The buttons keep their places, for the hand to learn them. What can't be done now is dim.

| Place | Button | |
|---|---|---|
| Up | Stop | Ctrl+C to the program in front. It needs the longest swipe. Dim at an empty prompt |
| Right | Copy | What is selected |
| Left | Paste | Several lines into a program that would take them as typed commands: it asks first |
| Down | Ctrl | Rest on it, or tap it, and a second ring opens with letters: C stop, R history, L clear, Z pause, D end |

The letters are yours to choose, in the order from the top clockwise: `"phone": { "terminalCtrl": ["C", "R", "L", "Z", "D"] }`
in `~/.config/nandoroid/config.json`, three to six of them.

Selecting needs **kitty**: the shell asks kitty for its own selection, so nothing in kitty is changed or
patched. When the shell first starts it puts a marked `include` at the top of `kitty.conf` and touches nothing else there;
kitty reads it at its next start. The include opens a socket in `$XDG_RUNTIME_DIR` on which kitty answers one
script only, `kitty_touch.py`; all other remote control stays refused (`kitty_allow.py`). To take it out for good:

```sh
sh ~/.config/quickshell/nandoroid/scripts/terminal/kitty.sh off
```

Any other terminal (foot, Alacritty...) has the ring with Stop, Paste and Ctrl, sent as keys, and no selecting. In a
program that takes the mouse (`vim` with `mouse=a`, `htop`) a resting finger still is the ring's. Without the shell a
long press reaches the terminal as before.

### How touch works

`touch-shell` (`touch/`, Rust, user service `hyprphone-touch`) is the only program that turns touches
into gestures. It holds the touchscreen alone (`EVIOCGRAB`) and passes the apps' touches on through a
virtual one (`/dev/uinput`), so an app sees nothing of a gesture. A finger that lands where a gesture
could start is held back until its first movement (10 px) shows which it is; a tap reaches the app when
it lifts, a long press after 0.3 s (in a terminal it is the shell's, see above). Held back rather than cancelled later, because Hyprland has no way to
cancel a touch for the app: up to 0.57 `CSeatManager::sendTouchCancel` is never called.

- `router.rs` decides who gets a finger, `nav.rs` where a swipe leads, `engine.rs` what happens then.
  Hyprland's state is read by a thread of its own and commands run on another, so no finger waits.
- The shell follows over `$XDG_RUNTIME_DIR/hyprphone-touch.sock` (the lines are listed in `engine.rs`):
  `services/TouchStream.qml`, then `NavGesture` (`panels/Recents`), `BackNavigation`, `DrawerPull`.
- Without the shell the swipes still work: home, neighbours, Back, and the rescue picker from home.
- If touch-shell dies, the kernel hands the touchscreen back to Hyprland in the same moment; if it
  hangs for 0.5 s a timer kills it. systemd starts it again, and until then the shell's strips do Back.
- Without `/dev/uinput` it only reads along: the gestures work, but the app under the finger gets the
  touches too. `install.sh` opens the device to the `input` group with a udev rule.
- `hyprphone-screen` asks it over the same socket to pass nothing on while the screen is off, and takes
  the touchscreen itself when it is not running.

Recents is drawn by the shell over the real desktop, which does not move: live pictures of the windows
(Hyprland's toplevel export, on the GPU) at first exactly in place. The alternative was a Hyprland plugin
that scales the desktop in the compositor. It would save a frame of delay, but has to be rebuilt for every
Hyprland build, and an error in it takes the whole session down.

Log: `journalctl --user -u hyprphone-touch` says at the start whether it `holds the touchscreen`, then where
each bottom swipe led. `touch-shell --replay FILE` plays recorded touches (`size W H`, `down ID X Y`,
`move ID X Y`, `drag ID X Y MS`, `up ID`, `sleep MS`; samples in `tests/motion/touches/`).


### How things move

What follows a finger goes on at the finger's speed when it is let go, and can be caught again on its
way: `widgets/Spring.qml` (grab, hold, release, glideTo) with `widgets/Speedometer.qml` for the speed.
Its `response` is the weight, in seconds, and `damping` below 1 lets it swing. Surfaces that move this way
have `no_anim` in `nandoroid.lua`, or Hyprland fades them in over the movement.

`tests/motion/motion.sh` films a gesture and says how late the movement began, how the speed changed at
the lift, and whether it stuttered: `motion.sh phone` on the phone for 10 seconds of real touches,
`motion.sh film NAME` in the cloud render for a recorded one. To measure something new, give it a line of
`MotionLog.note("name", value)`.

## Quick settings and power menu

One shade, as on Android. Pulled down on the left it shows the notifications; pull down again for the quick settings, swipe up to fold them away. Pulled on the right it opens with the quick settings unfolded, and a swipe up closes it. Settings > Notifications > Swipe down from the top > Two swipes makes it one shade for both halves: the first swipe shows the notifications with the first two rows of your tiles above them, the second brings the sliders and all tiles, a swipe up or Back folds them again.

- `services/QuickToggles.qml` says what a tile is and does, `panels/QuickSettings/phone/` draws it.
  The media player is a tile too (type `media`), four or two columns wide.
- Everything about the device is in one script, `config/shell/scripts/hyprphone-ctl.sh`: mobile data and
  hotspot (NetworkManager, ModemManager), airplane mode, flashlight (LED class), rotation sensor
  (iio-sensor-proxy), battery saver, sleep. `hyprphone-ctl.sh status` prints one line per control. A control
  without a backend is shown as an outline with the reason and comes alive when the backend appears. To
  replace one on your phone, put an executable at `~/.config/hyprphone/controls/NAME` that answers
  `status`, `on` and `off`. None of this has run on the phone yet; `tests/ctl.sh` checks it against
  stand-ins for the tools (`tests/fake-phone`).
- Tap switches, a long press opens the details. The pencil starts editing: drag to move, the badges
  remove, add and resize. A tile list from an older config is converted once: an untouched one becomes
  the phone default, an edited one keeps its order, sizes and removals (the old list stays in
  `quickSettings.togglesBefore`).
- The power menu's "Screen off" goes through `hyprphone-screen`, never `systemctl suspend`. Power off,
  restart and log out need a second tap.

## Sensors

From `net.hadess.SensorProxy` (on Eidolon the package `eidolon-sensors`, elsewhere iio-sensor-proxy), read by
`services/Sensors.qml`; a sensor is on only while something below wants it. None of this has run on the phone yet.

- **Auto-rotate** (`AutoRotate.qml`, a tile, off at first): one Hyprland monitor transform, with the same for
  `input:touchdevice`; touch-shell gets `turn N` and turns its gestures (`touch/src/turn.rs`). Never upside down.
  Known limit: lying down, the shade is too low for the quick settings tiles; the rest fits.
- **Automatic brightness** (`AutoBrightness.qml`, Settings > Display, on where there is a light sensor): the curve and
  the patience with shadows are in `core/functions/autoBrightness.js`. A move of the slider holds until the light is
  another one, and shifts the curve (`screen.autoBias`).
- **An ear at the phone in a call** (`EarSensor.qml`): dark and no touch, without locking. Calls of the modem only, and
  not one on the loudspeaker or in a headset where Eidolon says so.
- `hyprphone-screen` alone changes the backlight for them (`level PART`, `near`, `far`), so nothing lights a dark screen.

## Keyboard and rescue picker (no Quickshell needed)

Both are small Rust programs in `touch/` that draw their own Wayland layer surfaces, so they keep
working when the Quickshell shell crashes or hangs.

- `hyprphone-kbd` — the on-screen keyboard. It is the Wayland input method (`zwp_input_method_v2`):
  it slides up when a text field gets focus and hides when focus leaves, like Android's IME. Text
  goes in through the input method, Backspace/Enter (and typing into apps without text-input
  support) through a virtual keyboard. English and Russian letters, a symbols page, one-shot Shift
  and Caps (double tap), Backspace repeat, a hide key. Its window never takes keyboard focus, so a
  key tap leaves focus in the app; it pushes windows up with an exclusive zone. Colours follow the
  shell's Material theme when `~/.local/state/quickshell/user/generated/colors.json` exists. It runs
  as the user service `hyprphone-kbd.service` (restarts on its own) and is driven with
  `hyprphone-kbd ctl show|hide|toggle|status` (or `hyprphone-keyboard`, which also starts it).
  `SUPER + K` toggles it by hand. In the shell, tapping the app drawer's search field opens it and
  the drawer shrinks above it; taps on the keyboard no longer close shell panels.

  Which apps open it on their own: those that speak text-input-v3 or v1 to Hyprland, which covers
  GTK 3/4, Qt 6, foot, Firefox, and Electron/Chromium apps with the flags `install.sh` adds to
  `~/.config/electron-flags.conf` and `chromium-flags.conf` (`--ozone-platform-hint=auto
  --enable-wayland-ime --wayland-text-input-version=3`). Qt 5 and Xwayland apps never ask for it:
  use `SUPER + K`. After hiding it with its hide key, tapping the same field brings it back when the
  field reports a new cursor position (GTK 4 asks again by itself; an empty Qt field does not).
  When another input method (fcitx5, ibus, wvkbd) holds the seat it opens only on request and
  takes over within 3 s of the other one quitting. `hyprphone-kbd-report` logs a minute of text
  field activity into `~/hyprphone-kbd-report.txt`.
- Phosh's keyboards are the other choices: `hyprphone-keyboard use stevia` or
  `hyprphone-keyboard use squeekboard`, and `hyprphone-keyboard use hyprphone-kbd` goes back;
  `hyprphone-keyboard which` says which one is on. Only one input method can hold the seat, so
  their services conflict and the choice (`~/.config/hyprphone/keyboard`) decides which one
  Hyprland starts. Each runs as `hyprphone-osk@NAME.service` (`scripts/hyprphone-osk.sh`),
  outside the shell, takes English and Russian from `org.gnome.desktop.input-sources` (set to
  us + ru when empty; the globe key switches) and writes the same `hyprphone-kbd.visible` file,
  so the drawer stays above it; the drawer leaves the keyboard's strip out of its input region
  so key taps reach it.
  - Stevia (`phosh-osk-stevia`): word completion (with `hunspell-en_us`, `hunspell-ru`),
    long-press for ё, ъ and accents, a Terminal layout with Esc, Ctrl, Alt and arrows. Arch
    Linux ARM's stevia 0.59.0 does not run on Hyprland (it needs phoc's `zphoc_device_state_v1`);
    upstream main does, so until the next release build Eidolon's `packages/eidolon-stevia`.
  - squeekboard (`sudo pacman -S squeekboard`): ready-made in Arch Linux ARM, no completion;
    `config/squeekboard/keyboards/terminal/ru.yaml` adds the Russian terminal layout it lacks.
- `hyprphone-rescue` — an app picker for when the shell is gone: search with its own keyboard,
  the installed apps (`.desktop` files), Restart shell, Terminal, and Reboot / Power off. Open it by
  holding a finger in each bottom corner for about a second, with `SUPER + Escape`, or with the
  bottom swipe when Quickshell is not running. Starting it again closes it.

## Updates, dependencies, buttons

- **Updates**: `install.sh` keeps a git checkout of TupaMem/hyprphone (the repo you ran it from, or
  `~/.local/share/hyprphone/source` when installed from a tarball, as Eidolon does) and writes
  `~/.config/nandoroid/install_state.json`. Settings > About > Updates, or `hyprphone-update`,
  then runs `update.sh`: it fetches main (Latest) or the newest tag (Release), re-runs the installer
  without touching packages, rebuilds the keyboard, gestures and rescue picker, and restarts the shell.
  If the checkout is missing (no git or network during the install), `hyprphone-update` clones it first.
- **System updates** (Eidolon only): the same page shows Eidolon's packages, Arch's and the image, and
  "Update all" does the system first (`eidolon-update`, a service of its own), then the shell. A kernel,
  start-up or system scripts come only with a new image; the page says when there is one to make.
- **Android apps** (Eidolon only): Settings > Android apps sets the container's density, font, theme,
  language, resolution and how long it stays in memory, through `eidolon-android`. Without the command
  the page is not in the list.
- **Dependency Check** (Settings > About) lists every package the installer puts in, with a Phone
  section for the keyboard, gestures, rescue picker and what builds them. Install opens a terminal
  with paru, yay or pacman; the hyprphone parts are rebuilt with `hyprphone-update`.
- **Screen timeout**: after `screen.offAfter` seconds without a touch (`~/.config/nandoroid/config.json`,
  default 60, 0 = never) the screen fades off; for the last 3 seconds it is dimmed as a warning.
- **Power button** (`hyprphone-screen`, a user service that does not need Quickshell): a short press
  turns the screen off, the next press turns it on with the same brightness; plugging in a cable lights a dark screen for 10 seconds (a touch keeps it on); holding it for 2.5
  seconds (`HYPRPHONE_POWER_HOLD`) opens the power menu, from a dark screen too. While the screen is
  off, touches reach nothing. Off means backlight 0, not DPMS: the OnePlus 13 panel did not come back
  from DPMS off and the phone reset itself. The phone does not sleep, apps keep running.
  `hyprphone-screen on|off|toggle|status` does the same from a terminal or SSH. If the screen ever
  stays dark: `pkill hyprphone-scr` (over SSH, as root too): it lights the screen as it exits and is started again.
- **Screenshots**: power + volume down (`hyprphone-screen` sees both keys and keeps the volume, the
  screen and the power menu out of it), or the quick settings tile. The picture stands in the corner
  for 8 seconds with Share, Edit and Delete; a tap on it opens the gallery: swipe, pinch, double tap,
  swipe down to put it away. A deleted picture can be brought back for 6 seconds. Needs `grim`;
  editing needs `swappy` or `satty`.
- **Sharing** (`config/shell/services/Share.qml`) offers what is installed: devices of KDE Connect,
  LocalSend, Thunderbird, messengers (the picture is copied, to be pasted there) and the apps that open
  pictures. Android apps are not among them: their container sees neither the files nor the clipboard.
- **Night light** (Settings > Display > Eye Care): off, on by hand, or by itself from sunset to sunrise
  (the place is that of the weather) or between two times. By itself it comes over half an hour and is
  gone by the end of the night; the dark theme can follow the same hours. What is switched by hand holds
  until the next evening or morning. `services/NightTime.qml` decides, `scripts/night-light.sh` tells `hyprsunset`.
- **Lock screen** (Settings > Lock screen): opens with the password of the user account; a digits-only
  password makes the PIN pad enough, letters can be turned on. It shows notifications in full, only
  the apps, or none. The switch at the top of its page ("Use the lock screen", `lock.auto`) has it come when
  the screen turns off and at the start; it is off until turned on. "Lock now" is there to try the password first. It refuses to lock when the account
  has no password that could open it again. If Quickshell dies while locked, it locks again at its
  next start.
- **What runs under the lock**: a look at the time is all it is lit for, most of the time. On Eidolon the apps that its power
  service froze in the dark sleep on until the PIN keys come up (`services/AppSleep.qml`; how the two talk is in
  Eidolon's docs/POWER.md, "Behind the lock screen"; `lock.appsSleep`, on). A tap on the lock's player wakes them for a minute.
  The shell itself keeps to what the lock shows: work that only fills the desktop or the panels goes by
  `ScreenPower.inUse`, which is false in the dark and under the lock (a clock by the second, the uptime, lyrics, sound waves, live wallpapers,
  the system monitor's figures). An endless animation has to say when it runs (`tests/animations.py`): one that did
  not, in a window nobody saw, had the shell awake 60 times a second for good and the lock drawing without a pause.
- **The look of the lock**: Settings > Lock screen > Look, with a small lock screen that shows each change at once
  (`lock.clock`, `lock.weather`, `lock.showAlarm`, `lock.message`, `lock.leftButton`, `lock.rightButton`). A new face is a line in
  `panels/Lock/LockLook.qml` and a component in `LockClock.qml`; none may show seconds or move by itself. The weather there is
  what the shell knows: the forecast is kept for every hour it reaches (`Weather.nowcast`, `Weather.ahead`), so it is right hours
  later without the network. `services/Weather.qml` asks for a new one only while the phone is in use, and after a failure waits 5 minutes.
- **Buttons**: a press is cancelled when the finger slides off the button before lifting.
- **Battery**: `upower` is installed and its service enabled; the status bar battery icon reads it.
- **Brightness**: on the phone the Quick Settings slider is the backlight only (no "Dim" range),
  and it stops at 2% so the panel never goes black.

## What was adapted from nandoroid

- `config/shell/core/PhoneConfig.qml` — portrait/touch layout tokens (new singleton).
- `config/shell/core/Appearance.qml` — sidebars become full-width sheets; calendar, dashboard, lock input and context menu sized for a ~480dp portrait screen.
- `config/shell/panels/QuickSettings/QuickSettingsPanel.qml` — one full-bleed shade for quick settings and notifications, with zero gaps on phones.
- `config/shell/panels/Launcher/Launcher.qml`, `LauncherContent.qml` — edge-to-edge 80% height bottom sheet, 4-column app grid with adaptive cell width.
- `config/shell/panels/Recents/` — home and Recents, following the finger.
- `config/shell/panels/Gestures/` — the Back arrow, and edge strips that stand in for touch-shell.
- `config/shell/panels/Settings/` — a phone settings app: a grouped list, a page over it, Back from any depth to the one before. `services/SettingsPages.qml` lists the pages (one entry and a file in `pages/` make a new one); the pages are built from the rows in `widgets/phone/` (`SettingPage`, `SettingSection`, `SwitchRow`, `PickRow`, `StepperRow`, `SliderRow`, `ChoiceRow`…). The search reads the titles of rows and sections from the code of the pages (`core/functions/settingsIndex.js`), so a row needs nothing but `title: I18nService.tr("…")`; `also: ["…"]` adds other words to find it by.
- `config/shell/panels/SystemMonitor/` — full-screen window, top-level pages as tabs, stacked overview header, narrower process table (no User column).
- `config/shell/panels/Dashboard/` — clock and calendar as a full-screen sheet: the month with the picked day's events, alarms, timer, stopwatch. Notes, kanban, translator and pomodoro are gone (their files in `~/.cache/nandoroid` are left alone).
- `config/shell/panels/Session/SessionContent.qml`, `panels/Overview/Overview.qml` — power buttons and workspace previews sized to the screen width.
- `config/shell/panels/WallpaperSelector/` — a full-screen sheet: home or lock screen, a row of folders and online sources, previews in the shape of the screen.
- `config/shell/panels/Background/` — the home screen under the windows. A long press on a widget takes it in the hand: `WidgetEditor.qml` shows where it will land, sizes it by its corner and has the buttons to add, set up and remove one; `HomeWidget.qml` is one widget and its place. `services/HomeWidgets.qml` lists the widgets (a new one is a line there), `core/functions/widgetGrid.js` finds the free place (columns, clear of the status bar, the dock and the other widgets).
- `config/shell/widgets/phone/` — what these screens share: the sheet that slides from behind the bar, setting rows, round buttons, the media card.
- Spotlight and the Quick actions bar are gone: the app drawer searches, quick settings hold the tools.
- `config/shell/panels/StatusBar/` — bar is 54 px so the front camera (28 px hole, centred 27 px from the top; from LineageOS `device/oneplus/dodge`) sits inside it; the island pill is tall enough to hide the camera and the workspace dots leave the middle slot empty under it (`PhoneConfig.cameraCutout*`); the gradient fades with eased stops, and the text colour is picked from the strip of wallpaper actually under the bar.
- `config/nandoroid/config.json` — dock on, shown only while the workspace has no tiled windows (empty or only floating); 4 workspace dots (2 on each side of the camera).
- `config/shell/panels/Launcher/` — app drawer fills the screen below the status bar, with a handle, bigger icons and names only; it opens on the apps, not the keyboard, and a tap anywhere on the search pill focuses it and opens the keyboard (a tap beside the text line used to fall through and close the drawer).
- `config/shell/panels/Dock/` — apps only. Until something is pinned or moved by hand it holds what a phone has there out of the installed apps: calls, messages, browser, files, terminal (`dockApps` in `core/functions/launcherSearch.js`). The icons keep their own colours (Themed Icons mutes them), and the Recents, screenshots and drawer buttons are off; Settings > Home screen > Dock changes both; the screenshots are an app in the drawer.
- Search in the drawer finds apps, settings and actions by plain words, English or Russian (`WORDS` in the same file: add yours there). The chips under the field search files, the clipboard, emoji or the web; the old signs (`? ; : ! < >`) still work and choose the same chips.
- `config/shell/panels/OSD/`, `services/Osd.qml` — the card a volume key brings up: the slider follows the finger and stays while it is touched, the bell switches to silent, the arrow unfolds the other levels. The lock screen shows it too.
- `config/pipewire/`, `config/systemd/hyprphone-levels.service`, `services/SoundLevels.qml` — media, notifications and alarms each at a volume of their own: three sinks in front of Eidolon's sink for the speaker, run as a PipeWire client of their own (`~/.config/hyprphone/levels.conf`). A program's sound counts as a notification when the program marks it so (`media.role`); everything else is media. The alarm never goes below 30 % and stays on the speaker when headphones are on. While an alarm rings the volume keys move the alarm; in a phone call they move the voice of the other side (`services/CallSound.qml`, with Eidolon's `eidolon-calls`). `systemctl --user disable --now hyprphone-levels` brings back one level. `tests/levels.sh` measures all this on a real PipeWire.
- `config/shell/services/OnScreenKeyboard.qml`, `services/GlobalFocusGrab.qml` — the shell side of hyprphone-kbd: whether it is up and how tall, and keeping panels open when the keyboard is tapped (a tap on another program's window ends Hyprland focus grabs).
- `config/nandoroid/config.json` — phone preset: compact status bar (status icons / clock / battery), desktop clock/widgets/cava off, onboarding skipped.
- `config/hypr/` — Lua config: auto-scaled monitor, new apps on their own desktops, shell autostart, hardware key binds, layer rules.
- `scripts/hyprphone-keyboard.sh` — show/hide/toggle hyprphone-kbd (starts it if needed); wvkbd only as a fallback when hyprphone-kbd is not installed. Installed to `~/.local/bin/hyprphone-keyboard`.
- `touch/src/bin/hyprphone_screen.rs`, `touch/src/screen.rs`, `config/systemd/hyprphone-screen.service` — screen off and on.
- `config/systemd/hyprphone-kbd.service` — keyboard user service, installed to `~/.config/systemd/user/`.
- `install.sh` — non-interactive Arch ARM installer: package installs via `pacman` with AUR helper fallback, every package failure is non-fatal and reported; timestamped backups under `~/.local/state/hyprphone/backups/`; preserves `~/.config/nandoroid/config.json` and `user_persistence.lua`; injects into an existing `hyprland.lua` via a marked block.

## Layout preview (no phone needed)

`tests/render/render.sh` renders this checkout at the phone's 1440x3168 x3 (480x1056 logical) in a headless sway inside an Ubuntu 26.04 chroot (Qt 6.10, Quickshell built from source) and saves screenshots:

```bash
sudo tests/render/render.sh setup
sudo tests/render/render.sh start
sudo OUT=shots tests/render/render.sh shot after settings settings2 monitor0 dashboard session
```

Hyprland itself needs a GPU render node, so the preview uses sway; Hyprland window rules are emulated and Hyprland IPC data (monitors, workspaces) is absent.

## Uninstall

```bash
sh ~/.config/quickshell/nandoroid/scripts/terminal/kitty.sh off  # first: the include in kitty.conf
./install.sh --uninstall          # removes shell, hypr module, helper, config hooks
./install.sh --uninstall --purge  # also removes ~/.config/nandoroid
```

## Known limits

- Runtime-verified only statically (`bash -n`, `sh -n`, `qmlformat` parse, JSON check, dry-run, fake-HOME install/uninstall); not yet booted on the phone. `qmllint` skips Quickshell imports, so it was not used as a gate.
- `quickshell-git`, `matugen-bin`, `ttf-material-symbols-variable-git` are AUR packages; on Arch ARM they may need an AUR helper or manual build. Without the Material Symbols font, icons render as ligature text.
- Monitor scale is written from the panel mode at install time; re-run with `--scale N` or edit `~/.config/hypr/nandoroid/phone.lua` if the resolution changes.
- If `~/.config/hypr/hyprland.conf` exists instead of `hyprland.lua`, the installer deploys the module but does not activate it (Lua-only) and warns.
- The keyboard and rescue picker were checked in the headless sway preview (typing en/ru into the app drawer, Backspace, shell restart from the rescue picker), not yet on the phone. Apps that use neither text-input-v3 nor focus changes need `SUPER + K` or `hyprphone-keyboard show`.
- Screen off/on (`hyprphone-screen`) was checked with a stand-in backlight and Hyprland socket, not yet on the phone: the real power key, taking the touchscreen and the panel itself are open.
- Back was played through touch-shell and the shell in the cloud render (sway), with made-up thumbs: the numbers, the second look in Hyprland (wlr-screencopy) and Android's windows have not been tried on the phone. A dialog inside an app's own window is not seen from outside: in Firefox an open menu gets Alt+Left.
- The terminal ring was tried in the cloud render with kitty 0.45 and foot; for the 0.51 of Arch Linux ARM only its source was read. Neither the phone nor the on-screen keyboard open under the ring has been tried.
- The rescue picker shows a letter instead of each app's icon.

## License

AGPL-3.0 (see `LICENSE`), inherited from nandoroid-shell. Modified source is this repository.
