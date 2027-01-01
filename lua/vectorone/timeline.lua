-- Flight-scoped progress. Keep the clock, cursor and gate selection on
-- one snapshot so a redraw never combines fields from different trips.
local timeline = {}
local min, max, floor = math.min, math.max, math.floor

function timeline.encode(c, eta)
    local mode, seconds = "flight", floor(c.touchTime or c.airtime or 0)
    if c.phase == "COUNT" then
        mode, seconds = "count", math.ceil(eta)
    elseif c.phase == "READY" then
        mode = c.completed and "done" or "idle"
    elseif c.phase == "FAULT" then
        mode = "fault"
    end
    return string.format(
        "%d:%s:%d:%d:%d",
        c.flight,
        mode,
        math.floor(c.progress * 10000 + 0.5),
        seconds,
        c.skippedFrom or 0
    )
end

-- Cache the last good sample. An empty field, a late packet from an earlier
-- trip or a stale READY message must not put a moving craft back at zero.
local function accept(s, packet)
    if not packet or packet == s.packet then
        return
    end
    local id, mode, value, seconds, skip = packet:match("^(%d+):(%a+):(%d+):(%d+):(%d+)$")
    if not id then
        return
    end
    id, value, seconds, skip = tonumber(id), min(6, tonumber(value) / 10000), tonumber(seconds), tonumber(skip)
    if s.trip and id < s.trip then
        return
    end
    if not s.trip or id > s.trip then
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
    local gate = floor(min(s.target, s.value + 0.018))
    if s.skip > 0 and gate >= s.skip and gate < 5 then
        gate = s.skip - 1
    end
    return gate + 1
end

return timeline
