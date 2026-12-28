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
local desktops = dofile(dir .. "/config/hypr/nandoroid/desktops.lua")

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
        assert(moves[1].window == "address:" .. list[#list].address)
        return moves[1].workspace, moves[1].follow
    end
end

assert(open({ win("foot", 1) }) == nil, "the first app stays where it opened")
assert(open({ win("foot", 1), win("firefox", 2) }) == nil, "opened from the home screen")
local to, follow = open({ win("foot", 1), win("firefox", 1) })
assert(to == "2" and follow == true, "opened over another app: a new desktop")
assert(open({ win("foot", 1), win("files", 4), win("firefox", 1) }) == "5", "right of all others")
assert(open({ win("foot", 1), win("files", 10), win("firefox", 1) }) == "2", "no room on the right: the first gap")
assert(open({ win("firefox", 1), win("firefox", 1) }) == nil, "a second window of the same app")
assert(open({ win("firefox", 1), win("xdg-portal", 1, { floating = true }) }) == nil, "a dialog stays over its app")
assert(open({ win("firefox", 1), win("org.quickshell", 1, { floating = true, initial_title = "Settings" }) }) == "2", "Settings is an app")
assert(open({ win("firefox", 1), win("foot", -99) }) == nil, "a special workspace is left alone")

-- picked in Recents to stand beside other windows
local foot = win("foot", 1)
local function expect() desktops.expect({ "org.mozilla.firefox", "Firefox" }, { "0xgone", foot.address }) end
expect()
assert(open({ foot, win("firefox", 1) }) == nil, "the picked app stays beside the windows it was picked for")
assert(open({ foot, win("files", 1) }) == "2", "only that one")
expect()
assert(open({ foot, win("files", 3) }) == nil, "another app elsewhere is not it")
assert(open({ foot, win("firefox", 1, { floating = true }) }) == nil, "its splash screen")
to, follow = open({ foot, win("strange", 2), win("firefox", 2) })
assert(to == "1" and follow == false, "it opened late, on another desktop")
expect()
assert(open({ foot, win("strange", 1) }) == nil, "a class nobody knew")
expect()
foot.workspace = { id = -98, name = "special:min-17" }
to, follow = open({ foot, win("files", 1), win("firefox", 1) })
assert(to == "special:min-17" and follow == false, "the windows were put away meanwhile")
foot.workspace = { id = 1 }
expect()
assert(open({ win("files", 1), win("firefox", 1) }) == "2", "nothing left to stand beside")
expect()
desktops.expect({}, {})
assert(open({ foot, win("firefox", 1) }) == "2", "called off")
expect()
local time = os.time
os.time = function() return time() + 100 end
assert(open({ foot, win("firefox", 1) }) == "2", "it never came")
os.time = time

local f = assert(io.open(home .. "/nandoroid/config.json", "w"))
f:write('{ "phone": { "newApps": "beside" } }')
f:close()
assert(open({ win("foot", 1), win("firefox", 1) }) == nil, "the setting: beside")
expect()
assert(open({ foot, win("firefox", 2) }) == "1", "a picked app also then")
os.execute("rm -rf '" .. home .. "'")
print("ok")
