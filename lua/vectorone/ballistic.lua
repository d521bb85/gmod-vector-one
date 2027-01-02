-- Windless, separable quadratic drag. The two length scales are calibrated
-- in Source units for a capsule with a smaller vertical than lateral area.
local horizontal, vertical = 6300, 18000
local abs, sqrt, min, max = math.abs, math.sqrt, math.min, math.max
local log, atan = math.log, math.atan
local function resistance(g, vx, vy, vz)
    local speed = sqrt(vx * vx + vy * vy)
    local k = min(speed / horizontal, 1.3 * g / max(1, speed))
    return -vx * k, -vy * k, -vz * min(abs(vz) / vertical, 1.5 * g / max(1, abs(vz)))
end

-- Displacement, velocity and acceleration of one smoothed step of
-- acceleration. The second moment matters even after the ramp ends.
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
local first, cut, light, tail = 0.16, 0.105, 0.115, 0.10
local brakeAccel, exitAccel, sink = 825, 145, 135
local cutArea = edge(cut, cut)
local tailArea = edge(tail, tail)

-- Match an unpowered arc exactly at both ends, including acceleration.
-- On ascent, height gained after cutoff is L/2 log(1 + v²/(g L)).
-- Solve for the vertical speed that fits the requested summit.
local function ascent(g, height, entry, rise)
    local t = first + rise + cut
    local area = edge(t - first, first) - cutArea
    local v = sqrt(entry ^ 2 + 2 * g * height)
    for _ = 1, 8 do
        local decel = g + v * v / vertical
        local a = (v - entry + decel * cut) / rise
        local heightOff = entry * t + a * area - decel * cutArea
        local errorZ = heightOff + 0.5 * vertical * log(decel / g) - height
        if abs(errorZ) < 1e-8 then
            if v <= entry or decel > 2.5 * g then
                return
            end
            return v, a, -decel
        end
        local derivative = area / rise + 2 * v / vertical * (cut * area / rise - cutArea) + v / decel
        v = v - errorZ / derivative
        if v <= 0 then
            return
        end
    end
end

-- Work backwards from the handoff above the feet. Downward speed is
-- positive in this solve only. The physical fall never reaches terminal speed.
local function descent(g, height)
    local v = sqrt(g * vertical * (1 - math.exp(-2 * height / vertical)))
    local taper = brakeAccel - exitAccel
    for _ = 1, 9 do
        local fall = g - v * v / vertical
        if fall <= 0 then
            return
        end
        local time = light + (v - sink + fall * light + taper * tail) / brakeAccel
        if time <= 2 * light + 2 * tail then
            return
        end
        local area = edge(time - light, light)
        local drop = v * time + 0.5 * fall * time * time - (brakeAccel + fall) * area + taper * tailArea
        local errorZ = drop - 0.5 * vertical * log(fall / g) - height
        if abs(errorZ) < 1e-8 then
            return v, time, drop, -fall
        end
        local slope = -2 * v / vertical
        local derivative = time
            + slope * (0.5 * time * time - area)
            + (sink - taper * tail) * (1 + slope * light) / brakeAccel
            + v / fall
        v = v - errorZ / derivative
    end
end

-- Horizontal free flight has v(t)=v0/(1+v0 t/L). Fit v0 so the powered
-- rise, the logarithmic coast and the braking ramp cover exactly d.
local function traverse(d, run, width, coast, stop)
    local startArea = edge(run + cut, width) - cutArea
    local endArea = edge(stop - light, light) - tailArea
    local slow = stop - light - tail
    local v = d / (0.5 * (run + slow) + coast)
    for _ = 1, 7 do
        local a0 = -v * v / horizontal
        local ax = (v - a0 * cut) / run
        local x0 = ax * startArea + a0 * cutArea
        local ratio = 1 + v * coast / horizontal
        local w = v / ratio
        local a1 = -w * w / horizontal
        local bx = (w + a1 * light) / slow
        local x1 = x0 + horizontal * log(ratio)
        local lastArea = 0.5 * stop ^ 2 - edge(stop - light, light)
        local err = x1 + w * stop + a1 * lastArea - bx * endArea - d
        if abs(err) < 1e-8 then
            return v, ax, bx, x0, x1, w, a0, a1
        end
        local launch = startArea / run + 2 * v / horizontal * (cut * startArea / run - cutArea)
        local land = stop - 2 * w / horizontal * lastArea - (1 - 2 * w * light / horizontal) * endArea / slow
        v = v - err / (launch + coast / ratio + land / ratio ^ 2)
    end
end

