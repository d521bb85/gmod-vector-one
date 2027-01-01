-- Physical 3D2D navigation console. Map coordinates are world X and Y.
if not CLIENT then
    return
end
local C = VectorOneView
if not C then
    return
end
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

-- The single map is a height survey, independent of the player's PVS.
local terrain = include("vectorone/terrain.lua")
local map = { x = 0, y = 0, span = 360, pending = true }
local mx, my, mw, mh = 0, 0, C.w, 408
local midX, midY = mw / 2, mh / 2
local cols, rows = 252, 102
local rt = GetRenderTarget("vone_terrain_wide_v1", 1024, 512)
local imageMat = CreateMaterial("vone_terrain_wide_v1_mat", "UnlitGeneric", {
    ["$basetexture"] = rt:GetName(),
    ["$vertexcolor"] = 1,
    ["$vertexalpha"] = 1,
    ["$ignorez"] = 0,
    ["$nolod"] = 1,
})
local function pixel(p)
    local px = midX + (p.x - map.x) * mh / map.span
    local py = midY - (p.y - map.y) * mh / map.span
    return clamp(px, 20, mw - 20), clamp(py, 20, mh - 20), px < 0 or px > mw or py < 0 or py > mh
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
local surveyMask = bit.bor(MASK_SOLID_BRUSHONLY, CONTENTS_WATER, CONTENTS_WINDOW)
local function scan(y, step)
    local prev
    local size = step * 4
    local heightPixels = math.min(size, mh - y * 4)
    for x = 0, cols - 1, step do
        local u, v = world(x * 4 + size / 2, y * 4 + heightPixels / 2)
        local tr = terrain.column(map.survey, u, v, surveyMask)
        local height = tr.HitPos.z
        local normal = tr.HitNormal
        local light = clamp(0.62 + 0.28 * normal.z + 0.20 * normal.y + 0.12 * normal.x, 0.4, 1)
        local k = clamp(0.19 + (height - map.survey.origin.z) / math.max(600, map.span * 0.3), 0, 1)
        local r, g, b = 38 + 120 * k, 62 + 121 * k, 81 + 123 * k
        if tr.MatType == MAT_GRASS or tr.MatType == MAT_DIRT then
            r, g, b = 34 + 54 * k, 72 + 74 * k, 77 + 69 * k
        end
        if bit.band(tr.Contents or 0, CONTENTS_WATER) ~= 0 then
            r, g, b = 13, 47, 77
        end
        if prev and math.abs(prev - height) > map.span * 0.012 then
            light = light * 0.63
        end
        if tr.StartSolid or tr.HitSky or not tr.Hit then
            r, g, b = 12, 23, 35
        end
        prev = height
        surface.SetDrawColor(r * light, g * light, b * light, 255)
        surface.DrawRect(x * 4, y * 4, size, heightPixels)
    end
end
local function review(b)
    local report = b:GetNWString("v1_report", "")
    if report ~= "" and b.v1reviewed ~= report and stage(b) == "READY" and not b:GetNWBool("v1_planned") then
        return report
    end
