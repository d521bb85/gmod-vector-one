-- Physical 3D2D navigation console. Map coordinates are world X and Y.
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
    return {
        origin = p,
        angles = a,
        fov = math.max(84, math.deg(2 * math.atan(0.502 * ScrW() / ScrH()))),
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

local terrain = include("vectorone/terrain.lua")
local map = { x = 0, y = 0, span = 360, pending = true, topo = false }
local mapSize = 1024
local mx, my, mw, mh = 0, 0, 616, 414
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
-- Project all four corners before Start3D2D. Undo perspective on the
-- horizontal axis, since the outer edge is closer to the pilot.
local function project(b, screen, mx0, my0)
    local p = screen.center
    local x = screen.plane:Forward() * C.w * C.units * 0.5
    local y = screen.plane:Right() * C.h * C.units * 0.5
    local function point(v)
        return b:LocalToWorld(v):ToScreen()
    end
    local a, d = point(p - x - y), point(p + x - y)
    local l, r = point(p - x + y), point(p + x + y)
    if not a.visible or not d.visible or d.x - a.x < 1 then
        return
    end
    local t = (mx0 - a.x) / (d.x - a.x)
    if t < 0 or t > 1 then
        return
    end
    local top, bottom = Lerp(t, a.y, d.y), Lerp(t, l.y, r.y)
    if bottom <= top or my0 < top or my0 > bottom then
        return
    end
    local left = (p - x - C.eye):Dot(C.look:Forward())
    local right = (p + x - C.eye):Dot(C.look:Forward())
    return C.w * t * left / Lerp(t, right, left), C.h * (my0 - top) / (bottom - top)
end
local function pointer(b)
    local x, y = gui.MousePos()
    local u, v = project(b, C.screen, x, y)
    return u or -1, v or -1
end
-- Controls and map use the same local pixel coordinates as the frame.
local buttons = {
    { 378, 423, 68, 60 },
    { 306, 423, 68, 60 },
    { 226, 423, 68, 60 },
    { 10, 423, 205, 60 },
    { 646, 383, 332, 80 },
    { 476, 423, 132, 60 },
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
        elseif k == 6 then
            C.hudOff = not C.hudOff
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
    box(0, mh, mw, C.h - mh, dark)
    box(0, mh, mw, 2, hair)
    for k = 1, 4 do
        local r = buttons[k]
        local x, y = r[1] + r[3] * 0.5, r[2] + r[4] * 0.5
        local col = h == k and dark or white
        if h == k then
            box(r[1], r[2], r[3], r[4], ice)
        end
        if k < 3 then
            box(x - 12, y - 1.5, 24, 3, col)
            if k == 1 then
                box(x - 1.5, y - 12, 3, 24, col)
            end
        elseif k == 3 then
            circ(x, y, 10, col, 2)
            reticle(x, y, 17, 10, col)
            dot(x, y, 2.4, col)
        else
            x = r[1] + 30
            for _, s in ipairs({ -1, 1 }) do
                stroke(x + s * 15, y - 4, x, y - 12, 2.6, col)
                stroke(x + s * 15, y - 4, x, y + 4, 2.6, col)
                stroke(x + s * 15, y + 4, x, y + 12, 2.6, col)
            end
            text(map.topo and "TERRAIN" or "SATELLITE", 26, x + 29, y, col)
        end
    end
    box(218, 435, 2, 36, hair)
    box(462, 435, 2, 36, hair)
    local toggle = buttons[6]
    if h == 6 then
        box(toggle[1], toggle[2], toggle[3], toggle[4], ice)
    end
    text("HUD", 26, 495, 453, h == 6 and dark or white)
    local lit = not C.hudOff
    local col = h == 6 and dark or lit and blue or dim
    box(555, 451, 32, 4, col)
    dot(lit and 587 or 555, 453, 9, col)
    if h and h ~= 5 then
        local names = {
            "Zoom in",
            "Zoom out",
            "Center vehicle",
            map.topo and "Satellite view" or "Terrain view",
            "",
            lit and "Hide instruments" or "Show instruments",
        }
        local s = names[h]
        local w = width(s, 24) + 34
        local x = clamp(buttons[h][1] + buttons[h][3] * 0.5, w / 2 + 6, mw - w / 2 - 6)
        box(x - w / 2, mh - 51, w, 42, shadow)
        text(s, 24, x, mh - 31, white, 1)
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
    for i = -3, 3 do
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
    text(length .. " m", 22, l, mh - 50, white)
    box(l, mh - 27, w, 2, white)
    box(l, mh - 33, 2, 8, white)
    box(l + w - 2, mh - 33, 2, 8, white)
    if ready and onMap(hotX, hotY) then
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
    mapControls()
    box(mx, 0, 1, mh, dim)
    box(mx + mw - 1, 0, 1, mh, dim)
end
local function launch(available, hover)
    local r = buttons[5]
    local x, y, w, h = r[1], r[2], r[3], r[4]
    local ink = available and dark or muted
    box(x, y, w, h, available and (hover and white or blue) or tile)
    text("LAUNCH", 36, x + w / 2, y + h / 2, ink, 1)
end
local function warningText(b, healthy, ready, planned)
    local status = b:GetNWString("v1_msg", "")
    if not healthy then
        return "CHECK THRUSTERS"
    end
    if
        ready
        and not planned
        and status ~= ""
        and status ~= "READY FOR FLIGHT"
        and status ~= "LANDED  /  READY"
    then
        return status
    elseif status == "SITE CHANGED" then
        return status
    elseif status == "DIVERTING TO SAFE SITE" or status == "ALTERNATE SITE" then
        return "SITE ADJUSTED"
    elseif status == "RETURN TO LAUNCH" then
        return status
    elseif not ready and b:GetNWBool("v1_trim") then
        return "CORRECTING COURSE"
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
    local x, y, dy = 655, 100, 45
    box(x - 1.5, y, 3, dy * 6, dim)
    if active then
        box(x - 1.5, y, 3, v * dy, color)
    end
    for i, name in ipairs(gates) do
        local yy = y + (i - 1) * dy
        local skipped = (s.skip or 0) > 0 and i > s.skip and i <= 5
        local done = i < here and not skipped
        local lit = i == here
        dot(x, yy, 11, dark)
        dot(x, yy, lit and 9 or 7, (lit or done) and color or dim)
        if not done then
            dot(x, yy, lit and 5 or 4, dark)
        end
        text(name, 26, x + 24, yy, lit and white or done and ice or muted)
    end
    if active then
        dot(x, y + dy * v, 13, Color(color.r, color.g, color.b, 35))
        dot(x, y + dy * v, 6, color)
        dot(x, y + dy * v, 3.8, white)
    end
    text(clock, 30, 978, 37, (active or count) and white or muted, 2)
end

local function guidance(b, phase, goal, planned)
    local ready = phase == "READY"
    local healthy = b:GetNWInt("v1_jets") == 8 and phase ~= "FAULT"
    local warning = warningText(b, healthy, ready, planned)
    local range = (goal - b:GetPos()):Length2D() * 0.0254
    local function rule(y)
        box(646, y, 332, 2, hair)
    end
    local function message(s, y, ink)
        text(s, width(s, 30) > 352 and (width(s, 26) > 355 and 21 or 26) or 30, 812, y, ink, 1)
    end
    rule(71)
    if ready then
        label("FLIGHT PLAN", 646, 38, 0, white)
        local lit = planned and healthy
        dot(968, 38, 7, lit and blue or not healthy and red or dim)
        if planned then
            local function row(name, value, y)
                text(name, 30, 646, y, muted)
                text(value, 39, 978, y, white, 2)
            end
            row("Distance", one(range) .. " m", 130)
            rule(183)
            row("Apex rise", one(b:GetNWFloat("v1_peak") * 0.0254) .. " m", 237)
            rule(292)
            if not warning then
                message("Trajectory locked", 339, ice)
            end
        else
            local col = warning and (healthy and orange or red) or ice
            dot(812, 177, 49, tile)
            circ(812, 177, 26, col, 2)
            reticle(812, 177, 36, 21, col)
            dot(812, 177, 7, col)
            if not warning then
                message("Select a landing site", 277, white)
            end
        end
        launch(lit, hovered(hotX, hotY) == 5)
    else
        label("FLIGHT", 646, 38, 0, white)
        timeline(b)
        local function field(name, value, y)
            label(name, 978, y, 2)
            text(value, 36, 978, y + 40, white, 2)
        end
        field("TIME LEFT", one(b:GetNWFloat("v1_time")) .. " s", 126)
        field("RANGE", one(range) .. " m", 256)
        rule(411)
        if phase == "FAULT" then
            warning = "FLIGHT FAULT"
        elseif phase == "COUNT" then
            warning = "COUNTDOWN"
        elseif not warning then
            message("Autopilot active", 452, ice)
        end
    end
    if warning then
        local ink = phase == "COUNT" and ice or healthy and orange or red
        message(warning, ready and (planned and 339 or 277) or 452, ink)
    end
    box(mw, 0, 2, C.h, dim)
end

-- Transparent combiner inside the front pane. A dark keyline keeps the
-- instruments legible across both bright sky and shadowed terrain.
local function projectGlass(b, hdg)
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
end
local function drawScreen(b, hdg)
    local phase = stage(b)
    local ready = phase == "READY"
    local planned = b:GetNWBool("v1_planned")
    local plotted = b:GetNWBool("v1_chosen") and (planned or not ready)
    local goal = b:GetNWVector("v1_goal", b:GetPos())
    box(0, 0, C.w, C.h, dark)
    drawMap(b, goal, ready, plotted, hdg)
    guidance(b, phase, goal, planned)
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
    if depth or sky or C.mapping then
        return
    end
    local b = C.seated()
    if not IsValid(b) or b ~= C.body then
        return
    end
    local hdg = (90 - b:GetAngles().y) % 360
    if not looking() then
        hotX, hotY = pointer(b)
    else
        hotX, hotY = -1, -1
    end
    display(b, C.screen.origin, C.screen.plane, C.units, drawScreen, b, hdg)
    if not C.hudOff then
        local f = C.look:Forward()
        local a = C.look:Right():AngleEx(-f)
        local origin = C.eye + f * 35 - (a:Forward() * 800 + a:Right() * 450) * 0.039
        display(b, origin, a, 0.039, projectGlass, b, hdg)
    end
end)
