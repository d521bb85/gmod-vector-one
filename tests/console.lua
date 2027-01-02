-- Exercise the production mount and the curved window with a level capsule.
return function(env, loadIn, vec, V, close)
    local function noop() end
    local mock = setmetatable({
        VectorOneView = {},
        hook = { Add = noop },
        Material = noop,
        CreateMaterial = noop,
        LerpVector = function(t, a, b)
            return a + (b - a) * t
        end,
        math = setmetatable({
            Approach = function(x, y, d)
                return x + env.math.Clamp(y - x, -d, d)
            end,
        }, { __index = math }),
    }, { __index = env })
    local function axes(f, r, u)
        return {
            Forward = function()
                return f
            end,
            Right = function()
                return r
            end,
            Up = function()
                return u
            end,
        }
    end
    function mock.Angle(p)
        local a = math.rad(p)
        return axes(vec(math.cos(a), 0, -math.sin(a)), vec(0, -1, 0), vec(math.sin(a), 0, math.cos(a)))
    end
    local original = V.AngleEx
    function V:AngleEx(u)
        return axes(self, vec(u.z, 0, -u.x) * self.y, u)
    end
    loadIn(mock, "vectorone/structure.lua")
    V.AngleEx = original
    local C = mock.VectorOneView
    local screen, f, down = C.screen, C.look:Forward(), -C.look:Up()
    local function rim(sign)
        local lo, hi = 0, 1
        for _ = 1, 20 do
            local t = (lo + hi) / 2
            if C.throughGlass(f + down * (sign * t)) then
                lo = t
            else
                hi = t
            end
        end
        return sign * lo
    end
    local top, sill = rim(-1), rim(1)
    local phase = "READY"
    local body = {
        GetNWString = function()
            return phase
        end,
    }
    local function pose(occupied, dt)
        screen.pose(body, occupied, dt)
        close(screen.center.y, 0)
        close(screen.origin.y, screen.w * C.units / 2)
        close((screen.elbow - vec(34, 0, 17.4)):Length(), 16.8)
        close((screen.wrist - screen.elbow):Length(), 16.8)
        assert(screen.elbow.x < 58.6 - (screen.elbow.z - 7.6) * 0.463 - 3, "elbow hits cabin wall")
        local p = screen.center - C.eye
        local d, v = p:Dot(f), p:Dot(down)
        local half = screen.h * C.units / 2 + screen.rim
        local edge = (v - half) / d
        return (sill - edge) / (sill - top), d, (v + half) / d
    end
    pose(false, 1)
    for _ = 1, 100 do
        pose(true, 0.01)
    end
    local near, depth, bottom = pose(true, 0)
    assert(near > 0.31 and near < 0.36 and bottom < 0.64, "planning height")
    phase = "COUNT"
    close(pose(true, 1), near)
    phase = "LIFT"
    local last = near
    for _ = 1, 80 do
        local coverage, _, edge = pose(true, 0.01)
        assert(coverage <= last + 1e-6 and edge < 0.64, "travel clipped or reversed")
        last = coverage
    end
    for _, state in ipairs({ "COAST", "BRAKE", "LAND", "SETTLE" }) do
        phase = state
        local flying, distance = pose(true, 1)
        assert(flying < near - 0.1 and distance > depth)
        close(flying, last)
    end
    phase = "READY"
    close(pose(true, 1), near)
    for _ = 1, 100 do
        pose(false, 0.01)
    end
    print(
        string.format(
            "Centered console covers %.1f%% of window height at rest and %.1f%% in flight.",
            near * 100,
            last * 100
        )
    )
end
