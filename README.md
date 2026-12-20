# hyprphone

Phone-adapted Hyprland shell + one-command installer for Arch Linux ARM phones.

Built on [nandoroid-shell](https://github.com/na-ive/nandoroid-shell) (pinned commit `7794f3699ea9068e7a062c9eedcdd829d9c2de90`, AGPL-3.0). The whole shell is vendored under `config/shell/` and patched for portrait, touch-first use; upstream IPC targets, config path `~/.config/nandoroid/config.json`, and start command `quickshell -c nandoroid` are kept.

## Install

```bash
./install.sh            # minimal: Hyprland + shell + wvkbd + wtype + hyprgrass (best effort)
./install.sh --full     # also utilities, theming packages, JetBrains Mono/Noto CJK, Google Sans Flex
./install.sh --dry-run  # print everything, change nothing
./install.sh --yes      # fully non-interactive (default when stdin is not a TTY)
```

Useful flags: `--scale N` (default: auto from `/sys/class/drm/*/modes`, `clamp(round_half(width/480, 0.25), 1, 3)`), `--keyboard PKG|none`, `--no-packages`, `--shell-only`, `--no-autologin`, `--force-arch`, `--uninstall`, `--purge`. See `./install.sh --help`.

After install: reboot, or run `quickshell -c nandoroid` in an existing Hyprland session. tty1 autostart is written to `~/.bash_profile` plus a getty autologin drop-in (skip the system-wide part with `--no-autologin`).

## Gestures

| Gesture | Action | Source |
|---|---|---|
| Swipe from left/right edge inward | Back (`wtype -k Escape`) | QML edge strips + hyprgrass |
| Text field gets focus | Keyboard opens; leaving the field closes it | hyprphone-ime |
| Swipe up from bottom edge, window focused | Minimize to `special:minimized` | touch-shell |
| Swipe up from bottom edge, desktop empty | App launcher | touch-shell |
| Swipe down from top edge | Notification center | touch-shell |
| Swipe from a bottom corner, diagonal inward | Overview (Recents) | touch-shell |
| 1 finger rests, 2nd finger swipes left/right | Next / previous workspace | touch-shell |
| 3 fingers rest, then drag | Window floats and follows the fingers; drag to a side edge moves it to the neighbouring workspace | touch-shell |
| 3-finger horizontal swipe | Workspace switch | Native Hyprland (`workspace_swipe_touch`) |
| 3-finger swipe down | Quick Settings | hyprgrass |
| 3-finger swipe up | App launcher | hyprgrass |

touch-shell (`touch/`, Rust) reads the raw multitouch device with evdev and sends Hyprland
dispatchers over its IPC socket. Its edge and corner actions call the shell through
`quickshell -c nandoroid ipc call`; the commands are set in `config/hypr/nandoroid/nandoroid.lua`
(`touch_env`). It is built by `install.sh` (needs `cargo`: `pacman -S rust`) and started at session start.
Keyboard: opens when a text field gets focus and closes when focus leaves (`hyprphone-ime`, an input
method client, so it works like Android's IME). `SUPER + K` toggles it by hand. The bottom keyboard swipe is gone.

The QML edge strips (`config/shell/panels/Gestures/`) handle Back and need no plugins; 3-finger gestures
need hyprgrass (`install.sh` adds it via `hyprpm` when available). If 3-finger gestures do nothing, run
`hyprpm reload -n` inside Hyprland and log out/in.

## What was adapted from nandoroid

- `config/shell/core/PhoneConfig.qml` — portrait/touch layout tokens (new singleton).
- `config/shell/core/Appearance.qml` — sidebars become full-width sheets; calendar, dashboard, lock input and context menu sized for a ~480dp portrait screen.
- `config/shell/panels/QuickSettings/QuickSettingsPanel.qml`, `panels/NotificationCenter/NotificationCenterPanel.qml` — full-bleed panels with zero gaps on phones.
- `config/shell/panels/Launcher/Launcher.qml`, `LauncherContent.qml` — edge-to-edge 80% height bottom sheet, 4-column app grid with adaptive cell width.
- `config/shell/panels/Gestures/` + `shell.qml` — invisible edge gesture strips (Back, keyboard toggle).
- `config/nandoroid/config.json` — phone preset: compact status bar (status icons / clock / battery), dock disabled, desktop clock/widgets/cava off, onboarding skipped.
- `config/hypr/` — Lua config: auto-scaled monitor, touch workspace swipe, hyprgrass gesture map, shell autostart, hardware key binds, layer rules.
- `scripts/hyprphone-keyboard.sh` — wvkbd toggle (`wvkbd-mobintl` or `wvkbd`, `-L 200`), installed to `~/.local/bin/hyprphone-keyboard`.
- `install.sh` — non-interactive Arch ARM installer: package installs via `pacman` with AUR helper fallback, every package failure is non-fatal and reported; timestamped backups under `~/.local/state/hyprphone/backups/`; preserves `~/.config/nandoroid/config.json` and `user_persistence.lua`; injects into an existing `hyprland.lua` via a marked block.

## Uninstall

```bash
./install.sh --uninstall          # removes shell, hypr module, helper, config hooks
./install.sh --uninstall --purge  # also removes ~/.config/nandoroid
```

## Known limits

- Runtime-verified only statically (`bash -n`, `sh -n`, `qmlformat` parse, JSON check, dry-run, fake-HOME install/uninstall); not yet booted on the phone. `qmllint` skips Quickshell imports, so it was not used as a gate.
- `quickshell-git`, `matugen-bin`, `ttf-material-symbols-variable-git`, `wvkbd` are AUR packages; on Arch ARM they may need an AUR helper or manual build. Without the Material Symbols font, icons render as ligature text.
- Monitor scale is written from the panel mode at install time; re-run with `--scale N` or edit `~/.config/hypr/nandoroid/phone.lua` if the resolution changes.
- If `~/.config/hypr/hyprland.conf` exists instead of `hyprland.lua`, the installer deploys the module but does not activate it (Lua-only) and warns.
- No automatic on-screen keyboard show/hide on text focus; toggle via the bottom-edge swipe (or `hyprphone-keyboard toggle`).

## License

AGPL-3.0 (see `LICENSE`), inherited from nandoroid-shell. Modified source is this repository.
