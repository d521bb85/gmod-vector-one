-- Compare reference paths before issuing expensive Source hull sweeps.
-- The score is in seconds. Favor short trips, reserve thrust, and avoid
-- spending altitude on a high arc when a lower crossing is competitive.
local function plan(trajectory, heights, start, goal, preferred, initial, entry, clear)
    local candidates = {}
    local function add(r)
        if not r or r.total > 40 then
            return
        end
        local penalty = math.abs(r.peak - preferred) * 0.0015
        if r.peak > preferred then
            penalty = (r.peak - preferred) * 0.00032
        end
        r.cost = r.total + penalty + (r.powered and 0.8 + r.total * 0.075 or 0)
        if r.bend then
            r.cost = r.cost + 0.6 + math.abs(r.bend) / 1100
        end
        r.order = #candidates + 1
        candidates[r.order] = r
    end
    local distance = (goal - start):Length2D()
    if #heights == 0 then
        return
    end
    local highest = math.max(unpack(heights))
    local function crossing(height, departure, approach, bend)
        local quick = trajectory.powered(start, goal, height, initial, entry, departure, approach, bend)
        add(quick)
        if quick and quick.across.speed > trajectory.baseSpeed + 1 then
            -- A slower approach can clear an obstacle that a faster ramp hits.
            add(trajectory.powered(start, goal, height, initial, entry, departure, approach, bend, true))
        end
    end
    local prevHeight, prevArc
    for i, height in ipairs(heights) do
        local direct = trajectory.arc(start, goal, height, initial, entry)
        add(direct)
        -- Refine the first feasible rise instead of jumping a full altitude
        -- step when the lower arc narrowly missed a speed or brake limit.
        if direct and not prevArc and prevHeight and height > prevHeight and distance >= 10000 then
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
