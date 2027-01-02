-- Body-fixed optics for the console camera strip. Only the local pilot pays
-- for these views. Each texture holds the last complete frame of one lens.
local C = VectorOneView
if not CLIENT or not C then
    return
end
local w, h = 512, 256
local function lens(name, p, a, fov)
    return { name = name, p = p, a = a, fov = fov }
end
local feeds = {
    lens("NOSE", Vector(0, 0, 110), Angle(-90, 0, 0), 118),
    lens("ENGINES", Vector(-46, 0, -16.5), Angle(56, 0, 0), 108),
    lens("STARBOARD", Vector(-66, 0, 10), Angle(8, -90, 0), 96),
}

local function allocate(f)
    local key = "vone_optic_" .. f.name:lower()
    f.rt = GetRenderTarget(key, w, h)
    f.mat = CreateMaterial(key .. "_screen", "UnlitGeneric", {
        ["$basetexture"] = f.rt:GetName(),
        ["$vertexcolor"] = 1,
        ["$ignorez"] = 0,
        ["$nolod"] = 1,
    })
end

local function capture(view)
    render.Clear(4, 8, 13, 255, true, true)
    render.RenderView(view)
end

local function refresh(b, f)
    if not f.rt then
        allocate(f)
    end
    local view = {
        x = 0,
        y = 0,
        w = w,
        h = h,
        aspect = w / h,
        origin = b:LocalToWorld(f.p),
        angles = b:LocalToWorldAngles(f.a),
        fov = f.fov,
        znear = 1,
        drawviewer = false,
        drawviewmodel = false,
        drawhud = false,
        drawmonitors = false,
        dopostprocess = false,
        bloomtone = false,
    }
    render.PushRenderTarget(f.rt)
    C.feed = f.name
    local ok, err = pcall(capture, view)
    C.feed = nil
    render.PopRenderTarget()
    f.ready = ok
    if not ok and err ~= f.error then
        print("[Vector One] " .. f.name .. " camera: " .. tostring(err))
    end
    f.error = err
end

-- Round robin avoids three world renders in a single frame. A stationary
-- vehicle can sample more slowly. Never show a frame from another vehicle.
local owner, lastFrame, nextAt, index = nil, -1, 0, 1
hook.Add("RenderScene", "VOne.Optics", function()
    if C.feed or C.mapping or not C.screen then
        return
    end
    local b = C.seated()
    if not IsValid(b) or b ~= C.body then
        owner = nil
        return
    end
    if owner ~= b then
        owner, nextAt, index = b, 0, 1
        for _, f in ipairs(feeds) do
            f.ready = false
        end
    end
    local now, frame = RealTime(), FrameNumber()
    if frame == lastFrame or now < nextAt or gui.IsGameUIVisible() then
        return
    end
    lastFrame = frame
    local rate = b:GetNWString("v1_phase") == "READY" and 36 or 90
    nextAt = math.max(now + 0.5 / rate, nextAt + 1 / rate)
    refresh(b, feeds[index])
    index = index % #feeds + 1
end)

local white = Color(239, 247, 252)
-- The textures keep their native 2:1 aspect in the right column.
function C.drawFeeds(font)
    local x = C.w + 6
    local width = C.screen.w - x
    local height = width * h / w
    local gap = (C.h - #feeds * height) / (#feeds - 1)
    surface.SetDrawColor(11, 19, 26, 255)
    surface.DrawRect(C.w, 0, C.screen.w - C.w, C.h)
    surface.SetDrawColor(42, 61, 74, 255)
    surface.DrawRect(C.w + 2, 0, 2, C.h)
    surface.SetFont(font)
    for i, f in ipairs(feeds) do
        local y = (i - 1) * (height + gap)
        local ready = owner == C.body and f.ready
        if ready then
            surface.SetDrawColor(255, 255, 255, 255)
            surface.SetMaterial(f.mat)
            surface.DrawTexturedRect(x, y, width, height)
        end
        local label = surface.GetTextSize(f.name)
        surface.SetDrawColor(4, 9, 15, 196)
        surface.DrawRect(x + 8, y + 8, label + 24, 28)
        surface.SetDrawColor(ready and 111 or 89, ready and 208 or 105, ready and 255 or 120, 255)
        surface.DrawRect(x + 14, y + 15, 3, 14)
        draw.SimpleText(f.name, font, x + 23, y + 22, white, 0, 1)
    end
end
