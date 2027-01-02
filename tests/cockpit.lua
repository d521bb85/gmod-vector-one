-- Run the real 3D2D panel and input hooks against a deterministic camera.
-- This catches unregistered type sizes, stale buttons and missing state branches.
return function(env, callbacks, loadIn, vec, V)
    local function noop() end
    local function forward()
        return vec(1, 0, 0)
    end
    local function right()
        return vec(0, 1, 0)
    end
    local function up()
        return vec(0, 0, 1)
    end
    local axes = { p = 0, y = 0, r = 0, Forward = forward, Right = right, Up = up }
    function V.AngleEx()
        return axes
    end
    function V:ToScreen()
        return { x = self.x, y = self.y, visible = true }
    end
    function V.__unm(v)
        return vec(-v.x, -v.y, -v.z)
    end
    local function passthrough(_, value)
        return value
    end
    local zero = vec(0, 0, 0)
    local start = vec(0, 0, -50)
    local goal = vec(1000, 250, 0)
    local coords = {
        v1_trip = 4,
        v1_count = 3,
        v1_jets = 8,
        v1_phase = "READY",
        v1_goal = goal,
        v1_wanted = goal,
        v1_start = start,
        v1_peak = 930,
        v1_timeline = "4:idle:0:0:0",
        v1_chart = string.rep("130560", 33),
    }
    local function field(_, name, fallback)
        return coords[name] or fallback
    end
    local body = {
        LocalToWorld = passthrough,
        WorldToLocal = passthrough,
        LocalToWorldAngles = passthrough,
        GetNWInt = field,
        GetNWFloat = function(_, k)
            return coords[k] or 0
        end,
        GetNWString = field,
        GetNWBool = field,
        GetNWVector = field,
        GetNWEntity = field,
        GetUp = up,
        GetPos = function()
            return zero
        end,
        GetVelocity = function()
            return zero
        end,
        GetAngles = function()
            return axes
        end,
    }
    local panel = { center = vec(669, 246, 0), origin = zero, plane = axes, w = 1338, h = 492, rim = 0.413 }
    local C = {
        seated = function()
            return body
        end,
        body = body,
        look = { Forward = up, Right = right, Up = forward },
        screen = panel,
        w = 1008,
        h = 492,
        units = 1,
        eye = vec(0, 0, -22),
    }
    C.throughGlass = function(ray)
        return math.abs(ray.x) < ray.z * 0.5 and math.abs(ray.y) < ray.z * 0.5
    end
    env.ScrW = function()
        return 1600
    end
    env.ScrH = function()
        return 900
    end
    env.VectorOneView = C
    env.CLIENT = true
    env.Color = function(r, g, b, a)
        return { r = r, g = g, b = b, a = a or 255 }
    end
    env.Angle = function()
        return axes
    end
    env.math.Round = function(x)
        return math.floor(x + 0.5)
    end
    env.Lerp = function(t, a, b)
        return a + (b - a) * t
    end
    env.RealFrameTime = function()
        return 0.016
    end
    env.GetRenderTarget = function()
        return {
            GetName = function()
                return "map"
            end,
        }
    end
    env.CreateMaterial = noop
    env.vgui = { CursorVisible = noop }
    local mx, my, held = 0, 0, false
    local wheel, focused, menu, alt = 0, true, false, false
    env.system = {
        HasFocus = function()
            return focused
        end,
    }
    env.ANALOG_MOUSE_WHEEL = 3
    env.MOUSE_WHEEL_UP, env.MOUSE_WHEEL_DOWN = 112, 113
    env.MOUSE_LEFT = 1
    env.MOUSE_RIGHT = 2
    env.input = {
        GetAnalogValue = function(axis)
            assert(axis == env.ANALOG_MOUSE_WHEEL)
            return wheel
        end,
        IsKeyDown = function()
            return alt
        end,
        IsMouseDown = function(button)
            return button == held
        end,
    }
    env.gui = {
        MousePos = function()
            return mx, my
        end,
        IsGameUIVisible = function()
            return menu
        end,
        IsConsoleVisible = noop,
        EnableScreenClicker = noop,
    }
    local fonts, labels, left, heights = {}, {}, {}, {}
    local function text(s, font, x, y)
        assert(font and fonts[font], "missing font for " .. s)
        assert(x == x and y == y, "non-finite display coordinate")
        labels[s] = true
        left[s], heights[s] = x, y
        return #s * 11, 25
    end
    env.draw = { SimpleText = text, SimpleTextOutlined = text, NoTexture = noop }
    env.surface = setmetatable({
        CreateFont = function(id)
            fonts[id] = true
        end,
        GetTextSize = function(s)
            return #s * 11, 25
        end,
    }, {
        __index = function()
            return noop
        end,
    })
    env.cam = { Start3D2D = noop, End3D2D = noop, Start2D = noop, End2D = noop }
    local now = 0
    env.SysTime = function()
        return now
    end
    env.render = setmetatable({}, {
        __index = function()
            return noop
        end,
    })
    env.EyePos = function()
        return zero
    end
    local sent = {}
    local function write(x)
        sent[#sent + 1] = x
    end
    env.net = { Start = write, WriteUInt = write, WriteInt = write, SendToServer = noop }
    local register, pilotCamera = env.hook.Add
    env.hook.Add = function(event, id, callback)
        if event == "CalcView" and id == "VOne.Seat" then
            pilotCamera = callback
        end
        register(event, id, callback)
    end
    loadIn(env, "vectorone/cockpit.lua")
    env.hook.Add = register
    do
        -- The combined console fits with a margin for the bezel throughout travel.
        local oldW = env.ScrW
        for _, aspect in ipairs({ 4 / 3, 16 / 10, 16 / 9, 21 / 9, 32 / 9 }) do
            env.ScrW = function()
                return env.ScrH() * aspect
            end
            local fov = pilotCamera().fov
            local vertical = 0.75 * math.tan(math.rad(fov / 2))
            assert(vertical * aspect > 0.69 and vertical > 0.64, "clipped cabin display")
            assert(aspect ~= 16 / 9 or fov == 84, "changed default pilot view")
        end
        env.ScrW = oldW
    end
    print("Cockpit framing from 4:3 through 32:9 passed.")
    do
        local samples = 0
        local survey = callbacks["VOne.Survey"]
        env.surface.DrawRect = function(x, y, w, h)
            assert(x >= 0 and y >= 0 and x + w <= 1008 and y + h <= 408)
            samples = samples + 1
        end
        for _ = 1, 30 do
            survey()
        end
        assert(samples == 63 * 26 + 64 * 64 + 252 * 102, "incomplete terrain survey")
        coords.v1_phase = "COUNT"
        survey()
        coords.v1_phase = "READY"
        survey()
        assert(samples == 63 * 26 + 64 * 64 + 252 * 102, "countdown cancellation dropped the chart")
        env.surface.DrawRect = noop
    end
    local input = callbacks["VOne.Input"]
    local function frame()
        labels = {}
        callbacks["VOne.Panels"](false, false)
        assert(not C.lastError, tostring(C.lastError))
        assert(not (labels.TERRAIN or labels.SATELLITE or labels.HUD or labels["AUTOMATIC FLIGHT"]))
    end
    local function click(x, y, button)
        sent = {}
        mx, my, held = x, y, false
        input()
        frame()
        held = button or 1
        input()
        held = false
        input()
        return sent[1]
    end
    assert(click(989, 54) == "VOne.Pick" and sent[2] > 0 and sent[3] > 0)
    assert(click(850, 451) == nil and not labels.LAUNCH)
    coords.v1_msg = "NO CLEAR ARC"
    frame()
    assert(labels["NO CLEAR ARC"])
    coords.v1_planned = true
    coords.v1_chosen = true
    assert(click(850, 451) == "VOne.Go" and labels.LAUNCH)
    assert(labels.NOSE and labels.ENGINES and labels.STARBOARD)
    for _, y in ipairs({ 80, 246, 449 }) do
        assert(not click(1150, y) and not click(1010, y), "camera column accepted a navigation click")
    end
    assert(not click(228, 447))
    assert(click(504, 204) == "VOne.Pick" and sent[2] == goal.x and sent[3] == goal.y)
    assert(not click(45, 456) and not click(144, 455))
    do
        local function mouse(x, y, button, scroll)
            mx, my, held = x, y, button or false
            wheel = wheel + (scroll or 0)
            input()
            frame()
        end
        local function pick(x, y)
            assert(click(x, y) == "VOne.Pick" and #sent == 3)
            return sent[2], sent[3]
        end
        local function expect(x, y, u, v)
            local a, b = pick(x, y)
            assert(math.abs(a - u) <= 1 and math.abs(b - v) <= 1, "map anchor drifted")
        end
        local survey, bind = callbacks["VOne.Survey"], callbacks["VOne.MapWheel"]
        local function refresh()
            local samples = 0
            env.surface.DrawRect = function()
                samples = samples + 1
            end
            for _ = 1, 20 do
                survey()
            end
            env.surface.DrawRect = noop
            return samples
        end
        local detail = 63 * 26 + 252 * 102
        now = now + 0.1
        assert(refresh() == detail)
        sent = {}
        mouse(504, 204, 1)
        assert(#sent == 0)
        mouse(506, 205)
        assert(sent[1] == "VOne.Pick" and sent[2] == goal.x and sent[3] == goal.y)
        local u, v = pick(430, 156)
        local rect
        env.surface.DrawTexturedRectUV = function(x, y, w, h, l, t, r, b)
            assert(l >= 0 and t >= 0 and r <= 1 and b <= 1 and l < r and t < b)
            rect = { x, y, w, h }
        end
        sent = {}
        mouse(430, 156, 1)
        mouse(530, 196, 1)
        for i, size in ipairs({ 100, 40, 908, 368 }) do
            assert(math.abs(rect[i] - size) < 0.01, "terrain did not follow drag")
        end
        assert(refresh() == 0, "redrew the terrain during pan")
        mouse(610, 260)
        assert(#sent == 0)
        expect(610, 260, u, v)
        now = now + 0.1
        assert(refresh() == detail and refresh() == 0)
        env.surface.DrawTexturedRectUV = noop

        -- Even the final movement on button-up counts. Never hand a map
        -- gesture to the launch button or turn a return drag into a click.
        sent = {}
        mouse(610, 260, 1)
        mouse(430, 156, 1)
        mouse(610, 260)
        mouse(610, 260, 1)
        mouse(850, 451)
        mouse(200, 80, 1)
        mouse(-50, -20)
        assert(#sent == 0)
        assert(labels.NOSE and labels.ENGINES and labels.STARBOARD)
        for _, y in ipairs({ 80, 246, 449 }) do
            assert(not click(1150, y) and not click(1010, y), "camera column accepted a navigation click")
        end
        assert(not click(228, 447))
        expect(504, 204, goal.x, goal.y)

        u, v = pick(613, 161)
        local before = pick(690, 161)
        sent = {}
        mouse(613, 161)
        assert(bind(nil, "invprev", true, env.MOUSE_WHEEL_UP))
        assert(not bind(nil, "invprev", true, 1))
        mouse(613, 161, false, 2)
        assert(#sent == 0)
        expect(613, 161, u, v)
        local after = pick(690, 161)
        assert(after > u and after < before)
        mouse(850, 451, false, 3)
        assert(not bind(nil, "invnext", true, env.MOUSE_WHEEL_DOWN))
        assert(pick(690, 161) == after, "zoom outside terrain or repeated stale wheel input")
        mouse(613, 161, false, -2)
        assert(pick(690, 161) == before)
        assert(not click(613, 161, 2))
        expect(504, 204, u, v)
        sent = {}
        mouse(504, 204, 1)
        mouse(524, 222, 1, 1)
        mouse(524, 222)
        assert(#sent == 0)
        expect(524, 222, u, v)

        -- Losing capture must discard both the click and any queued zoom.
        for _, interrupt in ipairs({ "menu", "focus", "look" }) do
            sent = {}
            mouse(524, 222, 1)
            menu, focused, alt = interrupt == "menu", interrupt ~= "focus", interrupt == "look"
            mouse(524, 222, false, 2)
            assert(not bind(nil, "invprev", true, env.MOUSE_WHEEL_UP))
            menu, focused, alt = false, true, false
            for _ = 1, 35 do
                input()
            end
            frame()
            assert(#sent == 0)
            expect(524, 222, u, v)
        end
        -- Project an oblique display with unequal depths at the two
        -- edges. World anchors must still land at the same local pixels.
        local oldProjection = V.ToScreen
        local a, b = pick(398, 174)
        local function screen(x, y)
            local k = 22 / (22 + (x - 504) * 0.008)
            return 504 + (x - 504) * k, 246 + (y - 246) * k
        end
        panel.origin = vec(0, 0, -504 * 0.008)
        panel.plane = {
            Forward = function()
                return vec(1, 0, 0.008)
            end,
            Right = right,
        }
        function V:ToScreen()
            local k = 22 / (22 + self.z)
            return { visible = true, x = 504 + (self.x - 504) * k, y = 246 + (self.y - 246) * k }
        end
        frame()
        local x, y = screen(398, 174)
        expect(x, y, a, b)
        mouse(x, y, 1)
        x, y = screen(615, 251)
        mouse(x, y, 1, 1)
        mouse(x, y)
        V.ToScreen, panel.plane, panel.origin = oldProjection, axes, zero
        frame()
        expect(615, 251, a, b)
        for _, dir in ipairs({ 1, -1 }) do
            for _ = 1, 4 do
                mouse(504, 204, false, dir * 8)
            end
            local limit = pick(545, 204)
            mouse(504, 204, false, dir * 8)
            assert(pick(545, 204) == limit, "unstable zoom limit")
        end
        print("Map drag, zoom, gesture cancellation and terrain cache passed.")
    end
    -- Fix the chart at its closest zoom, centered on the world origin.
    -- Inspect the actual 3D2D geometry up to the start of the button bar.
    do
        coords.v1_planned = false
        assert(labels.NOSE and labels.ENGINES and labels.STARBOARD)
        for _, y in ipairs({ 80, 246, 449 }) do
            assert(not click(1150, y) and not click(1010, y), "camera column accepted a navigation click")
        end
        assert(not click(228, 447))
        for _ = 1, 4 do
            wheel = wheel + 8
            mx, my = 504, 204
            input()
        end
        coords.v1_planned = true
        local function site(x, y)
            return vec((x - 504) * 360 / 408, (204 - y) * 360 / 408, 0)
        end
        local original, location = body.GetPos
        body.GetPos = function()
            return location
        end
        local chart, ink, route, arrows, targets, alternate, mid
        env.surface.SetDrawColor = function(color)
            ink = color
        end
        local function inside(x, y)
            assert(x >= 0 and x <= 1008 and y >= 0 and y <= 408, "map geometry crossed bezel")
        end
        env.surface.DrawRect = function(x, y, w, h)
            if x == 0 and y == 0 and w == 1008 and h == 408 then
                chart = true
            elseif x == 0 and y == 408 and w == 1008 then
                chart = false
            end
            if chart then
                inside(x, y)
                inside(x + w, y + h)
            end
        end
        env.surface.DrawCircle = function(x, y, r)
            if chart then
                inside(x - r, y - r)
                inside(x + r, y + r)
            end
        end
        env.surface.DrawPoly = function(p)
            if not chart then
                return
            end
            for _, point in ipairs(p) do
                inside(point.x, point.y)
            end
            if ink.r == 111 then
                for _, point in ipairs(p) do
                    if math.abs(point.x - 504) < 1 then
                        mid = point.y
                    end
                end
                if #p == 3 then
                    arrows = arrows + 1
                elseif not route then
                    route = p
                end
            elseif ink.r == 240 and #p == 32 then
                targets = targets + 1
            elseif ink.r == 255 and ink.g == 186 then
                alternate = true
            end
        end
        local function plot(x, y, gx, gy, requested)
            location = site(x, y)
            coords.v1_goal = site(gx, gy)
            coords.v1_wanted = requested or coords.v1_goal
            route, arrows, targets, alternate = nil, 0, 0, false
            frame()
        end
        local function segment(x, y, gx, gy)
            assert(route and #route == 4, "missing route")
            local function endpoint(a, b, u, v)
                return math.abs((a.x + b.x) / 2 - u) < 0.001 and math.abs((a.y + b.y) / 2 - v) < 0.001
            end
            -- Clipping can rotate the first vertex without changing winding.
            for i = 1, 4 do
                if
                    endpoint(route[i], route[i % 4 + 1], x, y)
                    and endpoint(route[(i + 1) % 4 + 1], route[(i + 2) % 4 + 1], gx, gy)
                then
                    return
                end
            end
            error("route bent at edge")
        end
        plot(92, 242, 1900, 242)
        segment(92, 242, 1008, 242)
        assert(arrows == 2 and targets == 0)
        plot(-230, 208, 504, 208, site(1500, 208))
        segment(0, 208, 504, 208)
        assert(arrows == 0 and targets == 1 and alternate)
        plot(-100, 60, 1108, 362)
        segment(0, 85, 1008, 337)
        assert(arrows == 0 and targets == 0)
        plot(504, -800, 504, 810)
        segment(504, 0, 504, 408)
        plot(-500, 2, -40, 560)
        assert(not route and arrows == 0 and targets == 0)
        plot(5, 404, 1003, 4)
        segment(5, 404, 1003, 4)
        for _, sign in ipairs({ 1, -1 }) do
            coords.v1_bend = sign * 72 * 360 / 408
            mid = nil
            plot(-100, 204, 1108, 204)
            assert(mid and math.abs(mid - (204 - sign * 72)) < 2, "wrong lateral route on chart")
        end
        coords.v1_bend = 0
        body.GetPos = original
        coords.v1_goal, coords.v1_wanted = goal, goal
        env.surface.SetDrawColor, env.surface.DrawRect = noop, noop
        env.surface.DrawCircle, env.surface.DrawPoly = noop, noop
        print("Route clipping, off-chart markers and alternate site passed.")
    end
    coords.v1_phase = "COUNT"
    coords.v1_planned = false
    assert(click(850, 451) == "VOne.Cancel" and sent[2] == 4 and labels.CANCEL)
    assert(not click(300, 241))
    do
        coords.v1_down = true
        local function preflight(time, hatch, route, systems)
            coords.v1_time, coords.v1_count = time, math.ceil(time)
            frame()
            assert(labels[hatch] and labels[route] and labels[systems] and labels.CANCEL)
            -- Each check occupies one third of the 920-unit rule. Its
            -- 30-unit icon and 15-unit gap are part of the centered group.
            for i, status in ipairs({ hatch, route, systems }) do
                local midpoint = left[status] + (#status * 11 - 45) / 2
                assert(math.abs(midpoint - (44 + (i - 0.5) * 920 / 3)) < 0.01, "preflight alignment")
            end
            assert((labels["Hatch sealed"] == true) == (hatch == "Hatch sealed"))
            assert((labels["Guidance locked"] == true) == (route == "Guidance locked"))
            assert((labels["Systems ready"] == true) == (systems == "Systems ready"))
        end
        preflight(2.9, "Sealing hatch", "Guidance", "Systems")
        preflight(2.1, "Hatch sealed", "Acquiring route", "Systems")
        preflight(1.3, "Hatch sealed", "Guidance locked", "Testing systems")
        preflight(0.44, "Hatch sealed", "Guidance locked", "Systems ready")
        coords.v1_jets = 7
        preflight(0.4, "Hatch sealed", "Guidance locked", "Systems hold")
        coords.v1_jets = 8
        local chart = coords.v1_chart
        coords.v1_chart = ""
        preflight(0.32, "Hatch sealed", "Acquiring route", "Systems")
        coords.v1_chart = chart
        body.v1open = 0.1
        preflight(0.21, "Sealing hatch", "Guidance", "Systems")
        body.v1open = 0
        preflight(3, "Sealing hatch", "Guidance", "Systems")
        coords.v1_time = 0
    end
    print("Sequential countdown, interlocks and reset passed.")
    -- Verify which nozzle lights, independent of the order of the arcs in the UI.
    do
        local oldColor, oldPoly = env.surface.SetDrawColor, env.surface.DrawPoly
        local current, lit, main
        env.surface.SetDrawColor = function(col)
            current = col
        end
        env.surface.DrawPoly = function(points)
            if not current or points[1].y >= 75 then
                return
            end
            if current.r == 111 and current.g == 227 and current.b == 255 then
                for _, p in ipairs(points) do
                    lit.x = lit.x + p.x - 768
                    lit.y = lit.y + p.y - 39
                    lit.n = lit.n + 1
                end
            elseif current.r == 255 and current.g == 215 and current.b == 146 then
                main.x, main.y = points[1].x - 608, points[1].y - 39
            end
        end
        local function sample(phase, index, sign)
            coords.v1_phase = phase
            coords.v1_firing = 4 ^ (index - 1) * (sign > 0 and 1 or 2)
            lit, main = { x = 0, y = 0, n = 0 }, {}
            frame()
        end
        for i = 1, 4 do
            sample("LIFT", i, 1)
            assert(labels.MAIN and labels.RCS and lit.n == 0 and main.x and (main.x < 0) == (i <= 2))
            assert((main.y < 0) == (i == 1 or i == 4))
        end
        for i = 5, 8 do
            for _, sign in ipairs({ 1, -1 }) do
                sample("BRAKE", i, sign)
                assert(lit.n > 0 and not main.x)
                if i <= 6 then
                    assert(lit.y * sign > 0 and math.abs(lit.y) > math.abs(lit.x) and (lit.x < 0) == (i == 5))
                else
                    assert(lit.x * sign > 0 and math.abs(lit.x) > math.abs(lit.y) and (lit.y < 0) == (i == 7))
                end
            end
        end
        sample("FAULT", 7, 1)
        assert(lit.n == 0 and not main.x)
        sample("COUNT", 3, 1)
        assert(not labels.MAIN and not labels.RCS)
        coords.v1_firing = 0
        env.surface.SetDrawColor, env.surface.DrawPoly = oldColor, oldPoly
        print("Four bell positions and eight signed RCS exhaust directions passed.")
    end

    coords.v1_timeline = "4:flight:10000:2:0"
    do
        local chart, getPos, drawPoly = coords.v1_chart, body.GetPos, env.surface.DrawPoly
        coords.v1_chart = string.rep("000800", 8)
            .. string.rep("500999", 8)
            .. string.rep("999900", 8)
            .. string.rep("999100", 9)
        coords.v1_phase, coords.v1_powered, coords.v1_early = "FLIP", true, true
        coords.v1_profile = 23.5
        local function geometry(location)
            local path = {}
            body.GetPos = function()
                return location
            end
            env.surface.DrawPoly = function(points)
                if #points == 4 and points[1].y >= 170 and points[1].y <= 350 then
                    for _, p in ipairs(points) do
                        path[#path + 1] = string.format("%.4f,%.4f", p.x, p.y)
                    end
                end
            end
            frame()
            assert(labels.DESCENT and #path >= 24, "missing descent label or profile")
            return table.concat(path, " ")
        end
        local line = geometry(goal + vec(0, 0, 500))
        for _, dx in ipairs({ -0.5, 0.1, -0.1, 0, 1 }) do
            assert(geometry(goal + vec(dx, 0, 480 + dx)) == line, "vertical leg redrawn through marker")
        end
        coords.v1_profile = 21
        assert(geometry(goal) == line, "old network sample rewound the profile")
        coords.v1_profile = 30
        assert(geometry(goal) ~= line, "profile never advances")
        coords.v1_early, coords.v1_powered, coords.v1_profile = nil, nil, nil
        coords.v1_chart, body.GetPos, env.surface.DrawPoly = chart, getPos, drawPoly
        print("Profile strokes stay fixed when the vehicle crosses the landing axis.")
    end
    for _, phase in ipairs({
        "LIFT",
        "BOOST",
        "PITCH",
        "COAST",
        "FLIP",
        "BRAKE",
        "CAPTURE",
        "LAND",
        "SETTLE",
        "FAULT",
    }) do
        coords.v1_phase = phase
        assert(not click(850, 451))
        assert(labels.TOUCHDOWN and not labels.LAUNCH and not labels.CANCEL)
        assert(not click(327, 155))
    end
    do
        coords.v1_phase = "LAND"
        coords.v1_slope = 11.93
        coords.v1_leg1, coords.v1_leg3 = -25.84, 13.54
        coords.v1_contacts = 0
        body.v1gear = 1
        for i = 1, 4 do
            coords["v1_pad" .. i] = {}
        end
        frame()
        assert(labels["11.9°"] and labels.PRECISION and labels["CONTACT   0 / 4"])
        assert(labels["+66 cm"] and labels["-34 cm"])
        assert(left["+66 cm"] < left["-34 cm"] and heights["+66 cm"] < heights["-34 cm"])
        coords.v1_contacts = 5
        frame()
        assert(labels.SETTLING and labels["CONTACT   2 / 4"])
        coords.v1_contacts = 15
        frame()
        assert(labels["CONTACT   4 / 4"] and not labels.DEPLOYING)
        coords.v1_contacts = 0
        coords.v1_slope = 4.5
        frame()
        assert(labels.LEVELING)
        coords.v1_slope = 0
        frame()
        assert(labels["GEAR DOWN"])
        coords.v1_leg1, coords.v1_leg3 = 0, 0
        for i = 1, 4 do
            coords["v1_pad" .. i] = nil
        end
        body.v1gear = nil
    end
    coords.v1_powered = true
    coords.v1_phase = "COAST"
    frame()
    assert(labels.CRUISE and labels.TURN and not labels.COAST and not labels.FLIP)
    coords.v1_powered = false
    frame()
    assert(labels.COAST and labels.FLIP and not labels.CRUISE and not labels.TURN)
    do
        local function row(...)
            local edge, y = 0, nil
            for _, name in ipairs({ ... }) do
                local half = #name * 11 / 2
                assert(labels[name] and left[name] - half >= edge and left[name] + half <= C.w, name)
                assert(heights[name] >= 421 and heights[name] <= C.h - 13)
                assert(not y or y == heights[name])
                edge, y = left[name] + half + 10, heights[name]
            end
            return y
        end
        coords.v1_powered = true
        coords.v1_timeline = "5:flight:25000:15:0:15255:1190:7163:22070:22720:28792:30510"
        frame()
        local upper = row("ASCENT", "TURN", "APPROACH")
        local lower = row("LIFTOFF", "CRUISE", "BRAKING", "TOUCHDOWN")
        assert(lower - upper >= 25)
        assert(math.abs((left.BRAKING - left.TURN) - (C.w - 136) * 650 / 30510) < 0.01)
        -- Stress the caption layout with compressed events at both edges.
        coords.v1_powered = false
        coords.v1_timeline = "6:flight:20000:2:0:2000:1100:1600:28400:28900:29400:31000"
        frame()
        row("ASCENT", "FLIP", "APPROACH")
        row("LIFTOFF", "COAST", "BRAKING", "TOUCHDOWN")
        coords.v1_timeline = "7:flight:51000:3:1:3000:2750:2750:2750:2750:2750:4470"
        frame()
        assert(labels.LIFTOFF and labels.APPROACH and labels.TOUCHDOWN)
        assert(not (labels.ASCENT or labels.COAST or labels.FLIP or labels.BRAKING))
    end
    -- Count only the HUD draw calls. The physical alignment display
    -- must survive even when no destination is visible through the glass.
    do
        local glass, polygons, circles, ranges, blocked, rays
        env.cam.Start3D2D = function(_, _, scale)
            glass = scale == 0.039
        end
        env.surface.DrawPoly = function()
            if glass then
                polygons = polygons + 1
            end
        end
        env.surface.DrawCircle = function()
            if glass then
                circles = circles + 1
            end
        end
        env.draw.SimpleTextOutlined = function(s, ...)
            if glass and (s:match(" m$") or s:match(" cm$")) then
                ranges = ranges + 1
            end
            return text(s, ...)
        end
        env.util.TraceLine = function()
            rays = rays + 1
            return { Hit = blocked, StartSolid = false }
        end
        local function check(site, visible, expectedRays)
            coords.v1_goal = site
            polygons, circles, ranges, rays = 0, 0, 0, 0
            frame()
            assert(polygons == (visible and 8 or 0) and circles == 0, "incorrect target shape on glass")
            assert(ranges == (visible and 1 or 0) and rays == expectedRays, "stale range or unnecessary trace")
            assert(labels["ALT AGL"] and labels.GROUND)
            if coords.v1_phase ~= "COAST" then
                assert(labels.ALIGNMENT and labels.OFFSET)
            end
        end
        local original = panel.center
        panel.center = vec(1500, 0, 0)
        for _, mode in ipairs({ "COAST", "CAPTURE", "LAND", "SETTLE" }) do
            coords.v1_phase = mode
            local ahead = vec(20, 30, 820)
            check(ahead, true, 1)
            blocked = true
            check(ahead, false, 1)
            blocked = false
            check(vec(0, 0, -300), false, 0)
            check(vec(4, 700, 400), false, 0)
            check(vec(1800, 20, 5000), false, 0)
            check(vec(100, 50, 5), false, 0)
            panel.center = zero
            check(ahead, false, 0)
            -- Ray crosses the rightmost camera tile, outside the chart.
            panel.center = vec(-580, 0, 0)
            check(ahead, false, 0)
            assert(labels.NOSE and labels.ENGINES and labels.STARBOARD)
            C.feed = "ENGINES"
            frame()
            assert(not next(labels), "recursive camera panel")
            C.feed, panel.center = nil, vec(1500, 0, 0)
            check(ahead, true, 1)
        end
        panel.center = original
        coords.v1_goal = goal
    end
    print("Visible and hidden HUD targets, screen obstruction, sight lines and landing radar passed.")
    coords.v1_phase = "READY"
    coords.v1_report = "4 NOMINAL 10.42 145.2 59.8 40.1 54.4 0.53 0.17 0.5"
    assert(not click(300, 244) and labels["NEXT FLIGHT"] and not labels.TOUCHDOWN)
    assert(not click(850, 451))
    assert(click(503, 310) == "VOne.Pick" and not labels["NEXT FLIGHT"])
    print("Cockpit controls, chart projection, fonts, ten in-flight states and landing report passed.")
end
