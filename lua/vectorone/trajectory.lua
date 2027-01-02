-- Reference motion for the Source physics controller. Distances are in game units.
local Z = Vector(0, 0, 1)
local clamp, abs, sqrt, max, min = math.Clamp, math.abs, math.sqrt, math.max, math.min
local function flat(p)
    return Vector(p.x, p.y, 0)
end
local yawOnset = 0.18
-- Singleplayer Sandbox. Plan a powered pitch-over, a gravity arc, then a
-- retrograde burn. The reference is sampled in Source units, never imposed
-- on the prop. Propulsion comes from the eight Wire thrusters.
local function blend(x)
    x = clamp(x, 0, 1)
    return x * x * (3 - 2 * x)
end
-- A smooth range schedule leaves short hops alone. On long crossings
-- raise the speed only while there is pitch reserve for the air load.
local baseSpeed, topSpeed = 1640, 1940
local function cruiseLimit(d, g)
    local target = baseSpeed + (topSpeed - baseSpeed) * blend((d - 10000) / 32000)
    local airLimit = sqrt(5000 * 1.26 * g)
    return min(target, max(baseSpeed, airLimit))
end
-- A soft transition in Wire thrust, integrated twice. The return values
-- are displacement, speed and acceleration for one change of unit magnitude.
-- Outside the transition the polynomials reduce to coasting under constant
-- acceleration. The second moment w^2/10 is retained when fitting the arc.
local function edge(t, w)
    if t <= -w then
        return 0, 0, 0
    end
    if t >= w then
        return 0.5 * t * t + 0.1 * w * w, t, 1
    end
    local x = (t + w) / (2 * w)
    return w * w * x ^ 4 * (1 - 0.4 * x), w * x ^ 3 * (2 - x), x * x * (3 - 2 * x)
