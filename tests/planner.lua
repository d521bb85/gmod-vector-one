-- Run real route selection against controlled obstacles in the test world.
return function(env, trajectory, addon, c, vec, close)
    local original = env.util.TraceHull
    local wall, height, endBlock, sweeps, openSide
    env.util.TraceHull = function(t)
        if t.maxs.z == 122 or t.maxs.z == 132 then
            sweeps = sweeps + 1
            if endBlock and t.start == t.endpos and math.abs(t.start.x - 1500) < 10 then
                return { StartSolid = true }
            end
            if wall and t.start.x + t.mins.x <= wall and t.endpos.x + t.maxs.x >= wall then
                if openSide and math.min(t.start.y * openSide, t.endpos.y * openSide) > 160 + t.maxs.y then
                    return { Hit = false }
                end
                if math.min(t.start.z, t.endpos.z) + t.mins.z <= height then
                    return { Hit = true }
                end
            end
        end
        return original(t)
    end
    local function plan(x, barrier, elevation)
        wall, height, sweeps = barrier, elevation, 0
        local ok = addon.plan(c, vec(x, 0, 0))
        return ok and c.arc
    end
    local direct = assert(plan(4200))
    assert(not direct.powered and direct.delay == 0.4)
    local steep = assert(plan(4200, 250, 2300))
    assert(steep.delay > 0.4 and steep.peak > 2300, "failed to climb out of a basin")
    local approach = assert(plan(4200, 3940, 1900))
    assert(approach.peak > 1900, "did not clear the last ridge")
    local far = assert(plan(15500))
    assert(far.powered and far.peak < 4000 - 175 and far.total < 40)
    endBlock = true
    assert(plan(1500) and c.shift >= 35 and c.shift <= 37, "blocked handoff needs a nearby site")
    endBlock = false
    assert(not plan(4200, 1600, 4100) and not c.planned and c.message == "NO CLEAR ARC")
    assert(sweeps < 5000, "too many hull sweeps for a closed corridor")
    local bows = {}
    for _, sign in ipairs({ 1, -1 }) do
        openSide = sign
        local bend = assert(plan(4200, 2100, 4100))
        assert(bend.powered and bend.bend * sign > 0, "failed to go around the obstacle")
        -- Unequal boost and brake limits place midrange away from mid-time.
        local lo, hi = 0, bend.total
        for _ = 1, 20 do
            local t = (lo + hi) * 0.5
            if trajectory.sample(bend, t).x < bend.start.x + bend.d / 2 then
                lo = t
            else
                hi = t
            end
        end
        local mid = trajectory.sample(bend, (lo + hi) / 2)
        close(mid.y, bend.bend, 0.01)
        bows[#bows + 1] = bend
    end
    env.util.TraceHull = original
    print("Basin departure, ridge approach, long crossing, alternate handoff and closed corridor passed.")

    local start = vec(0, 0, 120)
    local goal = vec(32000, 0, 200)
    local rank = env.include("vectorone/planner.lua")
    local best = assert(rank(trajectory, { 3700, 2400, 900 }, start, goal, 2400, 0, 140, function()
        return true
    end))
    assert(best.powered and best.peak == 2400, "planner accepted the first candidate instead of the lowest cost")
    local first
    local nextBest = assert(rank(trajectory, { 3700, 2400, 900 }, start, goal, 2400, 0, 140, function(r)
        if first then
            return true
        end
        first = r.cost
        return false
    end))
    assert(nextBest.cost >= first and nextBest.total < 40)
    -- A long crossing has a constant-speed leg. It must keep the nose
    -- forward and use main thrust to balance both gravity and air load.
    local function cruise(r)
        local at = (r.burn + r.turnAt) * 0.5
        local _, velocity, accel = trajectory.sample(r, at)
        local drag = trajectory.drag(r, velocity)
        local angle = trajectory.attitude(r, at - 0.18)
        close(accel:Length(), 0, 0.001)
        close(velocity:Length2D(), r.speed, 0.01)
        assert(r.speed > 1820 and r.speed <= 1940)
        assert(drag:Dot(velocity) < 0 and drag.z == 0)
        close(r.g * math.tan(angle), -drag:Dot(r.dir), 0.01)
        for i = 0, 8 do
            local lo, hi = math.max(r.burn, r.up.time), math.min(r.turnAt, r.total - r.down.time)
            assert(hi > lo)
            local t = lo + (hi - lo) * i / 8 - 0.18
            local pitch = math.deg(trajectory.attitude(r, t))
            assert(pitch > 40 and pitch < 47, "powered cruise lost its forward pitch")
        end
        local brakeTime = r.total - 0.30 - 0.5 * r.across.fall / r.rate
        assert(trajectory.attitude(r, brakeTime) < -0.15, "missing braking reversal")
        close(trajectory.attitude(r, 0), 0)
        close(trajectory.attitude(r, r.total), 0)
    end
    cruise(best)
    cruise(assert(trajectory.powered(vec(-14345, 14784, -8003), vec(14653, -14725, -8192), -5141, 123, 140, 0, 0)))
    assert(trajectory.drag(direct, vec(1640, 0, 40)).x < 0)
    close(trajectory.drag(best, vec(0, 0, -135)).z, 135 ^ 2 / 18000)
    close(trajectory.drag(best, vec(300, -400, 40)):Length2D(), 500 ^ 2 / 6300)
    assert(trajectory.drag(best, vec(3000, 4000, 0)):Length() <= best.g * 1.3 + 0.001)
    print("Sustained powered pitch, opposing air load and braking transition passed.")
    -- Compare the horizontal schedule across the range envelope at normal
    -- gravity. The faster profile must buy its time without a harder stop.
    local previous, brakeDistance = 0, 0
    for _, distance in ipairs({ 4800, 10000, 14000, 18000, 22000, 26000, 30000, 34000, 38000, 42000 }) do
        local dest = vec(distance, 0, 0)
        local r = assert(trajectory.powered(start, dest, 2400, 0, 140, 0, 0))
        local standard = assert(trajectory.powered(start, dest, 2400, 0, 140, 0, 0, nil, "standard"))
        assert(r.speed > previous and r.speed <= trajectory.topSpeed)
        if distance <= 10000 then
            close(r.total, standard.total)
        else
            assert(r.total < standard.total)
        end
        local stop = r.total - 0.30 - r.across.fall / r.rate
        local pos, vel = trajectory.sample(r, stop)
        local remaining = distance - pos.x
        assert(remaining > brakeDistance and stop > r.burn)
        close(remaining, 0.5 * vel.x * r.across.fall / r.rate, 0.01)
        local last = vel.x
        for j = 1, 50 do
            local t = stop + r.across.fall / r.rate * j / 50
            local p, v, a = trajectory.sample(r, t)
            assert(p.x <= distance + 0.001 and v.x >= -0.001 and v.x <= last + 0.001)
            assert(a.x >= -504.001, "braking demand exceeded the acceleration limit")
            last = v.x
        end
        close(last, 0, 0.01)
        previous, brakeDistance = r.speed, remaining
    end
    close(previous, trajectory.topSpeed)
    local fallback = assert(rank(trajectory, { 2400 }, start, goal, 2400, 0, 140, function(r)
        return r.powered and r.speed <= trajectory.baseSpeed
    end))
    close(fallback.speed, trajectory.baseSpeed, 0.01)
    print("Distance schedule, brake reserve and slower crossing fallback passed.")
    local count = 0
    local function validate(r)
        assert(r.burn < r.turnAt and r.turnAt < r.brake and r.brake < r.total)
        assert(r.top < r.brake and r.speed <= trajectory.topSpeed + 0.01)
        local peak, topSpeed = trajectory.sample(r, r.top)
        close(peak.z, r.peak, 0.01)
        close(topSpeed.z, 0, 0.01)
        local p0, v0 = trajectory.sample(r, 0)
        close((p0 - r.start):Length(), 0)
        close(v0.z, r.entry)
        local p, v = trajectory.sample(r, r.total)
        close((p - r.finish):Length2D(), 0, 0.01)
        close(p.z - r.finish.z, 76, 0.01)
        close(v.z, -135, 0.01)
        close(v:Length2D(), 0, 0.01)
        for i = 1, 63 do
            local t = r.total * i / 64
            local _, velocity, accel = trajectory.sample(r, t)
            local p1, v1 = trajectory.sample(r, t - 0.0001)
            local p2, v2 = trajectory.sample(r, t + 0.0001)
            close(((p2 - p1) * 5000 - velocity):Length(), 0, 0.01)
            close(((v2 - v1) * 5000 - accel):Length(), 0, 0.1)
            assert(math.abs(trajectory.attitude(r, t)) < 1.1)
        end
        count = count + 1
    end
    validate(bows[1])
    validate(bows[2])
    validate(steep)
    validate(approach)
    validate(far)
    validate(best)
    -- Narrow obstruction near lift, then a long roof edge above a deep
    -- landing site. The profile must make progress on at least one axis.
    local roof = vec(0, 0, 584)
    local street = vec(1673, 0, -11144)
    local function clearRoof(r)
        for i = 0, 240 do
            local p = trajectory.sample(r, r.total * i / 240)
            if p.x >= 160 and p.x <= 250 and p.y > -30 and p.z < 2673 then
                return false
            end
            if p.x < 1280 and p.z < 433 then
                return false
            end
        end
        return true
    end
    local drop = assert(rank(trajectory, { 1128, 2836, 2882, 899 }, roof, street, 1471, 0, 140, clearRoof))
    validate(drop)
    assert(drop.early and drop.bend < 0 and drop.delay < 0.3 and drop.total < 15)
    close(drop.brake, drop.total - drop.down.fall)
    local data = env.include("vectorone/flightdata.lua")
    local flight = { arc = drop, start = roof, release = 10 }
    local points = data.path({}, data.chart(flight, trajectory.sample))
    close(data.cursor(flight, 10 + drop.top), data.apex)
    close(data.cursor(flight, 10 + drop.brake), data.brake)
    local lastCursor = -1
    for i = 0, 240 do
        local t = drop.total * i / 240
        local p, v = trajectory.sample(drop, t)
        assert(v:Length() > 100, "unnecessary hover on roof exit")
        local cursor = data.cursor(flight, 10 + t)
        assert(cursor > lastCursor and cursor <= data.last)
        local k = math.min(data.last - 1, math.floor(cursor))
        local x = points[k].x + (cursor - k) * (points[k + 1].x - points[k].x)
        assert(math.abs(x - p.x / drop.d) * 865 < 6, "profile departs from reference")
        lastCursor = cursor
    end
    print("Roof exit, continuous descent and time-based profile passed.")
    for _, distance in ipairs({ 480, 4200, 12800, 32000 }) do
        for _, altitude in ipairs({ -3200, 0, 2150 }) do
            for _, lag in ipairs({ 0, 0.55, 1 }) do
                local finish = vec(distance, 0, altitude)
                local peak = math.max(altitude, 120) + 1450
                validate(assert(trajectory.powered(start, finish, peak, 0, 140, lag, 1 - lag)))
                local r = trajectory.arc(start, finish, peak, 0, 140, lag)
                if r then
                    validate(r)
                end
            end
        end
    end
    print(count .. " ranked, delayed and powered references passed.")
end
