local timeline = dofile("lua/vectorone/timeline.lua")
local function test(fps)
    local s, now = {}, 0
    local prev, gate, elapsed = 0, 0, 0
    local c = { flight = 5, phase = "COUNT", progress = 0, airtime = 0 }
    local function step(packet, dt)
        now = now + dt
        timeline.update(s, packet, now)
        local here = timeline.gate(s)
        assert(s.value >= prev and here >= gate, "cursor or label went backwards")
        assert(s.value - prev <= 2.1 * math.min(0.05, dt) + 0.0005, "cursor jumped")
        if s.mode ~= "count" then
            assert(s.seconds >= elapsed, "clock went backwards")
            elapsed = s.seconds
        end
        prev, gate = s.value, here
    end
    step(timeline.encode(c, 3), 0)
    c.phase = "LIFT"
    for frame = 1, 3 * fps do
        c.airtime = frame / fps
        c.progress = math.floor(c.airtime / 0.08) * 0.08
        step(timeline.encode(c, 0), 1 / fps)
    end
    step("", 0.75)
    step("4:count:0:3:0", 0.01)
    step("5:count:0:3:0", 0.01)
    step("5:idle:0:0:0", 0.01)
    step("5:flight:1000:0:0", 0.01)
    assert(s.mode == "flight" and s.target > 2.9)
    -- Early capture after a diversion. The controller bypassed flip and braking.
    c.phase, c.progress, c.skippedFrom = "CAPTURE", 5.2, 3
    for _ = 1, 2 * fps do
        step(timeline.encode(c, 0), 1 / fps)
        assert(gate ~= 4 and gate ~= 5)
    end
    assert(gate == 6 and s.value > 5.19)
    c.phase, c.progress, c.touchTime = "SETTLE", 6, 9
    for _ = 1, fps do
        step(timeline.encode(c, 0), 1 / fps)
    end
    assert(gate == 7, "touchdown should light before the landing report")
    -- A rebound can require capture again without erasing touchdown.

    step("5:flight:54100:10:3", 1 / fps)
    step("5:done:60000:12:3", 1 / fps)
    for _ = 1, 2 * fps do
        step("5:idle:0:0:0", 1 / fps)
    end
    assert(s.value == 6 and gate == 7)
    timeline.update(s, "6:count:0:3:0", now + 0.1)
    assert(s.value == 0 and timeline.gate(s) == 0)
    timeline.update(s, "6:flight:20000:4:0", now + 0.2)
    local abort = {}
    timeline.update(abort, "7:flight:9900:3:0", 0)
    local events, last = "1", 1
    for frame = 1, 4 * fps do
        timeline.update(abort, "7:flight:58000:5:1", frame / fps)
        local current = timeline.gate(abort)
        if current ~= last then
            events = events .. current
            last = current
        end
    end
    assert(events == "16", "aborted liftoff must skip intermediate events")
    local frozen = s.value
    timeline.update(s, "6:fault:20000:4:0", now + 0.3)
    timeline.update(s, "6:flight:30000:5:0", now + 0.4)
    assert(s.mode == "fault" and s.value == frozen)
end

local function near(a, b)
    assert(math.abs(a - b) < 0.0001, string.format("expected %.5f, got %.5f", b, a))
end

local function timed(fps)
    local c = {
        flight = 8,
        arc = { liftTime = 1.18, burn = 5.973, turnAt = 20.88, brake = 21.53, total = 27.602 },
    }
    local s, now = {}, 0
    local function sample(phase, t, score)
        c.phase, c.airtime, c.progress = phase, t, score
        timeline.mark(c, phase)
        local packet = timeline.encode(c, 3)
        now = now + 1 / fps
        timeline.update(s, packet, now)
        return packet
    end
    local function advance()
        for _ = 1, 2 * fps do
            now = now + 1 / fps
            timeline.update(s, s.packet, now)
        end
    end
    sample("COUNT", 0, 0)
    assert(not s.marks and timeline.gate(s) == 0)
    sample("LIFT", 0, 0)
    local planned = 1.18 + c.arc.total + timeline.approach
    near(s.marks[2], 1.18 / planned)
    near(s.marks[4] - s.marks[3], 14.907 / planned)
    near(s.marks[5] - s.marks[4], 0.65 / planned)
    -- Refit on delayed release, then consume actual tick times once per gate.
    sample("LIFT", 1.3, 0.99)
    c.arc.burn = 5.9
    sample("BOOST", 1.4, 1)
    sample("PITCH", 1.7, 1.1)
    advance()
    local total = 1.4 + c.arc.total + timeline.approach
    near(s.marks[2], 1.4 / total)
    near(s.marks[3], 7.3 / total)
    local stale = sample("COAST", 7.31, 2)
    sample("COAST", total / 2, 2.52)
    advance()
    near(s.value, 3)
    near(s.marks[3], 7.31 / total)
    assert(timeline.gate(s) == 3)
    local packet = s.packet
    for _, bad in ipairs({ stale, packet .. ":", "8:flight:39000:16:0:1:2:3:4:5:4:8", "8:flight:30000:17:0" }) do
        timeline.update(s, bad, now)
        assert(s.packet == packet)
    end
    sample("FLIP", 22.29, 3)
    sample("BRAKE", 22.94, 4)
    sample("CAPTURE", 29.01, 5)
    sample("LAND", 30.72, 5.9)
    near(s.bounds[6], 29.01 / (29.01 + timeline.approach))
    sample("LAND", 31.4, 5.9)
    assert(timeline.gate(s) == 6 and s.target < 6)
    sample("SETTLE", 31.51, 6)
    advance()
    for i, t in ipairs({ 0, 1.4, 7.31, 22.29, 22.94, 29.01, 31.51 }) do
        near(s.marks[i], t / 31.51)
    end
    near(s.value, 6)
    sample("CAPTURE", 31.8, 6)
    sample("SETTLE", 32.5, 6)
    assert(s.elapsed == 31510 and timeline.gate(s) == 7)
    -- Early return collapses the skipped intervals and keeps the cursor bounded.
    c.flight = 9
    sample("COUNT", 0, 0)
    assert(s.value == 0 and not s.marks)
    sample("LIFT", 0, 0)
    c.skippedFrom = 1
    sample("CAPTURE", 2.4, 5)
    assert(timeline.gate(s) == 6 and s.value <= 2.1 / fps + 0.000001)
    advance()
    for i = 2, 5 do
        near(s.marks[i], s.marks[6])
    end
    local frozen = s.value
    sample("FAULT", 2.9, 5.2)
    advance()
    assert(s.value == frozen)
end

for _, fps in ipairs({ 20, 30, 60, 144, 240 }) do
    test(fps)
    timed(fps)
end
print("Timed and legacy flight timelines passed at 20, 30, 60, 144 and 240 FPS.")