local function fit(r, limit)
    local g, height, entry = r.g, r.peak - r.start.z, r.entry
    local w = sqrt(g * vertical)
    local down, stop, drop, az1 = descent(g, r.peak - r.finish.z - 76)
    if not down then
        return
    end
    local fall = 0.5 * w / g * log((w + down) / (w - down))
    local rise = max(
        r.delay + r.width + cut + 0.075 - first,
        (sqrt(entry ^ 2 + 2 * 570 * height / (1 + 570 / g)) - entry) / 570
    )
    -- Open the search more quickly for long, shallow burns. Refine the
    -- first viable interval, keeping its last feasible solution in r.
    local previous, feasible
    for attempt = 1, 20 do
        local up, a, az0 = ascent(g, height, entry, rise)
        if not up then
            return
        end
        local climb = w / g * atan(up / w)
        local burn = first + rise
        local run = burn - r.delay
        local coast = climb + fall
        local speed, ax, bx, x0, x1, v1, ax0, ax1 = traverse(r.d, run, r.width, coast, stop)
        if not speed then
            return
        end
        local pitch = atan(ax / (g + a))
        if speed <= limit and ax < 1100 and bx <= 1190 and pitch < r.tip * 0.93 then
            r.burn, r.cut, r.light = burn, cut, light
            r.top = burn + cut + climb
            r.brake = r.top + fall + light
            r.total = r.brake - light + stop
            local span = r.brake - burn
            r.turnAt = math.Clamp(r.top - 0.055 * span, burn + 0.33 * span, burn + 0.50 * span)
            -- Keep the flip close to the upcoming retrograde thrust
            -- direction so it does not demand a second large reversal.
            r.flip = math.Clamp(atan(bx / (g + brakeAccel)) + math.rad(5), math.rad(12), math.rad(43))
            r.speed, r.ax, r.bx, r.a = speed, ax, bx, a
            r.x0, r.x1, r.v1 = x0, x1, v1
            r.ax0, r.ax1, r.az0, r.az1 = ax0, ax1, az0, az1
            r.terminal, r.down, r.drop = w, down, drop
            feasible = rise
            if not previous then
                break
            end
        else
            previous = rise
        end
        if feasible then
            if feasible - previous < 0.015 then
                break
            end
            rise = (previous + feasible) * 0.5
        else
            rise = rise + 0.07 + max(0, attempt - 4) * 0.030
        end
    end
    if feasible then
        return r
    end
end

local function sample(r, t)
    if t < r.burn + cut then
        local s0, v0, a0 = edge(t - first, first)
        local s1, v1, a1 = edge(t - r.delay, r.width)
        local s2, v2, a2 = edge(t - r.burn, cut)
        local cx, cz = r.ax0 - r.ax, r.az0 - r.a
        return r.ax * s1 + cx * s2,
            r.entry * t + r.a * s0 + cz * s2,
            r.ax * v1 + cx * v2,
            r.entry + r.a * v0 + cz * v2,
            r.ax * a1 + cx * a2,
            r.a * a0 + cz * a2
    end
    if t < r.brake - light then
        local ratio = 1 + r.speed * (t - r.burn - cut) / horizontal
        local x, vx = r.x0 + horizontal * log(ratio), r.speed / ratio
        local u = (t - r.top) * r.g / r.terminal
        local vz, drop
        if u < 0 then
            vz = -r.terminal * math.tan(u)
            drop = -vertical * log(math.cos(u))
        else
            local e = math.exp(u)
            vz = -r.terminal * (e - 1 / e) / (e + 1 / e)
            drop = vertical * log(0.5 * (e + 1 / e))
        end
        return x, r.peak - r.start.z - drop, vx, vz, -vx * vx / horizontal, -r.g - vz * abs(vz) / vertical
    end
    local dt = t - r.brake + light
    local s3, v3, a3 = edge(t - r.brake, light)
    local s4, v4, a4 = edge(t - r.total + tail, tail)
    local cx, cz, taper = -r.bx - r.ax1, brakeAccel - r.az1, brakeAccel - exitAccel
    local x = r.x1 + r.v1 * dt + 0.5 * r.ax1 * dt ^ 2 + cx * s3 + r.bx * s4
    local z = r.finish.z + 76 - r.start.z + r.drop - r.down * dt + 0.5 * r.az1 * dt ^ 2 + cz * s3 - taper * s4
    return x,
        z,
        r.v1 + r.ax1 * dt + cx * v3 + r.bx * v4,
        -r.down + r.az1 * dt + cz * v3 - taper * v4,
        r.ax1 + cx * a3 + r.bx * a4,
        r.az1 + cz * a3 - taper * a4
end
return { fit = fit, sample = sample, resistance = resistance, horizontal = horizontal, vertical = vertical }
