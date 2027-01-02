-- Wire force ratings, in-flight mass (body, eight jets and canopy) and
-- nominal translation envelope with the feet stowed.
local P = { main = 145000, side = 41000, mass = 128 + 8 * 9 + 6, translation = 36500 }
local abs, min, max, clamp = math.abs, math.min, math.max, math.Clamp
local arm = 29 * math.sqrt(2) * 2
function P.bells(z, mx, my)
    -- Opposite corners receive opposite trim. Scale both moments together
    -- near saturation to avoid losing collective or rotating the torque axis.
    local main = clamp(z / 4, -P.main * 0.065, P.main * 0.91)
    local a, b = (mx - my) / arm, (mx + my) / arm
    local trim = max(abs(a), abs(b))
    if trim > P.main - abs(main) then
        local scale = (P.main - abs(main)) / trim
        a, b = a * scale, b * scale
    end
    return (main + a) / P.main,
        (main + b) / P.main,
        (main - a) / P.main,
        (main - b) / P.main,
        max(0, main / P.main)
end

function P.rcs(x, y, mz, turning)
    local budget = turning and 14700 or 8200
    local yaw = clamp(mz / 116, -budget, budget)
    local room = min(P.translation, P.side - abs(yaw))
    local a, b = clamp(x / 2, -room, room), clamp(y / 2, -room, room)
    local total = 2 * abs(yaw)
    -- Each pair consumes |u-v|+|u+v| = 2 max(|u|,|v|). Place yaw on
    -- jets already translating, within the headroom on both pairs.
    local first = yaw
    if total > 0 and abs(a) + abs(b) > 0 then
        local share = total * abs(a) / (abs(a) + abs(b))
        first = clamp(share, max(0, total - P.side + abs(b)), P.side - abs(a)) * (yaw < 0 and -1 or 1)
    end
    local second = 2 * yaw - first
    return (a - first) / P.side, (a + first) / P.side, (b + second) / P.side, (b - second) / P.side
end
return P
