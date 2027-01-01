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
        v1_chart = string.rep("13560", 33),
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
    local panel = { center = vec(504, 246, 0), origin = zero, plane = axes }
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
    env.MOUSE_LEFT = 1
    env.MOUSE_RIGHT = 2
    env.input = {
        IsKeyDown = noop,
        IsMouseDown = function(button)
            return button == held
        end,
    }
    env.gui = {
        MousePos = function()
            return mx, my
        end,
        IsGameUIVisible = noop,
        IsConsoleVisible = noop,
        EnableScreenClicker = noop,
    }
    local fonts, labels = {}, {}
    local function text(s, font, x, y)
        assert(font and fonts[font], "missing font for " .. s)
        assert(x == x and y == y, "non-finite display coordinate")
        labels[s] = true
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
    env.SysTime = function()
        return 0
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
    loadIn(env, "vectorone/cockpit.lua")
    do
        local samples = 0
        local survey = callbacks["VOne.Survey"]
        env.surface.DrawRect = function(x, y, w, h)
            assert(x >= 0 and y >= 0 and x + w <= 1008 and y + h <= 408)
            samples = samples + 1
        end
        for _ = 1, 20 do
            survey()
        end
        assert(samples == 63 * 26 + 252 * 102, "incomplete terrain survey")
        coords.v1_phase = "COUNT"
        survey()
        coords.v1_phase = "READY"
        survey()
        assert(samples == 63 * 26 + 252 * 102, "countdown cancellation dropped the chart")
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
    assert(not click(228, 447))
    assert(click(504, 204) == "VOne.Pick" and sent[2] == goal.x and sent[3] == goal.y)
    assert(not click(45, 456) and not click(144, 455))
    coords.v1_phase = "COUNT"
    coords.v1_planned = false
    assert(click(850, 451) == "VOne.Cancel" and sent[2] == 4 and labels.CANCEL)
    assert(not click(300, 241))
    coords.v1_timeline = "4:flight:10000:2:0"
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
    coords.v1_phase = "READY"
    coords.v1_report = "4 NOMINAL 10.42 145.2 59.8 40.1 54.4 0.53 0.17 0.5"
    assert(not click(300, 244) and labels["NEXT FLIGHT"] and not labels.TOUCHDOWN)
    assert(not click(850, 451))
    assert(click(503, 310) == "VOne.Pick" and not labels["NEXT FLIGHT"])
    print("Cockpit controls, chart projection, fonts, ten in-flight states and landing report passed.")
end
