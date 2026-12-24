-- lua tests/lua/desktops_test.lua: where new windows go (config/hypr/nandoroid/desktops.lua),
-- with a stand-in for Hyprland's `hl`.
local dir = arg[0]:match("^(.*)/tests/lua/") or "."
local home = os.tmpname()
os.remove(home)
os.execute("mkdir -p '" .. home .. "/nandoroid'")
local getenv = os.getenv
os.getenv = function(k) return k == "XDG_CONFIG_HOME" and home or getenv(k) end

local windows, moves, opened = {}, {}, nil
hl = {
    on = function(event, fn) assert(event == "window.open"); opened = fn end,
    animation = function(a) assert(a.leaf == "workspaces" and a.speed > 0) end,
    get_windows = function() return windows end,
    dispatch = function(m) moves[#moves + 1] = m end,
    dsp = { window = { move = function(t) return t end } },
}
dofile(dir .. "/config/hypr/nandoroid/desktops.lua")

local n = 0
local function win(class, ws, extra)
    n = n + 1
    local w = { address = string.format("0x%x", n), class = class, workspace = { id = ws }, floating = false, initial_title = "" }
    for k, v in pairs(extra or {}) do w[k] = v end
    return w
end
-- opens the last of `list`; the desktop it is sent to, or nil
local function open(list)
    windows, moves = list, {}
    opened(list[#list])
    assert(#moves <= 1)
    if moves[1] then
        assert(moves[1].window == "address:" .. list[#list].address and moves[1].follow == true)
        return moves[1].workspace
    end
end

assert(open({ win("foot", 1) }) == nil, "the first app stays where it opened")
assert(open({ win("foot", 1), win("firefox", 2) }) == nil, "opened from the home screen")
assert(open({ win("foot", 1), win("firefox", 1) }) == "2", "opened over another app: a new desktop")
assert(open({ win("foot", 1), win("files", 4), win("firefox", 1) }) == "5", "right of all others")
assert(open({ win("foot", 1), win("files", 10), win("firefox", 1) }) == "2", "no room on the right: the first gap")
assert(open({ win("firefox", 1), win("firefox", 1) }) == nil, "a second window of the same app")
assert(open({ win("firefox", 1), win("xdg-portal", 1, { floating = true }) }) == nil, "a dialog stays over its app")
assert(open({ win("firefox", 1), win("org.quickshell", 1, { floating = true, initial_title = "Settings" }) }) == "2", "Settings is an app")
assert(open({ win("firefox", 1), win("foot", -99) }) == nil, "a special workspace is left alone")

local f = assert(io.open(home .. "/nandoroid/config.json", "w"))
f:write('{ "phone": { "newApps": "beside" } }')
f:close()
assert(open({ win("foot", 1), win("firefox", 1) }) == nil, "the setting: beside")
os.execute("rm -rf '" .. home .. "'")
print("ok")
