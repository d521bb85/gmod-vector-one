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
for _, fps in ipairs({ 20, 30, 60, 144, 240 }) do
    test(fps)
end
print("Timeline passed at 20, 30, 60, 144 and 240 FPS.")
