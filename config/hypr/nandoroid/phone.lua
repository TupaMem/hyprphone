-- ─────────────────────────────────────────────────────────────────────────────
--  Hyprphone: phone-first Hyprland settings
--  install.sh rewrites the monitor scale for the detected panel width.
-- ─────────────────────────────────────────────────────────────────────────────

hl.monitor({
    output = "",
    mode = "preferred",
    position = "auto",
    scale = "2.25"
})

hl.config({
    general = {
        -- thin gaps: windows sit close to the screen edge and just below the bar
        gaps_in = 3,
        gaps_out = 4,
        border_size = 1,
        ["col.active_border"] = "rgba(0DB7D4AA)",
        ["col.inactive_border"] = "rgba(31313600)",
        resize_on_border = true,
        no_focus_fallback = true,
        layout = "dwindle"
    },
    dwindle = {
        preserve_split = true,
        smart_split = false,
        force_split = 2
    },
    decoration = {
        rounding = 22,
        blur = { enabled = false },
        shadow = { enabled = false },
        dim_inactive = false
    },
    animations = {
        enabled = true
    },
    input = {
        kb_layout = "us",
        repeat_delay = 300,
        repeat_rate = 30,
        follow_mouse = 0,
        touchpad = {
            natural_scroll = true,
            disable_while_typing = true
        }
    },
    misc = {
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        focus_on_activate = true,
        enable_swallow = false,
        -- a shell that crashed while the phone was locked may take the lock over again
        allow_session_lock_restore = true
    },
    cursor = {
        inactive_timeout = 3
    },
    -- partial redraw leaves tearing with two windows updating on their own (Adreno)
    debug = {
        damage_tracking = 1
    }
})

-- Windows with weight, in the shell's own pace (Appearance.animationCurves): they come in and
-- move with a little swing and go quickly. speed: tenths of a second.
hl.curve("hyprphoneSwing", { type = "bezier", points = { { 0.38, 1.21 }, { 0.22, 1 } } })
hl.curve("hyprphoneSettle", { type = "bezier", points = { { 0.2, 0 }, { 0, 1 } } })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 3.8, bezier = "hyprphoneSwing", style = "popin 85%" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 3.8, bezier = "hyprphoneSwing" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 2, bezier = "hyprphoneSettle", style = "popin 85%" })
hl.animation({ leaf = "fadeIn", enabled = true, speed = 1.8, bezier = "hyprphoneSettle" })
hl.animation({ leaf = "fadeOut", enabled = true, speed = 1.8, bezier = "hyprphoneSettle" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 3, bezier = "hyprphoneSettle", style = "slide" })
