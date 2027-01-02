-- Flight-scoped progress. Keep the clock, cursor and gate selection on
-- one snapshot so a redraw never combines fields from different trips.
local timeline = {}
local min, max, floor = math.min, math.max, math.floor

-- Nominal time from the end of the reference arc to first contact.
-- The same allowance is used by the cockpit ETA.
timeline.approach = 1.72
function timeline.approachTime(c)
    local site = c.targetStance
    if not site or site.slope <= 3 then
        return timeline.approach
    end
    return site.careful and 2.5 or 2.02
end

local event = { BOOST = 2, PITCH = 2, COAST = 3, FLIP = 4, BRAKE = 5, CAPTURE = 6, LAND = 6, SETTLE = 7 }
function timeline.mark(c, phase)
    if phase == "LIFT" then
        c.gateTimes = { 0 }
    elseif phase == "COUNT" then
        c.gateTimes = nil
    else
        local i, times = event[phase], c.gateTimes
        if i and times and not times[i] then
            times[i] = c.airtime
        end
    end
end

-- Plan times are relative to release. Replace each prediction on the
-- transition tick, including late release, early capture and first contact.
local function schedule(c)
    local r, times = c.arc, c.gateTimes
    local elapsed = times[7] or c.airtime
    local lift = times[2] or max(r.liftTime, elapsed)
    local approach = times[6] or lift + r.total
    -- Hold back one timestamp unit until contact. A larger sliding margin
    -- would push every marker backwards just before a nominal touchdown.
    local finish = times[7] or max(approach + timeline.approachTime(c), elapsed + 0.001)
    local points = { elapsed, lift, lift + r.burn, lift + r.turnAt, lift + r.brake, approach, finish }
    -- Bypassed phases take zero time. Their markers coincide with capture.
    for i = 2, 5 do
        points[i] = times[i] or times[6] or points[i]
    end
    for i = 1, 7 do
        points[i] = floor(points[i] * 1000 + 0.5)
    end
    return ":" .. table.concat(points, ":")
end

function timeline.encode(c, eta)
    local mode, seconds = "flight", floor(c.touchTime or c.airtime or 0)
    if c.phase == "COUNT" then
        mode, seconds = "count", math.ceil(eta)
    elseif c.phase == "READY" then
        mode = c.completed and "done" or "idle"
    elseif c.phase == "FAULT" then
        mode = "fault"
    end
    local timing = c.gateTimes and c.arc and (mode == "flight" or mode == "fault") and schedule(c) or ""
    return string.format(
        "%d:%s:%d:%d:%d%s",
        c.flight,
        mode,
        math.floor(c.progress * 10000 + 0.5),
        seconds,
        c.skippedFrom or 0,
        timing
    )
end

-- Milliseconds preserve short turns even on the longest cruise. The first
-- field is elapsed time, the other six are cumulative event times.
local function decode(timing)
    if not timing:match("^:%d+:%d+:%d+:%d+:%d+:%d+:%d+$") then
        return
    end
    local points = {}
    for value in timing:gmatch("%d+") do
        points[#points + 1] = tonumber(value)
    end
    local elapsed, total = points[1], points[7]
    if total <= 0 or elapsed > total then
        return
    end
    points[1] = 0
    for i = 2, 7 do
        if points[i] < points[i - 1] then
            return
        end
    end
    for i = 2, 7 do
        points[i] = points[i] / total
    end
    return elapsed, points, 6 * elapsed / total
end

-- Cache the last good sample. An empty field, a late packet from an earlier
-- trip or a stale READY message must not put a moving craft back at zero.
local function accept(s, packet)
    if not packet or packet == s.packet then
        return
    end
    local id, mode, value, seconds, skip, timing = packet:match("^(%d+):(%a+):(%d+):(%d+):(%d+)(.*)$")
    if not id then
        return
    end
    id, value, seconds, skip = tonumber(id), min(6, tonumber(value) / 10000), tonumber(seconds), tonumber(skip)
    if s.trip and id < s.trip then
        return
    end
    local elapsed, bounds, reached
    if timing ~= "" then
        reached = floor(value) + 1
        elapsed, bounds, value = decode(timing)
        if not bounds then
            return
        end
    end
    if not s.trip or id > s.trip then
        s.elapsed, s.bounds, s.marks, s.reached = nil, nil, nil, nil
        s.trip = id
        s.value = value
        s.target = value
        s.speed = 0
        s.mode = mode
        s.seconds = seconds
        s.skip = skip
    else
        local active = s.mode == "flight" or s.mode == "done" or s.mode == "fault"
        if active and (mode == "count" or mode == "idle") then
            return
        end
        if (s.mode == "done" or s.mode == "fault") and mode ~= s.mode then
            return
        end
        if s.elapsed and mode == "flight" and (not elapsed or elapsed < s.elapsed or reached < s.reached) then
            return
        end
        if mode == "count" and s.mode == "count" then
            seconds = min(s.seconds, seconds)
        elseif active then
            seconds = max(s.seconds, seconds)
        end
        s.target = max(s.target, value)
        s.seconds = seconds
        s.mode = mode
        if skip > 0 then
            s.skip = skip
        end
    end
    if bounds then
        s.elapsed, s.bounds, s.reached = elapsed, bounds, reached
        s.marks = s.marks or { unpack(bounds) }
    end
    s.packet = packet
end

function timeline.update(s, packet, now)
    accept(s, packet)
    local dt = min(0.05, max(0, now - (s.stamp or now)))
    s.stamp = now
    if not s.trip then
        return
    end
    if s.mode == "fault" or dt <= 0 then
        return
    end
    -- Smooth refits in normalized time, independently of cursor speed.
    if s.bounds then
        local blend = 1 - math.exp(-12 * dt)
        for i = 2, 6 do
            s.marks[i] = s.marks[i] + (s.bounds[i] - s.marks[i]) * blend
        end
    end
    -- A critically damped response suppresses the 12.5 Hz telemetry steps.
    -- Bound both speed and frame time when a diversion skips several gates.
    local gap = s.target - s.value
    if gap < 0.0005 then
        s.value, s.speed = s.target, 0
        return
    end
    local omega = 16
    local decay = math.exp(-omega * dt)
    local offset = omega * gap - s.speed
    local step = gap - (gap + offset * dt) * decay
    s.speed = min(2.1, max(0, (s.speed + omega * offset * dt) * decay))
    s.value = s.value + min(gap, 2.1 * dt, max(0, step))
end

function timeline.gate(s)
    if not s.trip or s.mode == "count" or s.mode == "idle" then
        return 0
    end
    -- Timed flights confirm events independently of the continuous cursor.
    if s.reached then
        return s.reached
    end
    local gate = floor(min(s.target, s.value + 0.018))
    if s.skip > 0 and gate >= s.skip and gate < 5 then
        gate = s.skip - 1
    end
    return gate + 1
end

return timeline
