-- Shared survey geometry. A BSP may contain a separate miniature skybox
-- above the playable space. Find the local ceiling from inside the room.
local terrain = {}
local limit = 16383
local min, max, clamp = math.min, math.max, math.Clamp
local cached
local minimumRise, cabinMargin = 201, 190

function terrain.minimumHeadroom(lift)
    return lift + minimumRise + cabinMargin
end

function terrain.bounds()
    if cached then
        return cached
    end
    local low, high = game.GetWorld():GetModelBounds()
    local function axis(a, b)
        if a and b and b - a > 128 and a < limit and b > -limit then
            return max(-limit, a - 64), min(limit, b + 64)
        end
        return -limit, limit
    end
    local x0, x1 = axis(low and low.x, high and high.x)
    local y0, y1 = axis(low and low.y, high and high.y)
    local z0, z1 = axis(low and low.z, high and high.z)
    local box = { low = Vector(x0, y0, z0), high = Vector(x1, y1, z1) }
    box.span = max(y1 - y0, (x1 - x0) * 408 / 1008, 360)
    if low and high and high.z - low.z > 128 then
        cached = box
    end
    return box
end

function terrain.contains(x, y)
    local box = terrain.bounds()
    return x >= box.low.x and x <= box.high.x and y >= box.low.y and y <= box.high.y
end

function terrain.ceiling(p)
    local top = terrain.bounds().high.z
    local t = util.TraceLine({ start = p, endpos = Vector(p.x, p.y, top), mask = MASK_SOLID_BRUSHONLY })
    if t.StartSolid then
        return p.z
    end
    return t.Hit and t.HitPos.z or top
end

function terrain.survey(p)
    local box = terrain.bounds()
    local top = terrain.ceiling(p) - 8
    local scale = min(box.span, clamp((top - p.z) * 0.78, 3200, 9600))
    return { origin = p, top = top, span = scale, box = box }
end

-- First try the launch area's air layer. Where the sky steps down,
-- find the local ceiling from a lower point and repeat below it.
function terrain.column(s, x, y, mask, filter)
    local bottom = Vector(x, y, s.box.low.z)
    local function cast(z)
        return util.TraceLine({ start = Vector(x, y, z), endpos = bottom, mask = mask, filter = filter })
    end
    local t = cast(s.top)
    if t.HitSky or t.StartSolid then
        local seed = Vector(x, y, s.origin.z)
        local lower = terrain.ceiling(seed) - 8
        if lower > seed.z and lower < s.top - 1 then
            return cast(lower), lower
        end
    end
    return t, s.top
end

-- On the first view only, fit a coarse sample of usable terrain to the wide
-- display. Preserve the full zoom range and keep the vehicle inside the crop.
function terrain.frame(s, aspect, mask)
    local p = s.origin
    local x0, x1, y0, y1 = p.x, p.x, p.y, p.y
    local step = s.span / 16
    for j = -8, 8 do
        for i = -math.floor(8 * aspect), math.floor(8 * aspect) do
            local x, y = p.x + i * step, p.y + j * step
            if terrain.contains(x, y) then
                local tr = terrain.column(s, x, y, mask)
                if tr.HitWorld and not tr.HitSky and not tr.StartSolid then
                    x0, x1 = min(x0, x), max(x1, x)
                    y0, y1 = min(y0, y), max(y1, y)
                end
            end
        end
    end
    local height, width = y1 - y0, x1 - x0
    if max(height, width / aspect) < 2 * step then
        return p.x, p.y, s.span
    end
    -- A tall play area can leave most of the wide screen blank. Frame
    -- the local terrain across the width, keeping the ship clear of edges.
    local span = min(s.box.span, max(4 * step, (width + 2 * step) / aspect, 360))
    local y = (y0 + y1) * 0.5
    if height > span then
        y = clamp(p.y, y0 + span * 0.42, y1 - span * 0.42)
    end
    return (x0 + x1) * 0.5, y, span
end

-- Try the usual arc first, then higher options for obstructions. If a
-- low roof rules those out, look for a shallower physically feasible arc.
function terrain.peaks(startZ, goalZ, preferred, top)
    local floor = max(startZ + minimumRise, goalZ + 241)
    local ceiling = top - cabinMargin
    local values = {}
    if floor > ceiling then
        return values
    end
    local initial = clamp(preferred, floor, ceiling)
    values[1] = initial
    local dz = max(195, (ceiling - initial) / 15)
    for i = 1, 15 do
        local nextZ = min(initial + dz * i, ceiling)
        if nextZ > values[#values] + 1 then
            values[#values + 1] = nextZ
        end
        if nextZ >= ceiling then
            break
        end
    end
    for i = 1, 6 do
        local nextZ = max(initial - i * max(90, (initial - floor) / 6), floor)
        if nextZ < initial - 1 then
            values[#values + 1] = nextZ
        end
        if nextZ <= floor then
            break
        end
    end
    return values
end

return terrain