end
local function moment(w)
    return 0.1 * w * w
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
    local cruise = cruiseLimit(d, g)
    local limit = max(cruise, 1730 + 0.4 * (cruise - baseSpeed))
    local dir = delta:GetNormalized()
    local heading = dir:Angle().y
    local turn = math.AngleDifference(heading, initial)
    local yawTime = yawDuration(turn)
    local yawRamp = min(0.40, yawTime * 0.5)
    local first, cut, light, tail = 0.16, 0.105, 0.115, 0.10
    -- The .18 s attitude preview begins at release, never during leg travel.
    local delay, width = 0.40 + (lag or 0), 0.22
    local a, b = 570, 825
    local tip = math.rad(clamp(23 + d * 0.007, 24, 55))
    local flip = math.rad(clamp(22 + d * 0.005, 24, 43))
    -- Leave the burn at the same height and sink rate as the original
    -- soft-landing controller, this time with thrust already tapering off.
    local exitSlope = 145
    local dv = 135 - (b - exitSlope) * tail
    local drop = peak
        - finish.z
        - 76
        + 0.5 * dv * dv / b
        + (g + b) * moment(light)
        - 0.6 * (b - exitSlope) * tail ^ 2
    local fall = sqrt(2 * drop / (g * (1 + g / b)))
    local retro = (g * fall - dv) / b
    if retro <= light + 2 * tail then
        return
    end
    -- Match the vertical speed carried from liftoff. Keep the apex and
    -- the complete unpowered descent / retro-burn solution independent of yaw.
    local dh = h - entry * first - 0.5 * entry * entry / g + g * moment(cut)
    local offset = moment(first) - moment(cut)
    if dh <= 0 then
        return
    end
    local rise = (sqrt(entry * entry + 2 * a * (dh - a * offset) / (1 + a / g)) - entry) / a
    rise = max(rise, delay + width + cut + 0.075 - first)
    for _ = 1, 16 do
        local room = dh - entry * rise
        if room <= 0 then
            return
        end
        local k = 0.5 * rise * rise
        local m = k + offset + entry * rise / g
        a = 2 * room / (m + sqrt(m * m + 4 * k * room / g))
        local burn = first + rise
        local top = burn + (entry + a * rise) / g
        local brake = top + fall
        local total = brake + retro
        local run, stop = burn - delay, retro - tail
        local weight = 0.5 * (brake + total - tail - burn - delay)
            + (moment(width) - moment(cut)) / run
            - (moment(light) - moment(tail)) / stop
        local speed = d / weight
        local ax, bx = speed / run, speed / stop
        if speed > limit or bx > 1190 then
            return
        end
        local pitch = math.atan(ax / (g + a))
        if ax < 1100 and pitch < tip * 0.93 then
            local coast = brake - burn
            local turnAt = clamp(top - 0.055 * coast, burn + 0.33 * coast, burn + 0.50 * coast)
            return {
                start = start,
                finish = finish,
                peak = peak,
                dir = dir,
                g = g,
                d = d,
                a = a,
                b = b,
                entry = entry,
                first = first,
                cut = cut,
                light = light,
                tail = tail,
                exitSlope = exitSlope,
                width = width,
                delay = delay,
                burn = burn,
                top = top,
                turnAt = turnAt,
                brake = brake,
                total = total,
                speed = speed,
                ax = ax,
                bx = bx,
                pitch = pitch,
                back = math.atan(bx / (g + b)),
                tip = tip,
                flip = flip,
                heading = heading,
                turn = turn,
                yawTime = yawTime,
                yawRamp = yawRamp,
                initial = initial,
            }
        end
        rise = rise + 0.07
    end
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
local function powered(start, finish, peak, initial, entry, departure, approach, bend, standard)
    local g = -physenv.GetGravity().z
    local along = flat(finish - start)
    local d = along:Length()
    if g < 300 or g > 900 or d < 1 or peak - start.z < 200 or peak - finish.z < 240 then
        return
    end
    local up = traverse(peak - start.z, entry, 0, 520, g * 0.51, 1520)
    local down = traverse(peak - finish.z - 76, 0, 135, g * 0.51, 680, 1520)
    local accel = min(g * 0.84, 590)
    -- Each speed ramp needs 0.75 * speed² / acceleration units. Leave
    -- at least 29% of the ground track between them before retiming.
    local limit = standard and baseSpeed or cruiseLimit(d, g)
    local across = traverse(d, 0, 0, accel, accel, min(limit, 0.84 * sqrt(accel * d / 1.5)))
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
    local rate = across.time / (total - delay - tail)
    local top = clamp(total * 0.5, up.time, max(up.time, total - down.time))
    local brake = max(top + 0.15, total - tail - across.fall / rate)
    local burn = delay + across.rise / rate
    local turnAt = brake - min(0.65, (brake - burn) * 0.5)
    local heading = along:Angle().y
    local turn = math.AngleDifference(heading, initial)
    return {
        powered = true,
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
local function sample(r, t)
    if r.powered then
        local x, z, vx, vz, ax, az = crossing(r, t)
        local pos, vel, acc = r.start + r.dir * x + Z * z, r.dir * vx + Z * vz, r.dir * ax + Z * az
        if r.bend then
            -- y(q) = 4 * bend * q * (1 - q), with q the along-track fraction.
            local q, speed = x / r.d, vx / r.d
            local normal = r.normal * (4 * r.bend)
            pos = pos + normal * (q * (1 - q))
            vel = vel + normal * ((1 - 2 * q) * speed)
            acc = acc + normal * ((1 - 2 * q) * ax / r.d - 2 * speed ^ 2)
        end
        return pos, vel, acc
    end
    local s0, v0, a0 = edge(t - r.first, r.first)
    local s1, v1, a1 = edge(t - r.delay, r.width)
    local s2, v2, a2 = edge(t - r.burn, r.cut)
    local s3, v3, a3 = edge(t - r.brake, r.light)
    local s4, v4, a4 = edge(t - r.total + r.tail, r.tail)
    local ga, gb, exit = r.g + r.a, r.g + r.b, r.b - r.exitSlope
    local z = r.entry * t + r.a * s0 - ga * s2 + gb * s3 - exit * s4
    local vz = r.entry + r.a * v0 - ga * v2 + gb * v3 - exit * v4
    local az = r.a * a0 - ga * a2 + gb * a3 - exit * a4
    local x = r.ax * (s1 - s2) - r.bx * (s3 - s4)
    local vx = r.ax * (v1 - v2) - r.bx * (v3 - v4)
    local ax = r.ax * (a1 - a2) - r.bx * (a3 - a4)
    return r.start + r.dir * x + Z * z, r.dir * vx + Z * vz, r.dir * ax + Z * az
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
-- Horizontal air resistance during powered crossings, in Source units/s².
-- At 1640 units/s it takes about 538 units/s² of thrust to maintain speed.
-- Bound the load after impacts and leave the gravity-only arcs unchanged.
local function drag(r, velocity)
    local horizontal = flat(velocity)
    local speed = horizontal:Length()
    if not r.powered or speed < 0.001 then
        return Vector(0, 0, 0)
    end
    return horizontal * -min(speed / 5000, r.g * 1.30 / speed)
end
local function attitude(r, t)
    local T = t + 0.18
    if r.powered then
        -- Lead the changing thrust direction by the attitude response time.
        -- At cruise the main engines support both weight and the drag load.
        local _, velocity, accel = sample(r, T)
        local thrust = flat(accel) - drag(r, velocity)
        local lift = r.g + accel.z
        local pitch = clamp(math.atan(thrust:Dot(r.dir) / lift), -0.91, math.rad(56))
        local bank = r.normal and clamp(thrust:Dot(r.normal) / lift, -0.38, 0.38) or 0
        return pitch, bank
    end
    if T < r.burn then
        local e = blend((T - r.delay + r.width) / (2 * r.width))
        return math.atan(math.tan(r.pitch) * e)
    end
    if T < r.turnAt then
        return r.pitch + (r.tip - r.pitch) * blend((T - r.burn) / (r.turnAt - r.burn))
    end
    local f = (T - r.turnAt) / (r.brake - r.turnAt)
    if f < 0.72 then
        return r.tip - (r.tip + r.flip) * blend(f / 0.72)
    end
    if f < 1 then
        return -r.flip + (r.flip - r.back) * blend((f - 0.72) / 0.28)
    end
    return -r.back * (1 - blend((T - r.total + 0.22) / 0.40))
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
}
