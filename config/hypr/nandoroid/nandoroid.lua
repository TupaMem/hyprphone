-- ─────────────────────────────────────────────────────────────────────────────
--  Hyprphone: Nandoroid shell autostart, physical-key binds, layer rules
-- ─────────────────────────────────────────────────────────────────────────────

local nandoroid = "quickshell -c nandoroid ipc call"
local scripts = os.getenv("HOME") .. "/.config/quickshell/nandoroid/scripts"
local keyboard = os.getenv("HOME") .. "/.local/bin/hyprphone-keyboard"
-- the app picker that works without the shell (touch/src/bin/hyprphone_rescue.rs)
local rescue = os.getenv("HOME") .. "/.local/bin/hyprphone-rescue"
-- power button when hyprphone-screen is not running: menu after a 2.5 s hold (scripts/hyprphone-power.sh)
local power = os.getenv("HOME") .. "/.local/bin/hyprphone-power"

-- Commands the touch-shell daemon runs for its edge and corner gestures
local touch_env = table.concat({
    "TS_SHADE='" .. nandoroid .. " notifications toggle'",
    -- the shell's drawer, or the rescue picker when the shell is not running
    "TS_DRAWER='pgrep -x quickshell >/dev/null && " .. nandoroid .. " launcher toggle || " .. rescue .. "'",
    "TS_RESCUE='" .. rescue .. "'",
    "TS_RECENTS='" .. nandoroid .. " recents toggle'",
    "TS_QUICK_SETTINGS='" .. nandoroid .. " quicksettings toggle'",
}, " ")

-- Start the shell and load Hyprland plugins (hyprgrass) at session start
hl.on("hyprland.start", function()
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE")
    hl.exec_cmd("command -v hyprpm >/dev/null 2>&1 && hyprpm reload -n || true")
    hl.exec_cmd("quickshell -c nandoroid")
    -- the app window follows the finger in a swipe (plugin/hpnav), built anew after an update
    hl.exec_cmd("~/.local/bin/hyprphone-plugin")
    -- SMS app stays in the background so an incoming message is announced
    hl.exec_cmd("command -v chatty >/dev/null 2>&1 && chatty --gapplication-service")
    -- touch-shell: every touch gesture, and the touches of the apps. Run as a user
    -- service (its gesture commands are in hyprphone-touch.service) by full path, since
    -- ~/.local/bin is often not on Hyprland's PATH; a restart loop when systemd is absent.
    hl.exec_cmd("systemctl --user import-environment WAYLAND_DISPLAY XDG_RUNTIME_DIR HYPRLAND_INSTANCE_SIGNATURE; "
        .. "systemctl --user restart hyprphone-touch.service || "
        .. "env " .. touch_env .. " sh -c \"while pgrep -x Hyprland >/dev/null; do ~/.local/bin/touch-shell; sleep 0.5; done\"")
    -- on-screen keyboard: opens when a text field gets focus, closes when focus leaves.
    -- A program of its own (not part of Quickshell), run as a user service that restarts it:
    -- Stevia, squeekboard or hyprphone-kbd, whichever `hyprphone-keyboard use` chose;
    -- hyprphone-kbd also when the chosen one does not run.
    hl.exec_cmd("systemctl --user import-environment WAYLAND_DISPLAY XDG_RUNTIME_DIR HYPRLAND_INSTANCE_SIGNATURE; "
        .. keyboard .. " start")
    -- screen off/on with the power key; also its own program, so a dark screen always comes back
    hl.exec_cmd("systemctl --user import-environment WAYLAND_DISPLAY XDG_RUNTIME_DIR HYPRLAND_INSTANCE_SIGNATURE; "
        .. "systemctl --user restart hyprphone-screen.service || "
        .. "sh -c 'while pgrep -x Hyprland >/dev/null; do ~/.local/bin/hyprphone-screen; sleep 1; done; ~/.local/bin/hyprphone-screen light'")
end)

