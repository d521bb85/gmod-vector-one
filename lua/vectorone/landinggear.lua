-- The landing datum is the height the controller aims for under the body.
-- Each shoe has its own vertical offset and its own normal in body space.
local gear = { radius = 98, limit = 12 }
local abs, max, min = math.abs, math.max, math.min
local sin, cos, rad = math.sin, math.cos, math.rad
local radius = gear.radius + 5
local ring = {}
for i = 0, 15 do
    local a = i * math.pi / 8
    ring[i + 1] = Vector(cos(a), sin(a), 0)
end

-- A symmetric least-squares fit separates a uniform grade from bumps,
-- holes and the lip of a ledge. Reject rough candidates before probing feet.
function gear.survey(p, yaw, sample)
    local gx, gy, mean = 0, 0, 0
    local heights = {}
    local low, high = 0, 0
    for i, d in ipairs(ring) do
        local hit = sample(d * radius)
        if not hit then
            return nil, "UNEVEN GROUND"
        end
        local h = hit.HitPos.z - p.z
        low, high = min(low, h), max(high, h)
        if high - low > 47 then
            return nil, "UNEVEN GROUND"
        end
        heights[i] = h
        mean = mean + h
        gx, gy = gx + d.x * h, gy + d.y * h
    end
    mean, gx, gy = mean / 16, gx / (8 * radius), gy / (8 * radius)
    local grade = math.sqrt(gx * gx + gy * gy)
    local slope = math.deg(math.atan(grade))
    if slope > gear.limit + 0.001 then
        return nil, "SLOPE TOO STEEP"
    end
    local careful = slope > 7
    local tolerance = careful and 1.65 or 2.4
    local function fits(d, h)
        return abs(h - mean - d.x * gx - d.y * gy) <= tolerance
    end
    if abs(mean) > tolerance then
        return nil, "UNEVEN GROUND"
    end
    for i, d in ipairs(ring) do
        if not fits(d * radius, heights[i]) then
            return nil, "UNEVEN GROUND"
        end
        if i % 2 == 1 then
            local q = d * 49
            local hit = sample(q)
            if not hit or not fits(q, hit.HitPos.z - p.z) then
                return nil, "UNEVEN GROUND"
            end
        end
    end

    -- Raise the belly a little on steeper slopes to preserve engine clearance.
    local lift = max(0, grade * radius - 14)
    local stance = { slope = slope, careful = careful, lift = lift, gx = gx, gy = gy }
    local cs, sn = cos(rad(yaw)), sin(rad(yaw))
    local function rotate(x, y)
        return Vector(x * cs - y * sn, x * sn + y * cs, 0)
    end
    for i = 1, 4 do
        local d = ring[4 * i - 1] * gear.radius
        local q = rotate(d.x, d.y)
        local tr = sample(q)
        if not tr then
            return nil, "FOOTING UNSAFE"
        end
        local h = tr.HitPos.z - p.z
        if not fits(q, h) then
            return nil, "UNEVEN GROUND"
        end
        local n = tr.HitNormal
        local deviation = 0
        -- Check the entire square sole in the final heading. A support
        -- point on a stair edge must not pass just because its center hits.
        for j = 1, 4 do
            local side = ring[4 * j - 1] * 8.5
            local corner = rotate(side.x, side.y)
            local hit = sample(q + corner)
            if not hit then
                return nil, "FOOTING UNSAFE"
            end
            local err = hit.HitPos.z - tr.HitPos.z + corner:Dot(n) / n.z
            if abs(err) > (careful and 0.45 or 0.7) then
                return nil, "FOOTING UNSAFE"
            end
            deviation = max(deviation, err)
        end
        local dz = h - lift + deviation
        if dz < -31 or dz > 16 then
            return nil, "GEAR TRAVEL LIMIT"
        end
        stance[i] = { dz = dz, normal = Vector(n.x * cs + n.y * sn, n.y * cs - n.x * sn, n.z) }
    end
    return stance
end

-- Limit vertical closure until heading and lateral errors are small
-- enough for the four planned footprints to match the actual shoes.
function gear.approach(site, height, distance, drift, tilt, yawError)
    local vz = -max(height, 0) * (site.careful and 1.08 or 1.36) - (site.careful and 2.8 or 3.8)
    if distance > 5 or drift > 12 or tilt > 3 or yawError > 2 then
        return max(vz, math.Clamp((22 - height) * 2, -50, 60))
    end
    return vz
end

function gear.rotation(foot)
    local a = Angle(0, 0, 0)
    local n = foot.normal
    if n.z < 0.9999999 then
        a:RotateAroundAxis(Vector(-n.y, n.x, 0):GetNormalized(), math.deg(math.acos(n.z)))
    end
    return a
end

-- Geometric support must be present at every real plate. Ignore the
-- assembly, props and water when measuring separation from the world.
function gear.support(pads)
    local mask, nearest, furthest = 0, math.huge, -math.huge
    for i = 1, 4 do
        local plate = pads[i]
        if IsValid(plate) then
            local foot = plate:LocalToWorld(Vector(0, 0, plate:OBBMins().z))
            local tr = util.TraceLine({
                start = foot + Vector(0, 0, 6),
                endpos = foot - Vector(0, 0, 12),
                mask = MASK_SOLID_BRUSHONLY,
            })
            if tr.HitWorld and not tr.StartSolid and not tr.HitSky and tr.HitNormal.z > 0.94 then
                local gap = foot.z - tr.HitPos.z
                nearest, furthest = min(nearest, gap), max(furthest, gap)
                if gap >= -1.6 and gap <= 0.85 then
                    mask = mask + 2 ^ (i - 1)
                end
            end
        end
    end
    return mask, nearest, furthest
end
return gear
