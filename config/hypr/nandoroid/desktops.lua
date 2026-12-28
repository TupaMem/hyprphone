-- ─────────────────────────────────────────────────────────────────────────────
--  Hyprphone: every app on a desktop of its own
--  Swipes move whole desktops (touch-shell, the shell's Recents). A newly opened app
--  gets an empty desktop to the right of the others, like a new card in Android's
--  Recents. A second app stands beside another only where the user puts it: from Recents,
--  whose "Add an app" says here which one is coming (M.expect).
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
        initial_class = w.initial_class or "",
        workspace = w.workspace and w.workspace.id or 0,
        workspace_name = w.workspace and w.workspace.name or "",
        is_app = not w.floating or (w.class == "org.quickshell" and OWN_APPS[title] == true),
    }
end

-- An app picked in the shell for the windows `beside` (addresses): its window goes to them.
-- `names`: what its class may be. None of them: nothing is expected any more.
local PATIENCE = 60 -- seconds for the app to start

function M.expect(names, beside)
    if #beside == 0 then M.expected = nil return end
    local known = {}
    for _, name in ipairs(names) do known[name:lower()] = true end
    M.expected = { names = known, beside = beside, till = os.time() + PATIENCE }
end

-- The desktop where the expected window belongs, as a name for Hyprland, and its number;
-- nil when `new` is another window, or nothing is left to stand beside.
function M.expected_at(new, windows)
    local e = M.expected
    if not e then return nil end
    if os.time() > e.till then M.expected = nil return nil end
    local at
    for _, address in ipairs(e.beside) do
        for _, w in ipairs(windows) do
            if not at and w.address == address then at = w end
        end
    end
    if not at then M.expected = nil return nil end
    -- some apps call their windows differently: what opens on that very desktop is it
    local named = e.names[new.class:lower()] or e.names[new.initial_class:lower()]
    if not named and not (new.is_app and new.workspace == at.workspace) then return nil end
    if new.is_app then M.expected = nil end -- a dialog or a splash comes before the window
    return at.workspace > 0 and tostring(at.workspace) or at.workspace_name, at.workspace
end

function M.on_open(w)
    if not w or not w.workspace then return end
    local new, windows = describe(w), {}
    for _, other in ipairs(hl.get_windows()) do
        if other.workspace then windows[#windows + 1] = describe(other) end
    end
    local to, at = M.expected_at(new, windows)
    if to then
        -- a task that was put away meanwhile stays away, with the new window
        if at ~= new.workspace then
            hl.dispatch(hl.dsp.window.move({ workspace = to, window = "address:" .. w.address, follow = false }))
        end
        return
    end
    if M.setting() == "beside" then return end
    local id = M.place(new, windows)
    if id then
        hl.dispatch(hl.dsp.window.move({ workspace = tostring(id), window = "address:" .. w.address, follow = true }))
    end
end

hl.on("window.open", M.on_open)

-- The slide between desktops, 200 ms (Hyprland's default is 800). After a swipe it runs
-- hidden under the shell's Recents, which waits for its end (switchTime in Recents.qml).
hl.animation({ leaf = "workspaces", enabled = true, speed = 2, bezier = "default", style = "slide" })

return M
