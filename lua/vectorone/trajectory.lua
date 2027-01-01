-- Reference motion for the Source physics controller. Distances are in game units.
local Z = Vector(0, 0, 1)
local clamp, abs, sqrt, max, min = math.Clamp, math.abs, math.sqrt, math.max, math.min
local function flat(p)
    return Vector(p.x, p.y, 0)
end
local yawOnset = 0.18
-- Singleplayer Sandbox. Plan a powered pitch-over, a gravity arc, then a
-- retrograde burn. The reference is sampled in Source units, never imposed
-- on the prop. Only the eight Wire thrusters change its motion.
local function blend(x)
    x = clamp(x, 0, 1)
    return x * x * (3 - 2 * x)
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
local function liftProfile(t, duration)
    local function ramp(T, speed)
        if t >= T then
            return speed * (t - 0.5 * T), speed, 0
        end
        local x = clamp(t / T, 0, 1)
        return speed * T * x ^ 3 * (1 - 0.5 * x), speed * blend(x), speed * 6 * x * (1 - x) / T
    end
    local h1, v1, a1 = ramp(0.40, 90)
    local h2, v2, a2 = ramp(duration, 50)
    return h1 + h2, v1 + v2, a1 + a2
end
local function arc(start, finish, peak, initial, entry)
    local g = -physenv.GetGravity().z
    local h = peak - start.z
    if g < 300 or g > 900 or h < 200 or peak - finish.z < 240 then
        return
    end
    local delta = flat(finish - start)
    local d = delta:Length()
    local dir = delta:GetNormalized()
    local heading = dir:Angle().y
    local turn = math.AngleDifference(heading, initial)
    local yawTime = yawDuration(turn)
    local yawRamp = min(0.40, yawTime * 0.5)
    local first, cut, light, tail = 0.16, 0.105, 0.115, 0.10
    -- The .18 s attitude preview begins at release, never during leg travel.
    local delay, width = 0.40, 0.22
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
        if speed > 1730 or bx > 1190 then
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
local function sample(r, t)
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
local function attitude(r, t)
    local T = t + 0.18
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
    sample = sample,
    steer = steer,
    attitude = attitude,
}
