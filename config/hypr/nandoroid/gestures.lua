-- ─────────────────────────────────────────────────────────────────────────────
--  Hyprphone: touch gestures
--  Native workspace swipe works without plugins. Edge / multi-finger actions
--  need hyprgrass (install.sh installs it via hyprpm when available).
-- ─────────────────────────────────────────────────────────────────────────────

hl.config({
    gestures = {
        workspace_swipe_touch = true
    }
})

if hl.gesture then
    hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })
end

if hl.plugin and hl.plugin.hyprgrass then
    local qs = "quickshell -c nandoroid ipc call"
    local kb = os.getenv("HOME") .. "/.local/bin/hyprphone-keyboard"

    hl.config({
        plugin = {
            hyprgrass = {
                sensitivity = 4.0,
                long_press_delay = 400,
                edge_margin = 10,
                hold_touches = true,
                hold_touches_delay = 40,
                resize_on_border_long_press = false
            }
        }
    })

    hl.plugin.hyprgrass.gesture({
        pattern = { kind = "swipe", fingers = 3, direction = "horizontal" },
        action = "workspace"
    })

    -- 3 fingers down: quick settings, up: app launcher
    hl.plugin.hyprgrass.bind({
        pattern = { kind = "swipe", fingers = 3, direction = "down" },
        action = hl.dsp.exec_cmd(qs .. " quicksettings toggle")
    })
    hl.plugin.hyprgrass.bind({
        pattern = { kind = "swipe", fingers = 3, direction = "up" },
        action = hl.dsp.exec_cmd(qs .. " launcher toggle")
    })

    -- Edge swipes: left/right inward = Back, bottom up = keyboard, top down = notifications
    hl.plugin.hyprgrass.bind({
        pattern = { kind = "edge", origin = "left", direction = "right" },
        action = hl.dsp.exec_cmd("wtype -k Escape")
    })
    hl.plugin.hyprgrass.bind({
        pattern = { kind = "edge", origin = "right", direction = "left" },
        action = hl.dsp.exec_cmd("wtype -k Escape")
    })
    hl.plugin.hyprgrass.bind({
        pattern = { kind = "edge", origin = "down", direction = "up" },
        action = hl.dsp.exec_cmd(kb .. " toggle")
    })
    hl.plugin.hyprgrass.bind({
        pattern = { kind = "edge", origin = "up", direction = "down" },
        action = hl.dsp.exec_cmd(qs .. " notifications toggle")
    })
end
