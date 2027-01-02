-- Single-player Sandbox entity assembly. World coordinates are Source units.
if not SERVER or not game.SinglePlayer() or engine.ActiveGamemode() ~= "sandbox" then
    return
end
local terrain = include("vectorone/terrain.lua")
VectorOne = VectorOne or {}
local V = VectorOne
local propulsion = include("vectorone/propulsion.lua")
local Z = Vector(0, 0, 1)
local X = Vector(1, 0, 0)
local Y = Vector(0, 1, 0)
local clamp, abs, sqrt, max, min = math.Clamp, math.abs, math.sqrt, math.max, math.min
local function flat(p)
    return Vector(p.x, p.y, 0)
end
local function cap(v, n)
    if v:LengthSqr() > n * n then
        return v:GetNormalized() * n
    end
    return v
end
local function polar(i)
    local a = math.rad(45 + 90 * (i - 1))
    return Vector(math.cos(a), math.sin(a), 0)
end
local small = "models/hunter/blocks/cube025x025x025.mdl"
local bodyModel = "models/hunter/blocks/cube1x1x1.mdl"
local shoe = "models/hunter/plates/plate025x025.mdl"
local groundOffset = 50
local liftHeight = 112
local minHeadroom = terrain.minimumHeadroom(liftHeight)
local foldTime = 0.75
local padMass = 9
local suspension = include("vectorone/landinggear.lua")
local padRadius = suspension.radius
local mask = bit.bor(MASK_SOLID, CONTENTS_WATER)
local logging =
    CreateConVar("vone_log", "0", FCVAR_ARCHIVE, "Write Vector One events to data/vectorone/flight.txt")
local function report(str)
    if not logging:GetBool() then
        return
    end
    file.CreateDir("vectorone")
    file.Append("vectorone/flight.txt", os.date("%H:%M:%S") .. " " .. str .. "\n")
end
V.log = report
local function note(c, s)
    c.message = s
    if IsValid(c.owner) and not c.testing and not IsValid(c.seat:GetDriver()) then
        c.owner:ChatPrint("Vector One • " .. s)
    end
