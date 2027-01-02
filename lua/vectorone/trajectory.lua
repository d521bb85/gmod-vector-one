-- Reference motion for the Source physics controller. Distances are in game units.
local Z = Vector(0, 0, 1)
local clamp, abs, sqrt, max, min = math.Clamp, math.abs, math.sqrt, math.max, math.min
local function flat(p)
    return Vector(p.x, p.y, 0)
end
local yawOnset = 0.18
local ballistic = include("vectorone/ballistic.lua")
local function blend(x)
    x = clamp(x, 0, 1)
    return x * x * (3 - 2 * x)
end
-- A smooth range schedule leaves short hops alone. On long crossings
-- raise the speed only while there is pitch reserve for the air load.
local baseSpeed, topSpeed = 1640, 1940
local function cruiseLimit(d, g)
    local target = baseSpeed + (topSpeed - baseSpeed) * blend((d - 10000) / 32000)
    return min(target, sqrt(ballistic.horizontal * 1.26 * g))
end
-- Yaw is part of the upright climb. The two velocity ramps keep the ship
-- moving through the handoff and end with zero change in acceleration.
local function yawDuration(turn)
    return max(0.88, abs(turn) / 145 + 0.40)
end
local function speedRamp(t, duration, speed)
    if t >= duration then
        return speed * (t - 0.5 * duration), speed, 0
    end
    local x = clamp(t / duration, 0, 1)
    return speed * duration * x ^ 3 * (1 - 0.5 * x), speed * blend(x), speed * 6 * x * (1 - x) / duration
end
local function liftProfile(t, duration)
    local h1, v1, a1 = speedRamp(t, 0.40, 90)
    local h2, v2, a2 = speedRamp(t, duration, 50)
    return h1 + h2, v1 + v2, a1 + a2
end
local function arc(start, finish, peak, initial, entry, lag)
    local g = -physenv.GetGravity().z
    local h = peak - start.z
    if g < 300 or g > 900 or h < 200 or peak - finish.z < 240 then
        return
    end
    local delta = flat(finish - start)
    local d = delta:Length()
    if d < 1 then
        return
    end
    local cruise = cruiseLimit(d, g)
    local limit = min(sqrt(1.26 * g * ballistic.horizontal), max(cruise, 1730 + 0.4 * (cruise - baseSpeed)))
    local dir = delta:GetNormalized()
    local heading = dir:Angle().y
    local turn = math.AngleDifference(heading, initial)
    return ballistic.fit({
        start = start,
        finish = finish,
        peak = peak,
        dir = dir,
        g = g,
        d = d,
        entry = entry,
        delay = 0.40 + (lag or 0),
        width = 0.22,
        heading = heading,
        turn = turn,
        initial = initial,
        yawTime = yawDuration(turn),
        yawRamp = 0.40,
        tip = math.rad(clamp(23 + d * 0.007, 24, 55)),
    }, limit)
end
-- A powered crossing buys horizontal range without raising the apex.
-- Each velocity ramp has mean (v0 + v1)/2 and peak acceleration
-- 1.5 * abs(v1 - v0) / duration. Solve for a common cruise speed.
local function traverse(distance, entry, exit, accel, brake, limit)
    local squared = (distance / 0.75 + entry ^ 2 / accel + exit ^ 2 / brake) / (1 / accel + 1 / brake)
    local speed = min(limit, sqrt(squared))
    if speed <= max(entry, exit) then
        return
    end
    local rise = 1.5 * (speed - entry) / accel
    local fall = 1.5 * (speed - exit) / brake
    local remaining = distance - 0.5 * ((speed + entry) * rise + (speed + exit) * fall)
    return {
        rise = rise,
        fall = fall,
        time = rise + fall + max(0, remaining) / speed,
        speed = speed,
        entry = entry,
        exit = exit,
        distance = distance,
    }
end
local function motionAt(path, t)
    if t <= 0 then
        return 0, path.entry, 0
    end
    if t >= path.time then
        return path.distance, path.exit, 0
    end
    local x, v, a = speedRamp(t, path.rise, path.speed - path.entry)
    local y, w, b = speedRamp(t - path.time + path.fall, path.fall, path.exit - path.speed)
    return path.entry * t + x + y, path.entry + v + w, a + b
