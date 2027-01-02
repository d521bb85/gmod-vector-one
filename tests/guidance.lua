return function(env, traj, vec, close)
    local propulsion = env.include("vectorone/propulsion.lua")
    local abs, max, min = math.abs, math.max, math.min
    -- Reconstruct total force and torque independently from the nozzle positions.
    local function bounded(a, b, c, d)
        assert(max(abs(a), abs(b), abs(c), abs(d)) <= 1 + 1e-10)
    end
    local samples, savings = 0, 0
    for _, turn in ipairs({ true, false }) do
        for ix = -5, 5 do
            for iy = -5, 5 do
                for it = -5, 5 do
                    local x, y, mz = ix * 18000, iy * 18000, it * 420000
                    local a, b, c, d = propulsion.rcs(x, y, mz, turn)
                    bounded(a, b, c, d)
                    local rating = propulsion.side
                    local limit = turn and 14700 or 8200
                    local yaw = env.math.Clamp(mz / 116, -limit, limit)
                    local room = min(propulsion.translation, rating - abs(yaw))
                    local ux = env.math.Clamp(x / 2, -room, room)
                    local uy = env.math.Clamp(y / 2, -room, room)
                    close((a + b) * rating, 2 * ux)
                    close((c + d) * rating, 2 * uy)
                    close((-a + b + c - d) * 29 * rating, 116 * yaw)
                    local even = 2 * (max(abs(ux), abs(yaw)) + max(abs(uy), abs(yaw)))
                    local cost = (abs(a) + abs(b) + abs(c) + abs(d)) * rating
                    assert(cost <= even + 1e-6)
                    if cost < even - 1 then
                        savings = savings + 1
                    end
                    samples = samples + 1
                end
            end
        end
    end
    assert(savings > 0)
    for i = -6, 6 do
        for j = -6, 6 do
            for k = -2, 10 do
                local mx, my = i * 1e6, j * 1e6
                local z = k * 0.4 * propulsion.main
                local a, b, c, d, power = propulsion.bells(z, mx, my)
                bounded(a, b, c, d)
                local mean = env.math.Clamp(z / (4 * propulsion.main), -0.065, 0.91)
                close((a + b + c + d) / 4, mean)
                close(power, max(0, mean))
                local arm = 29 / math.sqrt(2) * propulsion.main
                local roll, pitch = (a + b - c - d) * arm, (-a + b + c - d) * arm
                close((roll * my - pitch * mx) / 1e12, 0)
                assert(roll * mx + pitch * my >= -1e-5)
                if max(abs(a), abs(b), abs(c), abs(d)) < 0.99999 then
                    close(roll, mx)
                    close(pitch, my)
                end
                samples = samples + 1
            end
        end
    end
    print(
        string.format(
            "%d force and moment checks passed. %d RCS cases saved impulse over an equal split.",
            samples,
            savings
        )
    )

    local old = env.physenv.GetGravity
    local plan = env.include("vectorone/planner.lua")
    local count, arcs, smooth = 0, 0, 0
    for _, gravity in ipairs({ 300, 450, 600, 750, 900 }) do
        env.physenv.GetGravity = function()
            return vec(0, 0, -gravity)
        end
        for _, d in ipairs({ 180, 550, 1400, 3200, 6150, 8400, 12300, 17400, 24600, 32000, 42000 }) do
            for _, elevation in ipairs({ -1500, 0, 1900 }) do
                local start = vec(-0.3 * d, -0.4 * d, 120)
                local goal = vec(0.3 * d, 0.4 * d, elevation)
                local peak = max(120, elevation) + env.math.Clamp(427 + 0.29 * d, 522, 2940)
                local heights = { peak, peak + 1400, peak + 3200, max(120, elevation) + 400 }
                local r = assert(
                    plan(traj, heights, start, goal, peak, 72, 140, function()
                        return true
                    end),
                    string.format("missing route %d %d %d", gravity, d, elevation)
                )
                assert(r.cost > 0 and r.reserve >= 0.15 and r.impulse > 0)
                assert(r.burn < r.turnAt and r.turnAt < r.brake and r.brake < r.total)
                local last, sink = traj.sample(r, r.total)
                close((last - goal):Length2D(), 0, 1e-4)
                close(last.z - goal.z, 76)
                close(sink.z, -135)
                close(sink:Length2D(), 0)
                if r.smooth then
                    smooth = smooth + 1
                end
                if not r.powered then
                    arcs = arcs + 1
                    local off, light = r.burn + r.cut, r.brake - r.light
                    for _, join in ipairs({ off, light, r.top }) do
                        local p0, v0, a0 = traj.sample(r, join - 1e-7)
                        local p1, v1, a1 = traj.sample(r, join + 1e-7)
                        assert(
                            (p0 - p1):Length() < 0.002
                                and (v0 - v1):Length() < 0.002
                                and (a0 - a1):Length() < 0.002
                        )
                    end
                    local energy, speed = math.huge, math.huge
                    for i = 0, 32 do
                        local t = off + (light - off) * i / 32
                        local p, v, a = traj.sample(r, t)
                        local drag = traj.drag(r, v)
                        close((a - drag + vec(0, 0, gravity)):Length(), 0)
                        local nextEnergy = gravity * p.z + 0.5 * v:LengthSqr()
                        assert(nextEnergy < energy and v:Length2D() < speed)
                        energy, speed = nextEnergy, v:Length2D()
                    end
                end
                -- Compare the cheap planner estimate with dense sampling in
                -- world coordinates, independent of the planner's track axes.
                local impulse = 0
                for i = 1, 240 do
                    local t = (i - 0.5) * r.total / 240
                    local _, v, a = traj.sample(r, t)
                    local drag = traj.drag(r, v)
                    assert(drag:Dot(v) <= 0)
                    local need = a + vec(0, 0, gravity) - drag
                    local x, y, z = traj.demand(r, t)
                    close(need:Dot(r.dir), x)
                    close(need.z, z)
                    close(need:Length(), math.sqrt(x * x + y * y + z * z))
                    impulse = impulse + need:Length() * r.total / 240
                end
                assert(abs(r.impulse / impulse - 1) < 0.02, "impulse estimate drifted")
                count = count + 1
            end
        end
    end
    env.physenv.GetGravity = old
    assert(arcs > 0 and smooth > 0)
    print(
        string.format(
            "%d routes passed impulse and endpoint checks, including %d passive coasts and %d stretched crossings.",
            count,
            arcs,
            smooth
        )
    )
end
