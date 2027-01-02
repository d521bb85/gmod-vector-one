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
assert(boot(true, "gm_flatgrass", "sandbox", true) == boot(true, "gm_construct", "sandbox", true))
assert(boot(true, "custom_valley", "sandbox", false) == "vectorone/structure.lua,vectorone/cockpit.lua")
assert(boot(true, "gm_construct", "other", true) == "")
assert(
    boot(true, "gm_construct", "sandbox", true)
        == "self,vectorone/terrain.lua,vectorone/timeline.lua,vectorone/flightdata.lua,vectorone/cameras.lua,vectorone/cockpit.lua,vectorone/structure.lua,vectorone/flight.lua"
)
assert(boot(true, "gm_construct", "sandbox", false) == "vectorone/structure.lua,vectorone/cockpit.lua")
print("Map, mode and realm guards passed.")

dofile("tests/timeline.lua")
dofile("tests/cameras.lua")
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
function V:Length2D()
    return math.sqrt(self.x ^ 2 + self.y ^ 2)
end
function V:Dot(other)
    return self.x * other.x + self.y * other.y + self.z * other.z
end
function V:LengthSqr()
    return self:Dot(self)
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
env.include = function(name)
    return loadIn(env, name)
end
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
local data = loadIn(env, "vectorone/flightdata.lua")
local approved, rejected = 0, 0
for _, gravity in ipairs({ 300, 450, 600, 750, 900 }) do
    g = gravity
    for _, range in ipairs({ 161, 275, 640, 1275, 2250, 3750, 5715, 8100, 10900, 13600, 16000, 22000 }) do
        for _, rise in ipairs({ -1500, -425, 0, 350, 1200, 2400 }) do
            for _, degrees in ipairs({ -179, -130, -65, -5, 15, 82, 132, 180 }) do
                local climb = traj.climbTime(degrees)
                local z, entry = traj.liftProfile(climb, climb)
                local a = math.rad(degrees)
                local goal = vec(range * math.cos(a), range * math.sin(a), rise)
                local peak = math.max(112, rise) + math.min(2940, math.max(522, 427 + range * 0.29))
                local route = traj.arc(vec(0, 0, z), goal, peak, 0, entry)
                if route then
                    approved = approved + 1
                    local packet = data.chart({ arc = route, start = zero }, traj.sample)
                    assert(#packet == 165 and packet == data.chart({ arc = route, start = zero }, nil))
                    local cache = {}
                    local points = assert(data.path(cache, packet))
                    assert(data.path(cache, packet) == points and not data.path(cache, "error"))
                    close(points[data.apex].y, 1)
                    close(points[data.last].x, 1)
                    for i = 1, data.last do
                        assert(points[i].x >= points[i - 1].x, "profile moved backwards")
                        assert(points[i].y >= 0 and points[i].y <= 1)
                    end
                    local summit, v = traj.sample(route, route.top)
                    close(summit.z, peak, 0.01)
                    close(v.z, 0, 0.01)
                    local final, vf = traj.sample(route, route.total)
                    close((final - goal):Length2D(), 0, 0.01)
                    close(vf:Length2D(), 0, 0.01)
                    close(final.z, rise + 76, 0.01)
                    close(vf.z, -135, 0.01)
                else
                    rejected = rejected + 1
                end
            end
        end
    end
end
g = 600
assert(approved > 1200 and rejected > 0)
print(approved .. " sampled arcs and " .. rejected .. " envelope rejections across 2,880 inputs.")
local shot = {
    flight = 9,
    airtime = 11.8,
    touchTime = 10.42,
    maxH = 2350,
    maxTilt = 54.1,
    maxSpeed = 1570,
    trackLength = 5700,
    touchSpeed = 7,
    maxCross = 19,
}
local values = data.decode(data.result(shot, 0.2))
assert(
    values[1] == "9"
        and values[2] == "NOMINAL"
        and values[3] == "10.42"
        and values[9] == "0.18"
        and values[10] == "0.5"
)
shot.divert = true
assert(data.decode(data.result(shot, 1))[2] == "ADJUSTED")
shot.message = "RETURN TO LAUNCH"
assert(data.decode(data.result(shot, 1))[2] == "RETURNED" and not data.decode("9 RETURNED -"))
local now, blocked, occupied = 0, false, false
local callbacks = {}
local ground, roof, stepped, water = 0, 12000, false, false
local shelter = false
local world = {
    GetModelBounds = function()
        return vec(-16384, -16384, -16384), vec(16384, 16384, 16384)
    end,
}
env.SERVER = true
env.ErrorNoHalt = error
env.Color = noop
env.game = {
    SinglePlayer = yes,
    GetWorld = function()
        return world
    end,
    GetMap = function()
        return "custom_valley"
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
env.hook = {
    Add = function(_, id, fn)
        callbacks[id] = fn
    end,
}
local received = {}
env.net = {
    Receive = function(channel, fn)
        received[channel] = fn
    end,
}
env.timer = { Create = noop }
env.concommand = { Add = noop }
env.util = {
    AddNetworkString = noop,
    IsInWorld = yes,
    PointContents = noop,
    TraceLine = function(t)
        local ceiling = stepped and t.start.x > 1000 and roof - 1000 or roof
        if shelter and t.start.x < 330 then
            ceiling = ground + 142
        end
        local up = t.endpos.z > t.start.z
        local outside = t.start.z > ceiling
        local z = (up or outside) and ceiling or ground
        return {
            Hit = true,
            HitWorld = not water,
            HitSky = up or outside,
            HitNormal = vec(0, 0, 1),
            HitPos = vec(t.start.x, t.start.y, z),
        }
    end,
    TraceHull = function(t)
        local onSite = occupied and t.maxs.z == 6 and math.abs(t.start.x - 1500) < 10
        return { Hit = (blocked and t.maxs.z == 132) or onSite }
    end,
}
env.IsValid = function(item)
    return item ~= nil and not item.removed
end
dofile("tests/engines.lua")(env, data)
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
        return vec(0, 0, ground + 50)
    end,
    GetUp = function()
        return vec(0, 0, 1)
    end,
    GetAngles = function()
        return { y = 0 }
    end,
    SetNWString = noop,
    SetNWInt = noop,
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
assert(not addon.plan(c, vec(17000, 0, 0)) and not c.planned and not c.request)
assert(addon.plan(c, goal))
addon.start(c)
assert(c.phase == "COUNT")
local driver = {}
c.owner = driver
c.seat.GetDriver = function()
    return driver
end
local requestedTrip = c.flight
env.net.ReadUInt = function()
    return requestedTrip
end
local cancel = received["VOne.Cancel"]
cancel(32, driver)
assert(c.phase == "COUNT", "tests cannot be cancelled by a human pilot")
c.testing = false
cancel(32, {})
assert(c.phase == "COUNT", "only the pilot may cancel")
cancel(32, driver)
assert(c.phase == "READY" and c.planned and c.request == goal and c.launchAt == nil)
addon.start(c)
assert(c.phase == "COUNT" and c.flight == requestedTrip + 1)
cancel(32, driver)
assert(c.phase == "COUNT", "an earlier flight cannot cancel this launch")
requestedTrip = c.flight
now = c.launchAt
cancel(32, driver)
assert(c.phase == "COUNT", "expired countdown cannot be cancelled")
c.testing = true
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
do
    local tasks, coord = {}, 0
    env.timer.Simple = function(_, fn)
        tasks[#tasks + 1] = fn
    end
    env.net.ReadInt = function()
        local value = coord
        coord = 0
        return value
    end
    local function pick(x)
        coord = x
        received["VOne.Pick"](32, driver)
    end
    c.testing = false
    pick(1300)
    assert(c.planned and c.request.x == 1300)
    pick(1400)
    pick(1500)
    received["VOne.Go"](0, driver)
    assert(#tasks == 1 and not c.planned and c.phase == "READY", "launch while resolving a selection")
    now = now + 0.16
    pick(1600)
    pick(1700)
    pick(1800)
    tasks[1]()
    assert(#tasks == 2 and not c.planned, "stale timer consumed a newer request")
    now = now + 0.16
    tasks[2]()
    assert(c.planned and c.request.x == 1800, "last selection lost")
    env.Angle = function()
        return {
            Forward = function()
                return vec(1, 0, 0)
            end,
        }
    end
    addon.start(c)
    assert(c.phase == "COUNT")
    callbacks["VOne.Exit"](driver, c.seat)
    assert(c.planned and c.phase == "READY" and not c.launchAt, "countdown survived pilot exit")
    c.testing = true
end
print("Rapid target changes, stale timers and launch interlock passed.")
assert(addon.plan(c, goal))
c.pads[1].removed = true
addon.start(c)
assert(c.phase == "READY" and not c.planned)
print("Assembly rollback, invalid selection, countdown obstruction, alternate site and missing gear passed.")
local localWorld = env.game.GetWorld
env.game.GetWorld = function()
    return {
        GetModelBounds = function()
            return vec(-1800, 4200, -6400), vec(1800, 7400, -4900)
        end,
    }
end
local smallMap = env.include("vectorone/terrain.lua")
local surveyHere = smallMap.survey(vec(300, 6000, -6000))
assert(smallMap.contains(300, 6000) and not smallMap.contains(0, 0))
assert(surveyHere.span <= smallMap.bounds().span and smallMap.bounds().low.z < -6400)
local x0, y0, scale = smallMap.frame(surveyHere, 1008 / 408, 1)
assert(scale < surveyHere.span and math.abs(y0 - 6000) < scale * 0.5)
assert(math.abs(x0 - 300) < scale, "initial chart lost the vehicle")
env.game.GetWorld = localWorld
local terrain = env.include("vectorone/terrain.lua")
assert(terrain.contains(15400, -15100) and not terrain.contains(16900, 0))
for _, level in ipairs({ -11400, -4500, 0, 9600, 13400 }) do
    ground, roof = level, math.min(16300, level + 4800)
    local p = assert(addon.spawnSite(c, vec(0, 0, ground), vec(1, 0, 0)))
    close(p.z, ground)
    local survey = terrain.survey(p + vec(0, 0, 50))
    close(survey.top, roof - 8)
    assert(addon.plan(c, goal) and c.peak < roof - 175 and c.goal.z == ground)
end
ground, roof = 0, 760
assert(addon.plan(c, vec(550, 0, 0)) and c.peak <= roof - 190, "low ceiling")
roof = 330
assert(addon.spawnSite(c, zero, vec(1, 0, 0)) and not addon.plan(c, goal), "park only")
assert(c.message == "LOW CEILING")
roof = 155
assert(not addon.spawnSite(c, zero, vec(1, 0, 0)))
roof, shelter = 4000, true
assert(addon.spawnSite(c, zero, vec(1, 0, 0)).x >= 330, "check clearance outside a low shelter")
shelter = false
roof, stepped = 4000, true
assert(addon.plan(c, goal), "lower sky sector")
stepped = false
dofile("tests/planner.lua")(env, traj, addon, c, vec, close)
dofile("tests/guidance.lua")(env, traj, vec, close)
dofile("tests/landinggear.lua")(env, loadIn, vec, close, callbacks["VOne.Physics"])
do
    local cast = env.util.TraceLine
    local angle = 10
    env.util.TraceLine = function(t)
        local hit = cast(t)
        if not hit.HitSky then
            local rise = math.tan(math.rad(angle))
            hit.HitPos.z = ground + (hit.HitPos.x - goal.x) * rise
            hit.HitNormal = vec(-rise, 0, 1):GetNormalized()
        end
        return hit
    end
    assert(addon.plan(c, goal) and c.shift == 0)
    close(c.targetStance.slope, 10)
    assert(c.targetStance[1].dz > 0 and c.targetStance[2].dz < 0)
    angle = 13
    assert(not addon.plan(c, goal) and not c.targetStance and not c.planned)
    env.util.TraceLine = cast
end
water = true
assert(not addon.spawnSite(c, zero, vec(1, 0, 0)) and not addon.plan(c, goal))
print("Map bounds, elevated floors, deep valleys, stepped sky, water and headroom passed.")
dofile("tests/cockpit.lua")(env, callbacks, loadIn, vec, V)
dofile("tests/console.lua")(env, loadIn, vec, V, close)
