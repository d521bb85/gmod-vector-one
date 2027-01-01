-- Client geometry for the Vector One demonstrator. All dimensions in Source units.
if not CLIENT then
    return
end
VectorOneView = VectorOneView or {}
local C = VectorOneView
local vec = Vector
local X, Y, Z = vec(1, 0, 0), vec(0, 1, 0), vec(0, 0, 1)
local steel = Color(109, 131, 144)
local black = Color(19, 26, 34)
local deep = Color(35, 47, 63)
local function radial(a)
    return vec(math.cos(a), math.sin(a), 0)
end
local function shade(col, f)
    return Color(math.min(255, col.r * f), math.min(255, col.g * f), math.min(255, col.b * f), 255)
end
local dots = Material("sprites/light_glow02_add")
local function hideInternals(e)
    local p = LocalPlayer()
    if not IsValid(p) or p:InVehicle() then
        return
    end
    local gun = p:GetActiveWeapon()
    if IsValid(gun) and gun:GetClass() == "gmod_tool" and p:GetEyeTrace().Entity == e then
        e:AddWorldTip()
    end
end
local cushion = Material("models/debug/debugwhite")
local function drawSeat(seat)
    if LocalPlayer():GetVehicle() == seat then
        return
    end
    local rr, gg, bb = render.GetColorModulation()
    render.SetColorModulation(0.135, 0.19, 0.235)
    render.MaterialOverride(cushion)
    seat:DrawModel()
    render.MaterialOverride(nil)
    render.SetColorModulation(rr, gg, bb)
end
function C.scan()
    if C.scanAt and C.scanAt > RealTime() then
        return
    end
    C.scanAt = RealTime() + 0.45
    for _, jet in ipairs(ents.FindByClass("gmod_wire_thruster")) do
        if jet:GetNWInt("v1_jet", 0) > 0 then
            jet.RenderOverride = hideInternals
            if not jet.v1tip then
                jet.v1tip = jet.DrawWorldTip
                jet.DrawWorldTip = function(self)
                    local gun = LocalPlayer():GetActiveWeapon()
                    if IsValid(gun) and gun:GetClass() == "gmod_tool" and self.v1tip then
                        self:v1tip()
                    end
                end
            end
        end
    end
    if IsValid(C.body) and C.body:GetNWBool("v1_body") then
        local seat = C.body:GetNWEntity("v1_chair")
        if IsValid(seat) then
            seat.RenderOverride = drawSeat
        end
        return
    end
    C.body = nil
    for _, e in ipairs(ents.FindByClass("prop_physics")) do
        if e:GetNWBool("v1_body") then
            C.body = e
            break
        end
    end
end
hook.Add("Think", "VOne.Scan", C.scan)
function C.seated()
    local ply = LocalPlayer()
    if not IsValid(ply) then
        return
    end
    local seat = ply:GetVehicle()
    if not IsValid(seat) then
        return
    end
    local b = seat:GetNWEntity("v1_parent")
    if IsValid(b) then
        return b
    end
end
C.eye = vec(-21, 0, 68)
C.look = Angle(-51, 0, 0)
C.panel = C.eye + C.look:Forward() * 38 - C.look:Up() * 5.45
C.pa = C.look:Right():AngleEx(-C.look:Forward())
C.units = 0.042
C.w, C.h = 1440, 626
-- A pressure cabin above an octagonal equipment bay. All coordinates are
-- relative to the original physics frame, including the pilot's viewpoint.
local panes = CreateMaterial("vone_lander_glass", "UnlitGeneric", {
    ["$basetexture"] = "vgui/white",
    ["$vertexcolor"] = "1",
    ["$vertexalpha"] = "1",
    ["$translucent"] = "1",
    ["$nocull"] = "1",
})
local paintMat = CreateMaterial("vone_lander_panels", "UnlitGeneric", {
    ["$basetexture"] = "vgui/white",
    ["$vertexcolor"] = "1",
    ["$nocull"] = "1",
})
local pearl = Color(193, 201, 207)
local pearlShade = Color(148, 157, 166)
local gasket = Color(18, 23, 29)
local alloy = Color(99, 109, 119)
local ceramic = Color(209, 214, 220)
local edge = Color(52, 59, 64)
local function vertex(p, c)
    mesh.Position(p)
    mesh.Color(c.r, c.g, c.b, c.a or 255)
    mesh.TexCoord(0, 0, 0)
    mesh.AdvanceVertex()
