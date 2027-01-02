-- Geometry in the capsule's final heading, independent of engine tracing.
return function(env, loadIn, vec, close, tick)
    local gear = loadIn(env, "vectorone/landinggear.lua")
    local center = vec(1500, -1200, -6600)
    local function grade(angle, azimuth, yaw, bump)
        local k = math.tan(math.rad(angle))
        local gx, gy = k * math.cos(math.rad(azimuth)), k * math.sin(math.rad(azimuth))
        return gear.survey(center, yaw, function(d)
            local extra = bump and bump(d) or 0
            if extra == "hole" then
                return
            end
            return {
                HitPos = center + d + vec(0, 0, gx * d.x + gy * d.y + extra),
                HitNormal = vec(-gx, -gy, 1):GetNormalized(),
            }
        end)
    end
    local count = 0
    for _, angle in ipairs({ 0, 1.5, 3, 5.5, 6.99, 7.01, 10, 11.99, 12 }) do
        for direction = 0, 345, 15 do
            for _, yaw in ipairs({ -175, -71, 0, 45, 92, 179 }) do
                local site = assert(grade(angle, direction, yaw))
                close(site.slope, angle)
                assert(site.careful == (angle > 7))
                for i = 1, 4 do
                    local d = math.rad(45 + 90 * (i - 1) + yaw - direction)
                    local dz = 98 * math.tan(math.rad(angle)) * math.cos(d)
                    close(site[i].dz + site.lift, dz)
                    close(site[i].normal.z, math.cos(math.rad(angle)))
                    close(site[i].normal.x, -math.sin(math.rad(angle)) * math.cos(math.rad(direction - yaw)))
                    close(site[i].normal.y, -math.sin(math.rad(angle)) * math.sin(math.rad(direction - yaw)))
                end
                count = count + 1
            end
        end
    end
    for _, angle in ipairs({ 12.01, 15, 28, 47 }) do
        assert(not grade(angle, 22, 45))
    end
    assert(not grade(3, 0, 0, function(d)
        if d.x > 0 then
            return 12
        end
    end), "step")
    assert(not grade(3, 0, 0, function(d)
        if d:Length() < 50 then
            return -5
        end
    end), "inner pit")
    local function corner(d)
        return d.x > 74 and d.x < 76 and d.y > 74 and d.y < 76
    end
    assert(not grade(2, 0, 0, function(d)
        if corner(d) then
            return "hole"
        end
    end), "unsupported corner")
    assert(not grade(10, 0, 0, function(d)
        if corner(d) then
            return 0.6
        end
    end), "rough precision landing")
    assert(grade(5, 0, 0, function(d)
        if corner(d) then
            return 0.6
        end
    end))
    local hill = assert(grade(11, 10, 90))
    local normal = assert(grade(5, 20, 90))
    close(gear.approach(hill, 0, 0, 0, 0, 0), -2.8)
    close(gear.approach(normal, 0, 0, 0, 0, 0), -3.8)
    for i = 1, 4 do
        local errors = { 0, 0, 0, 0 }
        errors[i] = 15
        assert(gear.approach(hill, 9, unpack(errors)) > 0)
    end
    local timer = loadIn(env, "vectorone/timeline.lua")
    assert(timer.approachTime({ targetStance = hill }) > timer.approachTime({ targetStance = normal }))
    assert(timer.approachTime({ targetStance = normal }) > timer.approachTime({}))
    local plates = {}
    local cast = env.util.TraceLine
    env.util.TraceLine = function(t)
        return { HitWorld = true, HitNormal = vec(0, 0, 1), HitPos = vec(t.start.x, t.start.y, 0) }
    end
    for i = 1, 4 do
        plates[i] = {
            gap = 0.2,
            OBBMins = function()
                return vec(-6, -6, -1.75)
            end,
            LocalToWorld = function(self, p)
                return p + vec(0, 0, 1.75 + self.gap)
            end,
        }
    end
    for bits = 0, 15 do
        for i = 1, 4 do
            plates[i].gap = math.floor(bits / 2 ^ (i - 1)) % 2 == 1 and 0.2 or 3
        end
        assert(gear.support(plates) == bits, "contact map")
    end
    plates[2].removed = true
    assert(gear.support(plates) == 13)
    -- Drive the real physics callback through cutoff. A compression pulse
    -- delays the report but must not reignite a supported lander.
    local previous = env.VectorOne.ship
    local clock = env.CurTime
    local t, vz = 0, 0
    local zero = vec(0, 0, 0)
    local function noop() end
    env.CurTime = function()
        return t
    end
    env.util.TraceLine = function()
        return { HitWorld = true, HitPos = zero, HitNormal = vec(0, 0, 1) }
    end
    local rig = {
        phase = "SETTLE",
        release = -4,
        lift = -6,
        clock = 0,
        final = true,
        baseMass = 206,
        mainMax = 145000,
        thrust = 0.22,
        touchPower = 0.22,
        touchTime = 6,
        maxTilt = 0,
        maxH = 200,
        flight = 1,
        start = zero,
        goal = zero,
        arc = { brake = 1, top = 1 },
        ph = {
            GetVelocity = function()
                return vec(0, 0, vz)
            end,
        },
        body = {
            GetUp = function()
                return vec(0, 0, 1)
            end,
            GetPos = function()
                return vec(0, 0, 50)
            end,
            GetAngles = function()
                return { y = 0, p = 0, r = 0 }
            end,
            SetNWString = noop,
        },
        seat = {},
        pads = plates,
        jets = {},
        testing = true,
        down = true,
        lastCheck = 9,
        fwd = 0,
        reverse = 0,
        miss = 0,
        maxCross = 0,
    }
    for i = 1, 8 do
        rig.jets[i] = { TriggerInput = noop }
    end
    env.VectorOne.ship = rig
    local function step(time, speed)
        t, vz = time, speed
        tick()
    end
    plates[2].removed = nil
    plates[2].gap = 4
    step(0.5, 0)
    step(1.1, 0)
    assert(rig.phase == "SETTLE" and rig.thrust > 0 and rig.contacts == 13)
    plates[2].gap = 0.2
    step(1.15, -3.5)
    step(1.4, -3.5)
    assert(rig.thrust == 0 and rig.contacts == 15 and not rig.completed)
    step(1.5, 0)
    step(1.55, 3.8)
    assert(rig.thrust == 0 and not rig.stableSince)
    step(1.6, 0)
    step(2.07, 0)
    assert(rig.completed and rig.phase == "READY" and rig.thrust == 0)
    env.VectorOne.ship, env.CurTime, env.util.TraceLine = previous, clock, cast

    print(
        count
            .. " slope, approach heading and stroke combinations, terrain hazards and all 16 contact patterns passed."
    )
end
