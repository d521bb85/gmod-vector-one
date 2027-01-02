-- A shared wire format for the flight profile and immutable landing result.
-- Signal distances use Source units. Report distances use the indicated SI units.
local data = { apex = 12, brake = 25, last = 32 }
local clamp = math.Clamp
-- Sample the accepted trajectory only when it changes. The 33 normalized
-- pairs fit in one network string. Retain the apex and brake events exactly.
function data.chart(c, sample)
    local r = c.arc
    if not r then
        return ""
    end
    if r.chart then
        return r.chart
    end
    local low = math.min(c.start.z, r.finish.z)
    local points = {}
    local function point(t)
        local p = sample(r, t)
        local x = clamp((p - c.start):Dot(r.dir) / r.d, 0, 1)
        local y = clamp((p.z - low) / (r.peak - low), 0, 1)
        points[#points + 1] = string.format("%03d%03d", math.floor(999 * x + 0.5), math.floor(999 * y + 0.5))
    end
    for i = 0, data.apex do
        point(r.top * i / data.apex)
    end
    for i = 1, data.brake - data.apex do
        point(r.top + (r.brake - r.top) * i / (data.brake - data.apex))
    end
    for i = 1, data.last - data.brake do
        point(r.brake + (r.total - r.brake) * i / (data.last - data.brake))
    end
    r.chart = table.concat(points)
    return r.chart
end

-- Reference sample index, including the vertical lift from -1 to 0.
-- Horizontal position alone is ambiguous on a vertical segment.
function data.cursor(c, now)
    local r = c.arc
    if not r or c.phase == "COUNT" or c.phase == "READY" then
        return -1
    end
    if c.completed or c.final then
        return data.last
    end
    if not c.release then
        return clamp((c.airtime or 0) / r.liftTime, 0, 1) - 1
    end
    local t = clamp(now - c.release, 0, r.total)
    if t < r.top then
        return data.apex * t / r.top
    elseif t < r.brake then
        return data.apex + (data.brake - data.apex) * (t - r.top) / (r.brake - r.top)
    end
    return data.brake + (data.last - data.brake) * (t - r.brake) / (r.total - r.brake)
end

function data.path(cache, packet)
    if packet == cache.packet then
        return cache.points
    end
    if #packet ~= (data.last + 1) * 6 or packet:find("%D") then
        return nil
    end
    local points = {}
    for i = 0, data.last do
        local k = i * 6 + 1
        points[i] = { x = tonumber(packet:sub(k, k + 2)) / 999, y = tonumber(packet:sub(k + 3, k + 5)) / 999 }
    end
    cache.packet, cache.points = packet, points
    return points
end
data.labels = {
    "FLIGHT TIME",
    "GROUND TRACK",
    "APEX RISE",
    "TOP SPEED",
    "MAX TILT",
    "MAX CROSS TRACK",
    "TOUCHDOWN V/S",
    "FINAL OFFSET",
}
data.units = { "s", "m", "m", "m/s", "°", "m", "m/s", "cm" }
function data.result(c, distance)
    local result = c.message == "RETURN TO LAUNCH" and "RETURNED"
        or (c.divert or (c.shift or 0) > 5) and "ADJUSTED"
        or "NOMINAL"
    return string.format(
        "%d %s %.2f %.1f %.1f %.1f %.1f %.2f %.2f %.1f",
        c.flight,
        result,
        c.touchTime or c.airtime,
        (c.trackLength or 0) * 0.0254,
        c.maxH * 0.0254,
        (c.maxSpeed or 0) * 0.0254,
        c.maxTilt,
        (c.maxCross or 0) * 0.0254,
        (c.touchSpeed or 0) * 0.0254,
        distance * 2.54
    )
end
function data.decode(packet)
    local values = {}
    for token in packet:gmatch("%S+") do
        values[#values + 1] = token
    end
    if #values ~= #data.labels + 2 or not tonumber(values[1]) then
        return
    end
    if values[2] ~= "NOMINAL" and values[2] ~= "RETURNED" and values[2] ~= "ADJUSTED" then
        return
    end
    for i = 3, #values do
        if not tonumber(values[i]) then
            return
        end
    end
    return values
end
-- One two-bit field per Wire channel. Positive and negative pulses
-- drive opposite ports. Keep the existing plume samples independent.
function data.publishJets(body, jets, phase)
    local enabled = phase ~= "READY" and phase ~= "COUNT" and phase ~= "FAULT"
    local firing = 0
    for i = 1, 8 do
        local jet = jets[i]
        local level, pulse = 0, 0
        if IsValid(jet) then
            if enabled then
                level, pulse = jet.lastValue or 0, jet.v1pulse or 0
            end
            jet.v1pulse = 0
        end
        if i <= 4 then
            body:SetNWFloat("v1_main" .. i, math.Round(math.max(0, level) * 256) / 256)
        else
            if math.abs(pulse) > math.abs(level) then
                level = pulse
            end
            body:SetNWFloat("v1_rcs" .. i, math.Round(level * 256) / 256)
        end
        -- A pulse can start and stop inside the 80 ms sample period.
        local command = level ~= 0 and level or pulse
        if command ~= 0 then
            firing = firing + (command > 0 and 1 or 2) * 4 ^ (i - 1)
        end
    end
    body:SetNWInt("v1_firing", firing)
end

function data.direction(firing, index)
    local code = math.floor(firing / 4 ^ (index - 1)) % 4
    return code == 1 and 1 or code == 2 and -1 or 0
end

return data