end
local function track(c, e)
    c.parts[#c.parts + 1] = e
    if IsValid(c.body) and e ~= c.body then
        c.body:DeleteOnRemove(e)
    end
    return e
end
local function part(c, class, mdl, p, a, mass, col)
    local e = ents.Create(class)
    assert(IsValid(e), "Missing entity " .. class)
    track(c, e)
    e:SetModel(mdl)
    e:SetPos(p)
    e:SetAngles(a)
    e:SetCreator(c.owner)
    e:Spawn()
    e:Activate()
    assert(IsValid(e) and IsValid(e:GetPhysicsObject()), "No physics: " .. mdl)
    e:SetMaterial("models/debug/debugwhite")
    e:SetColor(col or Color(29, 38, 47))
    local ph = e:GetPhysicsObject()
    ph:EnableMotion(false)
    ph:SetMass(mass)
    ph:EnableDrag(false)
    ph:SetDamping(0, 0)
    e.DoNotDuplicate = true
    e:SetNWBool("v1_part", true)
    return e
end
local function weld(c, e)
    local w = constraint.Weld(c.body, e, 0, 0, 0, true, false)
    assert(IsValid(w), "Weld failed")
    track(c, w)
    e:DeleteOnRemove(w)
    e:GetPhysicsObject():EnableMotion(true)
    e:GetPhysicsObject():Wake()
end
local function hidePhysics(e)
    -- Only the physics shape collides. Structure.lua draws the finished surface.
    e:SetRenderMode(RENDERMODE_TRANSALPHA)
    e:SetColor(Color(0, 0, 0, 0))
    e:DrawShadow(false)
end
if V.ship then
    if IsValid(V.ship.body) then
        hidePhysics(V.ship.body)
    end
    for _, j in ipairs(V.ship.jets) do
        if IsValid(j) then
            j:DrawShadow(false)
        end
    end
    for i, e in ipairs(V.ship.pads) do
        if IsValid(e) and IsValid(V.ship.body) then
            hidePhysics(e)
            V.ship.body:SetNWEntity("v1_pad" .. i, e)
        end
    end
end
local function pad(c, i)
    local foot = c.stance and c.stance[i]
    local dz = foot and foot.dz or 0
    local rotation = foot and suspension.rotation(foot) or angle_zero
    local e = part(
        c,
        "prop_physics",
        shoe,
        c.body:LocalToWorld(polar(i) * padRadius + Z * (dz - 48.25)),
        c.body:LocalToWorldAngles(rotation),
        padMass,
        Color(53, 63, 70)
    )
    e:SetCollisionGroup(COLLISION_GROUP_WEAPON)
    hidePhysics(e)
    -- A new collision plate belongs to an already moving leg. Starting it
    -- at rest steals momentum and gives the pilot a bump before touchdown.
    local v = c.ph:GetVelocityAtPoint(e:GetPos())
    local omega = c.ph:GetAngleVelocity()
    weld(c, e)
    local plate = e:GetPhysicsObject()
    plate:SetMaterial("rubber")
    plate:SetVelocityInstantaneous(v)
    plate:AddAngleVelocity(omega - plate:GetAngleVelocity())
    c.pads[i] = e
    c.body:SetNWEntity("v1_pad" .. i, e)
    if i == 4 then
        c.body:SetNWFloat("v1_span", padRadius)
    end
end
local function gear(c, down)
    if down == c.down then
        return
    end
    c.down = down
    if not down then
        c.body:SetNWFloat("v1_span", padRadius)
        c.body:SetNWFloat("v1_foldEnd", CurTime() + foldTime)
    end
    c.body:SetNWBool("v1_down", down)
    if not down then
        c.contacts = 0
        c.stance = nil
        for i, e in ipairs(c.pads) do
            c.body:SetNWEntity("v1_pad" .. i, NULL)
            if IsValid(e) then
                e:Remove()
            end
        end
        c.pads = {}
        for i = #c.parts, 1, -1 do
            if not IsValid(c.parts[i]) then
                table.remove(c.parts, i)
            end
        end
    end
end
local function touchGear(c)
    if c.down and #c.pads == 0 then
        for i = 1, 4 do
            pad(c, i)
        end
    end
end
local function setJet(j, n)
    n = clamp(n, -1, 1)
    if abs(n) < 0.0105 then
        n = 0
    end
    -- Track short pulses that fall between successive display updates.
    if IsValid(j) and abs(n) > abs(j.v1pulse or 0) then
        j.v1pulse = n
    end
    if IsValid(j) and j.lastValue ~= n then
        j:TriggerInput("A", n)
        j.lastValue = n
    end
end
local function off(c)
    for _, e in ipairs(c.jets) do
        setJet(e, 0)
    end
    c.thrust = 0
end
local function attachEngine(c, i, pos, axis, power)
    local b = c.body
    local j = part(
        c,
        "gmod_wire_thruster",
        small,
        b:LocalToWorld(pos),
        b:LocalToWorldAngles((-axis):Angle() + Angle(90, 0, 0)),
        9
    )
    -- Wire's local +Z is the exhaust direction.

    local nz = j.ThrustOffset.z
    assert(nz > 0 and j:GetUp():Dot(b:LocalToWorld(axis) - b:GetPos()) < -0.99, "Jet axis")
    j:Setup(power / (nz * 50), 0, 1, "none", "none", true, true, true, "")
    j:SetCollisionGroup(COLLISION_GROUP_WEAPON)
    j:DrawShadow(false)
    j:SetNWInt("v1_jet", i)
    c.jets[i] = j
    weld(c, j)
end
-- The Nova vehicle uses the seated animation with its knees along local +Y.
-- Leave room below the toes for the footrest and behind the head for the bolster.
local function fitSeat(c, s)
    local a = Angle(-7.5, 0, 0)
    a:RotateAroundAxis(a:Up(), -90)
    s:SetPos(c.body:LocalToWorld(Vector(-8.5, 0, 19.75)))
    s:SetAngles(c.body:LocalToWorldAngles(a))
end
local function placeSeat(c)
    local s = ents.Create("prop_vehicle_prisoner_pod")
    assert(IsValid(s), "Cannot create pilot seat")
    track(c, s)
    s:SetModel("models/nova/jeep_seat.mdl")
    s:SetKeyValue("vehiclescript", "scripts/vehicles/prisoner_pod.txt")
    s:SetKeyValue("limitview", "0")
    s:SetCreator(c.owner)
    fitSeat(c, s)
    s:Spawn()
    s:Activate()
    assert(IsValid(s), "Pilot seat failed to spawn")
    local seatType = list.Get("Vehicles").Seat_Jeep
    if seatType then
        s.HandleAnimation = seatType.HandleAnimation
    end
    s:SetParent(c.body)
    s:SetMoveType(MOVETYPE_NONE)
    s:SetNotSolid(true)
    s:SetNWEntity("v1_parent", c.body)
    s.DoNotDuplicate = true
    c.body:SetNWEntity("v1_chair", s)
    c.seat = s
end
-- A welded collision shell takes prop and bullet impacts. The curved panes
-- and cabin framing are drawn separately so the pilot can see through them.
local function canopy(c)
    if IsValid(c.shell) then
        return
    end
    local b = c.body
    local hull =
        part(c, "prop_physics", "models/hunter/misc/sphere175x175.mdl", b:LocalToWorld(Z * 70), b:GetAngles(), 6)
    hull:SetRenderMode(RENDERMODE_TRANSALPHA)
    hull:SetColor(Color(0, 0, 0, 0))
    hull:DrawShadow(false)
    weld(c, hull)
    c.shell = hull
    c.baseMass = propulsion.mass
    b:SetNWEntity("v1_shell", hull)
end
function V.remove()
    local c = V.ship
    if not c then
        return
    end
    V.ship = nil
    -- Removing all tracked parts also removes any active thrust.
    if IsValid(c.seat) and IsValid(c.seat:GetDriver()) then
        c.seat:GetDriver():ExitVehicle()
    end
    for i = #c.parts, 1, -1 do
        if IsValid(c.parts[i]) then
            c.parts[i]:Remove()
        end
    end
end
local function downRay(c, p)
    return util.TraceLine({
        start = p,
        endpos = Vector(p.x, p.y, terrain.bounds().low.z),
        filter = c.parts,
        mask = mask,
    })
end
local minNormal = math.cos(math.rad(16))
local function dry(t)
    return t.HitWorld
        and not t.StartSolid
        and not t.HitSky
        and t.HitNormal.z >= minNormal
        and bit.band(t.Contents or 0, CONTENTS_WATER) == 0
        and bit.band(util.PointContents(t.HitPos + Z * 2), CONTENTS_WATER) == 0
end
-- Keep the full approach sweep clear above the hill. Trace the last
-- section in smaller columns so the uphill ground cannot block the hull.
local function clearApproach(c, p, top, stance)
    local sweep = { filter = c.parts, mask = mask }
    local function clear(x, y, w, upper, lower)
        sweep.start = p + Vector(x, y, upper)
        sweep.endpos = p + Vector(x, y, lower)
        sweep.mins = Vector(-w, -w, 0)
        sweep.maxs = Vector(w, w, 6)
        local tr = util.TraceHull(sweep)
        return not tr.StartSolid and not tr.Hit
    end
    local grade = abs(stance.gx) + abs(stance.gy)
    local capZ = 8 + grade * 105
    if not clear(0, 0, 105, top - p.z - 5, capZ) then
        return false
    end
    if capZ > 10 then
        for x = -84, 84, 42 do
            for y = -84, 84, 42 do
                local floor = stance.gx * x + stance.gy * y + grade * 21
                if not clear(x, y, 21, capZ, floor + 6) then
                    return false
                end
            end
        end
    end
    return true
end
local function footprint(c, p, yaw)
    return suspension.survey(p, yaw, function(offset)
        local tr = downRay(c, p + offset + Z * 34)
        if dry(tr) then
            return tr
        end
    end)
end
local function landing(c, x, y, top, survey, spawn, heading)
    if not terrain.contains(x, y) then
        return
    end
    local t
    if survey then
        t, top = terrain.column(survey, x, y, mask, c.parts)
    else
        t = downRay(c, Vector(x, y, top))
    end
    if not dry(t) then
        if
            bit.band(t.Contents or 0, CONTENTS_WATER) ~= 0
            or bit.band(util.PointContents(t.HitPos + Z * 2), CONTENTS_WATER) ~= 0
        then
            return nil, "WATER AT TARGET"
        end
        if not t.HitWorld or t.StartSolid then
            return nil, "SITE OBSTRUCTED"
        end
        if t.HitNormal.z < minNormal then
            return nil, "SLOPE TOO STEEP"
        end
        return nil, "NO SOLID GROUND"
    end
    local p = t.HitPos
    if spawn then
        local offset = p - spawn
        if offset.z > 78 or offset:Length() > 850 or flat(offset):Length() <= 127 then
            return
        end
        -- Floor height and ceiling clearance are separate measurements.
        -- The player may be indoors with a usable pad just outside.
        top = min(p.z + 180, terrain.ceiling(p + Z * 56) - 8)
    end
    if top - p.z < 174 or not util.IsInWorld(p + Z * 80) then
        return
    end
    local yaw = heading or 0
    if not heading and not spawn and IsValid(c.body) then
        yaw = (p - c.body:GetPos()):Angle().y
    end
    local stance, why = footprint(c, p, yaw)
    if not stance then
        return nil, why
    end
    if not clearApproach(c, p, top, stance) then
        return nil, "APPROACH BLOCKED"
    end
    local datum = p.z + stance.lift
    if survey and not spawn then
        -- A suitable footprint can still leave the wider brake-to-landing
        -- handoff inside a wall. Let the site search continue in that case.
        local exit = Vector(x, y, datum + groundOffset + 76)
        local handoff = util.TraceHull({
            start = exit,
            endpos = exit,
            filter = c.parts,
            mask = mask,
            mins = Vector(-112, -112, -35),
            maxs = Vector(112, 112, 122),
        })
        if handoff.StartSolid or handoff.Hit or not util.IsInWorld(exit) then
            return nil, "APPROACH BLOCKED"
        end
    end
    return Vector(x, y, datum), nil, stance
end
local function nearby(c, at, radius, top, spawn, heading)
    local survey, parking, reason
    if not top then
        local origin = IsValid(c.body) and c.body:GetPos() or at + Z * 56
        survey = terrain.survey(origin)
    end
    for d = 0, radius, 36 do
        local count = max(1, math.ceil(d * 0.145))
        for i = 0, count - 1 do
            local a = 2 * math.pi * i / count
            local p, why, stance =
                landing(c, at.x + d * math.cos(a), at.y + d * math.sin(a), top, survey, spawn, heading)
            if d == 0 then
                reason = why
            end
            if p then
                if not spawn or terrain.ceiling(p + Z * 56) - p.z >= 900 then
                    return p, nil, stance
                end
                parking = parking or p
            end
        end
    end
    return parking, reason
end
V.nearby = nearby
-- Use the player's floor rather than the topmost roof at the same XY.
-- A vehicle can be parked in a hangar even when there is no flight path.
local function spawnSite(c, playerPos, aim)
    local ahead = playerPos + aim * 240
    return nearby(c, ahead, 648, playerPos.z + 80, playerPos)
end
V.spawnSite = spawnSite
local function assemble(ply, p, test)
    local c = {
        owner = ply,
        testing = test,
        parts = {},
        jets = {},
        pads = {},
        phase = "READY",
        down = true,
        thrust = 0,
        message = "READY FOR FLIGHT",
        clock = 0,
        flight = 0,
    }
    V.ship = c
    local b = part(c, "prop_physics", bodyModel, p + Z * (groundOffset + 1), angle_zero, 128, Color(26, 35, 47))
    c.body = b
    hidePhysics(b)
    b:SetNWBool("v1_body", true)
    b:SetNWBool("v1_down", true)
    b:SetUseType(SIMPLE_USE)
    b:SetNWString("v1_phase", "READY")
    local ph = b:GetPhysicsObject()
    c.ph = ph
    c.baseMass = 128 + 8 * 9
    c.mainMax = propulsion.main
    c.sideMax = propulsion.side
    for i = 1, 4 do
        attachEngine(c, i, polar(i) * 29 - Z * 20, Z, c.mainMax)
    end
    attachEngine(c, 5, Y * 29 - Z * 4, X, c.sideMax)
    attachEngine(c, 6, -Y * 29 - Z * 4, X, c.sideMax)
    attachEngine(c, 7, X * 29 - Z * 4, Y, c.sideMax)
    attachEngine(c, 8, -X * 29 - Z * 4, Y, c.sideMax)
    placeSeat(c)
    canopy(c)
    local floor = downRay(c, p + Z * 34)
    c.stance = assert(footprint(c, floor.HitPos, 0))
    touchGear(c)
    ph:EnableMotion(true)
    ph:Wake()
    c.planned = false
    c.goal = p
    c.start = p
    c.alt = 0
    c.homeYaw = b:GetAngles().y
    report("Spawn " .. tostring(p) .. " mass " .. ph:GetMass() .. " inertia " .. tostring(ph:GetInertia()))
    return c
end
-- Keep all callers atomic, including development flights.
function V.spawn(ply, p, test)
    assert(
        IsValid(ply) and not V.ship and scripted_ents.GetStored("gmod_wire_thruster"),
        "Missing Wiremod or already spawned"
    )
    local ok, result = pcall(assemble, ply, p, test)
    if ok then
        return result
    end
    V.remove()
    error(result, 0)
end
local timeline = include("vectorone/timeline.lua")
-- Record the actual transition before the slower telemetry timer samples it.
local bypass = { LIFT = 1, BOOST = 2, PITCH = 2, COAST = 3, FLIP = 4 }
local function change(c, phase)
    if c.phase ~= phase then
        if (phase == "CAPTURE" or phase == "LAND") and not c.skippedFrom then
            c.skippedFrom = bypass[c.phase]
        end
        c.phase = phase
        c.clock = CurTime()
        timeline.mark(c, phase)
        c.body:SetNWString("v1_phase", phase)
        report(phase .. "  " .. tostring(c.body:GetPos()) .. " v " .. tostring(c.ph:GetVelocity()))
    end
end
local trajectory = include("vectorone/trajectory.lua")
local blend, liftProfile = trajectory.blend, trajectory.liftProfile
local sample, steer, attitude = trajectory.sample, trajectory.steer, trajectory.attitude
local planRoute = include("vectorone/planner.lua")
-- Validate the actual swept hull. Try the section that blocked the previous
-- path first, then check every remaining section before approving a route.
local function fitArc(c, start, goal, peak, initial, entry)
    local top = terrain.ceiling(start + Z * groundOffset)
    local heights = terrain.peaks(start.z, goal.z, peak, top)
    local blockedAt
    local sweep = { filter = c.parts, mask = mask }
    local narrow, wide = Vector(-106, -106, -35), Vector(-112, -112, -35)
    local narrowTop, wideTop = Vector(106, 106, 122), Vector(112, 112, 122)
    local function clear(r)
        local n = math.ceil(r.total / 0.12)
        local step = r.total / n
        local function segment(i, last)
            local t = i * step
            local center = sample(r, t) + Z * groundOffset
            sweep.start, sweep.endpos = last, center
            sweep.mins = t < 0.42 and narrow or wide
            sweep.maxs = t < 0.42 and narrowTop or wideTop
            local hit = util.TraceHull(sweep)
            if hit.StartSolid or hit.Hit or not util.IsInWorld(center) then
                blockedAt = i / n
                return
            end
            return center
        end
        local k, previous
        if blockedAt then
            k = clamp(math.floor(blockedAt * n + 0.5), 1, n)
            previous = segment(k, sample(r, (k - 1) * step) + Z * groundOffset)
            if not previous then
                return false
            end
        end
        local last = r.start + Z * groundOffset
        for i = 1, n do
            if i == k then
                last = previous
            else
                last = segment(i, last)
                if not last then
                    return false
                end
            end
        end
        return true
    end
    return planRoute(trajectory, heights, start, goal, peak, initial, entry, clear)
end
local function prepare(c, point)
    c.planned = false
    c.report = nil
    c.request = nil
    c.arc = nil
    c.peak = nil
    c.targetStance = nil
    if not terrain.contains(point.x, point.y) then
        note(c, "OUTSIDE MAP LIMITS")
        return false
    end
    if terrain.ceiling(c.body:GetPos()) - c.body:GetPos().z + groundOffset < minHeadroom then
        note(c, "LOW CEILING")
        return false
    end
    local p, reason, stance = nearby(c, point, 720)
    if not p then
        note(c, reason or "NO SAFE LANDING SITE")
        return false
    end
    local start = c.body:GetPos() - Z * groundOffset
    local dist = flat(p - start):Length()
    if dist < 160 then
        note(c, "PICK A MORE DISTANT SITE")
        return false
    end
    local initial = c.body:GetAngles().y
    local yaw = math.AngleDifference((p - start):Angle().y, initial)
    local climb = trajectory.climbTime(yaw)
    local height, entry = liftProfile(climb, climb)
    local release = start + Z * height
    -- The upper corners of a box enclosing the widely spaced legs
    -- can overlap the uphill side at rest. The surveyed shoes below
    -- the belly lift vertically out of their individual clear columns.
    local park = c.stance
    local floor = park and max(16, (abs(park.gx) + abs(park.gy)) * 104 - park.lift + 4) or 16
    local shaft = util.TraceHull({
        start = start + Z * groundOffset,
        endpos = release + Z * groundOffset,
        mins = Vector(-104, -104, floor - groundOffset),
        maxs = Vector(104, 104, 132),
        filter = c.parts,
        mask = mask,
    })
    if shaft.StartSolid or shaft.Hit then
        note(c, "LIFTOFF BLOCKED")
        return false
    end
    local peak = max(start.z + liftHeight, p.z) + clamp(427 + dist * 0.29, 522, 2940)
    local route = fitArc(c, release, p, peak, initial, entry)
    if not route then
        note(c, "NO CLEAR ARC")
        return false
    end
    route.liftTime = climb
    c.request = point
    c.arc = route
    c.start = start
    c.goal = p
    c.targetStance = stance
    c.peak = route.peak
    c.dist = dist
    c.planned = true
    c.shift = flat(p - point):Length()
    note(c, c.shift > 5 and "ALTERNATE SITE" or "TRAJECTORY LOCKED")
    return true
end
function V.plan(c, point)
    if c.phase ~= "READY" then
        return false
    end
    return prepare(c, point)
end
local function healthy(c)
    if not IsValid(c.body) or not IsValid(c.ph) or not IsValid(c.seat) or not IsValid(c.shell) then
        return false
    end
    for i = 1, 8 do
        if not IsValid(c.jets[i]) then
            return false
        end
    end
    for i = 1, 4 do
        if not IsValid(c.pads[i]) then
            return false
        end
    end
    return true
end
local data = include("vectorone/flightdata.lua")

function V.cancel(c, trip)
    if c.phase ~= "COUNT" or trip ~= c.flight or CurTime() >= c.launchAt then
        return
    end
    c.launchAt = nil
    c.planned = c.request ~= nil and c.arc ~= nil
    change(c, "READY")
    note(c, c.shift > 5 and "ALTERNATE SITE" or "TRAJECTORY LOCKED")
end

function V.start(c)
    if not c.planned or c.phase ~= "READY" then
        return
    end
    if IsValid(c.ph) and not c.ph:IsMotionEnabled() then
        c.planned = false
        note(c, "VEHICLE FROZEN")
        return
    end
    if not healthy(c) then
        c.planned = false
        note(c, "CHECK VEHICLE")
        return
    end
    local approved = c.goal
    if not V.plan(c, c.request) then
        return
    end
    if c.goal:DistToSqr(approved) > 1 then
        note(c, "SITE CHANGED")
        return
    end
    c.completed = false
    c.skippedFrom = nil
    c.progress = 0
    c.touchTime = nil
    c.launchAt = CurTime() + 3
    c.planned = false
    c.maxTilt = 0
    c.maxH = 0
    c.trackLength, c.maxSpeed = 0, 0
    c.previous = nil
    c.touchSpeed = nil
    c.report = nil
    c.lastCheck = 0
    c.airtime = 0
    c.flight = c.flight + 1
    -- Publish the trip before COUNT so a click on the first frame is valid.
    c.body:SetNWInt("v1_trip", c.flight)
    c.body:SetNWInt("v1_count", 3)
    c.body:SetNWString("v1_report", "")
    c.body:SetNWString("v1_chart", data.chart(c, sample))
    c.homeYaw = c.arc.initial
    c.spin = 0
    c.aborted = false
    c.error = nil
    change(c, "COUNT")
end
-- Distribute the air load over the welded masses. A single impulse on
-- the body creates a moment about the assembly center and wastes side thrust.
local function resist(e, dv)
    local ph = IsValid(e) and e:GetPhysicsObject()
    if IsValid(ph) then
        ph:ApplyForceCenter(dv * ph:GetMass())
    end
end
local function motors(c, vert, side, lean, velocity)
    local ph = c.ph
    local mass = c.baseMass + #c.pads * padMass
    local g = -physenv.GetGravity().z
    local drag = trajectory.drag(c.arc, velocity)
    if drag:LengthSqr() > 0.000001 then
        -- Apply only resistance directly. The Wire jets must produce the
        -- opposing force, subject to their real limits and current attitude.
        local dv = drag * engine.TickInterval()
        resist(c.body, dv)
        resist(c.shell, dv)
        for _, jet in ipairs(c.jets) do
            resist(jet, dv)
        end
        for _, plate in ipairs(c.pads) do
            resist(plate, dv)
        end
        side = side - drag
    end
    local world = side + Z * (vert + g)
    local force = ph:WorldToLocalVector(world) * mass
    local target = ph:WorldToLocalVector((Z + lean):GetNormalized())
    local rates = ph:GetAngleVelocity() * math.pi / 180
    -- The deployed foot plates sit well outboard of the body.
    local inertia = 123000 * (1 + 0.33 * #c.pads)
    local mx = inertia * (-target.y * 59 - rates.x * 13)
    local my = inertia * (target.x * 59 - rates.y * 13)
    local delta = math.rad(math.AngleDifference(c.homeYaw, c.body:GetAngles().y))
    local desiredYaw = clamp(delta * 4.8 + math.rad(c.spin or 0), -2.85, 2.85)
    local mz = 127000 * (desiredYaw - rates.z) * 9.4
    local m1, m2, m3, m4, power = propulsion.bells(force.z, mx, my)
    local s1, s2, s3, s4 = propulsion.rcs(force.x, force.y, mz, abs(c.spin or 0) > 1)
    setJet(c.jets[1], m1)
    setJet(c.jets[2], m2)
    setJet(c.jets[3], m3)
    setJet(c.jets[4], m4)
    setJet(c.jets[5], s1)
    setJet(c.jets[6], s2)
    setJet(c.jets[7], s3)
    setJet(c.jets[8], s4)
    c.thrust = power
end
-- A soft handover. Residual thrust damps the last downward motion
-- until the shoes carry the load. A single high foot cannot declare LANDED.
local function settle(c, t, vz, support)
    local age = t - c.clock
    local level = (c.touchPower or 0) * (1 - blend(age / 0.38))
    if age < 0.38 then
        level = clamp(level - support * vz * 0.024, 0, support * 0.98)
    end
    -- Retain a little load relief until all four soles stay supported.
    -- Confirm the final attitude again under full weight with engines off.
    if not c.unpoweredSince and (not c.bearingSince or t - c.bearingSince < 0.22) then
        level = max(level, support * 0.12)
    elseif level == 0 then
        c.unpoweredSince = c.unpoweredSince or t
    end
    for i = 1, 8 do
        setJet(c.jets[i], i <= 4 and level or 0)
    end
    c.thrust = level
end
local function retarget(c, goal, stance)
    c.goal, c.targetStance = goal, stance
    if #c.pads > 0 then
        gear(c, false)
    end
end
local function tick(c, t)
    local b = c.body
    if not IsValid(b) or not IsValid(c.seat) or not IsValid(c.ph) then
        V.remove()
        return
    end
    local p = b:GetPos()
    local v = c.ph:GetVelocity()
    local q = flat(c.goal - p)
    local distance = q:Length()
    local z = p.z - groundOffset
    local h = z - c.goal.z
    local g = -physenv.GetGravity().z
    local tilt = math.deg(math.acos(clamp(b:GetUp().z, -1, 1)))
    local phase = c.phase
    if phase == "READY" then
        if not IsValid(c.shell) and v:Length() < 5 and not IsValid(c.seat:GetDriver()) then
            canopy(c)
            c.message = "READY FOR FLIGHT"
            c.planned = false
            c.request = nil
        end
        return
    end
    if phase == "FAULT" then
        return
    end
    if phase == "COUNT" then
        if t < c.launchAt then
            return
        end
        if not healthy(c) or tilt > 7 or v:Length() > 20 or not c.ph:IsMotionEnabled() then
            change(c, "READY")
            note(c, "CHECK LANDING GEAR")
            return
        end
        -- Props can move during the countdown. Never silently launch toward
        -- a different site than the pilot saw when pressing LAUNCH.
        local approved = c.goal
        if not prepare(c, c.request) then
            change(c, "READY")
            return
        end
        if c.goal:DistToSqr(approved) > 1 then
            change(c, "READY")
            note(c, "SITE CHANGED")
            return
        end
        c.planned = false
        c.homeYaw = c.arc.initial
        c.fwd, c.reverse, c.miss, c.maxCross, c.cross = 0, 0, 0, 0, 0
        c.final, c.divert, c.recovery = false, false, 0
        c.lift = t
        c.release = nil
        c.fold = nil
        c.yawDrift = 0
        c.before = c.homeYaw
        c.departureStance = c.stance
        c.stableSince, c.reseat = nil, nil
        change(c, "LIFT")
        phase = c.phase
    end
    for _, j in ipairs(c.jets) do
        if not IsValid(j) then
            off(c)
            c.message = "THRUSTER LOST"
            change(c, "FAULT")
            return
        end
    end
    -- Recover immediately if an impact lifts or pushes the craft off its
    -- feet during the one-second stability check. Keep the same trip.
    if phase == "SETTLE" and (h > 9 or v.z > 26 or v:Length2D() > 25 or tilt > 7) then
        c.touchTime, c.touchSpeed = nil, nil
        c.final = true
        c.recovery = t + 0.8
        change(c, "CAPTURE")
        phase = c.phase
    end
    c.airtime = t - c.lift
    c.maxTilt = max(c.maxTilt, tilt)
    c.maxH = max(c.maxH, z - c.start.z)
    if phase ~= "SETTLE" then
        c.trackLength = (c.trackLength or 0) + (p - (c.previous or p)):Length2D()
        c.previous = p
        c.maxSpeed = max(c.maxSpeed or 0, v:Length())
    end
    local bounds = terrain.bounds()
    if tilt > 78 or c.airtime > 47 or p.z > bounds.high.z or p.z < bounds.low.z then
        off(c)
        gear(c, true)
        c.message = tilt > 78 and "ATTITUDE LIMIT"
            or c.airtime > 47 and "FLIGHT TIME LIMIT"
            or "OUTSIDE MAP LIMITS"
        change(c, "FAULT")
        return
    end
    local groundClear = z - c.start.z
    local r = c.arc
    -- Fold the feet as soon as they clear the surface. Yaw while rising,
    -- holding the body axis upright until all four struts are home.
    if not c.release then
        local d = flat(c.start - p)
        if groundClear > 9 and not c.fold then
            gear(c, false)
            c.fold = t
        end
        local dt = c.airtime
        steer(c, r, dt)
        local target, vz, az = liftProfile(dt, r.liftTime)
        local err = abs(math.AngleDifference(r.heading, b:GetAngles().y))
        local stowed = c.fold and t - c.fold >= foldTime + 0.075
        local aligned = err < 4 and abs(c.ph:GetAngleVelocity().z) < 24
        local clear = stowed and groundClear >= liftHeight and tilt < 5 and v.z > 65
        local depart = dt >= r.liftTime and aligned and clear and d:Length() < 27 and flat(v):Length() < 45
        if d:Length() > 14 or flat(v):Length() > 64 or tilt > 6 then
            c.recovery = t + 0.55
        end
        local fail = dt > r.liftTime + 1.65
        -- A shove may delay stow or heading capture. Keep climbing, then
        -- refit from that height with the actual upward speed. No hover.
        if depart and (dt > r.liftTime + 0.035 or abs(target - groundClear) > 8 or abs(v.z - vz) > 18) then
            local fresh = fitArc(c, c.start + Z * groundClear, c.goal, r.peak, r.initial, v.z)
            if fresh then
                fresh.liftTime = r.liftTime
                c.arc = fresh
                c.peak = fresh.peak
                r = fresh
            else
                fail = true
            end
        end
        if fail then
            c.release = t - r.total
            c.final = true
            retarget(c, c.start, c.departureStance)
            c.request = c.start
            c.divert = true
            c.homeYaw = c.before
            c.spin = 0
            c.aborted = true
            report(
                string.format(
                    "ABORT lift h=%.1f drift=%.1f speed=%.1f tilt=%.1f",
                    groundClear,
                    d:Length(),
                    v:Length(),
                    tilt
                )
            )
            note(c, "RETURN TO LAUNCH")
        elseif depart then
            c.release = t
            c.spin = 0
            c.homeYaw = r.heading
            report(
                string.format(
                    "RELEASE time=%.2f rise=%.1f vz=%.1f folded=%.2f turn=%.1f heading=%.1f err=%.2f drift=%.2f",
                    dt,
                    groundClear,
                    v.z,
                    t - c.fold,
                    r.turn,
                    r.heading,
                    err,
                    d:Length()
                )
            )
        else
            local vertical = az + clamp(16 * (target - groundClear) + 7.8 * (vz - v.z), -230, 260)
            local hold = cap(d * 9 - flat(v) * 5.5, 310)
            if tilt > 8 or d:Length() > 6 or flat(v):Length() > 25 then
                c.recovery = t + 0.36
            end
            motors(c, clamp(vertical, -g * 0.86, 610), hold, vector_origin, v)
            return
        end
    end
    local u = t - c.release
    if u < r.brake then
        c.yawDrift = max(c.yawDrift, abs(math.AngleDifference(r.heading, b:GetAngles().y)))
    end
    local lean = vector_origin
    local side, aZ
    if not c.final and u < r.total then
        local ref, vel, acc = sample(r, u)
        if c.divert then
            ref = ref + (c.goal - r.finish) * blend((u - r.top) / max(0.4, r.brake - r.top))
        end
        local posErr = ref - (p - Z * groundOffset)
        local dv = vel - v
        local errorXY = flat(posErr)
        local errorVel = flat(dv)
        local motion = flat(b:GetUp()):Dot(r.dir)
        local pitch = math.deg(math.asin(clamp(motion, -1, 1)))
        c.fwd = max(c.fwd, pitch)
        c.reverse = min(c.reverse, pitch)
        c.miss = max(c.miss, errorXY:Length())
        c.cross = abs(errorXY.x * r.dir.y - errorXY.y * r.dir.x)
        c.maxCross = max(c.maxCross, c.cross)
        if c.cross > 18 or errorVel:Length() > 80 or abs(dv.z) > 105 then
            c.recovery = t + 0.55
        end
        local phaseName = u < r.burn and (u < r.delay - r.width and "BOOST" or "PITCH")
            or u < r.turnAt and "COAST"
            or u < r.brake and "FLIP"
            or "BRAKE"
        change(c, phaseName)
        local free = not r.powered and u >= r.burn + r.cut and u < r.brake - r.light
        local gain = free and 1 or 1.35
        local adjust = cap(errorXY * (5.2 * gain) + errorVel * (3.9 * gain), free and 315 or 485)
        if free and errorXY:Length() < 3 and errorVel:Length() < 4 then
            adjust = vector_origin
        end
        side = flat(acc) + adjust
        aZ = acc.z + clamp(posErr.z * 5.2 + dv.z * 4.2, free and -125 or -460, 550)
        local angle, bank = attitude(r, u)
        -- Let the main thrust vector carry sustained tracking corrections.
        -- On coast preserve the flip and use short pulses for disturbances.
        local thrust = acc.z + g - trajectory.drag(r, vel).z
        local trim = free and vector_origin or cap(adjust * (0.78 / max(450, thrust)), 0.24)
        lean = r.dir * math.tan(angle) + trim
        if r.bend then
            lean = lean + r.normal * bank
        end
        if groundClear > 78 and u < r.top then
            gear(c, false)
        end
        -- Open the legs as the landing burn arrests the descent, leaving
        -- the full mechanical stroke plus a margin before ground contact.
        local stroke = clamp((r.total - r.brake) * 0.46, 0.06, max(0.06, r.total - r.brake - 0.74))
        if u > r.brake + stroke and (not r.powered or u > r.total - 1.65) then
            gear(c, true)
        end
        -- A shove near the end of the arc may leave too little room for
        -- the reference profile. Switch to a controlled capture of the pad.
        local sink = max(0, -v.z)
        local available = 4 * c.mainMax * 0.82 * b:GetUp().z / (c.baseMass + padMass * 4) - g
        local stopping = sink ^ 2 / (2 * clamp(available, 850, 1650))
        if u > r.top and (h < 67 or h < stopping + 55) then
            c.final = true
        end
    else
        c.final = true
    end
    if u > r.top and t > c.lastCheck and h > 28 and phase ~= "SETTLE" then
        c.lastCheck = t + 0.26
        local top = min(c.goal.z + max(180, h + 80), terrain.ceiling(c.goal + Z * 80) - 8)
        local safe = landing(c, c.goal.x, c.goal.y, top, nil, nil, c.homeYaw)
        if not safe or abs(safe.z - c.goal.z) > 8 then
            local alt, _, otherStance = nearby(c, c.request, 900, nil, nil, c.homeYaw)
            if alt then
                retarget(c, alt, otherStance)
                c.shift = flat(alt - c.request):Length()
                note(c, "DIVERTING TO SAFE SITE")
            else
                retarget(c, c.start, c.departureStance)
                c.homeYaw = c.before
                c.request = c.start
                note(c, "RETURN TO LAUNCH")
            end
            c.divert = true
            q = flat(c.goal - p)
            distance = q:Length()
            h = z - c.goal.z
            if (flat(c.goal - c.arc.finish)):Length() > 385 or abs(c.goal.z - c.arc.finish.z) > 140 or h < 190 then
                c.final = true
            end
        end
    end
    if c.final and phase ~= "SETTLE" then
        gear(c, true)
        local lateral = flat(v)
        if lateral:Length() > 95 and distance < 45 or tilt > 16 and h < 76 then
            c.recovery = t + 0.55
        end
        local slow = distance < 38 and lateral:Length() < 62
        local aimed = -min(495, sqrt(max(h - 48, 0) * 1870) + 65)
        if h < 90 then
            aimed = -clamp(h * 1.52 + 5, 5, 135)
        end
        if c.targetStance and c.targetStance.slope > 3 and h < 50 then
            local yawError = abs(math.AngleDifference(c.homeYaw, b:GetAngles().y))
            aimed = max(aimed, suspension.approach(c.targetStance, h, distance, lateral:Length(), tilt, yawError))
        end
        if not slow then
            aimed = max(aimed, clamp((155 - h) * 2.1, -270, 212))
        end
        if c.reseat then
            aimed = 70
            slow = false
            if h >= 34 then
                c.reseat = nil
                c.lastCheck = 0
            end
        end
        aZ = clamp((aimed - v.z) * 10, -g, 1650)
        local speed = min(575, max(40, sqrt(358 * distance) - 47))
        side = cap((cap(q * 1.8, speed) - lateral) * 3.65, 280)
        if h < 36 and slow then
            side = cap((q * 2 - lateral) * 4, 70)
        end
        if h > 94 and not slow then
            lean = cap(side * 0.00088, 0.23)
        else
            lean = vector_origin
        end
        change(c, slow and h < 100 and v.z > -92 and "LAND" or "CAPTURE")
    end
    phase = c.phase
    if c.down and c.final and h < 110 and abs(v.z) < 155 and tilt < 14 then
        if #c.pads == 0 then
            c.stance = c.targetStance
        end
        touchGear(c)
    end
    local support = g * (c.baseMass + padMass * 4) / (4 * c.mainMax)
    local nearest
    if phase == "LAND" or phase == "SETTLE" then
        c.contacts, nearest = suspension.support(c.pads)
    else
        c.contacts = 0
    end
    if
        phase == "LAND"
        and #c.pads == 4
        and h < 8
        and abs(v.z) < 13
        and tilt < 5
        and flat(v):Length() < 14
        and nearest <= 0.34
        and c.contacts > 0
    then
        c.unpoweredSince, c.bearingSince, c.stableSince = nil, nil, nil
        c.touchPower = min(c.thrust, support * 0.98)
        c.touchTime, c.touchSpeed = c.airtime, abs(v.z)
        change(c, "SETTLE")
        settle(c, t, v.z, support)
    elseif phase == "SETTLE" then
        -- Latch cutoff once the shoes carry weight. Small suspension
        -- oscillations then delay confirmation without pulsing the jets.
        local supported = c.contacts == 15 and h < 7 and v:Length2D() < 3 and tilt < 3
        c.bearingSince = supported and abs(v.z) < 8 and (c.bearingSince or t) or nil
        settle(c, t, v.z, support)
        c.stableSince = c.unpoweredSince and supported and abs(v.z) < 3 and (c.stableSince or t) or nil
        if t - c.clock > 1 then
            if c.stableSince and t - c.stableSince > 0.45 then
                c.completed = true
                c.error = distance
                -- Freeze measurements after stable contact. A bounce records a new contact.
                c.report = data.result(c, distance)
                change(c, "READY")
                note(c, "LANDED  /  READY")
                if c.yawDrift then
                    report(string.format("HEADING maxError=%.2f", c.yawDrift))
                end
                report(
                    string.format(
                        "ARC forward=%.1f retro=%.1f peakError=%.1f cross=%.1f",
                        c.fwd,
                        c.reverse,
                        c.miss,
                        c.maxCross
                    )
                )
                report(
                    string.format(
                        "LANDED xy=%.2f targetZ=%.1f tilt=%.2f maxTilt=%.2f height=%.1f time=%.2f",
                        distance,
                        c.goal.z,
                        tilt,
                        c.maxTilt,
                        c.maxH,
                        c.airtime
                    )
                )
                c.request = nil
            elseif t - c.clock > 2 and not c.stableSince then
                -- Relieve the feet and recheck the approach on a missed seat.
                c.touchTime, c.touchSpeed = nil, nil
                c.reseat = true
                change(c, "CAPTURE")
            end
        end
    else
        motors(c, aZ, side, lean, v)
    end
    if c.testing and t > (c.nextLog or 0) then
        c.nextLog = t + 0.12
        report(
            string.format(
                "t%.2f z%.1f vz%.1f dist%.1f vxy%.1f ang%s power%.2f",
                c.airtime,
                h,
                v.z,
                distance,
                flat(v):Length(),
                tostring(b:GetAngles()),
                c.thrust
            )
        )
    end
end
hook.Add("Tick", "VOne.Physics", function()
    local c = V.ship
    if not c then
        return
    end
    local ok, err = pcall(tick, c, CurTime())
    if not ok then
        report("ERROR " .. tostring(err))
        ErrorNoHalt("[Vector One] " .. tostring(err) .. "\n")
        off(c)
        if IsValid(c.body) then
            c.message = "CONTROLLER FAULT"
            change(c, "FAULT")
        else
            V.remove()
        end
    end
end)

-- Only the seated owner can request a destination, start or cancel.
util.AddNetworkString("VOne.Pick")
util.AddNetworkString("VOne.Go")
util.AddNetworkString("VOne.Cancel")
local function pilot(p, phase)
    local c = V.ship
    if
        not c
        or c.testing
        or not IsValid(c.seat)
        or c.owner ~= p
        or c.seat:GetDriver() ~= p
        or c.phase ~= (phase or "READY")
    then
        return
    end
    return c
end
net.Receive("VOne.Pick", function(_, p)
    local c = pilot(p)
    if not c or not IsValid(c.body) then
        return
    end
    local point = Vector(net.ReadInt(16), net.ReadInt(16), 0)
    local wait = (c.nextPick or 0) - CurTime()
    -- A double click should leave the last mark selected. Never permit a
    -- launch against an earlier mark while the most recent request waits.
    if wait > 0 then
        c.planned, c.request, c.report = false, nil, nil
        c.message = "PLOTTING ROUTE"
        if c.queued then
            c.queued.point = point
            return
        end
        local pending = { point = point }
        c.queued = pending
        timer.Simple(wait, function()
            -- A delayed timer must never consume the next burst of clicks.
            if c.queued ~= pending then
                return
            end
            c.queued = nil
            if IsValid(p) and pilot(p) == c and IsValid(c.body) then
                c.nextPick = CurTime() + 0.15
                V.plan(c, pending.point)
            end
        end)
        return
    end
    c.queued = nil
    c.nextPick = CurTime() + 0.15
    V.plan(c, point)
end)
net.Receive("VOne.Go", function(_, p)
    local c = pilot(p)
    if c and IsValid(c.body) then
        V.start(c)
    end
end)
net.Receive("VOne.Cancel", function(_, p)
    local c = pilot(p, "COUNT")
    if c and IsValid(c.body) then
        V.cancel(c, net.ReadUInt(32))
    end
end)
-- Flight events on one continuous rail. Each gate is reached by the real
-- autopilot. A delayed release, a diversion or a bounce cannot rewind it.
local function journey(c, t)
    local mode, r = c.phase, c.arc
    if c.completed then
        return 6
    end
    if mode == "COUNT" or not r then
        return 0
    end
    if mode == "READY" then
        return 0
    end
    if mode == "SETTLE" then
        -- Touchdown is an event. The report still waits for stable contact.
        return 6
    end
    if mode == "FAULT" then
        return c.progress or 0
    end
    local u = c.release and t - c.release or 0
    local turn = r.turnAt
    local function between(k, lo, hi)
        return k + clamp((u - lo) / (hi - lo), 0, 0.995)
    end
    if mode == "LIFT" then
        return min(0.99, c.airtime / r.liftTime)
    elseif mode == "BOOST" or mode == "PITCH" then
        return between(1, 0, r.burn)
    elseif mode == "COAST" then
        return between(2, r.burn, turn)
    elseif mode == "FLIP" then
        return between(3, turn, r.brake)
    elseif mode == "BRAKE" then
        return between(4, r.brake, r.total)
    elseif mode == "LAND" or mode == "CAPTURE" then
        local d = c.body:GetPos() - c.goal
        local gap = max(0, d.z - groundOffset, flat(d):Length())
        return 6 - clamp(math.log(1 + gap / 3.3) / math.log(1 + 76 / 3.3), 0.035, 1)
    end
    return c.progress or 0
end
local function state()
    local c = V.ship
    if not c or not IsValid(c.body) then
        return
    end
    local b = c.body
    local p = b:GetPos()
    local h = downRay(c, p)
    local phase = c.phase
    local alt = max(p.z - groundOffset - h.HitPos.z, 0)
    local range = flat(p - c.goal):Length()
    local eta = 0
    if phase == "COUNT" then
        eta = max(0, c.launchAt - CurTime())
    elseif c.arc and phase ~= "READY" and phase ~= "FAULT" and phase ~= "SETTLE" then
        local time = c.release and CurTime() - c.release or min(0, c.airtime - c.arc.liftTime)
        local gap = max(0, p.z - groundOffset - c.goal.z)
        local duration = timeline.approachTime(c)
        local remaining = duration * math.log(1 + min(gap, 76) / 3.3) / math.log(1 + 76 / 3.3)
        eta = c.final and max(remaining + max(gap - 76, 0) / 360, range / 240)
            or max(0, c.arc.total - time) + duration
    end
    b:SetNWBool("v1_trim", (c.recovery or 0) > CurTime())
    b:SetNWFloat("v1_cross", c.cross or 0)
    b:SetNWFloat("v1_yaw", b:GetAngles().y % 360)
    b:SetNWFloat("v1_heading", (c.arc and c.arc.heading or 0) % 360)
    local site = c.stance or c.targetStance
    local target = c.targetStance or c.stance
    b:SetNWFloat("v1_slope", target and target.slope or 0)
    b:SetNWInt("v1_contacts", c.contacts or 0)
    for i = 1, 4 do
        local foot = site and site[i]
        b:SetNWFloat("v1_leg" .. i, foot and foot.dz or 0)
    end
    b:SetNWFloat("v1_alt", max(0, alt - (c.down and c.stance and c.stance.lift or 0)))
    b:SetNWFloat("v1_power", c.thrust)
    b:SetNWFloat("v1_profile", data.cursor(c, CurTime()))
    data.publishJets(b, c.jets, phase)
    b:SetNWString("v1_chart", data.chart(c, sample))
    b:SetNWString("v1_report", c.report or "")
    b:SetNWFloat("v1_peak", (c.peak or c.start.z) - c.start.z)
    local score = journey(c, CurTime())
    c.progress = max(c.progress or 0, score)
    b:SetNWFloat("v1_progress", c.progress)
    if phase == "SETTLE" then
        c.touchTime = c.touchTime or c.airtime
    end
    b:SetNWString("v1_timeline", timeline.encode(c, eta))
    b:SetNWFloat("v1_airtime", c.touchTime or c.airtime or 0)
    b:SetNWFloat("v1_time", eta)
    b:SetNWVector("v1_goal", c.goal)
    b:SetNWVector("v1_wanted", c.request or c.goal)
    b:SetNWVector("v1_start", c.start)
    b:SetNWFloat("v1_bend", c.arc and c.arc.bend or 0)
    b:SetNWBool("v1_powered", c.arc and c.arc.powered or false)
    b:SetNWBool("v1_early", c.arc and c.arc.early or false)
    b:SetNWBool("v1_planned", c.planned or false)
    b:SetNWBool("v1_chosen", c.request ~= nil)
    b:SetNWBool("v1_test", c.testing or false)
    b:SetNWString("v1_msg", c.message or "")
    b:SetNWInt("v1_trip", c.flight)
    b:SetNWInt("v1_count", phase == "COUNT" and math.ceil(eta) or 0)
    local count = 0
    for _, j in ipairs(c.jets) do
        if IsValid(j) then
            count = count + 1
        end
    end
    b:SetNWInt("v1_jets", count)
end
timer.Create("VOne.Telemetry", 0.08, 0, state)
hook.Add("PlayerUse", "VOne.Board", function(_, e)
    local c = V.ship
    if not c or not IsValid(c.body) or not IsValid(c.seat) then
        return
    end
    if e == c.body or e == c.seat or e:GetNWBool("v1_part") then
        return false
    end
end)
hook.Add("KeyPress", "VOne.Board", function(p, k)
    local c = V.ship
    if k ~= IN_USE or not c or c.testing or c.owner ~= p or c.phase ~= "READY" or p:InVehicle() then
        return
    end
    if not IsValid(c.body) or not IsValid(c.seat) or IsValid(c.seat:GetDriver()) then
        return
    end
    if (c.seatDelay or 0) > CurTime() then
        return
    end
    local d = c.body:GetPos() + Z * 26 - p:EyePos()
    if d:Length() < 165 and p:GetAimVector():Dot(d:GetNormalized()) > 0.38 then
        c.seatDelay = CurTime() + 0.75
        timer.Simple(0, function()
            if V.ship == c and IsValid(c.seat) and IsValid(p) and not p:InVehicle() and c.phase == "READY" then
                p:EnterVehicle(c.seat)
            end
        end)
    end
end)
hook.Add("PlayerLeaveVehicle", "VOne.Exit", function(p, s)
    local c = V.ship
    if not c or s ~= c.seat or not IsValid(c.body) then
        return
    end
    c.seatDelay = CurTime() + 0.8
    if c.phase == "COUNT" and not c.testing then
        V.cancel(c, c.flight)
    end
    if c.phase ~= "READY" and c.phase ~= "COUNT" then
        return
    end
    for i = 0, 7 do
        local d = Angle(0, i * 45, 0):Forward()
        local q = c.body:GetPos() + d * 135 + Z * 45
        local tr = util.TraceHull({
            start = q,
            endpos = q - Z * 140,
            mins = Vector(-17, -17, 0),
            maxs = Vector(17, 17, 73),
            filter = p,
        })
        if tr.HitWorld and not tr.StartSolid and tr.HitNormal.z > 0.94 then
            local pt = tr.HitPos
            timer.Simple(0, function()
                if IsValid(p) and not p:InVehicle() then
                    p:SetPos(pt + Z * 2)
                end
            end)
            break
        end
    end
end)
local function summon(p)
    if not IsValid(p) or p:InVehicle() then
        return
    end
    if V.ship and V.ship.testing then
        p:ChatPrint("Vector One • Flight test in progress")
        return
    end
    if V.ship and V.ship.phase ~= "READY" and V.ship.phase ~= "FAULT" then
        return
    end
    if not scripted_ents.GetStored("gmod_wire_thruster") then
        p:ChatPrint("Vector One • Install and enable Wiremod, then reload the map")
        return
    end
    local aim = flat(p:GetAimVector()):GetNormalized()
    if aim:IsZero() then
        aim = X
    end
    local pt = spawnSite(V.ship or { parts = {} }, p:GetPos(), aim)
    if not pt then
        p:ChatPrint(
            "Vector One • Find a dry, gently sloping or level area with room for the cabin and try !v1 again"
        )
        return
    end
    V.remove()
    local ok, err = pcall(V.spawn, p, pt, false)
    if not ok then
        ErrorNoHalt("[Vector One] " .. tostring(err) .. "\n")
        p:ChatPrint("Vector One • Assembly failed. Check Wiremod and the console.")
        return
    end
    if terrain.ceiling(pt + Z * 50) - pt.z < minHeadroom then
        p:ChatPrint("Vector One • Parked under cover. Use !v1 in an open area to fly.")
    else
        p:ChatPrint("Vector One • Approach the capsule and press E")
    end
end
concommand.Add("vone_spawn", summon)
hook.Add("PlayerSay", "VOne.Chat", function(p, str)
    if string.Trim(str):lower() == "!v1" then
        summon(p)
        return ""
    end
end)
concommand.Add("vone_remove", function(p)
    local c = V.ship
    if
        c
        and p == c.owner
        and not c.testing
        and not p:InVehicle()
        and (c.phase == "READY" or c.phase == "FAULT")
    then
        V.remove()
    end
end)
hook.Add("PreCleanupMap", "VOne.Clear", function()
    V.remove()
end)
hook.Add("PhysgunPickup", "VOne.Lock", function(_, e)
    local c = V.ship
    if c and (e == c.seat or e:GetNWBool("v1_part")) then
        return false
    end
end)
report("Controller loaded")