end
hook.Add("RenderScene", "VOne.Survey", function()
    local b = C.body
    if not IsValid(b) or (not b:GetNWBool("v1_test") and EyePos():DistToSqr(b:GetPos()) > 1500 ^ 2) then
        return
    end
    local mode = stage(b)
    -- Cancelling a countdown should preserve the current chart and zoom.
    -- Defer the next survey until the landing report is dismissed.
    if mode ~= "READY" or review(b) then
        if mode ~= "COUNT" then
            map.body = nil
        end
        return
    end
    local deadline = SysTime() + 0.0016
    if map.body ~= b then
        map.survey = terrain.survey(b:GetPos())
        map.body = b
        move(terrain.frame(map.survey, mw / mh, surveyMask))
    end
    if not map.pending and map.row >= rows then
        return
    end
    render.PushRenderTarget(rt)
    if map.pending then
        render.Clear(12, 21, 32, 255, true, true)
        map.row, map.step = 0, 4
        map.pending = false
    end
    render.OverrideAlphaWriteEnable(true, false)
    cam.Start2D()
    local function batch()
        -- Preview at 1/16 of the sample count, then refine in place.
        -- Yield between rows on slower machines and stop when cached.
        for _ = 1, 8 do
            scan(map.row, map.step)
            map.row = map.row + map.step
            if map.row >= rows then
                if map.step == 1 then
                    break
                end
                map.row, map.step = 0, 1
            end
            if SysTime() >= deadline then
                break
            end
        end
    end
    local ok, err = pcall(batch)
    cam.End2D()
    render.OverrideAlphaWriteEnable(false, false)
    render.PopRenderTarget()
    if not ok then
        map.row = rows
        print("[Vector One] Survey: " .. tostring(err))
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
local function drawMap(b, goal, plotted, hdg)
    box(mx, my, mw, mh, tile)
    surface.SetDrawColor(255, 255, 255, 255)
    surface.SetMaterial(imageMat)
    surface.DrawTexturedRectUV(mx, my, mw, mh, 0, 0, mw / 1024, mh / 512)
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
    if onMap(hotX, hotY) then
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

local function timeline(s)
    local here = progress.gate(s)
    local v = s.value or 0
    local color = s.mode == "fault" and red or blue
    local x, y, dx = 68, 435, 144
    footer()
    box(x, y - 1, dx * 6, 2, dim)
    box(x, y - 1, dx * v, 3, color)
    for i, name in ipairs(gates) do
        local xx = x + (i - 1) * dx
        local skipped = (s.skip or 0) > 0 and i > s.skip and i <= 5
        local past = i <= here and not skipped
        dot(xx, y, 7, past and color or dim)
        if not past then
            dot(xx, y, 4.2, dark)
        end
        text(name, 21, xx, y + 31, skipped and dim or i == here and white or past and ice or muted, 1)
    end
    dot(x + dx * v, y, 15, Color(color.r, color.g, color.b, 54))
    dot(x + dx * v, y, 7, white)
    dot(x + dx * v, y, 4, color)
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
local function header(b, phase, s)
    local healthy = phase ~= "FAULT" and b:GetNWInt("v1_jets") == 8
    local notice = warningText(b)
    local title = phaseName[phase] or phase
    label(title, 36, 39, 0, healthy and blue or red)
    if notice and healthy then
        text(notice, 24, 504, 39, orange, 1)
    end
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
    local function altitude(z)
        return 346 - 171 * clamp((z - floor) / (peak - floor), 0, 1)
    end
    local x, y = 68 + along * 865, altitude(pos.z - 50)
    local finish = altitude(goal.z)
    for i = 0, 3 do
        box(68, 346 - i * 57, 865, 1, hair)
    end
    for i = 0, 12 do
        box(68 + 865 * i / 12, 346, 1, 6, dim)
    end
    local data = b:GetNWString("v1_chart", "")
    local sx, sy = 68, altitude(start.z)
    local function segment(px, py, past)
        if past then
            if px > sx + 0.1 then
                polygon(
                    { { x = sx, y = sy }, { x = px, y = py }, { x = px, y = 347 }, { x = sx, y = 347 } },
                    Color(63, 182, 242, 22)
                )
            end
            stroke(sx, sy, px, py, 4, blue)
        else
            local n = math.max(1, math.ceil(math.sqrt((px - sx) ^ 2 + (py - sy) ^ 2) / 18))
            for i = 0, n - 1 do
                local a, c = i / n, (i + 0.54) / n
                stroke(Lerp(a, sx, px), Lerp(a, sy, py), Lerp(c, sx, px), Lerp(c, sy, py), 2.6, muted)
            end
        end
        sx, sy = px, py
    end
    local joined = false
    b.v1profile = b.v1profile or {}
    local points = flightData.path(b.v1profile, data)
    if points then
        for i = 0, flightData.last do
            local px = 68 + 865 * points[i].x
            local py = 346 - 171 * points[i].y
            if not joined and (px > x or (px == x and py < y and along < 0.1)) then
                segment(x, y, true)
                joined = true
            end
            if joined and px == x and py > y and along < 0.1 then
                py = y
            end
            segment(px, py, not joined)
            if i == flightData.apex or i == flightData.brake then
                for j = py + 10, 340, 12 do
                    box(px, j, 1, 6, dim)
                end
                dot(px, py, 5, white)
                dot(px, py, 3, dark)
                if i == flightData.apex then
                    text(
                        "APEX   " .. one((peak - start.z) * 0.0254) .. " m",
                        22,
                        clamp(px, 360, 642),
                        130,
                        muted,
                        1
                    )
                else
                    text("BRAKE", 20, px + 12, math.max(197, py - 36), muted, 1)
                end
            end
        end
    end
    if not joined then
        segment(x, y, true)
    end
    segment(933, finish, false)
    dot(68, altitude(start.z), 6, blue)
    circ(933, finish, 11, white, 2)
    reticle(933, finish, 18, 8, white)
    text("LIFT", 19, 68, 380, muted, 1)
    text("LAND", 19, 933, 380, muted, 1)
    box(x, y, 1, math.max(0, 346 - y), blue)
    dot(x, y, 32, Color(53, 176, 226, 28))
    local tilt = math.asin(clamp(b:GetUp():Dot(delta:GetNormalized()), -1, 1))
    arrow(x, y, tilt, 1.34, dark)
    arrow(x, y, tilt, 1.12, white)
    arrow(x, y, tilt, 0.72, blue)
    metric(42, 121, "RANGE", one((goal - pos):Length2D() * 0.0254), "m", 39)
    text("TIME TO LAND", 24, 966, 121, muted, 2)
    text(one(b:GetNWFloat("v1_time")) .. " s", 39, 966, 169, white, 2)
end
local function offset(b, goal)
    local p = b:GetPos() - goal
    local yaw = Angle(0, b:GetAngles().y, 0)
    return p:Dot(yaw:Right()), -p:Dot(yaw:Forward()), p:Length2D()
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
    vessel(px, py, 0, false)
    text("ALIGNMENT", 20, 28, 115, muted)
    text("TOP VIEW", 20, 28, 373, muted)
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
    text("GEAR", 23, 627, 374, muted)
    local deployed = n == 4 and (b.v1gear or 0) > 0.99
    text(deployed and "DOWN   4 / 4" or "DEPLOYING", 24, 968, 374, deployed and ice or orange, 2)
end

-- Only mark a site the pilot can see. Check the viewport before entering
-- 3D2D, where ToScreen would use the display's transform.
local function blocksView(e)
    return e ~= LocalPlayer() and not e:GetNWBool("v1_part") and not IsValid(e:GetNWEntity("v1_parent"))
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
    -- The articulating console is a rendered mesh without a collision hull.
    local screen = C.screen
    local normal = screen.plane:Up()
    local denom = ray:Dot(normal)
    if math.abs(denom) > 0.001 then
        local t = (screen.center - C.eye):Dot(normal) / denom
        if t > 0 and t < 1 then
            local hit = C.eye + ray * t - screen.center
            if
                math.abs(hit:Dot(screen.plane:Forward())) <= C.w * C.units / 2 + 0.38
                and math.abs(hit:Dot(screen.plane:Right())) <= C.h * C.units / 2 + 0.38
            then
                return
            end
        end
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
        timeline(s)
    end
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
    do
        local f = C.look:Forward()
        local a = C.look:Right():AngleEx(-f)
        local origin = C.eye + f * 35 - (a:Forward() * 800 + a:Right() * 450) * 0.039
        display(b, origin, a, 0.039, projectGlass, b, hdg, visibleTarget(b))
    end
end)
