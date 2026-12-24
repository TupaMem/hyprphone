-- ─────────────────────────────────────────────────────────────────────────────
--  Hyprphone: touch gestures
--  touch-shell (touch/, service hyprphone-touch) reads all of them and is the only one
--  that does: it holds the touchscreen and gives Hyprland the touches that are no gesture.
--  What the desktops do with new apps is in desktops.lua.
-- ─────────────────────────────────────────────────────────────────────────────

require("nandoroid/desktops")

-- Touchpad (a laptop, a docked phone): Hyprland's own workspace swipe
if hl.gesture then
    hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })
end

-- hyprgrass, where an earlier version installed it: loaded, but with nothing to do. A
-- second program answering the same swipes ran every action twice.
if hl.plugin and hl.plugin.hyprgrass then
    hl.config({ plugin = { hyprgrass = { resize_on_border_long_press = false } } })
end
