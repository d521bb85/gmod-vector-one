-- Compare the same force profile that flies the route. Integrate in
-- acceleration units so impulse / g is the equivalent hover time.
local abs, sqrt, min, max = math.abs, math.sqrt, math.min, math.max
local propulsion = include("vectorone/propulsion.lua")
local mainLimit = 4 * propulsion.main / propulsion.mass
local sideLimit = 2 * propulsion.translation / propulsion.mass
local function estimate(r, demand)
    local impulse, trim, peak, side = 0, 0, 0, 0
    local function phase(lo, hi, n)
        local dt = (hi - lo) / n
        for i = 1, n do
            local x, y, z = demand(r, lo + (i - 0.5) * dt)
            -- Project into the available pitch and bank envelope. A
            -- clipped thrust direction leaves work for the side jets.
            local forward = math.Clamp(x, -1.286 * z, 1.482 * z)
            local lateral = math.Clamp(y, -0.38 * z, 0.38 * z)
            local len = sqrt(x * x + y * y + z * z)
            local residual = sqrt((x - forward) ^ 2 + (y - lateral) ^ 2)
            impulse = impulse + len * dt
            trim = trim + residual * dt
            peak = max(peak, len)
            side = max(side, residual)
        end
    end
    if r.powered then
        local stop = r.total - r.across.fall / r.rate - r.tail
        phase(0, r.burn, 12)
        phase(r.burn, stop, min(28, math.ceil((stop - r.burn) / 0.38)))
        phase(stop, r.total, 12)
    else
        phase(0, r.burn + r.cut, 12)
        -- The analytic coast requires no translational thrust.
        phase(r.brake - r.light, r.total, 12)
    end
    r.impulse = impulse
    r.trim = trim
    r.reserve = 1 - max(peak / mainLimit, side / sideLimit)
    return r.reserve >= 0.15
end

local function plan(trajectory, heights, start, goal, preferred, initial, entry, clear)
    local candidates = {}
    local function add(r)
        if not r or r.total > 40 then
            return
        end
        if not estimate(r, trajectory.demand) then
            return
        end
        local load = (r.impulse + 1.5 * r.trim) / r.g
        local margin = max(0, 0.4 - r.reserve)
        r.cost = 0.36 * r.total + 0.64 * load + margin * margin * 12 + abs(r.peak - preferred) * 0.00008
        if r.bend then
            r.cost = r.cost + 0.15 + abs(r.bend) / 3200
        end
        r.order = #candidates + 1
        candidates[r.order] = r
    end
    local distance = (goal - start):Length2D()
    if #heights == 0 then
        return
    end
    local highest = math.max(unpack(heights))
    local steep = start.z - goal.z > max(900, 0.6 * distance)
    local function earlyExit(height, departure, bend)
        add(trajectory.powered(start, goal, height, initial, entry, departure, 0, bend, "early"))
    end
    local function crossing(height, departure, approach, bend)
        local quick = trajectory.powered(start, goal, height, initial, entry, departure, approach, bend)
        add(quick)
        if quick and departure == 0 and approach == 0 and quick.total > quick.up.time + quick.down.time + 0.1 then
            add(trajectory.powered(start, goal, height, initial, entry, departure, approach, bend, "smooth"))
        end
        if quick and quick.across.speed > trajectory.baseSpeed + 1 then
            -- A slower approach can clear an obstacle that a faster ramp hits.
            add(trajectory.powered(start, goal, height, initial, entry, departure, approach, bend, "standard"))
        end
    end
    local prevHeight, prevArc
    for i, height in ipairs(heights) do
        local direct = trajectory.arc(start, goal, height, initial, entry)
        add(direct)
        -- Refine the first feasible rise instead of jumping a full altitude
        -- step when the lower arc narrowly missed a speed or brake limit.
        if direct and not prevArc and prevHeight and height > prevHeight and distance >= 1800 then
            local low, high, best = prevHeight, height
            for _ = 1, 6 do
                local mid = (low + high) * 0.5
                local arc = trajectory.arc(start, goal, mid, initial, entry)
                if arc then
                    high, best = mid, arc
                else
                    low = mid
                end
            end
            add(best)
        end
        prevHeight, prevArc = height, direct
        add(trajectory.arc(start, goal, height, initial, entry, 0.75))
        add(trajectory.arc(start, goal, height, initial, entry, 1.65))
        crossing(height, 0, 0)
        crossing(height, 0.55, 0)
        crossing(height, 0, 0.55)
        crossing(height, 1, 1)
        if steep then
            earlyExit(height, 0)
            earlyExit(height, 0.55)
            -- A small detour near the release point can save a large
            -- vertical climb over a roof fixture or a neighboring tower.
            if i == 1 or i == #heights or height == highest or i % 4 == 0 then
                for _, offset in ipairs({ 120, 320, 860, 1780 }) do
                    if offset > distance * 0.45 then
                        break
                    end
                    earlyExit(height, 0, offset)
                    earlyExit(height, 0, -offset)
                end
            end
        end
        -- Compare both sides at nominal, high and low altitudes. Each bow
        -- stays in the same ranked queue and needs the full clearance test.
        if i == 1 or i == #heights or height == highest then
            for _, offset in ipairs({ 320, 860, 1780, 3200 }) do
                if offset > distance * 0.45 then
                    break
                end
                crossing(height, 0, 0, offset)
                crossing(height, 0, 0, -offset)
            end
        end
    end
    table.sort(candidates, function(a, b)
        if a.cost == b.cost then
            return a.order < b.order
        end
        return a.cost < b.cost
    end)
    for _, r in ipairs(candidates) do
        if clear(r) then
            return r
        end
    end
end
return plan
