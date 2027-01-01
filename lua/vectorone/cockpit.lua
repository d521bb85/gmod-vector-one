-- Physical 3D2D displays. Map coordinates are world X and Y.
if not CLIENT then
    return
end
local C = VectorOneView
if not C then
    return
end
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
for _, size in ipairs({ 18, 19, 20, 21, 22, 24, 26, 28, 30, 32, 34, 36, 39, 42, 45, 48, 54, 60, 64, 70, 78 }) do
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
        w = w + width(s:sub(i, i), 20) + 1.4
    end
    x = x - (align or 0) * (w - 1.4) / 2
    for i = 1, #s do
        local c = s:sub(i, i)
        text(c, 20, x, y, col or muted)
        x = x + width(c, 20) + 1.4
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
local function stroke(x1, y1, x2, y2, w, col)
    local x, y = x2 - x1, y2 - y1
    local len = math.sqrt(x * x + y * y)
    if len < 0.01 then
        return
    end
    local a, b = -y * w * 0.5 / len, x * w * 0.5 / len
    polygon({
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
local function dot(x, y, r, col)
    local p = {}
    for i = 0, 31 do
        local a = i * math.pi / 16
        p[#p + 1] = { x = x + r * math.cos(a), y = y + r * math.sin(a) }
    end
    polygon(p, col)
end
local function reticle(x, y, r, g, col)
    box(x - r, y - 1, r - g, 2, col)
    box(x + g, y - 1, r - g, 2, col)
    box(x - 1, y - r, 2, r - g, col)
    box(x - 1, y + g, 2, r - g, col)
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
local function metric(s, unit, n, x, y)
    text(s, n, x, y, white)
    text(unit, 22, x + width(s, n) + 9, y + n * 0.19, muted)
end
local function stage(b)
    return b:GetNWString("v1_phase", "READY")
end
local gazeX, gazeY = 0, 0
local function looking()
    return math.abs(gazeX) + math.abs(gazeY) > 0.3 or input.IsKeyDown(KEY_LALT)
end
local function camera(b)
    local p = b:LocalToWorld(C.eye)
    local a = b:LocalToWorldAngles(C.look)
    if looking() then
        a:RotateAroundAxis(a:Up(), -gazeX)
        a:RotateAroundAxis(a:Right(), -gazeY)
    end
    return { origin = p, angles = a, fov = 84, znear = 1, drawviewer = false }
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

local terrain = include("vectorone/terrain.lua")
local map = { x = 0, y = 0, span = 360, pending = true, topo = false }
local mapSize = 1024
local mx, my, mw, mh = 352, 0, 736, 510
local midX, midY = mx + mw / 2, my + mh / 2
local crop = (1 - mh / mw) * 0.5
local rt = GetRenderTarget("vone_nav_raw_4", mapSize, mapSize)
local mono = GetRenderTarget("vone_nav_chart_4", mapSize, mapSize)
local grade = CreateMaterial("vone_grade_4", Material("pp/colour"):GetShader(), { ["$fbtexture"] = rt:GetName() })
local imageMat = CreateMaterial("vone_chart_4", "UnlitGeneric", {
    ["$basetexture"] = mono:GetName(),
    ["$vertexcolor"] = 1,
    ["$vertexalpha"] = 1,
    ["$ignorez"] = 0,
    ["$nolod"] = 1,
})
local function pixel(p)
    local px = midX + (p.x - map.x) * mh / map.span
    local py = midY - (p.y - map.y) * mh / map.span
    return clamp(px, mx + 20, mx + mw - 20),
        clamp(py, my + 20, my + mh - 20),
        px < mx or px > mx + mw or py < my or py > my + mh
end
local function world(x, y)
    return map.x + (x - midX) * map.span / mh, map.y - (y - midY) * map.span / mh
end
local function move(x, y, range)
    local bounds = terrain.bounds()
    map.x = clamp(x, bounds.low.x, bounds.high.x)
    map.y = clamp(y, bounds.low.y, bounds.high.y)
    map.span = clamp(range, 360, bounds.span)
    map.pending = true
end
local function redrawMap()
    local h = map.span * 0.5 * mw / mh
    local s = map.survey
    local cameraZ = math.min(s.top - 4, s.origin.z + math.max(1750, map.span * 0.5))
    local here = Vector(map.x, map.y, s.origin.z)
    local roof = terrain.ceiling(here)
    if roof > here.z + 50 then
        cameraZ = math.min(cameraZ, roof - 12)
    end
    render.PushRenderTarget(rt)
    render.Clear(29, 35, 47, 255, true, true)
    render.OverrideAlphaWriteEnable(true, false)
    C.mapping = true
    local ok, err = pcall(render.RenderView, {
        origin = Vector(map.x, map.y, cameraZ),
        angles = Angle(90, 90, 0),
        x = 0,
        y = 0,
        w = mapSize,
        h = mapSize,
        znear = 3,
        zfar = math.max(512, cameraZ - s.box.low.z + 32),
        drawhud = false,
        drawviewmodel = false,
        drawmonitors = false,
        dopostprocess = false,
        ortho = { left = -h, right = h, top = -h, bottom = h },
    })
    C.mapping = false
    render.OverrideAlphaWriteEnable(false, false)
    render.PopRenderTarget()
    -- Isolate the chart grade from the player's screen and postprocess settings.
    render.PushRenderTarget(mono)
    render.Clear(9, 17, 26, 255, true, true)
    render.OverrideAlphaWriteEnable(true, false)
    grade:SetTexture("$fbtexture", rt)
    grade:SetFloat("$pp_colour_colour", 0.08)
    grade:SetFloat("$pp_colour_contrast", 1.14)
    grade:SetFloat("$pp_colour_brightness", 0.02)
    render.SetMaterial(grade)
    render.DrawScreenQuad()
    render.OverrideAlphaWriteEnable(false, false)
    render.PopRenderTarget()
    if not ok then
        print("[Vector One] Map: " .. tostring(err))
        map.topo = true
    end
    map.pending = false
    map.rows = {}
    map.row = 0
end
-- Range scan gives a second, height-coded view, including areas outside the camera PVS.
local function scanRow()
    local y = map.row
    local row = {}
    for x = 0, 105 do
        local u, v = world(mx + (x + 0.5) * mw / 106, my + (y + 0.5) * mh / 90)
        local tr = terrain.column(map.survey, u, v, bit.bor(MASK_SOLID_BRUSHONLY, CONTENTS_WATER, CONTENTS_WINDOW))
        local z = tr.HitPos.z
        local water = bit.band(tr.Contents or 0, CONTENTS_WATER) ~= 0
        local n = clamp(0.65 + 0.2 * tr.HitNormal.z + 0.13 * tr.HitNormal.x + 0.2 * tr.HitNormal.y, 0.35, 1)
        local k = clamp(0.24 + (z - map.survey.origin.z) / math.max(500, map.span * 0.32), 0, 1)
        local col = Color((39 + 135 * k) * n, (72 + 128 * k) * n, (91 + 124 * k) * n)
        if tr.MatType == MAT_GRASS or tr.MatType == MAT_DIRT then
            col = Color(39 * n, 98 * n, 94 * n)
        end
        if water then
            col = Color(20, 59, 103)
        end
        if tr.StartSolid or tr.HitSky or not tr.Hit then
            col = dark
        end
        local last = row[#row]
        if last and last.col.r == col.r and last.col.g == col.g and last.col.b == col.b then
            last.w = last.w + mw / 106
        else
            row[#row + 1] = { x = mx + x * mw / 106, w = mw / 106 + 0.5, col = col }
        end
    end
    map.rows[y + 1] = row
    map.row = y + 1
end
hook.Add("RenderScene", "VOne.Survey", function()
    if C.mapping or not IsValid(C.body) or EyePos():DistToSqr(C.body:GetPos()) > 1500 ^ 2 then
        return
    end
    local b = C.body
    local ready = stage(b) == "READY"
    if map.body ~= b or (ready and not map.ready) then
        local p = b:GetPos()
        map.survey = terrain.survey(p)
        local scale = map.body ~= b and map.survey.span or map.span
        map.body = b
        move(p.x, p.y, scale)
    end
    map.ready = ready
    if map.pending then
        redrawMap()
    end
    if map.row and map.row < 90 and map.topo then
        for _ = 1, 3 do
            if map.row < 90 then
                scanRow()
            end
        end
    end
end)
local function inRect(x, y, l, t, w, h)
    return x >= l and x < l + w and y >= t and y < t + h
end
local hotX, hotY = -1, -1
local function pointer(b)
    local mx0, my0 = gui.MousePos()
    -- The camera is fixed normal to the panel. Project with the active view
    -- before Start3D2D so screen size, aspect ratio and FOV stay in sync.
    local center = b:LocalToWorld(C.panel)
    local a = b:LocalToWorldAngles(C.pa)
    local p = center:ToScreen()
    local edge = (center + (a:Forward() * C.w + a:Right() * C.h) * C.units * 0.5):ToScreen()
    local dx, dy = edge.x - p.x, edge.y - p.y
    if not p.visible or dx < 1 or dy < 1 then
        return -1, -1
    end
    return (1 + (mx0 - p.x) / dx) * C.w * 0.5, (1 + (my0 - p.y) / dy) * C.h * 0.5
end
-- These bounds are shared by drawing, hover testing and network input.
local buttons = {
    { 1016, 438, 54, 54 },
    { 962, 438, 54, 54 },
    { 898, 438, 54, 54 },
    { 834, 438, 54, 54 },
    {
        1118,
        410,
        292,
        76,
    },
}
local function hovered(x, y)
    for k, r in ipairs(buttons) do
        if inRect(x, y, r[1], r[2], r[3], r[4]) then
            return k
        end
    end
end
local function onMap(x, y)
    return inRect(x, y, mx, my, mw, mh) and not inRect(x, y, 826, 430, 252, 71)
end
local function click(b, x, y, right)
    local k = hovered(x, y)
    if k then
        if right then
            return
        end
        local p = b:GetPos()
        if k == 1 then
            move(map.x, map.y, map.span / 1.65)
        elseif k == 2 then
            move(map.x, map.y, map.span * 1.65)
        elseif k == 3 then
            move(p.x, p.y, map.span)
        elseif k == 4 then
            map.topo = not map.topo
        elseif k == 5 and stage(b) == "READY" and b:GetNWBool("v1_planned") and b:GetNWInt("v1_jets") == 8 then
            net.Start("VOne.Go")
            net.SendToServer()
        end
    elseif onMap(x, y) then
        local u, v = world(x, y)
        if right then
            move(u, v, map.span)
            return
        end
        if stage(b) ~= "READY" then
            return
        end
        -- Reject off-world clicks before packing signed 16-bit coordinates.
        -- An explicit invalid pick clears the previous server-side selection.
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
hook.Add("Think", "VOne.Input", function()
    local b = C.seated()
    if not b then
        if C.cursor then
            gui.EnableScreenClicker(false)
            C.cursor = false
        end
        hotX, hotY = -1, -1
        gazeX, gazeY = 0, 0
        return
    end
    if
        gui.IsGameUIVisible()
        or gui.IsConsoleVisible()
        or vgui.CursorVisible() and IsValid(g_SpawnMenu) and g_SpawnMenu:IsVisible()
    then
        return
    end
    if not C.cursor then
        C.cursor = true
        gui.EnableScreenClicker(true)
        leftDown, rightDown = true, true
        map.pending = true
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
    if not looking() and (l and not leftDown or r and not rightDown) then
        click(b, hotX, hotY, r)
    end
    leftDown, rightDown = l, r
end)
local function mapControls()
    local h = hovered(hotX, hotY)
    for k = 1, 4 do
        local r = buttons[k]
        local x, y = r[1] + 27, r[2] + 27
        local col = h == k and dark or white
        box(r[1], r[2], 54, 54, h == k and ice or shadow)
        if k < 3 then
            box(x - 11, y - 1, 22, 2, col)
            if k == 1 then
                box(x - 1, y - 11, 2, 22, col)
            end
        elseif k == 3 then
            circ(x, y, 8, col, 2)
            reticle(x, y, 14, 9, col)
            dot(x, y, 2.4, col)
        else
            stroke(x - 13, y - 3, x, y - 10, 2, col)
            stroke(x, y - 10, x + 13, y - 3, 2, col)
            stroke(x - 13, y - 3, x, y + 4, 2, col)
            stroke(x, y + 4, x + 13, y - 3, 2, col)
            stroke(x - 13, y + 4, x, y + 11, 2, col)
            stroke(x, y + 11, x + 13, y + 4, 2, col)
        end
    end
    if h and h < 5 then
        local names = { "Zoom in", "Zoom out", "Center vehicle", map.topo and "Satellite" or "Terrain" }
        local s = names[h]
        local w = width(s, 20) + 28
        box(1070 - w, 395, w, 35, shadow)
        text(s, 20, 1056, 412, white, 2)
    end
end
local function arrow(x, y, a, s, col)
    local cs, sn = math.cos(a), math.sin(a)
    local function pos(i, j)
        return { x = x + s * (i * cs - j * sn), y = y + s * (j * cs + i * sn) }
    end
    polygon({ pos(0, -16), pos(12, 13), pos(0, 7) }, col)
    polygon({ pos(0, -16), pos(0, 7), pos(-12, 13) }, col)
end
local function vessel(x, y, a, off)
    local rad = math.rad(a)
    if not off then
        dot(x, y, 25, Color(53, 170, 248, 43))
        circ(x, y, 25, Color(133, 222, 255, 140))
    end
    arrow(x, y, rad, 1.32, shadow)
    arrow(x, y, rad, 1, blue)
    arrow(x, y, rad, 0.61, white)
end
local function drawMap(b, goal, ready, plotted, hdg)
    box(mx, my, mw, mh, tile)
    if map.topo and map.row == 90 then
        for i, row in ipairs(map.rows) do
            for _, r in ipairs(row) do
                box(r.x, my + (i - 1) * mh / 90, r.w, math.ceil(mh / 90), r.col)
            end
        end
    else
        surface.SetDrawColor(107, 151, 192, 255)
        surface.SetMaterial(imageMat)
        surface.DrawTexturedRectUV(mx, my, mw, mh, 0, crop, 1, 1 - crop)
        box(mx, my, mw, mh, Color(6, 19, 32, 63))
    end
    -- A quiet reference grid, with brighter marks at the intersections.
    for i = -4, 4 do
        local x = midX + i * 80
        line(x, 0, x, mh, Color(183, 218, 244, 20))
        for j = -3, 3 do
            local y = midY + j * 80
            if i == 0 then
                line(mx, y, mx + mw, y, Color(183, 218, 244, 20))
            end
            reticle(x, y, 3, 0, Color(202, 222, 243, 57))
        end
    end
    local x, y, off = pixel(b:GetPos())
    local gx, gy = pixel(goal)
    if plotted then
        local sx, sy = pixel(b:GetNWVector("v1_start"))
        local wx, wy, hidden = pixel(b:GetNWVector("v1_wanted"))
        if not hidden and math.abs(wx - gx) + math.abs(wy - gy) > 3 then
            reticle(wx, wy, 8, 1, orange)
            line(wx, wy, gx, gy, orange)
        end
        stroke(sx, sy, gx, gy, 2, Color(146, 203, 234, 130))
        stroke(x, y, gx, gy, 5, shadow)
        stroke(x, y, gx, gy, 2.4, blue)
        dot(gx, gy, 13, shadow)
        circ(gx, gy, 13, white, 2)
        dot(gx, gy, 4.5, white)
        reticle(gx, gy, 19, 13, white)
    end
    vessel(x, y, hdg, off)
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
    text(length .. " m", 19, l, 452, white)
    box(l, 475, w, 2, white)
    box(l, 469, 2, 8, white)
    box(l + w - 2, 469, 2, 8, white)
    if ready and onMap(hotX, hotY) then
        local hx, hy = clamp(hotX, mx + 14, mx + mw - 14), clamp(hotY, 14, mh - 14)
        reticle(hx, hy, 14, 5, white)
        local tx, ty = world(hotX, hotY)
        local s = fmt("X %d     Y %d", math.Round(tx), math.Round(ty))
        local len = width(s, 19) + 25
        local ax, ay = clamp(hx, mx + len * 0.5 + 6, mx + mw - len * 0.5 - 6), hy < 72 and hy + 39 or hy - 39
        box(ax - len * 0.5, ay - 16, len, 32, shadow)
        text(s, 19, ax, ay, white, 1)
    end
    mapControls()
    box(mx, 0, 1, mh, dim)
    box(mx + mw - 1, 0, 1, mh, dim)
end
local function attitude(a)
    local x, y, R = 176, 340, 78
    local sn, cs = math.sin(math.rad(a.r)), math.cos(math.rad(a.r))
    local shift = clamp(-a.p * 1.22, -R + 5, R - 5)
    local function onDial(u, v)
        return x + cs * u - sn * v, y + sn * u + cs * v
    end
    dot(x, y, R, Color(10, 18, 27))
    local pts = {}
    local theta = math.asin(shift / R)
    for i = 0, 48 do
        local t = theta + (math.pi - theta * 2) * i / 48
        local xx, yy = onDial(math.cos(t) * R, math.sin(t) * R)
        pts[#pts + 1] = { x = xx, y = yy }
    end
    polygon(pts, Color(28, 57, 79))
    circ(x, y, R, dim)
    for i = -6, 6 do
        local t = math.rad(i * 10)
        local d = i % 3 == 0 and 11 or 5
        stroke(
            x + math.sin(t) * (R + 4),
            y - math.cos(t) * (R + 4),
            x + math.sin(t) * (R + d + 4),
            y - math.cos(t) * (R + d + 4),
            2,
            i % 3 == 0 and white or dim
        )
    end
    local ix, iy = onDial(0, -R - 2)
    local lx, ly = onDial(-6, -R + 8)
    local rx, ry = onDial(6, -R + 8)
    polygon({ { x = ix, y = iy }, { x = rx, y = ry }, { x = lx, y = ly } }, blue)
    for i = -7, 7 do
        local v = i * 20 + shift
        if math.abs(v) < R - 4 then
            local u = i == 0 and math.sqrt(R * R - v * v) - 2 or i % 2 == 0 and 29 or 15
            local ax, ay = onDial(-u, v)
            local bx, by = onDial(u, v)
            stroke(ax, ay, bx, by, i == 0 and 2.4 or 1.4, i == 0 and blue or muted)
        end
    end
    for _, dir in ipairs({ -1, 1 }) do
        stroke(x + dir * 56, y, x + dir * 21, y, 4, white)
        stroke(x + dir * 21, y, x + dir * 16, y + 7, 4, white)
    end
    dot(x, y, 5, dark)
    dot(x, y, 2.7, white)
end
local function instruments(b)
    local a, v = b:GetAngles(), b:GetVelocity()
    label("ALTITUDE AGL", 30, 33)
    metric(one(b:GetNWFloat("v1_alt") * 0.0254), "m", 70, 28, 85)
    box(30, 134, 291, 1, hair)
    label("VERTICAL", 30, 164)
    label("GROUND", 192, 164)
    metric(signed(v.z * 0.0254), "m/s", 39, 28, 201)
    metric(one(v:Length2D() * 0.0254), "m/s", 39, 190, 201)
    box(30, 231, 291, 1, hair)
    attitude(a)
    label("PITCH", 30, 437)
    text(signed(a.p) .. "°", 36, 28, 474, white)
    label("ROLL", 321, 437, 2)
    text(signed(a.r) .. "°", 36, 323, 474, white, 2)
end
local function compass(hdg, target)
    local x, y = 1264, 129
    label("HEADING", x, 33, 1)
    text(angle(hdg), 54, x, 82, white, 1)
    local directions = { [0] = "N", [90] = "E", [180] = "S", [270] = "W" }
    for i = math.ceil((hdg - 52) / 5), math.floor((hdg + 52) / 5) do
        local xx = x + (i * 5 - hdg) * 2.65
        local major = i % 3 == 0
        box(xx - 1, y, 2, major and 14 or 6, major and muted or dim)
        if i % 6 == 0 then
            local d = (i * 5) % 360
            text(directions[d] or tostring(d), 19, xx, y + 34, directions[d] and white or muted, 1)
        end
    end
    polygon({ { x = x - 6, y = y - 15 }, { x = x + 6, y = y - 15 }, { x = x, y = y - 4 } }, blue)
    if target then
        local d = math.AngleDifference(target, hdg)
        local xx = x + clamp(d, -51, 51) * 2.65
        if math.abs(d) <= 51 then
            box(xx - 1, y - 2, 3, 20, blue)
        else
            text(d > 0 and "›" or "‹", 34, xx, y + 3, blue, 1)
        end
    end
end
local function launch(available, hover)
    local r = buttons[5]
    local x, y, w, h = r[1], r[2], r[3], r[4]
    local ink = available and dark or muted
    box(x, y, w, h, available and (hover and white or blue) or tile)
    text("LAUNCH", 28, x + w * 0.5, y + h * 0.5, ink, 1)
end
local function nav(b, hdg, ready, plotted, planned, phase, goal)
    local p = b:GetPos()
    local status = b:GetNWString("v1_msg", "")
    local healthy = b:GetNWInt("v1_jets") == 8 and phase ~= "FAULT"
    local actual = goal - p
    local target = plotted and (90 - b:GetNWFloat("v1_heading")) % 360 or nil
    if plotted and (status == "DIVERTING TO SAFE SITE" or status == "RETURN TO LAUNCH") then
        target = (90 - actual:Angle().y) % 360
    end
    compass(hdg, target)
    box(1118, 191, 292, 1, hair)
    local warning
    if not healthy then
        warning = "CHECK THRUSTERS"
    elseif
        ready
        and not planned
        and status ~= ""
        and status ~= "READY FOR FLIGHT"
        and status ~= "LANDED  /  READY"
    then
        warning = status
    elseif status == "SITE CHANGED" then
        warning = "SITE CHANGED"
    elseif status == "DIVERTING TO SAFE SITE" or status == "ALTERNATE SITE" then
        warning = "SITE ADJUSTED"
    elseif status == "RETURN TO LAUNCH" then
        warning = "RETURN TO LAUNCH"
    elseif not ready and b:GetNWBool("v1_trim") then
        warning = "CORRECTING COURSE"
    end
    if plotted then
        label("RANGE", 1118, 224)
        metric(one(actual:Length2D() * 0.0254), "m", 48, 1116, 269)
        label("BEARING", 1410, 224, 2)
        text(angle(target), 39, 1410, 271, ice, 2)
        label("APEX RISE", 1118, 332)
        text(one(b:GetNWFloat("v1_peak") * 0.0254) .. " m", 30, 1410, 330, white, 2)
    else
        label("POSITION", 1118, 224)
        text("X", 22, 1118, 270, muted)
        text(math.Round(p.x), 34, 1410, 270, white, 2)
        text("Y", 22, 1118, 324, muted)
        text(math.Round(p.y), 34, 1410, 324, white, 2)
    end
    if warning then
        text(warning, width(warning, 20) > 292 and 18 or 20, 1264, 380, healthy and orange or red, 1)
    elseif ready and not planned then
        text("Select a landing site", 24, 1264, 379, ice, 1)
    end
    if ready then
        launch(planned and healthy, hovered(hotX, hotY) == 5)
    else
        box(1118, 409, 292, 1, hair)
        if phase == "FAULT" then
            text("FLIGHT FAULT", 28, 1264, 454, red, 1)
        elseif phase == "COUNT" then
            text("COUNTDOWN", 26, 1264, 454, blue, 1)
        else
            label("TIME LEFT", 1118, 456)
            text(one(b:GetNWFloat("v1_time")) .. " s", 39, 1410, 452, white, 2)
        end
    end
end
-- Stable event positions, with a single interpolated flight cursor. Guidance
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

local function timeline(b)
    local s = updateTimeline(b)
    local count = s.mode == "count"
    local idle = not s.trip or s.mode == "idle"
    local fault = s.mode == "fault"
    local v = s.value or 0
    local active = not idle and not count
    local here = progress.gate(s)
    local elapsed = s.seconds or 0
    local clock = fmt("T+ %02d:%02d", math.floor(elapsed / 60), elapsed % 60)
    if count then
        clock = fmt("T− 00:%02d", clamp(elapsed, 0, 3))
    elseif idle then
        clock = "T− 00:00"
    end
    local color = fault and red or blue
    box(0, mh, C.w, 1, dim)
    label("FLIGHT TIME", 30, 545)
    text(clock, 32, 28, 585, (active or count) and white or muted)
    box(188, 539, 1, 57, hair)
    local start, dx, y = 268, 180, 548
    local cx = start + dx * v
    box(start, y - 1, dx * 6, 3, dim)
    if active then
        box(start, y - 1, dx * v, 3, color)
    end
    for i, name in ipairs(gates) do
        local x = start + (i - 1) * dx
        local skipped = (s.skip or 0) > 0 and i > s.skip and i <= 5
        local done = i < here and not skipped
        local lit = i == here
        dot(x, y, 10, dark)
        dot(x, y, lit and 9 or 6.5, (lit or done) and color or muted)
        if not done then
            dot(x, y, lit and 5 or 4, dark)
        end
        label(name, x, 588, 1, lit and (fault and red or white) or done and ice or muted)
    end
    if active then
        dot(cx, y, 13, Color(color.r, color.g, color.b, 35))
        dot(cx, y, 6, color)
        dot(cx, y, 3.8, white)
    end
end
function C.draw(b)
    local phase = stage(b)
    local ready = phase == "READY"
    local planned = b:GetNWBool("v1_planned")
    local plotted = b:GetNWBool("v1_chosen") and (planned or not ready)
    local goal = b:GetNWVector("v1_goal", b:GetPos())
    local hdg = (90 - b:GetAngles().y) % 360
    box(0, 0, C.w, C.h, dark)
    drawMap(b, goal, ready, plotted, hdg)
    instruments(b)
    nav(b, hdg, ready, plotted, planned, phase, goal)
    timeline(b)
end
hook.Add("PostDrawTranslucentRenderables", "VOne.Panels", function(depth, sky)
    local b = C.body
    if depth or sky or not IsValid(b) or C.mapping or EyePos():DistToSqr(b:GetPos()) > 1100 ^ 2 then
        return
    end
    local a = b:LocalToWorldAngles(C.pa)
    local center = b:LocalToWorld(C.panel)
    if (EyePos() - center):Dot(a:Up()) < 0 then
        return
    end
    local origin = center - (a:Forward() * C.w + a:Right() * C.h) * C.units * 0.5
    if C.seated() == b and not looking() then
        hotX, hotY = pointer(b)
    else
        hotX, hotY = -1, -1
    end
    cam.Start3D2D(origin, a, C.units)
    local ok, err = pcall(C.draw, b)
    cam.End3D2D()
    if not ok and C.lastError ~= err then
        C.lastError = err
        print("[Vector One] " .. tostring(err))
    end
end)
