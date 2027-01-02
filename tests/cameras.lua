-- Run the real client scheduler against a render target stack and game clock.
local function noop() end
local function run(fps, phase, limit)
    local seat, scene, target, failed, menu
    local owner = {
        w = 1008,
        h = 492,
        screen = { w = 1338 },
        seated = function()
            return seat
        end,
    }
    local now, draws, errorCount, allocations = 0, 0, 0, 0
    local names, projected, positions = {}, {}, {}
    local function xyz(x, y, z)
        return { x, y, z }
    end
    local body = {
        LocalToWorld = function(_, v)
            return xyz(v[1] + 30, v[2], v[3] + 200)
        end,
        LocalToWorldAngles = function(_, a)
            return xyz(a[1], a[2] + 15, a[3])
        end,
        GetNWString = function()
            return phase
        end,
    }
    owner.body = body
    local env = setmetatable({
        CLIENT = true,
        VectorOneView = owner,
        Vector = xyz,
        Angle = xyz,
        Color = noop,
        FrameNumber = function()
            return now
        end,
        RealTime = function()
            return now / fps
        end,
        IsValid = function(v)
            return v == body
        end,
        gui = {
            IsGameUIVisible = function()
                return menu
            end,
        },
        hook = {
            Add = function(name, _, handler)
                assert(name == "RenderScene")
                scene = handler
            end,
        },
        GetRenderTarget = function(name, w, h)
            assert(w == 512 and h == 256)
            allocations = allocations + 1
            return {
                GetName = function()
                    return name
                end,
            }
        end,
        CreateMaterial = function(_, _, kv)
            return kv["$basetexture"]
        end,
        render = {
            PushRenderTarget = function(rt)
                assert(not target)
                target = rt:GetName()
            end,
            PopRenderTarget = function()
                assert(target)
                target = nil
            end,
            Clear = noop,
            RenderView = function(view)
                draws = draws + 1
                if failed then
                    error("simulated render failure")
                end
                names[#names + 1] = owner.feed
                positions[owner.feed] = view
                assert(target == "vone_optic_" .. owner.feed:lower())
                assert(not (view.drawhud or view.drawviewmodel or view.drawmonitors or view.drawviewer))
                assert(view.aspect == 2 and view.w == 512 and view.h == 256)
                scene()
            end,
        },
        surface = {
            DrawRect = noop,
            SetDrawColor = noop,
            SetMaterial = noop,
            SetFont = noop,
            GetTextSize = function()
                return 100
            end,
            DrawTexturedRect = function(x, y, w, h)
                assert(x == 1014 and w == 324 and h == 162 and x + w == owner.screen.w and y + h <= owner.h)
                projected[#projected + 1] = y
            end,
        },
        draw = { SimpleText = noop },
        print = function()
            errorCount = errorCount + 1
        end,
    }, { __index = _G })
    setfenv(assert(loadfile("lua/vectorone/cameras.lua")), env)()
    local display = owner.drawFeeds
    local function tick()
        local before = draws
        now = now + 1
        scene()
        scene()
        assert(draws - before <= 1 and not owner.feed and not target)
    end
    tick()
    seat, menu = body, true
    tick()
    assert(draws == 0 and allocations == 0)
    menu = false
    for _ = 1, fps * 2 do
        tick()
    end
    assert(draws <= math.min(limit, fps) * 2 + 1 and draws >= math.min(limit, fps) * 2 - 2, draws)
    assert(allocations == 3 and #names == draws and errorCount == 0)
    local expected = { "NOSE", "ENGINES", "STARBOARD" }
    for i, name in ipairs(names) do
        assert(name == expected[(i - 1) % 3 + 1])
    end
    assert(positions.NOSE.origin[3] > 308.5 and positions.NOSE.angles[1] == -90)
    assert(positions.ENGINES.origin[3] < 200 and positions.ENGINES.angles[1] > 40)
    assert(positions.STARBOARD.angles[2] == -75)
    display()
    assert(table.concat(projected, ",") == "0,165,330")
    seat = nil
    local total = draws
    for _ = 1, fps do
        tick()
    end
    assert(draws == total)
    seat, failed = body, true
    tick()
    projected = {}
    display()
    assert(#projected == 0 and errorCount == 1)
    failed = false
    for _ = 1, fps do
        tick()
    end
    display()
    assert(#projected == 3 and allocations == 3)
end
for _, fps in ipairs({ 20, 60, 144, 240 }) do
    run(fps, "READY", 36)
    run(fps, "COAST", 90)
end
print("Three camera views, update limits, recursion, seat changes and render recovery passed.")