end
local function panel(a, b, c, d, ca, cb, cc, cd)
    vertex(a, ca)
    vertex(b, cb)
    vertex(c, cc)
    vertex(a, ca)
    vertex(c, cc)
    vertex(d, cd)
end
local windows = {}
local function bake()
    local faces = {}
    windows = {}
    local function face(a, b, c, d, col, finish)
        faces[#faces + 1] = { a, b, c, d, col, finish or col }
    end
    local function coat(col, t, f)
        return shade(col, (0.895 + 0.128 * math.cos(t + 1.23) + 0.042 * math.cos(t * 2 - 0.55)) * (f or 1))
    end
    local function shellStrip(lo, hi, n, col, f, first, last)
        for k = first or 0, (last or n) - 1 do
            local a, c = 2 * math.pi * k / n, 2 * math.pi * (k + 1) / n
            local u, v = radial(a), radial(c)
            face(
                u * lo[1] + Z * lo[2],
                v * lo[1] + Z * lo[2],
                v * hi[1] + Z * hi[2],
                u * hi[1] + Z * hi[2],
                coat(col, a, f),
                coat(col, c, f)
            )
        end
    end
    local function turned(rows, n)
        for i = 1, #rows - 1 do
            shellStrip(rows[i], rows[i + 1], n, rows[i][3], rows[i][4])
        end
    end
    -- Recessed engine deck and a single continuous dark belt around the bay.
    turned({ { 0, -21.5, black }, { 36, -21.5, deep }, { 42, -19, black }, { 42, -12, gasket } }, 48)
    local function section(r, h, z)
        return {
            vec(r, -h, z),
            vec(r, h, z),
            vec(h, r, z),
            vec(-h, r, z),
            vec(-r, h, z),
            vec(-r, -h, z),
            vec(-h, -r, z),
            vec(h, -r, z),
        }
    end
    local bay = {
        { 0, 0, -18, gasket },
        { 46, 24, -18, deep },
        { 50, 25, -15, black },
        { 52, 25, -12, pearl },
        { 52, 25, 15, gasket },
        { 52, 25, 19, edge },
        { 50, 24, 21, pearl },
        { 46, 24, 22, pearl },
        { 0, 0, 22, pearl },
    }
    for j = 1, #bay - 1 do
        local low, high = section(unpack(bay[j], 1, 3)), section(unpack(bay[j + 1], 1, 3))
        for i = 1, 8 do
            local k = i % 8 + 1
            local color = bay[j][4]
            if j == 4 and i % 2 == 0 then
                color = gasket
            end
            face(low[i], low[k], high[k], high[i], coat(color, (i - 1) * math.pi / 4))
        end
    end
    -- The four pale service doors have one chamfer, a shadow gap and a latch.
    for i = 0, 3 do
        local t = math.pi * i * 0.5
        local d, r = radial(t), radial(t + math.pi * 0.5)
        local function inset(y, z, sections)
            local function corner(v, a, c)
                return d * v[1] + r * (y + v[2] * a) + Z * (z + v[3] * c)
            end
            for k = 1, #sections - 1 do
                local a, b = sections[k], sections[k + 1]
                for _, m in ipairs({ -1, 1 }) do
                    face(corner(a, m, -1), corner(a, m, 1), corner(b, m, 1), corner(b, m, -1), coat(a[4], t, 0.81))
                    face(
                        corner(a, -1, m),
                        corner(a, 1, m),
                        corner(b, 1, m),
                        corner(b, -1, m),
                        coat(a[4], t, m == 1 and 1.05 or 0.6)
                    )
                end
            end
            local v = sections[#sections]
            face(corner(v, -1, -1), corner(v, 1, -1), corner(v, 1, 1), corner(v, -1, 1), coat(v[4], t))
        end
        inset(
            0,
            1.5,
            { { 51.96, 24, 13.4, pearlShade }, { 53.1, 23.2, 12.85, pearl }, { 54.5, 22.35, 12.1, ceramic } }
        )
        inset(
            0,
            -1.7,
            { { 54.45, 12.8, 6.45, pearlShade }, { 55.05, 12.4, 6.2, pearlShade }, { 55.7, 11.9, 5.75, pearl } }
        )
        inset(0, -7.2, { { 55.71, 2.4, 0.51, edge } })
    end
    turned({
        { 0, 21, gasket },
        { 34, 21, gasket },
        { 32, 24, black },
        { 30, 26, deep },
        { 30, 30, black },
        { 34, 31, edge },
        { 39.5, 35, pearlShade },
        { 40.25, 36, pearl },
        { 40.25, 51, pearlShade },
        { 40.25, 51.32, pearl },
        { 38, 51.32, pearl },
    }, 48)
    turned({
        { 0, 34, gasket },
        { 37.6, 34, deep },
        { 39.1, 36, deep },
        { 39.1, 51.32, deep },
        { 37.8, 51.32, gasket },
    }, 48)
    -- Shared cabin surface, with a swept sill and black-framed forward panes.
    local function belt(k, j)
        local t = k * math.pi / 6
        local v = radial(t)
        local edgeFactor = math.min(1, math.abs(k) / 3)
        local sill = 54 + edgeFactor ^ 4 * 14
        local flare = math.max(0, math.cos(t))
        local r, z
        if j == 1 then
            r, z = 40.25, 51.32
        elseif j == 2 then
            r, z = 40.25, sill
        elseif j == 3 then
            r, z = 40.25 + flare * 5, 88
        elseif j == 4 then
            r, z = 40.25 + flare * 5, 90
        elseif j == 5 then
            r, z = 34, 106
        elseif j == 6 then
            r, z = 29.2, 111.7
        elseif j == 7 then
            r, z = 27, 113
        elseif j == 8 then
            r, z = 25.2, 113
        else
            r, z = 0, 113
        end
        return v * r + Z * z
    end
    local function framed(a, b, c, d, idx)
        local function reduce(u, v)
            return LerpVector(v, LerpVector(u, a, b), LerpVector(u, d, c))
        end
        local s = idx == 1 and 0.055 or 0.105
        local x, y = idx == 1 and 0.07 or 0.13, idx == 1 and 0.067 or 0.11
        local q = { reduce(s, x), reduce(1 - s, x), reduce(1 - s, 1 - y), reduce(s, 1 - y) }
        local p = { a, b, c, d }
        for m = 1, 4 do
            local n = m % 4 + 1
            face(p[m], p[n], q[n], q[m], gasket)
        end
        windows[#windows + 1] = { pts = q, side = (a.y + b.y) * 0.5, main = idx == 1 }
    end
    for k = -6, 5 do
        local t = (k + 0.5) * math.pi / 6
        local front = k >= -3 and k < 3
        for j = 1, 8 do
            local a, b, c, d = belt(k, j), belt(k + 1, j), belt(k + 1, j + 1), belt(k, j + 1)
            if j == 8 then
                windows[#windows + 1] = { pts = { a, b, c, d }, side = 0 }
            elseif j == 2 and front then
                framed(a, b, c, d, 1)
            elseif j == 4 and k >= -2 and k < 2 then
                framed(a, b, c, d, 2)
            else
                local col = (j == 3 or j == 7) and gasket or j >= 6 and ceramic or pearl
                face(a, b, c, d, coat(col, t, j >= 4 and 1.04 or 1))
                if j < 7 then
                    local function lining(p)
                        return vec(p.x * 0.974, p.y * 0.974, p.z - (j >= 4 and 0.55 or 0))
                    end
                    face(lining(a), lining(b), lining(c), lining(d), j == 3 and gasket or deep)
                end
            end
        end
    end
    local obj = Mesh()
    mesh.Begin(obj, MATERIAL_TRIANGLES, #faces * 2)
    for _, q in ipairs(faces) do
        panel(q[1], q[2], q[3], q[4], q[5], q[6], q[6], q[5])
    end
    mesh.End()
    return obj
end
local function hatch(b)
    local p = LocalPlayer()
    if not IsValid(p) then
        return
    end
    local q = b:WorldToLocal(p:EyePos())
    local board = b:GetNWString("v1_phase") == "READY"
        and not p:InVehicle()
        and q:Length() < 114
        and not b:GetNWBool("v1_test")
    if board and (b.v1open or 0) < 0.01 then
        b.v1door = q.y > 0 and 1 or -1
    end
    b.v1open = math.Approach(b.v1open or 0, board and 1 or 0, FrameTime() * 1.75)
end
local function glazing(b)
    if #windows == 0 then
        return
    end
    local eye = b:WorldToLocal(EyePos())
    local inside = C.seated() == b or eye:Distance(Z * 72) < 38
    render.SetMaterial(panes)
    mesh.Begin(MATERIAL_TRIANGLES, #windows * 2)
    for _, entry in ipairs(windows) do
        local q = entry.pts
        local a, d, c, f = q[1], q[2], q[3], q[4]
        local n = (d - a):Cross(f - a):GetNormalized()
        local mid = (a + c) * 0.5
        local outward = n:Dot((eye - mid):GetNormalized())
        local strength = math.max(0, n:Dot(vec(0.55, -0.69, 0.47))) ^ 8
        local rim = (1 - math.abs(outward)) ^ 2
        local lo = Color(10, 18, 24, 176 + rim * 53)
        local hi = Color(53 + strength * 72, 66 + strength * 70, 78 + strength * 69, 195 + rim * 44)
        if inside then
            lo = Color(57, 111, 146, 8)
            hi = Color(107, 163, 199, 13)
        elseif outward < 0 then
            lo, hi = Color(9, 18, 23, 222), Color(14, 26, 39, 218)
        end
        if entry.main and math.abs(entry.side) > 24 and entry.side * (b.v1door or 1) > 0 then
            local r = (b.v1open or 0) * 0.95
            a = LerpVector(r, a, f)
            d = LerpVector(r, d, c)
        end
        panel(b:LocalToWorld(a), b:LocalToWorld(d), b:LocalToWorld(c), b:LocalToWorld(f), lo, lo, hi, hi)
    end
    mesh.End()
end
-- Soft contact shading follows the brush directly under the bay and shoes.
-- The physics cube otherwise casts a hard, square shadow through the nozzles.
local function contactShadow(p, radius, clearance, opacity)
    local tr = util.TraceLine({ start = p + Z * 6, endpos = p - Z * (clearance + 2), mask = MASK_SOLID_BRUSHONLY })
    if not tr.Hit or tr.StartSolid or tr.HitNormal.z < 0.92 then
        return
    end
    local h = math.max(p.z - tr.HitPos.z, 0)
    local a = math.Round(opacity * math.Clamp(1 - h / clearance, 0, 1))
    if a < 2 then
        return
    end
    local n = tr.HitNormal
    local u = n:Cross(Y):GetNormalized()
    local v = n:Cross(u)
    local c = tr.HitPos + n * 0.17
    local dark = Color(1, 4, 8, a)
    local soft = Color(1, 4, 8, a * 0.67)
    local clear = Color(1, 4, 8, 0)
    local k = radius * (1 + 0.3 * h / clearance)
    local function point(j)
        local t = math.pi * j / 12
        return (u * math.cos(t) + v * math.sin(t)) * k
    end
    mesh.Begin(MATERIAL_TRIANGLES, 24 * 3)
    for i = 0, 23 do
        local x, y = point(i), point(i + 1)
        local a0, b0 = c + x * 0.48, c + y * 0.48
        vertex(c, dark)
        vertex(a0, soft)
        vertex(b0, soft)
        panel(a0, b0, c + y, c + x, soft, soft, clear, clear)
    end
    mesh.End()
end
local function contacts(b)
    if C.seated() == b or b:GetNWFloat("v1_alt") > 124 or EyePos():DistToSqr(b:GetPos()) > 1800 ^ 2 then
        return
    end
    render.SetMaterial(panes)
    contactShadow(b:GetPos() - Z * 48.25, 85, 118, 149)
    if (b.v1gear or 0) > 0.995 then
        for i = 0, 3 do
            local r = radial(math.rad(i * 90 + 45))
            contactShadow(b:LocalToWorld(r * b:GetNWFloat("v1_span", 98) - Z * 48.25), 17.5, 13, 189)
        end
    end
end
hook.Add("PostDrawTranslucentRenderables", "VOne.Glass", function(depth, sky)
    if depth or sky or C.mapping or not IsValid(C.body) or EyePos():DistToSqr(C.body:GetPos()) > 7000 ^ 2 then
        return
    end
    contacts(C.body)
    glazing(C.body)
end)
-- Each turned component has a single continuous profile. Adjacent faces
-- share the very same rim, including the return into the bell's throat.
local titanium = Color(131, 150, 166)
local carbon = Color(36, 48, 61)
local rubber = Color(19, 24, 31)
local throat = Color(6, 10, 16)
local bellProfile = {
    { 0, -20.4, deep },
    { 7.25, -20.4, carbon },
    { 7.25, -25, carbon },
    { 7, -26, alloy },
    { 7, -26.55, deep },
    { 6.7, -27, carbon },
    { 6.6, -28, steel },
    { 5.25, -28.65, black },
    { 4.9, -29.3, alloy },
    { 4.95, -30, titanium },
    { 5.32, -31.25, titanium },
    { 6.27, -33.5, titanium },
    { 7.23, -36.6, alloy },
    { 7.80, -39, steel },
    { 7.95, -39.55, deep },
    { 8.08, -39.8, carbon },
    { 8.12, -40.94, alloy },
    { 7.92, -41.34, steel },
    { 7.08, -41.34, carbon },
    { 6.93, -41.01, deep },
    { 6.64, -39.7, gasket },
    { 5.52, -36.25, rubber },
    { 4.68, -33.7, throat },
    { 3.74, -30.65, throat },
    { 0, -30.65, throat },
}
local shoeProfile = {
    { 0, -1.75, rubber },
    { 10.25, -1.75, rubber },
    { 11, -1.13, rubber },
    { 11, 1.02, carbon },
    { 10.62, 1.49, edge },
    { 9.8, 1.6, carbon },
    { 5.4, 1.6, rubber },
    { 4.35, 2.07, edge },
    { 3.92, 2.95, carbon },
    { 3.45, 3.74, deep },
    { 2.5, 4.14, gasket },
    { 0, 4.14, gasket },
}
local pinProfile = {
    { 0, -3.42, steel },
    { 1.17, -3.42, alloy },
    { 1.68, -3.07, deep },
    { 1.68, 3.07, alloy },
    { 1.17, 3.42, steel },
    { 0, 3.42, steel },
}
local function lathe(rows, segments)
    local obj = Mesh()
    mesh.Begin(obj, MATERIAL_TRIANGLES, 2 * (#rows - 1) * segments)
    for k = 0, segments - 1 do
        local x, y = 2 * math.pi * k / segments, 2 * math.pi * (k + 1) / segments
        local u, v = radial(x), radial(y)
        for i = 1, #rows - 1 do
            local a, c = rows[i], rows[i + 1]
            local ax, ay = u * a[1] + Z * a[2], v * a[1] + Z * a[2]
            local bx, by = u * c[1] + Z * c[2], v * c[1] + Z * c[2]
            local function brushed(theta)
                local f = 0.80 + 0.25 * math.cos(theta + 0.87) + 0.27 * math.max(0, math.cos(theta - 0.35)) ^ 13
                if a[2] == c[2] then
                    f = 0.8
                end
                return shade(a[3], f)
            end
            local l, r = brushed(x), brushed(y)
            panel(ax, ay, by, bx, l, r, r, l)
        end
    end
    mesh.End()
    return obj
end
-- Each bidirectional Wire thruster has two outlets. Local +X/+Y force
-- exhausts on its negative side. Both exits share one physical command.
local vents = {}
for i = 5, 8 do
    local along = i <= 6 and X or Y
    local across = i <= 6 and Y or X
    for _, side in ipairs({ -1, 1 }) do
        local dir = along * side
        local pos = dir * 51.3 + across * (i % 2 == 1 and 29 or -29) + Z * 4
        vents[#vents + 1] = { index = i, sign = -side, pos = pos, dir = dir, angle = Angle(90, dir:Angle().y, 0) }
    end
end
local bells = {}
for i = 1, 4 do
    bells[i] = radial(math.rad(i * 90 - 45)) * 25 - Z * 35.54
end
local bell, shoeMesh, pin, port, leg, ram, band, ventMesh
local function component(b, obj, p, a, scale)
    local m = Matrix()
    m:SetTranslation(b:LocalToWorld(p))
    m:SetAngles(b:LocalToWorldAngles(a))
    if scale then
        m:Scale(scale)
    end
    render.SetMaterial(paintMat)
    cam.PushModelMatrix(m)
    obj:Draw()
    cam.PopModelMatrix()
end
local shell
local function drawHull(b)
    if not shell then
        shell = bake()
    end
    local m = Matrix()
    m:SetTranslation(b:GetPos())
    m:SetAngles(b:GetAngles())
    render.SetMaterial(paintMat)
    cam.PushModelMatrix(m)
    shell:Draw()
    cam.PopModelMatrix()
end
local function paint(b)
    local down = b:GetNWBool("v1_down")
    local now = CurTime()
    local dt = math.max(0, now - (b.v1frame or now))
    b.v1frame = now
    if down then
        b.v1gear = math.Approach(b.v1gear or 1, 1, dt * 1.32)
    else
        -- Reference the server clock even when the frame rate varies.
        b.v1gear = math.Clamp((b:GetNWFloat("v1_foldEnd", 0) - now) / 0.75, 0, 1)
    end
    local extension = b.v1gear ^ 2 * (3 - 2 * b.v1gear)
    local function w(p)
        return b:LocalToWorld(p)
    end
    local function box(p, v, col, a)
        render.DrawBox(w(p), b:LocalToWorldAngles(a or angle_zero), -v * 0.5, v * 0.5, col)
    end
    local function rod(p, q, size, obj)
        local d = q - p
        local a = d:Angle()
        a.p = a.p + 90
        component(b, obj, p, a, vec(size, size, d:Length()))
    end
    if not bell then
        bell = lathe(bellProfile, 48)
        ventMesh = lathe({
            { 0, -7, gasket },
            { 2.54, -7, carbon },
            { 2.54, -1.2, edge },
            { 2.35, -0.32, alloy },
            { 2.14, 0, titanium },
            { 1.78, 0, edge },
            { 1.55, -0.39, throat },
            { 0, -0.39, throat },
        }, 18)
        shoeMesh = lathe(shoeProfile, 36)
        pin = lathe(pinProfile, 16)
        local function tube(c)
            return lathe({ { 0, 0, black }, { 1, 0, c }, { 1, 1, black }, { 0, 1, black } }, 20)
        end
        leg = tube(Color(41, 44, 48))
        ram = tube(Color(72, 79, 85))
        band = tube(Color(131, 139, 145))
        port = lathe({
            { 0, 0, pearl },
            { 8.9, 0, pearl },
            { 8.9, 10.6, ceramic },
            { 8.4, 11.3, pearlShade },
            { 8.1, 11.5, alloy },
            { 7.55, 11.5, gasket },
            { 7.05, 11, edge },
            { 6.7, 10.65, black },
            { 0, 10.65, black },
        }, 40)
    end
    hatch(b)
    drawHull(b)
    for _, v in ipairs(vents) do
        component(b, ventMesh, v.pos, v.angle)
    end
    -- Opposed fork braces share the ankle of each telescoping leg. The
    -- deployed pivot is exactly 3.2 units above the physical pad center.
    local reach = b:GetNWFloat("v1_span", 98) - 55
    local length = math.sqrt(reach ^ 2 + 58.05 ^ 2)
    local theta = Lerp(extension, math.rad(-12), math.pi - math.atan2(reach, 58.05))
    local span = Lerp(extension ^ 2.4, 22, length)
    for i = 0, 3 do
        local az = i * 90 + 45
        local r = radial(math.rad(az))
        local t = vec(-r.y, r.x, 0)
        local spin = Angle(0, az, 0)
        component(b, bell, r * 25 + Z * 5.8, spin)
        local hub = r * 55 + Z * 13
        local axis = r * math.sin(theta) + Z * math.cos(theta)
        local foot = hub + axis * span
        local contact = Angle(0, az, 0)
        contact:RotateAroundAxis(t, -90 * (1 - extension))
        -- Weld compliance lets the four plates settle independently. Tie each
        -- piston and its round shoe to the actual plate after deployment.
        local pad = b:GetNWEntity("v1_pad" .. (i + 1))
        if extension > 0.999 and IsValid(pad) then
            local padCenter = b:WorldToLocal(pad:GetPos())
            local padAngle = b:WorldToLocalAngles(pad:GetAngles())
            local anchor = padCenter + padAngle:Up() * 3.2
            if anchor:DistToSqr(foot) < 36 then
                foot = anchor
                axis = (foot - hub):GetNormalized()
                contact = padAngle
            end
        end
        local function along(f)
            return LerpVector(f, hub, foot)
        end
        local joint = along(0.77)
        render.SetColorMaterial()
        box(hub - r * 1.6, vec(9.4, 12, 8), gasket, spin)
        box(hub - r * 1.6 + Z * 3.95, vec(9.4, 11.8, 0.85), edge, spin)
        rod(hub, foot, 2.24, ram)
        rod(along(0.075), joint, 3.8, leg)
        for _, f in ipairs({ 0.087, 0.30, 0.53, 0.754 }) do
            local mid = along(f)
            rod(mid - axis * 0.21, mid + axis * 0.21, 3.88, band)
        end
        local pivot = Angle(0, az, 90)
        component(b, pin, foot, pivot)
        component(b, pin, hub + r * 2.35, pivot, vec(1.34, 1.34, 1.91))
        for _, s in ipairs({ -1, 1 }) do
            local mount = r * 54 + t * 13 * s - Z * 10.8
            local knuckle = joint + t * 2.5 * s
            rod(mount, knuckle, 1.14, leg)
            rod(mount, hub + t * 4 * s, 0.8, ram)
            component(b, pin, mount, pivot, vec(1.2, 1.2, 0.72))
        end
        component(b, shoeMesh, foot - contact:Up() * 3.2, contact)
    end
    for _, s in ipairs({ -1, 1 }) do
        component(b, port, vec(-5, 36 * s, 47.5), Angle(90, 90 * s, 0))
        -- The two monitor trunnions end behind the bezel, outside the display.
        local axle = C.panel + C.look:Forward() * 1.4 - C.look:Up() * 7.2
        rod(axle + Y * 31 * s, axle + Y * 36.6 * s, 1.2, ram)
    end
    render.SetColorMaterial()
    box(X * 40.2 + Z * 48.1, vec(0.65, 11, 3.1), gasket)
    local tilt = C.look
    local f = tilt:Forward()
    box(C.panel + f * 1.4, vec(2.6, 63.4, 28.6), black, tilt)
    box(C.panel + f * 2.95, vec(0.8, 57, 20), deep, tilt)
    for j = -1, 1, 2 do
        box(C.panel + f * 1.5 + Y * 31.6 * j, vec(3, 0.8, 17), steel, tilt)
    end
end
local haze = Material("particle/smokesprites_0001")
local fire = Material("effects/fire_cloud1")
local function plumeAxis(p, d)
    local side = d:Cross(EyePos() - p)
    if side:LengthSqr() < 0.0001 then
        return d:Angle():Right()
    end
    return side:GetNormalized()
end
-- A hot core, an orange mixing layer, and a transparent outer boundary.
-- The cold jets use the same cross section, widening into fading white mist.
local function stream(p, d, side, length, radius, strength, clock, seed, hot)
    local steps = hot and 13 or 7
    local prev
    render.SetMaterial(panes)
    mesh.Begin(MATERIAL_TRIANGLES, steps * 8)
    for j = 0, steps do
        local x = j / steps
        local wave = clock * (hot and 34 or 26) - x * 14 + seed * 3.13
        local ripple = 0.64 * math.sin(wave) + 0.36 * math.sin(1.71 * wave + seed)
        local width, edgeColor, midColor, coreColor
        if hot then
            local opacity = strength * (1 - x ^ 2)
            width = radius * (0.76 + 1.35 * x) * (1 - x) ^ 0.7 * (1 + 0.29 * x * ripple)
            coreColor = Color(255, 244 - 135 * x * x, 155 * (1 - x) ^ 2, 251 * opacity)
            midColor = Color(255, 151 - 100 * x, 33 * (1 - x), 206 * opacity)
            edgeColor = Color(255, 58, 8, 0)
        else
            width = radius * (0.26 + 1.03 * x) * (1 + 0.18 * ripple)
            local fade = strength * (1 - x) ^ 1.55
            coreColor = Color(245, 252, 255, 199 * fade)
            midColor = Color(204, 222, 228, 123 * fade)
            edgeColor = Color(183, 201, 216, 0)
        end
        local c = p + d * (length * x) + side * (radius * x * ripple * 0.21)
        local w = side * width
        local row = { c - w, c - w * (0.45 + 0.12 * ripple), c, c + w * (0.48 - 0.085 * ripple), c + w }
        local col = { edgeColor, midColor, coreColor, midColor, edgeColor }
        if prev then
            for k = 1, 4 do
                panel(prev.p[k], prev.p[k + 1], row[k + 1], row[k], prev.c[k], prev.c[k + 1], col[k + 1], col[k])
            end
        end
        prev = { p = row, c = col }
    end
    mesh.End()
end
local function mainExhaust(b, i, power, now, near)
    local p = b:LocalToWorld(bells[i])
    local axis = -b:GetUp()
    local side = plumeAxis(p, axis)
    local q = math.Clamp(power / 0.63, 0, 1.3)
    local lit = math.min(1, q * 2.7)
    local t = now * 42 + i * 2.6
    local flicker = 0.056 * math.sin(t) + 0.038 * math.sin(1.81 * t)
    local len = (5 + 88 * q ^ 0.91) * (1 + flicker)
    local width = 3.1 + 5.5 * math.sqrt(q)
    local strength = (0.50 + 0.50 * math.min(1, q)) * lit
    local hit
    if b:GetNWFloat("v1_alt") < 145 then
        local tr = util.TraceLine({ start = p, endpos = p + axis * len, mask = MASK_SOLID_BRUSHONLY })
        if tr.Hit then
            len = math.max(0.25, len * tr.Fraction)
            hit = tr.HitPos + tr.HitNormal * 0.45
        end
    end
    stream(p - axis * 0.6, axis, side, len, width, strength, now, i, true)
    render.SetMaterial(fire)
    local n = near and 11 or 5
    for j = 1, n do
        local x = ((j + now * 34 + i * 0.31) % n) / n
        local z = now * 16 - x * 10 + i * 3
        local spread = x * (0.38 + 0.23 * x)
        local pos = p + axis * (x * len) + side * (width * spread * math.sin(z * 1.6))
        local size = width * (1.9 + 0.33 * math.sin(z * 3)) * (1 - 0.53 * x)
        render.DrawSprite(pos, size, size, Color(255, 134 - 80 * x, 26, 164 * strength * (1 - x * x)))
    end
    render.SetMaterial(dots)
    local bloom = (28 + q * 28) * (1 + flicker)
    render.DrawSprite(p + axis * 1.4, bloom, bloom, Color(255, 122, 31, 205 * strength))
    render.DrawSprite(p + axis * 2, width * 2.8, width * 2.8, Color(255, 226, 144, 244 * lit))
    if hit then
        render.DrawSprite(hit, bloom, bloom * 0.69, Color(255, 126, 40, 164 * strength))
    end
end
local function airExhaust(b, vent, i, power, now, near)
    local origin = b:LocalToWorld(vent.pos)
    local axis = b:LocalToWorld(vent.pos + vent.dir) - origin
    local side = plumeAxis(origin, axis)
    local other = axis:Cross(side)
    local level = math.min(1.2, math.sqrt(power / 0.42))
    local opacity = math.min(1, power * 15) * (0.53 + 0.47 * level)
    local length = 10 + 53 * level
    local width = 3.8 + 9 * level
    stream(origin, axis, side, length * 0.78, width * 0.78, opacity, now, i, false)
    -- Separate expanding vapor packets convect away from the vent.
    -- No sparks or additive fire at the steering outlets.
    render.SetMaterial(haze)
    local count = near and 12 or 5
    for j = 1, count do
        local x = ((j + now * count * 6 + i * 0.63) % count) / count
        local r = width * x
        local wave = now * 19 - x * 14 + i * 1.83
        local drift = side * math.cos(wave * 2.1) + other * math.sin(wave * 1.45)
        local pos = origin + axis * (length * x) + drift * (r * 0.54)
        local size = 4.5 + r * (2.5 + 0.45 * math.sin(wave))
        local alpha = opacity * (1 - x) ^ 1.45
        render.DrawSprite(pos, size, size, Color(233, 242, 248, 172 * alpha))
    end
end
local function exhaust(b)
    local now = CurTime()
    local dt = math.max(0, now - (b.v1jetFrame or now))
    b.v1jetFrame = now
    local near = EyePos():DistToSqr(b:GetPos()) < 1650 ^ 2
    local levels = b.v1levels or {}
    b.v1levels = levels
    local function smooth(id, target, decay)
        local v = levels[id] or target
        v = Lerp(1 - math.exp(-dt * (target > v and 37 or decay)), v, target)
        levels[id] = v
        return v
    end
    local phase = b:GetNWString("v1_phase")
    if phase == "READY" or phase == "COUNT" or phase == "FAULT" then
        b.v1levels = nil
        return
    end
    for i = 1, 4 do
        local v = smooth(i, b:GetNWFloat("v1_main" .. i, 0), 24)
        if v > 0.009 then
            mainExhaust(b, i, v, now, near)
        end
    end
    for i, vent in ipairs(vents) do
        local f = b:GetNWFloat("v1_rcs" .. vent.index, 0) * vent.sign
        local v = smooth(4 + i, math.max(0, f), 16)
        if v > 0.012 then
            airExhaust(b, vent, i, v, now, near)
        end
    end
end
hook.Add("PostDrawTranslucentRenderables", "VOne.Exhaust", function(depth, sky)
    local b = C.body
    if depth or sky or C.mapping or not IsValid(b) or EyePos():DistToSqr(b:GetPos()) > 5800 ^ 2 then
        return
    end
    exhaust(b)
end)
hook.Add("PostDrawOpaqueRenderables", "VOne.Frame", function(depth, sky)
    if depth or sky or C.mapping or not IsValid(C.body) or EyePos():DistToSqr(C.body:GetPos()) > 7000 ^ 2 then
        return
    end
    paint(C.body)
end)