end
-- Spend available time on a shallower climb and descent. Scale both
-- shoulders together and solve again for speed, preserving endpoint rates.
local function stretch(path, budget)
    if budget <= path.time then
        return
    end
    local ratio = path.rise / (path.rise + path.fall)
    local bias = ratio * path.entry + (1 - ratio) * path.exit
    local span = min(budget, 2 * path.distance / (bias + max(path.entry, path.exit)))
    if span <= path.time then
        return
    end
    local peak = 2 * path.distance / span - bias
    if peak > path.speed then
        return
    end
    path.rise, path.fall = span * ratio, span * (1 - ratio)
    path.time, path.speed = span, peak
end
local function powered(start, finish, peak, initial, entry, departure, approach, bend, mode)
    local g = -physenv.GetGravity().z
    local along = flat(finish - start)
    local d = along:Length()
    if g < 300 or g > 900 or d < 1 or peak - start.z < 200 or peak - finish.z < 240 then
        return
    end
    local early, smooth = mode == "early", mode == "smooth"
    local up = traverse(peak - start.z, entry, 0, 520, g * 0.51, 1520)
    local down
    if early then
        -- A deep drop permits a faster sink. Limit drag to half the
        -- vehicle weight at peak speed and keep braking inside the
        -- envelope used for a normal ballistic descent.
        down = traverse(peak - finish.z - 76, 0, 135, g * 0.73, 825, min(2320, sqrt(0.5 * g * ballistic.vertical)))
    else
        down = traverse(peak - finish.z - 76, 0, 135, g * 0.51, 680, 1520)
    end
    local accel, brakeAccel = min(g * 1.10, 710), min(g * 0.84, 590)
    -- Each speed ramp needs 0.75 * speed² / acceleration units. Leave
    -- at least 29% of the ground track between them before retiming.
    local limit = min(mode == "standard" and baseSpeed or topSpeed, cruiseLimit(d, g))
    local across =
        traverse(d, 0, 0, accel, brakeAccel, min(limit, 0.84 * sqrt(d / (0.75 * (1 / accel + 1 / brakeAccel)))))
    if not up or not down or not across then
        return
    end
    -- Start pitching only after the requested fraction of the climb.
    -- Stretch horizontal motion when a large elevation change needs longer.
    local delay = 0.20 + departure * up.time
    local tail = 0.30 + approach * down.time
    local duration = across.time
    if bend then
        -- A quadratic bow has maximum slope 4 * offset / d. Slow its
        -- traversal to reserve lateral authority for tracking corrections.
        local slope = 4 * abs(bend) / d
        local side = slope * (accel + 2 * across.speed ^ 2 / d)
        duration = duration * max(1, sqrt(side / 180), across.speed * sqrt(1 + slope ^ 2) / max(1700, limit))
    end
    local total = max(up.time + down.time, delay + duration + tail)
    if early then
        -- Cross the roof while still climbing, then keep descending.
        -- Do not spread a short horizontal transfer over the entire
        -- drop or insert a level wait at either end of the crossing.
        if total > up.time + down.time then
            return
        end
        local span = max(duration, up.time - delay + 0.42 * duration)
        tail = max(tail, total - delay - span)
    end
    local rate = across.time / (total - delay - tail)
    if smooth then
        stretch(up, min(total - down.time, total * 0.39))
        stretch(down, min(total - up.time, total * 0.39))
    end
    local top = clamp(total * 0.5, up.time, max(up.time, total - down.time))
    local brake = max(top + 0.15, total - tail - across.fall / rate)
    local burn = delay + across.rise / rate
    local turnAt = brake - min(0.65, (brake - burn) * 0.5)
    if early then
        -- Horizontal deceleration can precede the landing burn by
        -- several seconds. Mark descent until the vertical brake ramp.
        turnAt = max(top, turnAt)
        brake = max(brake, total - down.fall)
    end
    local heading = along:Angle().y
    local turn = math.AngleDifference(heading, initial)
    return {
        powered = true,
        early = early,
        smooth = smooth,
        bend = bend,
        normal = bend and Vector(-along.y, along.x, 0) * (1 / d),
        start = start,
        finish = finish,
        dir = along:GetNormalized(),
        d = d,
        g = g,
        peak = peak,
        entry = entry,
        total = total,
        speed = across.speed * rate,
        up = up,
        down = down,
        across = across,
        rate = rate,
        delay = delay,
        tail = tail,
        width = 0,
        top = top,
        burn = burn,
        turnAt = turnAt,
        brake = brake,
        initial = initial,
        heading = heading,
        turn = turn,
        yawTime = yawDuration(turn),
        yawRamp = 0.40,
    }
