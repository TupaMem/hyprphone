-- ─────────────────────────────────────────────────────────────────────────────
--  Hyprphone: every app on a desktop of its own
--  Swipes move whole desktops (touch-shell, the shell's Recents). A newly opened app
--  gets an empty desktop to the right of the others, like a new card in Android's
--  Recents. A second app stands beside another only where the user puts it.
--
--  The setting: ~/.config/nandoroid/config.json, phone.newApps
--    "desktop"  each app on its own desktop (default)
--    "beside"   next to the windows that are already there
-- ─────────────────────────────────────────────────────────────────────────────

local M = {}

local MAX_DESKTOPS = 10 -- as in touch/src/desktop.rs

-- hyprphone's own full-screen windows float, but are apps all the same
local OWN_APPS = { ["Settings"] = true, ["System Monitor"] = true }

function M.setting()
    local base = os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")
    local file = io.open(base .. "/nandoroid/config.json", "r")
    if not file then return "desktop" end
    local text = file:read("*a")
    file:close()
    return text:match('"newApps"%s*:%s*"(%a+)"') or "desktop"
end

-- Desktop number for a window that opened on `here`, or nil to leave it there.
-- windows: { { address, class, workspace, is_app }, ... }, the new one included.
function M.place(new, windows)
    if not new.is_app or new.workspace < 1 then return nil end
    local used, last = {}, 0
    for _, w in ipairs(windows) do
        if w.address ~= new.address and w.workspace > 0 then
            used[w.workspace] = true
            -- another window of the app in front belongs with it
            if w.workspace == new.workspace and w.is_app and w.class == new.class then return nil end
        end
    end
    if not used[new.workspace] then return nil end -- it opened on an empty desktop
    for id in pairs(used) do last = math.max(last, id) end
    if last < MAX_DESKTOPS then return last + 1 end
    local id = 1
    while used[id] do id = id + 1 end
    return id
end

local function describe(w)
    local title = w.initial_title or w.title or ""
    return {
        address = w.address,
        class = w.class or "",
        workspace = w.workspace and w.workspace.id or 0,
        is_app = not w.floating or (w.class == "org.quickshell" and OWN_APPS[title] == true),
    }
end

function M.on_open(w)
    if not w or not w.workspace or M.setting() == "beside" then return end
    local windows = {}
    for _, other in ipairs(hl.get_windows()) do
        if other.workspace then windows[#windows + 1] = describe(other) end
    end
    local id = M.place(describe(w), windows)
    if id then
        hl.dispatch(hl.dsp.window.move({ workspace = tostring(id), window = "address:" .. w.address, follow = true }))
    end
end

hl.on("window.open", M.on_open)

-- The slide between desktops, 200 ms (Hyprland's default is 800). After a swipe it runs
-- hidden under the shell's Recents, which waits for its end (switchTime in Recents.qml).
hl.animation({ leaf = "workspaces", enabled = true, speed = 2, bezier = "default", style = "slide" })

return M
