-- Physical 3D2D navigation console. Map coordinates are world X and Y.
if not CLIENT then
    return
end
local C = VectorOneView
if not C then
    return
end
include("vectorone/cameras.lua")
local flightData = include("vectorone/flightdata.lua")
local fmt = string.format
local clamp = math.Clamp
-- The primary screen is deliberately quiet. Amber and red are reserved for
-- a change of destination or a fault. Units share the same scale as telemetry.
local white = Color(240, 246, 252)
local muted = Color(162, 181, 198)
local dim = Color(64, 82, 99)
local hair = Color(36, 51, 65)
local dark = Color(4, 8, 13)
local tile = Color(13, 23, 33)
local blue = Color(111, 208, 255)
local ice = Color(156, 223, 255)
local orange = Color(255, 186, 100)
local red = Color(255, 112, 92)
local shadow = Color(3, 10, 17, 205)
local font = {}
for _, size in ipairs({
    18,
    19,
    20,
    21,
    22,
    23,
    24,
    25,
    26,
    27,
    28,
    30,
    32,
    34,
    36,
    39,
    42,
    45,
    48,
    54,
    60,
    64,
    70,
    78,
    124,
}) do
    font[size] = "VectorDisplay." .. size
    surface.CreateFont(font[size], {
        font = "Segoe UI",
        size = size,
        weight = size < 25 and 600 or size < 40 and 500 or 400,
        antialias = true,
        extended = true,
    })
end
local function text(s, n, x, y, col, align)
    return draw.SimpleText(s, font[n], x, y, col or white, align or 0, 1)
end
local function width(s, n)
    surface.SetFont(font[n])
    return surface.GetTextSize(s)
end
local function label(s, x, y, align, col)
    local w = 0
    for i = 1, #s do
        w = w + width(s:sub(i, i), 26) + 1.4
    end
    x = x - (align or 0) * (w - 1.4) / 2
    for i = 1, #s do
        local c = s:sub(i, i)
        text(c, 26, x, y, col or muted)
        x = x + width(c, 26) + 1.4
    end
end
local function box(x, y, w, h, col)
    surface.SetDrawColor(col)
    surface.DrawRect(x, y, w, h)
end
local function line(x, y, r, b, col)
    surface.SetDrawColor(col)
    surface.DrawLine(x, y, r, b)
end
local function polygon(points, col)
    draw.NoTexture()
    surface.SetDrawColor(col)
    surface.DrawPoly(points)
end
local function stroke(x1, y1, x2, y2, w, col, paint)
    paint = paint or polygon
    local x, y = x2 - x1, y2 - y1
    local len = math.sqrt(x * x + y * y)
    if len < 0.01 then
        return
    end
    local a, b = -y * w * 0.5 / len, x * w * 0.5 / len
    paint({
        { x = x1 + a, y = y1 + b },
        { x = x1 - a, y = y1 - b },
        { x = x2 - a, y = y2 - b },
        { x = x2 + a, y = y2 + b },
    }, col)
end
local function circ(x, y, r, col, n)
    for k = 0, (n or 1) - 1 do
        surface.DrawCircle(x, y, r + k, col.r, col.g, col.b, col.a)
    end
