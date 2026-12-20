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
        gaps_in = 6,
        gaps_out = 10,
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
        rounding = 16,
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
        enable_swallow = false
    },
    cursor = {
        inactive_timeout = 3
    }
})