end
local function crossing(r, t)
    local x, vx, ax = motionAt(r.across, (t - r.delay) * r.rate)
    local up, climb, lift = motionAt(r.up, t)
    local down, sink, drop = motionAt(r.down, t - r.total + r.down.time)
    return x, up - down, vx * r.rate, climb - sink, ax * r.rate ^ 2, lift - drop
end
-- Scalar track components keep route scoring free of temporary Source vectors.
local function components(r, t)
    if not r.powered then
        local x, z, vx, vz, ax, az = ballistic.sample(r, t)
        return x, 0, z, vx, 0, vz, ax, 0, az
    end
    local x, z, vx, vz, ax, az = crossing(r, t)
    if not r.bend then
        return x, 0, z, vx, 0, vz, ax, 0, az
    end
    local q, speed = x / r.d, vx / r.d
    local b = 4 * r.bend
    return x,
        b * q * (1 - q),
        z,
        vx,
        b * (1 - 2 * q) * speed,
        vz,
        ax,
        b * ((1 - 2 * q) * ax / r.d - 2 * speed ^ 2),
        az
end
local function sample(r, t)
    local x, y, z, vx, vy, vz, ax, ay, az = components(r, t)
    local p, v, a = r.start + r.dir * x + Z * z, r.dir * vx + Z * vz, r.dir * ax + Z * az
    if r.bend then
        p, v, a = p + r.normal * y, v + r.normal * vy, a + r.normal * ay
    end
    return p, v, a
end
local function demand(r, t)
    local _, _, _, vx, vy, vz, ax, ay, az = components(r, t)
    local dx, dy, dz = ballistic.resistance(r.g, vx, vy, vz)
    return ax - dx, ay - dy, az + r.g - dz
end
-- Integrated yaw rate with rounded shoulders and a constant-rate middle.
-- Use the same signed shortest arc for the entire turn, including at 180 deg.
local function steer(c, r, u)
    local t = u - yawOnset
    local duration, ramp = r.yawTime, r.yawRamp
    if t >= duration then
        c.homeYaw = r.heading
        c.spin = 0
        return
    end
    local function shoulder(x)
        x = clamp(x / ramp, 0, 1)
        return ramp * x ^ 3 * (1 - 0.5 * x)
    end
    local rate = r.turn / (duration - ramp)
    local travel
    if t < ramp then
        travel = shoulder(t)
    elseif t <= duration - ramp then
        travel = t - 0.5 * ramp
    else
        travel = duration - ramp - shoulder(duration - t)
    end
    c.homeYaw = r.initial + rate * travel
    local ahead = t + 0.075
    c.spin = rate * blend(ahead / ramp) * blend((duration - ahead) / ramp)
end
local function drag(r, v)
    return Vector(ballistic.resistance(r.g, v.x, v.y, v.z))
end
local function thrustAngles(r, t)
    local f, b, h = demand(r, t)
    local lift = max(1, h)
    return clamp(math.atan(f / lift), -0.91, math.rad(56)), clamp(b / lift, -0.38, 0.38)
end
local function attitude(r, t)
    local T = t + 0.18
    if r.powered then
        return thrustAngles(r, T)
    end
    if T < r.burn then
        return thrustAngles(r, min(T, r.burn - r.cut))
    end
    if T < r.turnAt then
        local pitch = thrustAngles(r, r.burn - r.cut)
        return pitch + (r.tip - pitch) * blend((T - r.burn) / (r.turnAt - r.burn))
    end
    local f = (T - r.turnAt) / (r.brake - r.turnAt)
    if f < 0.72 then
        return r.tip - (r.tip + r.flip) * blend(f / 0.72)
    end
    if f < 1 then
        local back = thrustAngles(r, r.brake + r.light)
        return -r.flip + (r.flip + back) * blend((f - 0.72) / 0.28)
    end
    local brake = thrustAngles(r, max(r.brake + r.light, min(T, r.total - 0.20)))
    return brake * (1 - blend((T - r.total + 0.22) / 0.40))
end

local function climbTime(turn)
    return max(1.18, yawOnset + yawDuration(turn) + 0.075)
end
return {
    blend = blend,
    climbTime = climbTime,
    liftProfile = liftProfile,
    arc = arc,
    powered = powered,
    baseSpeed = baseSpeed,
    topSpeed = topSpeed,
    sample = sample,
    steer = steer,
    attitude = attitude,
    drag = drag,
    demand = demand,
}