end
local function dot(x, y, r, col, paint)
    paint = paint or polygon
    local p = {}
    for i = 0, 31 do
        local a = i * math.pi / 16
        p[#p + 1] = { x = x + r * math.cos(a), y = y + r * math.sin(a) }
    end
    paint(p, col)
end
local function reticle(x, y, r, g, col, fill)
    fill = fill or box
    fill(x - r, y - 1, r - g, 2, col)
    fill(x + g, y - 1, r - g, 2, col)
    fill(x - 1, y - r, 2, r - g, col)
    fill(x - 1, y + g, 2, r - g, col)
end
local function one(x)
    return fmt("%.1f", math.abs(x) < 0.05 and 0 or x)
end
local function signed(x)
    if math.abs(x) < 0.05 then
        return "0.0"
    end
    return fmt("%+.1f", x)
end
local function angle(x)
    return fmt("%03d°", math.Round(x) % 360)
end
local function stage(b)
    return b:GetNWString("v1_phase", "READY")
end
local gazeX, gazeY = 0, 0
local function looking()
    return math.abs(gazeX) + math.abs(gazeY) > 0.3 or input.IsKeyDown(KEY_LALT)
end
local function camera(b)
    local aspect = ScrW() / ScrH()
    local p = b:LocalToWorld(C.eye)
    local a = b:LocalToWorldAngles(C.look)
    if looking() then
        a:RotateAroundAxis(a:Up(), -gazeX)
        a:RotateAroundAxis(a:Right(), -gazeY)
    end
    return {
        origin = p,
        angles = a,
        -- Allow for the entire centered bezel on narrow viewports.
        fov = math.max(84, math.deg(2 * math.atan(0.95 / aspect))),
        -- Keep the seated body in view when looking down. Start the view
        -- beyond the head and glasses without hiding the forearms or screens.
        znear = 9,
        drawviewer = true,
    }
end
hook.Add("CalcView", "VOne.Seat", function()
    local b = C.seated()
    if b then
        return camera(b)
    end
end)
hook.Add("CalcVehicleView", "VOne.Seat", function()
    local b = C.seated()
    if b then
        return camera(b)
    end
end)
local blocked = {
    CHudHealth = true,
    CHudBattery = true,
    CHudAmmo = true,
    CHudSecondaryAmmo = true,
    CHudCrosshair = true,
    CHudSuitPower = true,
    CHudVehicle = true,
    CHudWeaponSelection = true,
}
hook.Add("HUDShouldDraw", "VOne.Clean", function(name)
    if blocked[name] and C.seated() then
        return false
    end
end)
hook.Add("ShouldDrawLocalPlayer", "VOne.Seat", function()
    if C.seated() then
        return false
    end
end)

-- The single map is a height survey, independent of the player's PVS.
local terrain = include("vectorone/terrain.lua")
local map = { x = 0, y = 0, span = 360, pending = true }
local mx, my, mw, mh = 0, 0, C.w, 408
local midX, midY = mw / 2, mh / 2
-- View coordinates change immediately. The two detail textures retain
-- their own world bounds so a drag can reuse the last complete preview.
local function layer(name, tw, th, w, h)
    local rt = GetRenderTarget("vone_map_" .. name, tw, th)
    local material = CreateMaterial("vone_chart_" .. name, "UnlitGeneric", {
        ["$basetexture"] = rt:GetName(),
        ["$vertexcolor"] = 1,
        ["$vertexalpha"] = 1,
        ["$ignorez"] = 0,
        ["$nolod"] = 1,
    })
    return { rt = rt, material = material, tw = tw, th = th, w = w, h = h }
end
local overview = layer("overview", 64, 64, 64, 64)
local front = layer("a", 1024, 512, mw, mh)
local back = layer("b", 1024, 512, mw, mh)

local function drawLayer(image)
    if not image.ready then
        return
    end
    local scale = mh / map.span
    local px = image.span / image.h * scale
    local left = midX + (image.x - map.x) * scale - image.w * px / 2
    local top = midY + (map.y - image.y) * scale - image.h * px / 2
    local x, y = math.max(0, left), math.max(0, top)
    local r, bottom = math.min(mw, left + image.w * px), math.min(mh, top + image.h * px)
    if r <= x or bottom <= y then
        return
    end
    local w, h = image.tw * px, image.th * px
    surface.SetMaterial(image.material)
    surface.DrawTexturedRectUV(
        x,
        y,
        r - x,
        bottom - y,
        (x - left) / w,
        (y - top) / h,
        (r - left) / w,
        (bottom - top) / h
    )
end
local function pixel(p)
    return midX + (p.x - map.x) * mh / map.span, midY - (p.y - map.y) * mh / map.span
end
local function world(x, y)
    return map.x + (x - midX) * map.span / mh, map.y - (y - midY) * map.span / mh
end
local function move(x, y, range)
    local bounds = terrain.bounds()
    x = clamp(x, bounds.low.x, bounds.high.x)
    y = clamp(y, bounds.low.y, bounds.high.y)
    range = clamp(range, 360, bounds.span)
    if x == map.x and y == map.y and range == map.span then
        return
    end
    map.x, map.y, map.span = x, y, range
    map.pending = true
    map.refreshAt = SysTime() + 0.075
end
-- Solve for the new center with the grabbed world point fixed to the pointer.
local function anchor(u, v, x, y, span)
    span = clamp(span, 360, terrain.bounds().span)
    move(u - (x - midX) * span / mh, v + (y - midY) * span / mh, span)
end

local surveyMask = bit.bor(MASK_SOLID_BRUSHONLY, CONTENTS_WATER, CONTENTS_WINDOW)
local function scan(image, size)
    local prev
    local y = image.row
    local heightPixels = math.min(size, image.h - y)
    local units = image.span / image.h
    local v = image.y - (y + heightPixels / 2 - image.h / 2) * units
    for x = 0, image.w - 1, size do
        local u = image.x + (x + size / 2 - image.w / 2) * units
        local tr = terrain.column(map.survey, u, v, surveyMask)
        local height = tr.HitPos.z
        local normal = tr.HitNormal
        local light = clamp(0.62 + 0.28 * normal.z + 0.20 * normal.y + 0.12 * normal.x, 0.4, 1)
        local k = clamp(0.19 + (height - map.survey.origin.z) / math.max(600, image.span * 0.3), 0, 1)
        local r, g, b = 38 + 120 * k, 62 + 121 * k, 81 + 123 * k
        if tr.MatType == MAT_GRASS or tr.MatType == MAT_DIRT then
            r, g, b = 34 + 54 * k, 72 + 74 * k, 77 + 69 * k
        end
        if bit.band(tr.Contents or 0, CONTENTS_WATER) ~= 0 then
            r, g, b = 13, 47, 77
        end
        if prev and math.abs(prev - height) > image.span * 0.012 then
            light = light * 0.63
        end
        if tr.StartSolid or tr.HitSky or not tr.Hit then
            r, g, b = 12, 23, 35
        end
        prev = height
        surface.SetDrawColor(r * light, g * light, b * light, 255)
        surface.DrawRect(x, y, size, heightPixels)
    end
end
local function review(b)
    local report = b:GetNWString("v1_report", "")
    if report ~= "" and b.v1reviewed ~= report and stage(b) == "READY" and not b:GetNWBool("v1_planned") then
        return report
    end
end
-- Build a preview off screen, then sharpen that texture in place. The
-- small overview fills newly exposed edges while the pointer is moving.
local function paintRows(image, size, deadline)
    render.PushRenderTarget(image.rt)
    if image.row == 0 and not image.ready then
        render.Clear(12, 21, 32, 255, true, true)
    end
    render.OverrideAlphaWriteEnable(true, false)
    cam.Start2D()
    local function batch()
        for _ = 1, 8 do
            scan(image, size)
            image.row = image.row + size
            if image.row >= image.h or SysTime() >= deadline then
                break
            end
        end
    end
    local ok, err = pcall(batch)
    cam.End2D()
    render.OverrideAlphaWriteEnable(false, false)
    render.PopRenderTarget()
    if not ok then
        map.failed = true
        print("[Vector One] Survey: " .. tostring(err))
    end
    return ok and image.row >= image.h
end

hook.Add("RenderScene", "VOne.Survey", function()
    if C.feed then
        return
    end
    local b = C.body
    if not IsValid(b) or (not b:GetNWBool("v1_test") and EyePos():DistToSqr(b:GetPos()) > 1500 ^ 2) then
        return
    end
    local mode = stage(b)
    if mode ~= "READY" or review(b) then
        if mode ~= "COUNT" then
            map.body = nil
        end
        return
    end
    local now = SysTime()
    local deadline = now + 0.0016
    if map.body ~= b then
        map.survey = terrain.survey(b:GetPos())
        map.body, map.failed = b, false
        move(terrain.frame(map.survey, mw / mh, surveyMask))
        map.pending, map.refreshAt, map.building = true, 0, false
        front.ready, back.ready = false, false
        local lo, hi = map.survey.box.low, map.survey.box.high
        overview.x, overview.y = (lo.x + hi.x) / 2, (lo.y + hi.y) / 2
        overview.span = math.max(hi.x - lo.x, hi.y - lo.y)
        overview.row, overview.ready = 0, false
    end
    if map.failed then
        return
    end
    -- Finish the first preview even if a gesture starts while it is loading.
    if map.pending and (not front.ready and not map.building or now >= map.refreshAt) then
        back.x, back.y, back.span = map.x, map.y, map.span
        back.row, back.ready = 0, false
        map.pending, map.building = false, true
    end
    if map.building and (not map.pending or not front.ready) then
        if paintRows(back, 16, deadline) then
            front, back = back, front
            front.row, front.ready = 0, true
            map.building = false
        end
    elseif not overview.ready then
        overview.ready = paintRows(overview, 1, deadline)
    elseif not map.pending and front.row < front.h then
        paintRows(front, 4, deadline)
    end
end)

local function inRect(x, y, l, t, w, h)
    return x >= l and x < l + w and y >= t and y < t + h
end
local hotX, hotY = -1, -1
-- Cache the 3D projection during rendering. Think can then use the current
-- mouse position, including the final motion on the release frame.
local projection = {}
local function project(b, screen)
    -- Project only the interactive left region of the shared face.
    local x = screen.plane:Forward() * C.w * C.units * 0.5
    local y = screen.plane:Right() * C.h * C.units * 0.5
    local p = screen.origin + x + y
    local function point(v)
        return b:LocalToWorld(v):ToScreen()
    end
    local a, d = point(p - x - y), point(p + x - y)
    local l, r = point(p - x + y), point(p + x + y)
    projection.body = nil
    if not a.visible or not d.visible or not l.visible or not r.visible or d.x - a.x < 1 then
        return
    end
    projection.body = b
    projection.a, projection.d, projection.l, projection.r = a, d, l, r
    projection.left = (p - x - C.eye):Dot(C.look:Forward())
    projection.right = (p + x - C.eye):Dot(C.look:Forward())
end
local function pointer(b, x, y, capture)
    if projection.body ~= b then
        return -1, -1
    end
    local a, d, l, r = projection.a, projection.d, projection.l, projection.r
    local t = (x - a.x) / (d.x - a.x)
    if not capture and (t < 0 or t > 1) then
        return -1, -1
    end
    t = clamp(t, 0, 1)
    local top, bottom = Lerp(t, a.y, d.y), Lerp(t, l.y, r.y)
    if bottom <= top or (not capture and (y < top or y > bottom)) then
        return -1, -1
    end
    local left, right = projection.left, projection.right
    return C.w * t * left / Lerp(t, right, left), C.h * (y - top) / (bottom - top)
end
-- Controls and map use the same local pixel coordinates as the frame.
local buttons = {
    { 16, 420, 78, 60 },
    { 104, 420, 78, 60 },
    { 192, 420, 86, 60 },
    { 708, 420, 284, 60 },
}
local function hovered(x, y)
    for k, r in ipairs(buttons) do
        if inRect(x, y, r[1], r[2], r[3], r[4]) then
            return k
        end
    end
end
local function onMap(x, y)
    return inRect(x, y, mx, my, mw, mh)
end
local function click(b, x, y, right)
    local phase = stage(b)
    local k = hovered(x, y)
    if phase == "COUNT" then
        if k == 4 and not right then
            net.Start("VOne.Cancel")
            net.WriteUInt(b:GetNWInt("v1_trip"), 32)
            net.SendToServer()
        end
        return
    end
    if phase ~= "READY" then
        return
    end
    local report = review(b)
    if report then
        if k == 4 and not right then
            b.v1reviewed = report
            local p = b:GetPos()
            move(p.x, p.y, map.span)
        end
        return
    end
    if k then
        if right then
            return
        end
        if k == 1 then
            move(map.x, map.y, map.span / 1.65)
        elseif k == 2 then
            move(map.x, map.y, map.span * 1.65)
        elseif k == 3 then
            local p = b:GetNWBool("v1_planned") and b:GetNWVector("v1_goal") or b:GetPos()
            move(p.x, p.y, map.span)
        elseif b:GetNWBool("v1_planned") and b:GetNWInt("v1_jets") == 8 then
            net.Start("VOne.Go")
            net.SendToServer()
        end
    elseif onMap(x, y) then
        local u, v = world(x, y)
        if right then
            move(u, v, map.span)
            return
        end
        if not terrain.contains(u, v) then
            u, v = 32767, 32767
        end
        net.Start("VOne.Pick")
        net.WriteInt(math.Round(u), 16)
        net.WriteInt(math.Round(v), 16)
        net.SendToServer()
    end
end

local leftDown, rightDown = false, false
local lastWheel, grab
local function menuOpen()
    return gui.IsGameUIVisible()
        or gui.IsConsoleVisible()
        or vgui.CursorVisible() and IsValid(g_SpawnMenu) and g_SpawnMenu:IsVisible()
end
local function planning(b)
    return b == map.body and stage(b) == "READY" and not review(b)
end

-- Read the cumulative wheel axis once in Think. Bind presses only suppress
-- weapon cycling and never apply a second zoom step.
hook.Add("PlayerBindPress", "VOne.MapWheel", function(_, bind, pressed, code)
    if
        not pressed
        or (code ~= MOUSE_WHEEL_UP and code ~= MOUSE_WHEEL_DOWN)
        or (bind ~= "invprev" and bind ~= "invnext")
    then
        return
    end
    local b = C.seated()
    if
        b
        and planning(b)
        and system.HasFocus()
        and not looking()
        and not menuOpen()
        and onMap(pointer(b, gui.MousePos()))
    then
        return true
    end
end)

local function handlePointer(b, l, r, wheel, sx, sy)
    local x, y = pointer(b, sx, sy)
    local chart = planning(b)
    if grab and (grab.body ~= b or not chart or r or projection.body ~= b) then
        grab = nil
    end
    if grab then
        -- A small dead zone in physical screen pixels allows for click jitter.
        local dx, dy = sx - grab.sx, sy - grab.sy
        if dx * dx + dy * dy >= 25 or not onMap(x, y) or wheel ~= 0 then
            grab.dragged = true
        end
        if grab.dragged then
            local tx, ty = pointer(b, sx, sy, true)
            local range = map.span
            if onMap(x, y) then
                range = range / 1.22 ^ wheel
            end
            anchor(grab.u, grab.v, clamp(tx, 0, mw), clamp(ty, 0, mh), range)
        elseif not l then
            click(b, grab.x, grab.y, false)
        end
        if not l then
            grab = nil
        end
        return
    end
    if chart and onMap(x, y) then
        local u, v = world(x, y)
        if wheel ~= 0 then
            anchor(u, v, x, y, map.span / 1.22 ^ wheel)
        elseif l and not r and not leftDown then
            grab = { body = b, x = x, y = y, sx = sx, sy = sy, u = u, v = v }
        elseif r and not l and not rightDown then
            click(b, x, y, true)
        end
    elseif l and not leftDown and not r and not onMap(x, y) then
        click(b, x, y, false)
    end
end

hook.Add("Think", "VOne.Input", function()
    local b = C.seated()
    if not b then
        if C.cursor then
            gui.EnableScreenClicker(false)
            C.cursor = false
        end
        hotX, hotY = -1, -1
        gazeX, gazeY = 0, 0
        projection.body, grab, lastWheel = nil, nil, nil
        return
    end
    local value = input.GetAnalogValue(ANALOG_MOUSE_WHEEL)
    local wheel = clamp(value - (lastWheel or value), -8, 8)
    lastWheel = value
    if menuOpen() or not system.HasFocus() then
        grab, lastWheel = nil, nil
        leftDown, rightDown = true, true
        return
    end
    if not C.cursor then
        C.cursor = true
        gui.EnableScreenClicker(true)
        leftDown, rightDown = true, true
    end
    if not vgui.CursorVisible() then
        gui.EnableScreenClicker(true)
    end
    local l, r = input.IsMouseDown(MOUSE_LEFT), input.IsMouseDown(MOUSE_RIGHT)
    local tx, ty = 0, 0
    if input.IsKeyDown(KEY_LALT) then
        local x, y = gui.MousePos()
        tx = clamp(x / ScrW() * 2 - 1, -1, 1) * 107
        ty = clamp(y / ScrH() * 2 - 1, -1, 1) * 73
    end
    local f = 1 - math.exp(-RealFrameTime() * 13)
    gazeX, gazeY = Lerp(f, gazeX, tx), Lerp(f, gazeY, ty)
    if looking() then
        grab = nil
    elseif grab or wheel ~= 0 or l and not leftDown or r and not rightDown then
        handlePointer(b, l, r, wheel, gui.MousePos())
    end
    leftDown, rightDown = l, r
end)
local function footer()
    box(0, mh, C.w, C.h - mh, dark)
    box(0, mh, C.w, 2, hair)
end
local function action(title, primary)
    local r = buttons[4]
    local hover = hovered(hotX, hotY) == 4
    local col = primary and (hover and white or blue) or hover and ice or tile
    box(r[1], r[2], r[3], r[4], col)
    text(title, 30, r[1] + r[3] / 2, r[2] + r[4] / 2, (hover or primary) and dark or white, 1)
end
local function mapControls(b, goal, plotted)
    local h = hovered(hotX, hotY)
    footer()
    for i = 1, 3 do
        local r = buttons[i]
        local x, y = r[1] + r[3] / 2, r[2] + r[4] / 2
        local ink = h == i and dark or white
        box(r[1], r[2], r[3], r[4], h == i and ice or tile)
        if i == 3 then
            circ(x, y, 11, ink, 2)
            reticle(x, y, 18, 10, ink)
            dot(x, y, 3, ink)
        else
            box(x - 12, y - 1.5, 24, 3, ink)
            if i == 1 then
                box(x - 1.5, y - 12, 3, 24, ink)
            end
        end
    end
    local status = b:GetNWString("v1_msg", "")
    if b:GetNWInt("v1_jets") ~= 8 then
        text("CHECK THRUSTERS", 28, 979, 450, red, 2)
    elseif plotted then
        local adjusted = status == "ALTERNATE SITE" or status == "SITE CHANGED"
        local range = (goal - b:GetPos()):Length2D() * 0.0254
        local details = "Range   " .. one(range) .. " m"
        if adjusted then
            local shift = (goal - b:GetNWVector("v1_wanted", goal)):Length2D()
            details = details .. "     Shift   " .. one(0.0254 * shift) .. " m"
        elseif b:GetNWFloat("v1_slope") >= 1 then
            details = details .. "     Slope   " .. one(b:GetNWFloat("v1_slope")) .. "°"
        end
        text(
            status == "SITE CHANGED" and "Site changed. Confirm" or details,
            adjusted and 24 or 27,
            492,
            450,
            adjusted and orange or ice,
            1
        )
        action("LAUNCH", true)
    else
        local idle = status == ""
            or status == "READY FOR FLIGHT"
            or status == "LANDED  /  READY"
            or status == "TRAJECTORY LOCKED"
        text(idle and "Select a landing point" or status, 28, 978, 450, idle and muted or orange, 2)
    end
    if h and h < 4 then
        local s = h == 1 and "Zoom in"
            or h == 2 and "Zoom out"
            or plotted and "Center on target"
            or "Center on vehicle"
        local w = width(s, 24) + 34
        local x = math.max(w / 2 + 8, buttons[h][1] + buttons[h][3] / 2)
        box(x - w / 2, mh - 51, w, 42, shadow)
        text(s, 24, x, mh - 30, white, 1)
    end
end

-- Clip filled geometry in chart coordinates. A screen-space rectangle would
-- not follow the tilted 3D2D panel. Never move a world point onto the bezel.
local function clipEdge(points, axis, edge, sign)
    local prev = points[#points]
    if not prev then
        return points
    end
    local out = {}
    local a = (prev[axis] - edge) * sign
    for _, p in ipairs(points) do
        local b = (p[axis] - edge) * sign
        if a * b < 0 then
            local t = a / (a - b)
            local hit = { x = Lerp(t, prev.x, p.x), y = Lerp(t, prev.y, p.y) }
            hit[axis] = edge
            out[#out + 1] = hit
        end
        if b >= 0 then
            out[#out + 1] = p
        end
        prev, a = p, b
    end
    return out
end
local function chartPolygon(points, col)
    for _, p in ipairs(points) do
        if not onMap(p.x, p.y) then
            points = clipEdge(points, "x", 0, 1)
            points = clipEdge(points, "x", mw, -1)
            points = clipEdge(points, "y", 0, 1)
            points = clipEdge(points, "y", mh, -1)
            break
        end
    end
    if #points >= 3 then
        polygon(points, col)
    end
end
local function chartBox(x, y, w, h, col)
    local l, t = math.max(0, x), math.max(0, y)
    local r, b = math.min(mw, x + w), math.min(mh, y + h)
    if r > l and b > t then
        box(l, t, r - l, b - t, col)
    end
end
local function chartRing(x, y, r, col, n)
    local edge = r + n
    if math.min(x, y, mw - x, mh - y) >= edge then
        circ(x, y, r, col, n)
        return
    end
    -- Only a ring crossing the bezel needs individual clipped segments.
    local u, v = x + r, y
    for i = 1, 32 do
        local a = i * math.pi / 16
        local px, py = x + r * math.cos(a), y + r * math.sin(a)
        stroke(u, v, px, py, n, col, chartPolygon)
        u, v = px, py
    end
end

local function arrow(x, y, a, s, col, paint)
    paint = paint or polygon
    local cs, sn = math.cos(a), math.sin(a)
    local function pos(i, j)
        return { x = x + s * (i * cs - j * sn), y = y + s * (j * cs + i * sn) }
    end
    paint({ pos(0, -16), pos(12, 13), pos(0, 7) }, col)
    paint({ pos(0, -16), pos(0, 7), pos(-12, 13) }, col)
end
local function vessel(x, y, a, paint)
    local rad = math.rad(a)
    dot(x, y, 25, Color(53, 170, 248, 43), paint)
    local ring = paint and chartRing or circ
    ring(x, y, 25, Color(133, 222, 255, 140), 1)
    arrow(x, y, rad, 1.32, shadow, paint)
    arrow(x, y, rad, 1, blue, paint)
    arrow(x, y, rad, 0.61, white, paint)
end
-- Project the same quadratic offset as the flight reference. Subdivide
-- only curved tracks and clip each stroke independently to the chart.
local function trackLine(x, y, gx, gy, bend)
    local dx, dy = gx - x, gy - y
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 0.01 then
        return
    end
    local offset = bend * mh / map.span
    local steps = clamp(math.ceil(math.sqrt(math.abs(offset) * 2)), 1, 64)
    local px, py = x, y
    for i = 1, steps do
        local q = i / steps
        local scale = 4 * offset * q * (1 - q) / length
        local u, v = x + dx * q + dy * scale, y + dy * q - dx * scale
        stroke(px, py, u, v, 5, shadow, chartPolygon)
        stroke(px, py, u, v, 2.4, blue, chartPolygon)
        px, py = u, v
    end
end
local function drawRoute(b, goal, plotted, hdg)
    local x, y = pixel(b:GetPos())
    if plotted then
        local gx, gy = pixel(goal)
        local wx, wy = pixel(b:GetNWVector("v1_wanted", goal))
        if math.abs(wx - gx) + math.abs(wy - gy) > 3 then
            stroke(wx, wy, gx, gy, 1, orange, chartPolygon)
            if onMap(wx, wy) then
                reticle(wx, wy, 8, 1, orange, chartBox)
            end
        end
        trackLine(x, y, gx, gy, b:GetNWFloat("v1_bend", 0))
        if onMap(gx, gy) then
            dot(gx, gy, 13, shadow, chartPolygon)
            chartRing(gx, gy, 13, white, 2)
            dot(gx, gy, 4.5, white, chartPolygon)
            reticle(gx, gy, 19, 13, white, chartBox)
        end
    end
    if onMap(x, y) then
        vessel(x, y, hdg, chartPolygon)
    end
end
local function drawMap(b, goal, plotted, hdg)
    box(mx, my, mw, mh, tile)
    surface.SetDrawColor(255, 255, 255, 255)
    if map.body == b then
        if map.pending or map.building then
            drawLayer(overview)
        end
        drawLayer(front)
    end
    -- A quiet reference grid, with brighter marks at the intersections.
    for i = -5, 5 do
        local x = midX + i * 84
        line(x, 0, x, mh, Color(183, 218, 244, 20))
        for j = -3, 3 do
            local y = midY + j * 64
            if i == 0 then
                line(mx, y, mx + mw, y, Color(183, 218, 244, 20))
            end
            reticle(x, y, 3, 0, Color(202, 222, 243, 57))
        end
    end
    drawRoute(b, goal, plotted, hdg)
    local north = mx + 37
    text("N", 21, north, 28, white, 1)
    arrow(north, 55, 0, 0.8, white)
    local unit = map.span * 0.0254 / mh
    local length = 1
    for _, v in ipairs({ 1, 2, 5, 10, 20, 25, 50, 100 }) do
        if v / unit < 119 then
            length = v
        end
    end
    local w = math.floor(length / unit)
    local l = mx + 24
    text(length .. " m", 22, l, mh - 50, white)
    box(l, mh - 27, w, 2, white)
    box(l, mh - 33, 2, 8, white)
    box(l + w - 2, mh - 33, 2, 8, white)
    if grab and grab.dragged then
        if onMap(hotX, hotY) then
            circ(clamp(hotX, 14, mw - 14), clamp(hotY, 14, mh - 14), 10, ice, 2)
        end
    elseif onMap(hotX, hotY) then
        local hx, hy = clamp(hotX, mx + 14, mx + mw - 14), clamp(hotY, 14, mh - 14)
        reticle(hx, hy, 14, 5, white)
        local tx, ty = world(hotX, hotY)
        local p = b:GetPos()
        local range = math.sqrt((p.x - tx) ^ 2 + (p.y - ty) ^ 2) * 0.0254
        local s = one(range) .. " m"
        local len = width(s, 24) + 28
        local ax = clamp(hx, mx + len / 2 + 6, mx + mw - len / 2 - 6)
        local ay = hy < 72 and hy + 43 or hy - 43
        box(ax - len / 2, ay - 19, len, 38, shadow)
        text(s, 24, ax, ay, white, 1)
    end
    mapControls(b, goal, plotted)
    box(mx, 0, 1, mh, dim)
    box(mx + mw - 1, 0, 1, mh, dim)
end

local function warningText(b)
    local status = b:GetNWString("v1_msg", "")
    if status == "RETURN TO LAUNCH" then
        return status
    end
    if status == "DIVERTING TO SAFE SITE" or status == "ALTERNATE SITE" then
        return "SITE ADJUSTED"
    end
    if b:GetNWBool("v1_trim") then
        return "CORRECTING COURSE"
    end
end

-- Time-scaled events, with a single interpolated flight cursor. Guidance
-- submodes (pitch, capture, course correction) never restart the timeline.
local gates = { "LIFTOFF", "ASCENT", "COAST", "FLIP", "BRAKING", "APPROACH", "TOUCHDOWN" }
local progress = include("vectorone/timeline.lua")
local function updateTimeline(b)
    local s = b.v1cursor or {}
    b.v1cursor = s
    progress.update(s, b:GetNWString("v1_timeline", ""), CurTime())
    return s
end

-- Integrate once per game frame even if the pilot looks away from the screen.
hook.Add("Think", "VOne.Timeline", function()
    if IsValid(C.body) then
        updateTimeline(C.body)
    end
end)

-- Stagger captions so even a short turn keeps its true width. Only the
-- text can slide along a row when labels would collide or leave the panel.
local function timeline(s, powered, early)
    local here = progress.gate(s)
    local color = s.mode == "fault" and red or blue
    local x, y, span = 68, 450, C.w - 136
    local cursor = x + span * (s.value or 0) / 6
    footer()
    box(x, y - 1, span, 2, dim)
    box(x, y - 1, cursor - x, 3, color)
    local names, positions, centers, halves = {}, {}, {}, {}
    for row = 1, 2 do
        local edge = 12
        for i = row, #gates, 2 do
            if not (s.skip and s.skip > 0 and i > s.skip and i <= 5) then
                local xx = x + span * (s.marks and s.marks[i] or (i - 1) / 6)
                local name = powered and (i == 3 and "CRUISE" or i == 4 and (early and "DESCENT" or "TURN"))
                    or gates[i]
                local half = width(name, 21) / 2
                names[i], positions[i], halves[i] = name, xx, half
                centers[i] = math.max(xx, edge + half)
                edge = centers[i] + half + 12
            end
        end
        edge = C.w - 12
        for i = #gates + 1 - row, row, -2 do
            if names[i] then
                local xx, half = positions[i], halves[i]
                local cx = math.min(centers[i], edge - half)
                edge = cx - half - 12
                local side = row == 1 and 1 or -1
                local past = i <= here
                local tint = past and color or dim
                line(xx, y + side * 6, cx, y + side * 14, tint)
                dot(xx, y, 6, tint)
                if not past then
                    dot(xx, y, 3.5, dark)
                end
                text(names[i], 21, cx, y + side * 26, i == here and white or past and ice or muted, 1)
            end
        end
    end
    dot(cursor, y, 14, Color(color.r, color.g, color.b, 54))
    dot(cursor, y, 7, white)
    dot(cursor, y, 4, color)
end
local function metric(x, y, title, value, units, n)
    text(title, 25, x, y, muted)
    local w = text(value, n or 45, x, y + 48, white)
    text(units, 24, x + w + 8, y + 54, ice)
end
local function countdown(b)
    local count = clamp(b:GetNWInt("v1_count", 3), 0, 3)
    label("LIFTOFF IN", 504, 63, 1, ice)
    text(fmt("T−00:%02d", count), 124, 504, 188, white, 1)
    -- Sequence the indications on the server countdown. A missing or
    -- late condition holds the following checks, even on a restart.
    local remaining = b:GetNWFloat("v1_time", 3)
    if math.ceil(remaining) ~= count then
        remaining = count
    end
    local elapsed = 3 - remaining
    local previous = true
    local function check(i, ready, title, active, pending)
        local due = elapsed >= 0.55 + (i - 1) * 0.90
        local done = previous and due and ready
        local waiting = previous and not done
        local color = done and blue or waiting and (due and orange or ice) or dim
        local status = done and title or waiting and active or pending
        local center = C.w / 2 + (i - 2) * (C.w - 88) / 3
        local x, y = center - (width(status, 27) + 15) / 2, 344
        circ(x, y, 15, color, 2)
        if done then
            stroke(x - 7, y, x - 2, y + 5, 3, color)
            stroke(x - 2, y + 5, x + 8, y - 6, 3, color)
        elseif waiting then
            dot(x, y, 4, color)
        end
        text(status, 27, x + 30, y, done and white or waiting and color or muted)
        previous = done
    end
    box(44, 287, 920, 1, hair)
    check(1, (b.v1open or 0) < 0.01, "Hatch sealed", "Sealing hatch", "Hatch")
    check(
        2,
        b:GetNWBool("v1_chosen") and b:GetNWString("v1_chart", "") ~= "",
        "Guidance locked",
        "Acquiring route",
        "Guidance"
    )
    local healthy = b:GetNWInt("v1_jets") == 8 and b:GetNWBool("v1_down")
    check(3, healthy, "Systems ready", healthy and "Testing systems" or "Systems hold", "Systems")
    footer()
    action("CANCEL", false)
end
local function landed(b, data)
    if b.v1receipt ~= data then
        b.v1receipt = data
        b.v1readout = flightData.decode(data)
    end
    local values = b.v1readout
    if not values then
        text("Landed", 54, 504, 194, white, 1)
        footer()
        action("NEXT FLIGHT", true)
        return
    end
    local outcome = values[2]
    text("Landed", 54, 38, 53, white)
    local result = outcome == "RETURNED" and "Returned to launch"
        or outcome == "ADJUSTED" and "Adjusted landing site"
        or "Flight complete"
    text(result, 28, 968, 54, outcome == "NOMINAL" and ice or orange, 2)
    box(0, 104, C.w, 2, hair)
    local titles, units = flightData.labels, flightData.units
    for i, name in ipairs(titles) do
        local x = 37 + 244 * ((i - 1) % 4)
        local y = i <= 4 and 157 or 299
        metric(x, y, name, values[i + 2], units[i], 42)
    end
    box(38, 255, 930, 1, hair)
    footer()
    action("NEXT FLIGHT", true)
end
local phaseName = {
    LIFT = "LIFTOFF",
    BOOST = "ASCENT",
    PITCH = "ASCENT",
    COAST = "COAST",
    FLIP = "FLIP",
    BRAKE = "BRAKING",
    CAPTURE = "APPROACH",
    LAND = "LANDING",
    SETTLE = "TOUCHDOWN",
    FAULT = "FLIGHT FAULT",
}
-- Top view, nose up. Bell and outlet order matches the hull in structure.lua.
local ports = {}
local function arcPoint(a, radius)
    return { x = 768 + radius * math.cos(a), y = 39 + radius * math.sin(a) }
end
-- Clockwise from the nose. A positive command exhausts opposite to
-- the thrust axis. Build the eight vent arcs once, outside the draw loop.
for i, channel in ipairs({ -6, 7, 8, 6, 5, -8, -7, -5 }) do
    local segments = {}
    local first = (i - 1) * 45 + 4.5 - 90
    for j = 0, 5 do
        local a, b = math.rad(first + j * 6), math.rad(first + (j + 1) * 6)
        segments[j + 1] = { arcPoint(a, 18), arcPoint(a, 29), arcPoint(b, 29), arcPoint(b, 18) }
    end
    ports[i] = { channel = math.abs(channel), sign = channel > 0 and 1 or -1, segments = segments }
end
local litBell = Color(255, 215, 146)
local litPort = Color(111, 227, 255)
local coldPort = Color(50, 66, 79)
local function engines(b, phase)
    local firing = phase == "FAULT" and 0 or b:GetNWInt("v1_firing", 0)
    box(478, 17, 1, 44, hair)
    text("MAIN", 22, 504, 39, muted)
    for i = 1, 4 do
        local x = 608 + (i < 3 and -14 or 14)
        local y = 39 + ((i == 1 or i == 4) and -14 or 14)
        local sign = flightData.direction(firing, i)
        circ(x, y, 10, sign == 0 and dim or litBell, 2)
        if sign > 0 then
            dot(x, y, 8, litBell)
        elseif sign < 0 then
            box(x - 6, y - 2, 12, 4, litBell)
        end
    end
    text("RCS", 22, 675, 39, muted)
    draw.NoTexture()
    for _, port in ipairs(ports) do
        local hot = flightData.direction(firing, port.channel) == port.sign
        surface.SetDrawColor(hot and litPort or coldPort)
        for _, piece in ipairs(port.segments) do
            surface.DrawPoly(piece)
        end
    end
    arrow(768, 39, 0, 0.51, ice)
    box(829, 17, 1, 44, hair)
end

local function header(b, phase, s)
    local healthy = phase ~= "FAULT" and b:GetNWInt("v1_jets") == 8
    local notice = warningText(b)
    local cruise = b:GetNWBool("v1_powered")
    local title = cruise
            and (phase == "COAST" and "CRUISE" or phase == "FLIP" and (b:GetNWBool("v1_early") and "DESCENT" or "TURN"))
        or phaseName[phase]
        or phase
    label(title, 36, 39, 0, healthy and blue or red)
    if notice and healthy then
        text(notice, 21, 454, 39, orange, 2)
    end
    engines(b, phase)
    local elapsed = s.seconds or 0
    text(fmt("T+ %02d:%02d", math.floor(elapsed / 60), elapsed % 60), 28, 972, 39, white, 2)
    box(0, 78, C.w, 1, hair)
end
local function profile(b, goal)
    local start = b:GetNWVector("v1_start")
    local pos = b:GetPos()
    local delta = goal - start
    delta.z = 0
    local peak = math.max(start.z + 1, start.z + b:GetNWFloat("v1_peak"))
    local floor = math.min(start.z, goal.z)
    local along = clamp((pos - start):Dot(delta) / math.max(1, delta:LengthSqr()), 0, 1)
    local height = 144
    local function altitude(z)
        return 346 - height * clamp((z - floor) / (peak - floor), 0, 1)
    end
    local x, y = 68 + along * 865, altitude(pos.z - 50)
    local finish = altitude(goal.z)
    for i = 0, 3 do
        box(68, 346 - i * height / 3, 865, 1, hair)
    end
    for i = 0, 12 do
        box(68 + 865 * i / 12, 346, 1, 6, dim)
    end
    local data = b:GetNWString("v1_chart", "")
    local sx, sy = 68, altitude(start.z)
    local function segment(px, py, covered)
        if covered > 0 then
            local ex, ey = Lerp(covered, sx, px), Lerp(covered, sy, py)
            if ex > sx + 0.1 then
                polygon(
                    { { x = sx, y = sy }, { x = ex, y = ey }, { x = ex, y = 347 }, { x = sx, y = 347 } },
                    Color(63, 182, 242, 22)
                )
            end
            stroke(sx, sy, ex, ey, 4, blue)
        end
        if covered < 1 then
            -- Anchor the dash pattern to the full segment. Advancing
            -- the cursor only clips the leading dash, never reflows it.
            local n = math.max(1, math.ceil(math.sqrt((px - sx) ^ 2 + (py - sy) ^ 2) / 18))
            for i = math.floor(n * covered), n - 1 do
                local a, c = math.max(i / n, covered), (i + 0.54) / n
                if a < c then
                    stroke(Lerp(a, sx, px), Lerp(a, sy, py), Lerp(c, sx, px), Lerp(c, sy, py), 2.6, muted)
                end
            end
        end
        sx, sy = px, py
    end
    -- The measured vehicle marker can leave the reference. Never use
    -- its lateral position to splice or reorder points in a vertical leg.
    local trip = b:GetNWInt("v1_trip")
    local cursor = b:GetNWFloat("v1_profile", -1)
    local cache = b.v1profile
    if not cache or cache.trip ~= trip or cache.packet ~= data then
        cache = { trip = trip, cursor = cursor }
        b.v1profile = cache
    end
    cache.cursor = Lerp(1 - math.exp(-RealFrameTime() * 20), cache.cursor, math.max(cursor, cache.cursor))
    local points = flightData.path(cache, data)
    if points then
        for i = 0, flightData.last do
            local px = 68 + 865 * points[i].x
            local py = 346 - height * points[i].y
            segment(px, py, clamp(cache.cursor - i + 1, 0, 1))
        end
        segment(933, finish, 0)
    end
    dot(68, altitude(start.z), 6, blue)
    circ(933, finish, 11, white, 2)
    reticle(933, finish, 18, 8, white)
    text("LIFT", 19, 68, 380, muted, 1)
    text("LAND", 19, 933, 380, muted, 1)
    box(x, y, 1, math.max(0, 346 - y), blue)
    if points then
        local function event(i)
            local p = points[i]
            local px, py = 68 + 865 * p.x, 346 - height * p.y
            for j = py + 10, 340, 12 do
                box(px, j, 1, 6, dim)
            end
            dot(px, py, 5, white)
            dot(px, py, 3, dark)
            return px, py
        end
        event(flightData.apex)
        local bx, by = event(flightData.brake)
        -- Place the caption below the incoming path or above the
        -- outgoing path. Keep it inside the plot on a vertical descent.
        local left = bx > 190
        local tx = left and bx - 68 or bx + 68
        local ty = left and by + 23 or math.max(190, by - 23)
        box(tx - 38, ty - 12, 76, 24, dark)
        text("BRAKE", 20, tx, ty, muted, 1)
    end
    dot(x, y, 32, Color(53, 176, 226, 28))
    local tilt = math.asin(clamp(b:GetUp():Dot(delta:GetNormalized()), -1, 1))
    arrow(x, y, tilt, 1.34, dark)
    arrow(x, y, tilt, 1.12, white)
    arrow(x, y, tilt, 0.72, blue)
    metric(42, 108, "GROUND RANGE", one((goal - pos):Length2D() * 0.0254), "m", 39)
    metric(301, 108, "REL ALT", signed((pos.z - 50 - goal.z) * 0.0254), "m", 39)
    metric(563, 108, "APEX RISE", one((peak - start.z) * 0.0254), "m", 39)
    text("TIME TO LAND", 24, 966, 108, muted, 2)
    text(one(b:GetNWFloat("v1_time")) .. " s", 39, 966, 156, white, 2)
end
local function offset(b, goal)
    local p = b:GetPos() - goal
    local yaw = Angle(0, b:GetAngles().y, 0)
    return p:Dot(yaw:Right()), -p:Dot(yaw:Forward()), p:Length2D()
end
-- Port is positive local Y. The four gauges surround the top view
-- in physical order. Positive travel extends a shoe below its neutral height.
local function shoeGauges(b)
    local mask = b:GetNWInt("v1_contacts", 0)
    local count = 0
    for i = 1, 4 do
        local port = i <= 2
        local x = port and 91 or 520
        local y = (i == 1 or i == 4) and 163 or 320
        local active = math.floor(mask / 2 ^ (i - 1)) % 2 == 1
        if active then
            count = count + 1
        end
        local dz = -b:GetNWFloat("v1_leg" .. i, 0)
        local travel = math.Round(dz * 2.54)
        local col = active and ice or muted
        local sx = x + (port and 56 or -56)
        box(sx - 1, y - 28, 3, 56, dim)
        box(sx - 6, y - 2, 13, 3, muted)
        local marker = y + clamp(dz * 0.91, -27, 27)
        box(sx - 7, marker - 2, 15, 5, active and ice or white)
        circ(x, y - 11, 9, col, 2)
        if active then
            dot(x, y - 11, 6, ice)
        end
        text(travel == 0 and "0 cm" or fmt("%+d cm", travel), 22, x, y + 18, col, 1)
    end
    return count
end
local function landing(b, goal)
    local x, y, r = 317, 243, 125
    local u, v, d = offset(b, goal)
    local scale = math.min(12, 104 / math.max(0.01, d))
    reticle(x, y, r + 16, 12, dim)
    for i = 1, 3 do
        circ(x, y, r * i / 3, i == 3 and muted or dim, i == 3 and 2 or 1)
    end
    for i = 0, 35 do
        local a = i * math.pi / 18
        local sn, cs = math.sin(a), math.cos(a)
        local l = i % 9 == 0 and 16 or 7
        stroke(x + r * cs, y + r * sn, x + (r - l) * cs, y + (r - l) * sn, 1.6, muted)
    end
    circ(x, y, 16, white, 2)
    reticle(x, y, 25, 11, white)
    local vel = b:GetVelocity()
    local px, py = x + u * scale, y + v * scale
    local yaw = Angle(0, b:GetAngles().y, 0)
    local lead = math.min(0.35 * scale, 57 / math.max(1, vel:Length2D()))
    stroke(px, py, px + vel:Dot(yaw:Right()) * lead, py - vel:Dot(yaw:Forward()) * lead, 3, blue)
    vessel(px, py, 0)
    text("ALIGNMENT", 20, 28, 109, muted)
    text("LEG TRIM", 20, 558, 109, muted, 2)
    local contacts = shoeGauges(b)
    local slope = b:GetNWFloat("v1_slope")
    text("SLOPE", 25, 824, 128, muted)
    text(one(slope) .. "°", 39, 824, 176, white)
    box(585, 79, 1, 329, hair)
    metric(
        627,
        128,
        "OFFSET",
        d > 39.37 and one(d * 0.0254) or fmt("%.0f", d * 2.54),
        d > 39.37 and "m" or "cm",
        54
    )
    metric(627, 248, "SINK RATE", one(math.max(0, -vel.z) * 0.0254), "m/s", 39)
    metric(824, 248, "DRIFT", one(vel:Length2D() * 0.0254), "m/s", 39)
    box(627, 341, 342, 1, hair)
    local n = 0
    for i = 1, 4 do
        if IsValid(b:GetNWEntity("v1_pad" .. i)) then
            n = n + 1
        end
    end
    local deployed = n == 4 and (b.v1gear or 0) > 0.99
    local mode = contacts > 0 and "SETTLING"
        or not deployed and "DEPLOYING"
        or slope > 7 and "PRECISION"
        or slope > 3 and "LEVELING"
        or "GEAR DOWN"
    text(mode, 23, 627, 374, (contacts > 0 or deployed) and muted or orange)
    text(fmt("CONTACT   %d / 4", contacts), 24, 968, 374, contacts == 4 and ice or white, 2)
end

-- Only mark a site the pilot can see. Check the viewport before entering
-- 3D2D, where ToScreen would use the display's transform.
local function blocksView(e)
    return e ~= LocalPlayer() and not e:GetNWBool("v1_part") and not IsValid(e:GetNWEntity("v1_parent"))
end
-- The world trace cannot see the console, including its camera strip.
local function behindPanel(ray, screen)
    if not screen or not screen.center then
        return false
    end
    local normal = screen.plane:Up()
    local denom = ray:Dot(normal)
    if math.abs(denom) <= 0.001 then
        return false
    end
    local t = (screen.center - C.eye):Dot(normal) / denom
    if t <= 0 or t >= 1 then
        return false
    end
    local hit = C.eye + ray * t - screen.center
    return math.abs(hit:Dot(screen.plane:Forward())) <= screen.w * C.units / 2 + screen.rim
        and math.abs(hit:Dot(screen.plane:Right())) <= screen.h * C.units / 2 + screen.rim
end
local function visibleTarget(b)
    local phase = stage(b)
    if phase == "READY" or phase == "COUNT" or phase == "FAULT" or not b:GetNWBool("v1_chosen") then
        return
    end
    local goal = b:GetNWVector("v1_goal")
    local ray = b:WorldToLocal(goal) - C.eye
    local depth = ray:Dot(C.look:Forward())
    if depth <= 0 or not C.throughGlass or not C.throughGlass(ray) then
        return
    end
    local viewport = goal:ToScreen()
    if
        not viewport.visible
        or viewport.x < 0
        or viewport.x >= ScrW()
        or viewport.y < 0
        or viewport.y >= ScrH()
    then
        return
    end
    if behindPanel(ray, C.screen) then
        return
    end
    -- Aim just above the ground so the landing surface does not hide itself.
    local tr = util.TraceLine({
        start = b:LocalToWorld(C.eye),
        endpos = goal + Vector(0, 0, 1),
        mask = MASK_VISIBLE,
        filter = blocksView,
    })
    if tr.Hit or tr.StartSolid then
        return
    end
    local scale = 35 / 0.039 / depth
    return 800 + ray:Dot(C.look:Right()) * scale, 450 - ray:Dot(C.look:Up()) * scale, goal
end

-- Transparent combiner inside the front pane. A dark keyline keeps the
-- instruments legible across both bright sky and shadowed terrain.
local function projectGlass(b, hdg, xTarget, yTarget, target)
    local a, v = b:GetAngles(), b:GetVelocity()
    local key = Color(1, 11, 17, 185)
    local tint = Color(180, 238, 255, 248)
    local function ink(s, n, x, y, c, align)
        draw.SimpleTextOutlined(s, font[n], x, y, c or white, align or 1, 1, 2, key)
    end
    local function tick(x, y, w, h, c)
        box(x - 1, y - 1, w + 2, h + 2, key)
        box(x, y, w, h, c or tint)
    end
    -- Heading tape and track index. No opaque panel covers the sightline.
    for k = -5, 5 do
        local d = (math.floor(hdg / 5) + k) * 5
        local x = 800 + (d - hdg) * 6
        if math.abs(x - 800) <= 137 then
            tick(x - 1, 132, 2, d % 15 == 0 and 12 or 6)
        end
    end
    tick(798, 123, 4, 22, white)
    ink(angle(hdg), 32, 800, 102)
    local function tape(side, name, value, unit, step)
        local x = 800 + side * 393
        local align = side < 0 and 0 or 2
        local tx = x - side * 31
        ink(name, 22, tx, 258, tint, align)
        ink(one(value), 45, tx, 300, white, align)
        ink(unit, 22, tx, 337, tint, align)
        tick(x - 1, 241, 2, 116)
        local v0 = value / step
        for j = math.max(0, math.ceil(v0 - 3)), math.floor(v0 + 3) do
            local y = 299 + (v0 - j) * 19
            local w = j % 5 == 0 and 15 or 8
            tick(x + (side > 0 and 0 or -w), y - 1, w, 2)
        end
        tick(x + (side > 0 and -15 or 2), 297, 13, 4, white)
    end
    tape(-1, "ALT AGL", b:GetNWFloat("v1_alt") * 0.0254, "m", 5)
    tape(1, "GROUND", v:Length2D() * 0.0254, "m/s", 2)
    ink("V/S  " .. signed(v.z * 0.0254) .. " m/s", 26, 442, 384, white, 0)
    ink("PITCH  " .. signed(a.p) .. "°", 22, 1158, 384, tint, 2)
    ink("ROLL  " .. signed(a.r) .. "°", 22, 1158, 421, tint, 2)
    if not target then
        return
    end
    local x, y = xTarget, yTarget
    for i = 0, 3 do
        local t = i * math.pi / 2
        local sx, sy = math.cos(t) * 18, math.sin(t) * 18
        stroke(x + sx, y + sy, x - sy, y + sx, 5, key)
        stroke(x + sx, y + sy, x - sy, y + sx, 2.4, tint)
    end
    -- Keep the range clear of the heading and air data tapes.
    if x > 570 and x < 1030 and y > 205 then
        ink(one((b:GetPos() - target):Length2D() * 0.0254) .. " m", 25, x, y - 40, ice)
    end
end
local function drawScreen(b, hdg)
    local phase = stage(b)
    local goal = b:GetNWVector("v1_goal", b:GetPos())
    box(0, 0, C.w, C.h, dark)
    local data = review(b)
    if data then
        landed(b, data)
    elseif phase == "READY" then
        drawMap(b, goal, b:GetNWBool("v1_planned"), hdg)
    elseif phase == "COUNT" then
        countdown(b)
    else
        local s = updateTimeline(b)
        header(b, phase, s)
        if phase == "CAPTURE" or phase == "LAND" or phase == "SETTLE" then
            landing(b, goal)
        elseif phase == "FAULT" then
            text("Flight interrupted", 48, 504, 213, white, 1)
            text(b:GetNWString("v1_msg", "FLIGHT FAULT"), 30, 504, 284, red, 1)
        else
            profile(b, goal)
        end
        timeline(s, b:GetNWBool("v1_powered"), b:GetNWBool("v1_early"))
    end
    C.drawFeeds(font[20])
end

local function display(b, origin, a, scale, fn, ...)
    cam.Start3D2D(b:LocalToWorld(origin), b:LocalToWorldAngles(a), scale)
    local ok, err = pcall(fn, ...)
    cam.End3D2D()
    if not ok and C.lastError ~= err then
        C.lastError = err
        print("[Vector One] " .. tostring(err))
    end
end
hook.Add("PostDrawTranslucentRenderables", "VOne.Panels", function(depth, sky)
    if depth or sky or C.mapping or C.feed then
        return
    end
    local b = C.seated()
    if not IsValid(b) or b ~= C.body then
        return
    end
    local hdg = (90 - b:GetAngles().y) % 360
    if not looking() then
        project(b, C.screen)
        hotX, hotY = pointer(b, gui.MousePos())
        if grab and grab.dragged and not onMap(hotX, hotY) then
            hotX, hotY = -1, -1
        end
    else
        hotX, hotY = -1, -1
        projection.body = nil
    end
    display(b, C.screen.origin, C.screen.plane, C.units, drawScreen, b, hdg)
    do
        local f = C.look:Forward()
        local a = C.look:Right():AngleEx(-f)
        local origin = C.eye + f * 35 - (a:Forward() * 800 + a:Right() * 450) * 0.039
        display(b, origin, a, 0.039, projectGlass, b, hdg, visibleTarget(b))
    end
end)
