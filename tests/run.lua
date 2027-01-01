-- These tests execute the same controller and planner files as the game.
-- Only the engine interface is simulated. No live map or Steam account is needed.
local function close(actual, expected, tolerance)
    assert(
        math.abs(actual - expected) < (tolerance or 1e-6),
        string.format("expected %.8f, got %.8f", expected, actual)
    )
end
local function noop() end
local function yes()
    return true
end
local function loadIn(env, file)
    return setfenv(assert(loadfile("lua/" .. file)), env)()
end
local function boot(single, level, mode, server)
    local calls = {}
    local function record(file)
        calls[#calls + 1] = file or "self"
    end
    loadIn({
        game = {
            SinglePlayer = function()
                return single
            end,
            GetMap = function()
                return level
            end,
        },
        engine = {
            ActiveGamemode = function()
                return mode
            end,
        },
        SERVER = server,
        include = record,
        AddCSLuaFile = record,
    }, "autorun/vector_one.lua")
    return table.concat(calls, ",")
end
assert(boot(false, "gm_construct", "sandbox", true) == "")
assert(boot(true, "gm_flatgrass", "sandbox", true) == "")
assert(boot(true, "gm_construct", "other", true) == "")
assert(
    boot(true, "gm_construct", "sandbox", true)
        == "self,vectorone/timeline.lua,vectorone/cockpit.lua,vectorone/structure.lua,vectorone/flight.lua"
)
assert(boot(true, "gm_construct", "sandbox", false) == "vectorone/structure.lua,vectorone/cockpit.lua")
print("Map, mode and realm guards passed.")

dofile("tests/timeline.lua")
local V = {}
V.__index = V
local function vec(x, y, z)
    return setmetatable({ x = x, y = y, z = z }, V)
end
function V.__add(a, b)
    return vec(a.x + b.x, a.y + b.y, a.z + b.z)
end
function V.__sub(a, b)
    return vec(a.x - b.x, a.y - b.y, a.z - b.z)
end
function V.__mul(a, k)
    return vec(a.x * k, a.y * k, a.z * k)
end
function V:Length()
    return math.sqrt(self.x ^ 2 + self.y ^ 2 + self.z ^ 2)
end
function V:DistToSqr(b)
    return (self - b):Length() ^ 2
end
function V:GetNormalized()
    return self * (1 / self:Length())
end
function V:Angle()
    return { y = math.deg(math.atan2(self.y, self.x)) }
end
local function delta(a, b)
    return (a - b + 180) % 360 - 180
end
local g = 600
local env = setmetatable({
    Vector = vec,
    physenv = {
        GetGravity = function()
            return vec(0, 0, -g)
        end,
    },
    math = setmetatable({
        Clamp = function(x, lo, hi)
            return math.min(hi, math.max(lo, x))
        end,
        AngleDifference = delta,
    }, { __index = math }),
}, { __index = _G })
local traj = loadIn(env, "vectorone/trajectory.lua")
local zero = vec(0, 0, 0)
for _, turn in ipairs({ 0, 1, -45, 90, -133, 179.9, 180 }) do
    local duration = traj.climbTime(turn)
    local previous = 0
    for i = 1, 120 do
        local height, speed = traj.liftProfile(duration * i / 120, duration)
        assert(speed > 0 and height > previous, "climb stopped")
        previous = height
    end
    local h, v, a = traj.liftProfile(duration, duration)
    assert(h >= 112)
    close(v, 140)
    close(a, 0)
    local r = assert(traj.arc(vec(0, 0, h), vec(1800, 0, 0), 1100, -turn, v))
    local c = {}
    traj.steer(c, r, 0)
    close(c.homeYaw, -turn)
    traj.steer(c, r, duration)
    close(delta(c.homeYaw, r.heading), 0)
    close(c.spin, 0)
    close(traj.attitude(r, 0), 0)
end
local count = 0
for _, gravity in ipairs({ 450, 600, 750 }) do
    g = gravity
    for _, destination in ipairs({
        vec(275, 0, 0),
        vec(-500, 650, -60),
        vec(1900, -600, 300),
        vec(-3930, -4149, 272),
    }) do
        local origin = vec(0, 0, 180)
        local peak = math.max(112, destination.z) + math.max(522, 427 + destination:Length() * 0.29)
        local r = assert(traj.arc(origin, destination, peak, 25, 140))
        assert(r.burn < r.turnAt and r.turnAt < r.brake and r.brake < r.total)
        local start, velocity = traj.sample(r, 0)
        close((start - origin):Length(), 0)
        close(velocity.z, 140)
        local top, vtop, gravityOnly = traj.sample(r, r.top)
        close(top.z, peak)
        close(vtop.z, 0)
        close(gravityOnly.z, -g)
        local finish, vend = traj.sample(r, r.total)
        close(finish.x, destination.x)
        close(finish.y, destination.y)
        close(finish.z, destination.z + 76)
        close(vend.z, -135)
        close(vend.x, 0)
        close(vend.y, 0)
        assert(traj.attitude(r, r.brake) < 0)
        close(traj.attitude(r, r.total), 0)
        count = count + 1
    end
end
g = 0
assert(not traj.arc(zero, vec(1000, 0, 0), 800, 0, 140))
g = 600
assert(not traj.arc(zero, vec(1000, 0, 0), 100, 0, 140))
print(count .. " reference trajectories and 7 upright climbs passed.")

-- A flat test map with a switchable blockage in the vertical departure shaft.
local now, blocked, occupied = 0, false, false
local callbacks = {}
env.SERVER = true
env.Color = noop
env.game = {
    SinglePlayer = yes,
    GetMap = function()
        return "gm_construct"
    end,
}
env.engine = {
    ActiveGamemode = function()
        return "sandbox"
    end,
}
env.bit = {
    bor = noop,
    band = function()
        return 0
    end,
}
env.CurTime = function()
    return now
end
env.CreateConVar = function()
    return {
        GetBool = function()
            return false
        end,
    }
end
env.include = function(name)
    return loadIn(env, name)
end
env.hook = {
    Add = function(_, id, fn)
        callbacks[id] = fn
    end,
}
env.net = { Receive = noop }
env.timer = { Create = noop }
env.concommand = { Add = noop }
env.util = {
    AddNetworkString = noop,
    IsInWorld = yes,
    PointContents = noop,
    TraceLine = function(t)
        return { HitWorld = true, HitNormal = vec(0, 0, 1), HitPos = vec(t.start.x, t.start.y, 0) }
    end,
    TraceHull = function(t)
        local onSite = occupied and t.maxs.z == 6 and math.abs(t.start.x - 1500) < 10
        return { Hit = (blocked and t.maxs.z == 132) or onSite }
    end,
}
env.IsValid = function(item)
    return item ~= nil and not item.removed
end
env.scripted_ents = { GetStored = yes }
local partial = {
    SetModel = noop,
    Remove = function(self)
        self.removed = true
    end,
}
env.ents = {
    Create = function()
        return partial
    end,
}
loadIn(env, "vectorone/flight.lua")
local addon = env.VectorOne
assert(not pcall(addon.spawn, {}, zero, true))
assert(partial.removed and not addon.ship, "failed assembly left parts behind")
local body = {
    GetPos = function()
        return vec(0, 0, 50)
    end,
    GetUp = function()
        return vec(0, 0, 1)
    end,
    GetAngles = function()
        return { y = 0 }
    end,
    SetNWString = noop,
}
local c = {
    parts = {},
    testing = true,
    phase = "READY",
    seat = {},
    shell = {},
    body = body,
    flight = 0,
    ph = {
        GetVelocity = function()
            return zero
        end,
        IsMotionEnabled = yes,
    },
    jets = { {}, {}, {}, {}, {}, {}, {}, {} },
    pads = { {}, {}, {}, {} },
}
addon.ship = c
local goal = vec(1500, 0, 0)
assert(addon.plan(c, goal))
assert(not addon.plan(c, vec(15000, 0, 0)) and not c.planned and not c.request)
assert(addon.plan(c, goal))
addon.start(c)
assert(c.phase == "COUNT")
blocked = true
now = 3.1
callbacks["VOne.Physics"]()
assert(c.phase == "READY" and not c.planned and c.message == "LIFTOFF BLOCKED")
blocked = false
assert(addon.plan(c, goal))
addon.start(c)
occupied = true
now = now + 3.1
callbacks["VOne.Physics"]()
assert(c.phase == "READY" and c.planned and c.message == "SITE CHANGED")
assert(c.goal:DistToSqr(goal) > 1, "an alternate must require confirmation")
occupied = false
assert(addon.plan(c, goal))
c.pads[1].removed = true
addon.start(c)
assert(c.phase == "READY" and not c.planned)
print("Assembly rollback, invalid selection, countdown obstruction, alternate site and missing gear passed.")