-- ─────────────────────────────────────────────────────────────────────────────
--  Physical keyboard / hardware key binds
-- ─────────────────────────────────────────────────────────────────────────────
hl.bind("SUPER + Q", hl.dsp.window.close())
hl.bind("SUPER + Return", hl.dsp.exec_cmd(scripts .. "/launch_first_available.sh kitty foot alacritty"))
hl.bind("SUPER + Space", hl.dsp.exec_cmd(nandoroid .. " launcher toggle"))
hl.bind("SUPER + N", hl.dsp.exec_cmd(nandoroid .. " quicksettings toggle"))
hl.bind("SUPER + A", hl.dsp.exec_cmd(nandoroid .. " notifications toggle"))
hl.bind("SUPER + Tab", hl.dsp.exec_cmd(nandoroid .. " recents toggle"))
hl.bind("SUPER + I", hl.dsp.exec_cmd(nandoroid .. " settings toggle"))
hl.bind("SUPER + P", hl.dsp.exec_cmd(nandoroid .. " session toggle"))
hl.bind("SUPER + SHIFT + S", hl.dsp.global("quickshell:regionScreenshot"))
hl.bind("SUPER + F", hl.dsp.window.fullscreen("fullscreen"))
hl.bind("SUPER + K", hl.dsp.exec_cmd(keyboard .. " toggle"))
hl.bind("SUPER + Escape", hl.dsp.exec_cmd(rescue))

-- Hardware keys on phones (volume rocker, power)
local volume = "sh " .. scripts .. "/volume-key.sh"
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd(volume .. " up"), { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd(volume .. " down"), { locked = true, repeating = true })
hl.bind("XF86AudioMute", hl.dsp.exec_cmd(volume .. " mute"), { locked = true })
hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("brightnessctl set 5%+"), { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl set 5%-"), { locked = true, repeating = true })
-- power: hyprphone-screen reads the key itself (short press: screen off/on, 2.5 s hold: menu);
-- these two only stand in for the hold when it is not running
hl.bind("XF86PowerOff", hl.dsp.exec_cmd(power .. " down"), { locked = true })
hl.bind("XF86PowerOff", hl.dsp.exec_cmd(power .. " up"), { locked = true, release = true })

-- ─────────────────────────────────────────────────────────────────────────────
--  Layer rules (Nandoroid panels)
-- ─────────────────────────────────────────────────────────────────────────────
hl.layer_rule({ match = { namespace = "quickshell:.*" }, blur = 0 })
hl.layer_rule({ match = { namespace = "nandoroid:.*" }, blur = 0 })
hl.layer_rule({ match = { namespace = "overview" }, no_anim = 1 })
hl.layer_rule({ match = { namespace = "hyprphone:.*" }, no_anim = 1 })
-- These follow the finger and move by themselves (config/shell/widgets/Spring.qml); Hyprland
-- would fade them in over 0.8 s meanwhile, which looks like lag
hl.layer_rule({ match = { namespace = "quickshell:launcher" }, no_anim = 1 })
hl.layer_rule({ match = { namespace = "nandoroid:(notification-center|quick-settings|dashboard|wallpaperselector|dock|notificationPopup)" }, no_anim = 1 })
hl.layer_rule({ match = { namespace = "quickshell:osd" }, no_anim = 1 })
hl.layer_rule({ match = { namespace = "quickshell:regionSelector" }, no_anim = 1 })
hl.layer_rule({ match = { namespace = "quickshell:recordingMarker" }, no_anim = 1 })
hl.layer_rule({ match = { namespace = "quickshell:background" }, blur = 0 })
hl.layer_rule({ match = { namespace = "quickshell:desktop-widgets" }, blur = 0 })

-- Phone-style floating panels from the shell
hl.window_rule({ match = { title = "^(Settings)$" }, float = 1, center = 1, border_size = 0 })
hl.window_rule({ match = { title = "^(System Monitor)$" }, float = 1, center = 1, border_size = 0 })
hl.window_rule({ match = { title = "^(Welcome to NAnDoroid)$" }, float = 1, center = 1, border_size = 0 })
