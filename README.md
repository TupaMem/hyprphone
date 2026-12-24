# hyprphone

Phone-adapted Hyprland shell + one-command installer for Arch Linux ARM phones.

Built on [nandoroid-shell](https://github.com/na-ive/nandoroid-shell) (pinned commit `7794f3699ea9068e7a062c9eedcdd829d9c2de90`, AGPL-3.0). The whole shell is vendored under `config/shell/` and patched for portrait, touch-first use; upstream IPC targets, config path `~/.config/nandoroid/config.json`, and start command `quickshell -c nandoroid` are kept.

## Install

```bash
./install.sh            # minimal: Hyprland + shell + keyboard + rescue picker + wtype + hyprgrass (best effort)
./install.sh --full     # also utilities, theming packages, JetBrains Mono/Noto CJK, Google Sans Flex
./install.sh --dry-run  # print everything, change nothing
./install.sh --yes      # fully non-interactive (default when stdin is not a TTY)
```

Useful flags: `--scale N` (default: auto from `/sys/class/drm/*/modes`, `clamp(round_half(width/480, 0.25), 1, 3)`), `--keyboard PKG|none`, `--no-packages`, `--shell-only`, `--no-autologin`, `--force-arch`, `--uninstall`, `--purge`. See `./install.sh --help`.

After install: reboot, or run `quickshell -c nandoroid` in an existing Hyprland session. tty1 autostart is written to `~/.bash_profile` plus a getty autologin drop-in (skip the system-wide part with `--no-autologin`).

## Gestures

| Gesture | Action | Source |
|---|---|---|
| Swipe from left/right edge inward | Back: an arrow follows the finger and lights up past the threshold; the keyboard hides, an open panel closes, or the app gets Escape (Android apps: Android's Back) | touch-shell + shell |
| Text field gets focus | Keyboard opens; leaving the field closes it | hyprphone-kbd |
| Hold both bottom corners for a second | Rescue app picker (works without the shell) | touch-shell → hyprphone-rescue |
| Swipe up from the bottom edge | The app follows the finger; a flick goes home: all windows of the workspace are put away together and stay in recents. In recents: home. Over a panel: closes it | touch-shell + shell |
| Swipe up from above the bottom edge, empty workspace | App drawer: moves with the finger, opens on a flick up or past a quarter of its height | touch-shell, shell |
| The same, resting before the lift | Recents: a card a task, the last used on the right. Tap: go there in place of the open app; long press: next to it; swipe a window up: close it; tap beside the cards: home | touch-shell + shell |
| Swipe along the bottom edge | The previous or next app in recents, following the finger | touch-shell + shell |
| Swipe down on the open launcher, list at its top | Closes on a flick down or past 110 px, with the same settling; less springs back | shell |
| Swipe down from the top, left half | Notification center, following the finger; a swipe up below the sheet closes it | touch-shell + shell |
| Swipe down from the top, right half | Quick Settings, the same | touch-shell + shell |
| 1 finger rests, 2nd finger swipes left/right | Next / previous workspace | touch-shell |
| 3 fingers rest, then drag | Window floats and follows the fingers; drag to a side edge moves it to the neighbouring workspace | touch-shell |
| 3-finger horizontal swipe | Workspace switch | Native Hyprland (`workspace_swipe_touch`) |
| 3-finger swipe down | Quick Settings | hyprgrass |
| 3-finger swipe up | App launcher | hyprgrass |

touch-shell (`touch/`, Rust) reads the raw multitouch device with evdev and sends Hyprland
dispatchers over its IPC socket. Its edge and corner actions call the shell through
`quickshell -c nandoroid ipc call`; the commands are set in `config/hypr/nandoroid/nandoroid.lua`
(`touch_env`). It is built by `install.sh` (needs `cargo`: `pacman -S rust`) and runs as the user service
`hyprphone-touch.service`, started with Hyprland and restarted if it stops. It reads the touchscreen
through evdev, so the user must be in the `input` group (`install.sh` adds it; reboot once after).
Check it with `systemctl --user status hyprphone-touch` or `journalctl --user -u hyprphone-touch`.
Each swipe up logs where it went: `journalctl --user -u hyprphone-touch | grep pull` shows
`Streamed` (the drawer followed the finger), `App` (home, recents), `Window` and `Unheard` (no shell connected: the old
toggle) or `Ignored`. `touch-shell --replay FILE` plays recorded touches (`size W H`, `down ID X Y`,
`move ID X Y`, `up ID`, `sleep MS`) through the same path, for testing without a touchscreen.
## Quick settings and power menu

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

The QML edge strips (`config/shell/panels/Gestures/`) handle Back and need no plugins; 3-finger gestures
need hyprgrass (`install.sh` adds it via `hyprpm` when available). If 3-finger gestures do nothing, run
`hyprpm reload -n` inside Hyprland and log out/in.

## Updates, dependencies, buttons

- **Updates**: `install.sh` keeps a git checkout of TupaMem/hyprphone (the repo you ran it from, or
  `~/.local/share/hyprphone/source` when installed from a tarball, as Eidolon does) and writes
  `~/.config/nandoroid/install_state.json`. Settings > About > Shell Update, or `hyprphone-update`,
  then runs `update.sh`: it fetches main (Latest) or the newest tag (Release), re-runs the installer
  without touching packages, rebuilds the keyboard, gestures and rescue picker, and restarts the shell.
  If the checkout is missing (no git or network during the install), `hyprphone-update` clones it first.
- **Dependency Check** (Settings > About) lists every package the installer puts in, with a Phone
  section for the keyboard, gestures, rescue picker and what builds them. Install opens a terminal
  with paru, yay or pacman; the hyprphone parts are rebuilt with `hyprphone-update`.
- **Power button** (`hyprphone-screen`, a user service that does not need Quickshell): a short press
  turns the screen off, the next press turns it on with the same brightness; plugging in a cable lights a dark screen for 10 seconds (a touch keeps it on); holding it for 2.5
  seconds (`HYPRPHONE_POWER_HOLD`) opens the power menu, from a dark screen too. While the screen is
  off, touches reach nothing. Off means backlight 0, not DPMS: the OnePlus 13 panel did not come back
  from DPMS off and the phone reset itself. The phone does not sleep, apps keep running.
  `hyprphone-screen on|off|toggle|status` does the same from a terminal or SSH. If the screen ever
  stays dark: `pkill hyprphone-scr` (over SSH, as root too): it lights the screen as it exits and is started again.
- **Lock screen** (Settings > Lock screen): opens with the password of the user account; a digits-only
  password makes the PIN pad enough, letters can be turned on. It shows notifications in full, only
  the apps, or none. Lock now, or automatically when the screen turns off and at the start; the
  automatic lock and the screen timeout are off until turned on. It refuses to lock when the account
  has no password that could open it again. If Quickshell dies while locked, it locks again at its
  next start.
- **Buttons**: a press is cancelled when the finger slides off the button before lifting.
- **Battery**: `upower` is installed and its service enabled; the status bar battery icon reads it.
- **Brightness**: on the phone the Quick Settings slider is the backlight only (no "Dim" range),
  and it stops at 2% so the panel never goes black.

## What was adapted from nandoroid

- `config/shell/core/PhoneConfig.qml` — portrait/touch layout tokens (new singleton).
- `config/shell/core/Appearance.qml` — sidebars become full-width sheets; calendar, dashboard, lock input and context menu sized for a ~480dp portrait screen.
- `config/shell/panels/QuickSettings/QuickSettingsPanel.qml`, `panels/NotificationCenter/NotificationCenterPanel.qml` — full-bleed panels with zero gaps on phones.
- `config/shell/panels/Launcher/Launcher.qml`, `LauncherContent.qml` — edge-to-edge 80% height bottom sheet, 4-column app grid with adaptive cell width.
- `config/shell/panels/Gestures/` + `shell.qml` — invisible edge gesture strips (Back, keyboard toggle).
- `config/shell/panels/Settings/Settings.qml`, `widgets/PhoneNavList.qml` — Settings fills the screen below the status bar; the nav rail becomes a full-width category list, a category opens full screen with a back button (Back gesture / Escape returns to the list); network/Bluetooth details take the whole width.
- `config/shell/panels/SystemMonitor/` — full-screen window, top-level pages as tabs, stacked overview header, narrower process table (no User column).
- `config/shell/panels/Dashboard/` — clock and calendar as a full-screen sheet: the month with the picked day's events, alarms, timer, stopwatch. Notes, kanban, translator and pomodoro are gone (their files in `~/.cache/nandoroid` are left alone).
- `config/shell/panels/Session/SessionContent.qml`, `panels/Overview/Overview.qml` — power buttons and workspace previews sized to the screen width.
- `config/shell/panels/WallpaperSelector/` — a full-screen sheet: home or lock screen, a row of folders and online sources, previews in the shape of the screen.
- `config/shell/widgets/phone/` — what these screens share: the sheet that slides from behind the bar, setting rows, round buttons, the media card.
- Spotlight and the Quick actions bar are gone: the app drawer searches, quick settings hold the tools.
- Settings pages (Audio, System, headers) — subtitles wrap; label + control rows put the controls on their own line on phones.
- `config/shell/panels/StatusBar/` — bar is 54 px so the front camera (28 px hole, centred 27 px from the top; from LineageOS `device/oneplus/dodge`) sits inside it; the island pill is tall enough to hide the camera and the workspace dots leave the middle slot empty under it (`PhoneConfig.cameraCutout*`); the gradient fades with eased stops, and the text colour is picked from the strip of wallpaper actually under the bar.
- `config/nandoroid/config.json` — dock on, shown only while the workspace has no tiled windows (empty or only floating); 4 workspace dots (2 on each side of the camera).
- `config/shell/panels/Launcher/` — app drawer fills the screen below the status bar, with a handle, bigger icons and names only; it opens on the apps, not the keyboard, and a tap anywhere on the search pill focuses it and opens the keyboard (a tap beside the text line used to fall through and close the drawer).
- `config/shell/services/OnScreenKeyboard.qml`, `services/GlobalFocusGrab.qml` — the shell side of hyprphone-kbd: whether it is up and how tall, and keeping panels open when the keyboard is tapped (a tap on another program's window ends Hyprland focus grabs).
- `config/nandoroid/config.json` — phone preset: compact status bar (status icons / clock / battery), desktop clock/widgets/cava off, onboarding skipped.
- `config/hypr/` — Lua config: auto-scaled monitor, touch workspace swipe, hyprgrass 3-finger gesture map, shell autostart, hardware key binds, layer rules.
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
- The rescue picker shows a letter instead of each app's icon.

## License

AGPL-3.0 (see `LICENSE`), inherited from nandoroid-shell. Modified source is this repository.
