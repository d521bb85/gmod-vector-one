-- Client geometry for the Vector One demonstrator. All dimensions in Source units.
if not CLIENT then
    return
end
VectorOneView = VectorOneView or {}
local C = VectorOneView
local vec = Vector
local X, Y, Z = vec(1, 0, 0), vec(0, 1, 0), vec(0, 0, 1)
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
-- The physical seat supplies vehicle input. Its upholstered shell is part of the cabin.
local function hideSeat() end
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
            seat.RenderOverride = hideSeat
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
-- One continuous face. The navigation canvas starts at the top left.
-- The three camera tiles share its glass, pitch, pixel scale and arm.
C.eye = vec(-6.3, 0, 60)
C.look = Angle(8, 0, 0)
C.w, C.h, C.units = 1008, 492, 0.0238
local plane = C.look:Right():AngleEx(-C.look:Forward())
local right, down, back = plane:Forward(), plane:Right(), -plane:Up()
local screen = { plane = plane, w = C.w + 6 + 324, h = C.h, rim = 0.413 }
C.screen = screen
local halfW, halfH = screen.w * C.units / 2, screen.h * C.units / 2
local panelCenter = C.eye + back * 30.4 + down * 12.84
local function onPanel(x, y, z)
    return panelCenter + right * x + down * y + back * z
end
local panelOrigin = onPanel(-halfW, -halfH, 0)
local wrist = onPanel(0, halfH - 1.6, 2.12)
local panelReach = -back * 6.4 - down * 4.17
local parkedPanel = vec(3.1, 0, -11.2)
local floorPivot = vec(34, 0, 17.4)
local linkLength = 16.8
local function ease(t)
    return t * t * (3 - 2 * t)
end
function screen.pose(b, occupied, dt)
    local mode = b:GetNWString("v1_phase", "READY")
    local near = occupied and (mode == "READY" or mode == "COUNT")
    b.v1reach = math.Approach(b.v1reach or 0, near and 1 or 0, dt / 0.72)
    b.v1park = math.Approach(b.v1park or (occupied and 0 or 1), occupied and 0 or 1, dt / 0.78)
    local delta = LerpVector(ease(b.v1park), panelReach * ease(b.v1reach), parkedPanel)
    screen.offset = delta
    screen.center = panelCenter + delta
    screen.origin = panelOrigin + delta
    screen.wrist = wrist + delta

    -- The two equal links meet on the forward side of the bisector.
    -- The joint folds toward the hull, away from the pilot's knees.
    local d = screen.wrist - floorPivot
    local rise = math.sqrt(math.max(0, linkLength * linkLength - 0.25 * d:LengthSqr()))
    screen.elbow = floorPivot + d * 0.5 + vec(d.z, 0, -d.x):GetNormalized() * rise
end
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
-- The shell and its openings share a conical coordinate system. Positive X
-- is the nose of the cockpit, positive Y the boarding side.
local ivory = Color(236, 234, 229)
local shadow = Color(120, 120, 119)
local graphite = Color(55, 60, 67)
local gasket = Color(19, 21, 25)
local lining = Color(48, 52, 59)
local nickel = Color(185, 184, 181)
local steel = Color(112, 115, 119)
local amber = Color(242, 125, 52)
local throat = Color(10, 9, 9)
local pi, sin, cos = math.pi, math.sin, math.cos
local slopeRatio, brow = 0.463, 79
local function shellRadius(z)
    return 58.6 - (z - 7.6) * slopeRatio
end
local function skin(a, z, offset)
    return radial(a) * (shellRadius(z) + (offset or 0)) + Z * z
end
local function enamel(a, z, level)
    local sun = cos(a + 0.97)
    local light = 0.895
        + 0.103 * sun
        + 0.038 * cos(2 * a - 0.18)
        + 0.089 * math.max(0, cos(a - 0.49)) ^ 22
        + 0.063 * math.max(0, cos(a + 1.43)) ^ 70
    return shade(ivory, (level or 1) * (light + 0.042 * math.Clamp((z - 10) / 78, 0, 1)))
end

-- Construct indexed rows once. Each patch shares the samples along its seams.
local function grid(emit, rows, segments, sample)
    local last
    for _, row in ipairs(rows) do
        local line = {}
        for j = 0, segments do
            local p, c = sample(row, j / segments)
            line[j] = { p, c }
            if last and j > 0 then
                emit(last[j - 1], last[j], line[j], line[j - 1])
            end
        end
        last = line
    end
end
local function bake(build)
    local faces, parts = {}, {}
    local function flush()
        if #faces == 0 then
            return
        end
        local obj = Mesh()
        mesh.Begin(obj, MATERIAL_TRIANGLES, #faces * 2)
        for _, q in ipairs(faces) do
            local a, b, c, d = q[1], q[2], q[3], q[4]
            panel(a[1], b[1], c[1], d[1], a[2], b[2], c[2], d[2])
        end
        mesh.End()
        parts[#parts + 1] = obj
        faces = {}
    end
    build(function(a, b, c, d)
        faces[#faces + 1] = { a, b, c, d }
        if #faces == 3000 then
            flush()
        end
    end)
    flush()
    return parts
end

-- From the keel to the compression seal just above the leg pivots.
local belly = {
    { 0, -18.9, 0.59 },
    { 30, -18.9, 0.61 },
    { 35, -18.5, 0.65 },
    { 40, -17.35, 0.70 },
    { 44, -15.6, 0.76 },
    { 47, -13.7, 0.80 },
    { 50, -11, 0.85 },
    { 53, -7.3, 0.90 },
    { 55.75, -3.3, 0.94 },
    { 57.9, 0.5, 0.97 },
    { 58.3, 1.9, 1 },
    { 58.25, 2.52, 1.04 },
    { 57.9, 2.95, 0.77 },
    { 57.55, 3.03, 0.54 },
    { 57.5, 3.05, gasket },
    { 58.62, 3.17, gasket },
    { 58.83, 3.47, steel },
    { 58.83, 3.67, graphite },
    { 58.83, 6.35, graphite },
    { 58.8, 6.62, steel },
    { 58.5, 6.88, gasket },
    { 58.1, 6.94, gasket },
    { 58.1, 6.97, 0.65 },
    { 58.5, 7.18, 1.03 },
    { 58.6, 7.6, 1 },
}
local floorSeam, roofSeam
local function ends(emit)
    local function finish(row, a)
        local f = row[3]
        local c = type(f) == "number" and enamel(a, row[2], f) or shade(f, 0.85 + 0.29 * cos(a + 0.87))
        return radial(a) * row[1] + Z * row[2], c
    end
    local function cap(rows, seam)
        grid(emit, rows, #seam - 1, function(row, u)
            return finish(row, seam[1 + math.Round(u * (#seam - 1))])
        end)
    end
    cap(belly, floorSeam)
    -- Tangent ogive with an inset circumferential seal and a blunt tip.
    local base = shellRadius(brow)
    local crown = {
        { base, brow, 1 },
        { base - 0.22, 79.38, 0.87 },
        { base - 0.34, 79.42, steel },
        { base - 0.53, 79.44, gasket },
        { base - 0.82, 80.22, graphite },
        { base - 0.76, 80.28, nickel },
        { base - 0.80, 80.41, 1 },
        { 23.84, 82.48, 1 },
        { 21.67, 85.99, 1.005 },
        { 18.94, 90.01, 1.02 },
        { 15.91, 94.08, 1.03 },
        { 12.25, 98.55, 1.045 },
        { 8.64, 102.44, 1.06 },
        { 5.94, 105.07, 1.07 },
        { 3.53, 107.13, 1.08 },
        { 1.91, 108.21, 1.09 },
        { 1.08, 108.46, 1.10 },
        { 0, 108.5, 1.1 },
    }
    cap(crown, roofSeam)
end

-- Sharp control vertices in (height, half-angle). Offset the straight
-- runs first, then round their intersections. Offsetting a short fillet
-- directly would invert its inner edge once the trim exceeds its radius.
local glassEdge = {
    { 22.6, 32.42 },
    { 29.96, 40.8 },
    { 52, 42 },
    { 71.32, 43.2 },
    { 76.4, 35.14 },
}
local doorEdge = {
    { 12.65, 14.68 },
    { 16.95, 19.8 },
    { 45, 22.3 },
    { 68.76, 25.4 },
    { 72.55, 18.64 },
}
local paneSteps = 38
local travel = 54
-- The hatch lifts off its seal before the bogies move. The inner release
-- handle projects 2.91 units inward. Allow room for the aft jet fairing.
local standOff = 4.1
local rollerRows = {
    { z = 10.55, angle = 12.3, edge = 14.7 },
    { z = 75.0, angle = 16.3, edge = 70.55 },
}
local function hatchEase(t)
    t = math.Clamp(t, 0, 1)
    return t * t * (3 - 2 * t)
end
local function hatchMotion(open)
    local lift = hatchEase(open / 0.26) * standOff
    local yaw = hatchEase((open - 0.26) / 0.74) * travel
    return yaw, radial(math.rad(90 + yaw)) * lift
end
-- Both roller pairs travel on continuous rails beyond the door aperture.
local function rails(emit)
    for _, rail in ipairs(rollerRows) do
        local z = rail.z
        grid(
            emit,
            {
                { -1.07, -0.07, shadow },
                { -0.85, 0.69, steel },
                { -0.46, 0.73, nickel },
                { -0.33, 0.28, gasket },
                { 0.33, 0.28, gasket },
                { 0.46, 0.73, steel },
                { 0.83, 0.69, nickel },
                { 1.07, -0.07, shadow },
            },
            36,
            function(row, u)
                local a = math.rad(65 + u * (travel + 50))
                local d = (u == 0 or u == 1) and -0.07 or row[2]
                return skin(a, z + row[1], d), row[3]
            end
        )
    end
end
local function outline(rows, offset)
    local vertices, line = {}, {}
    local function tangent(a, b, r)
        local x, y = (b[2] - a[2]) * r, b[1] - a[1]
        local scale = 1 / math.sqrt(x * x + y * y)
        return x * scale, y * scale
    end
    local points = {}
    for i, p in ipairs(rows) do
        points[i] = { p[1], math.rad(p[2]) }
    end
    local function directions(poly, i)
        local p = poly[i]
        local r = shellRadius(p[1])
        local ux, uy, vx, vy = 1, 0, -1, 0
        if i > 1 then
            ux, uy = tangent(poly[i - 1], p, r)
        end
        if i < #poly then
            vx, vy = tangent(p, poly[i + 1], r)
        end
        return ux, uy, vx, vy
    end
    for i, p in ipairs(points) do
        local ux, uy, vx, vy = directions(points, i)
        local m = offset / (1 + ux * vx + uy * vy)
        local z = p[1] - m * (ux + vx)
        vertices[i] = { z, p[2] + m * (uy + vy) / shellRadius(z) }
    end
    for i, p in ipairs(vertices) do
        local ux, uy, vx, vy = directions(vertices, i)
        if i == 3 then
            line[#line + 1] = p
        else
            local trim = 0.65
            for j = 0, 4 do
                local t = j / 4
                local a, b = -trim * (1 - t) ^ 2, trim * t * t
                line[#line + 1] = { p[1] + a * uy + b * vy, p[2] + (a * ux + b * vx) / shellRadius(p[1]) }
            end
        end
    end
    return line
end
-- Project the curved inner rim once from the pilot's eye. Angular
-- coordinates are fixed in the cabin, even while the craft pitches.
local glass = outline(glassEdge, -3.23)
local rim = {}
local function rimPoint(row, fraction)
    local p = skin(row[2] * fraction, row[1], -0.85) - C.eye
    rim[#rim + 1] = { side = p.y / p.x, height = p.z / p.x }
end
for i = 0, paneSteps do
    rimPoint(glass[1], 2 * i / paneSteps - 1)
end
for i = 2, #glass - 1 do
    rimPoint(glass[i], 1)
end
for i = 0, paneSteps do
    rimPoint(glass[#glass], 1 - 2 * i / paneSteps)
end
for i = #glass - 1, 2, -1 do
    rimPoint(glass[i], -1)
end

function C.throughGlass(ray)
    if ray.x <= 0 then
        return false
    end
    local x, y = ray.y / ray.x, ray.z / ray.x
    local inside, prev = false, rim[#rim]
    for _, pt in ipairs(rim) do
        if (pt.height > y) ~= (prev.height > y) then
            local t = (y - prev.height) / (pt.height - prev.height)
            if x < Lerp(t, prev.side, pt.side) then
                inside = not inside
            end
        end
        prev = pt
    end
    return inside
end

-- Use precisely the same angular samples on the skin, caps and liner.
local sectors = {
    { 0, math.rad(60), outline(glassEdge, 0), paneSteps },
    { pi / 2, math.rad(30), outline(doorEdge, 0), 18 },
    { pi, math.rad(60), nil, 44 },
    { pi * 1.5, math.rad(30), nil, 24 },
}
local function seam(top)
    local angles = {}
    local function span(a, b, n)
        for i = 0, n - 1 do
            angles[#angles + 1] = Lerp(i / n, a, b)
        end
    end
    for _, section in ipairs(sectors) do
        local center, extent, rows, n = unpack(section, 1, 4)
        if rows then
            local w = rows[top and #rows or 1][2]
            local side = math.ceil(n / 3)
            span(center - extent, center - w, side)
            span(center - w, center + w, n)
            span(center + w, center + extent, side)
        else
            span(center - extent, center + extent, n)
        end
    end
    angles[#angles + 1] = angles[1]
    return angles
end
floorSeam, roofSeam = seam(false), seam(true)

local function surfaceBand(emit, rows, segments, angles, offset, color)
    grid(emit, rows, segments, function(row, u)
        local a, z = angles(row, u), row[1]
        return skin(a, z, offset), color and shade(color, 0.75 + 0.16 * cos(a)) or enamel(a, z)
    end)
end
local function surround(emit, center, extent, rows, n)
    for _, depth in ipairs({ 0, -1.45 }) do
        local inner = depth < 0 and lining or nil
        local function full(_, u)
            return center + (2 * u - 1) * extent
        end
        if not rows then
            surfaceBand(emit, { { 7.6 }, { brow } }, n, full, depth, inner)
        else
            -- Keep the same samples on the brow, sill and bevel, even when
            -- the opening is wider at one end than at the other.
            local bottom, top = rows[1], rows[#rows]
            local start, finish = { 7.6, bottom[2] }, { brow, top[2] }
            local sides = { start }
            for _, row in ipairs(rows) do
                sides[#sides + 1] = row
            end
            sides[#sides + 1] = finish
            local function across(row, u)
                return center + (2 * u - 1) * row[2]
            end
            surfaceBand(emit, { start, bottom }, n, across, depth, inner)
            surfaceBand(emit, { top, finish }, n, across, depth, inner)
            for _, s in ipairs({ -1, 1 }) do
                surfaceBand(emit, sides, math.ceil(n / 3), function(row, u)
                    return center + s * Lerp(u, row[2], extent)
                end, depth, inner)
            end
        end
    end
end
local function frame(emit, center, edge, profile, n)
    local lines = {}
    for i, r in ipairs(profile) do
        lines[i] = { outline(edge, r[1]), r[2], r[3] }
    end
    for _, s in ipairs({ -1, 1 }) do
        local function border(row, u, top)
            local path = row[1]
            local ix = top and (s == 1 and #path or 1) or math.Round(u * (#path - 1)) + 1
            local r = path[ix]
            local a = center + r[2] * (top and (2 * u - 1) or s)
            return skin(a, r[1], row[2]), shade(row[3], 0.91 + 0.09 * cos(a + 1))
        end
        grid(emit, lines, #lines[1][1] - 1, function(row, u)
            return border(row, u, false)
        end)
        grid(emit, lines, n, function(row, u)
            return border(row, u, true)
        end)
    end
end
local windows = {}
local function cabin(emit)
    ends(emit)
    rails(emit)
    for _, section in ipairs(sectors) do
        surround(emit, unpack(section, 1, 4))
    end
    frame(emit, 0, glassEdge, {
        { 0, 0, ivory },
        { -0.39, 0.75, nickel },
        { -1.25, 1.05, steel },
        { -1.58, 0.92, gasket },
        { -1.73, 0.78, graphite },
        { -2.85, 0.12, graphite },
        { -3.13, -0.34, gasket },
        { -3.23, -0.85, gasket },
        { -3.23, -1.64, gasket },
        { -2.55, -2.82, steel },
        { -1.66, -2.62, gasket },
        { -1.10, -1.99, graphite },
        { -0.32, -1.84, nickel },
        { 0, -1.45, lining },
    }, paneSteps)
    frame(emit, pi / 2, doorEdge, {
        { 0, 0, nickel },
        { -0.24, 0.41, steel },
        { -0.48, 0.41, gasket },
        { -0.72, -1.69, gasket },
        { -1.35, -1.75, gasket },
        { -1.35, -1.91, graphite },
        { -0.36, -1.91, graphite },
        { 0, -1.45, lining },
    }, 18)
    windows = {}
    grid(
        function(a, b, c, d)
            windows[#windows + 1] = { a, b, c, d }
        end,
        glass,
        paneSteps,
        function(row, u)
            local a = row[2] * (2 * u - 1)
            return skin(a, row[1], -0.85), a
        end
    )
end
-- Rounded rectangles on the developed cone. The returns and reveals follow
-- the same curvature as the paint instead of floating above a flat decal.
local function inset(emit, a, z, w, h, corner, profile)
    local function point(layer, u)
        local k = math.floor(u * 4) % 4
        local angle = (k + ((u * 4) % 1)) * pi / 2
        local x = (k == 0 or k == 3) and 1 or -1
        local y = k < 2 and 1 or -1
        local r = corner - layer[1]
        local t = math.max(0, r)
        local v = math.max(0, h - corner + math.min(0, r)) * y + t * sin(angle)
        local scale = 1 - 0.18 * v / shellRadius(z)
        local dx = (math.max(0, w - corner + math.min(0, r)) * x + t * cos(angle)) * scale
        return skin(a + dx / shellRadius(z + v), z + v, layer[2]), layer[3]
    end
    -- Include both end points of each corner and subdivide the broad arcs.
    grid(emit, profile, 48, function(layer, u)
        local i = math.floor(u * 48 + 0.5)
        local k = math.floor(i / 12)
        local j = i % 12
        if j < 6 then
            return point(layer, (k + j / 6) / 4)
        end
        local p, c = point(layer, (k + 0.99999) / 4)
        local q = point(layer, ((k + 1) % 4) / 4)
        local t = j / 6 - 1
        local a0, a1 = math.atan2(p.y, p.x), math.atan2(q.y, q.x)
        local delta = (a1 - a0 + pi) % (2 * pi) - pi
        return skin(a0 + t * delta, Lerp(t, p.z, q.z), layer[2]), c
    end)
end
local function fastener(emit, p, normal, r)
    local t = normal:Cross(Z)
    if t:LengthSqr() < 0.01 then
        t = X
    else
        t:Normalize()
    end
    local q = normal:Cross(t)
    grid(
        emit,
        {
            { 1.1, 0, graphite },
            { 1.08, 0.32, steel },
            { 0.91, 0.54, amber },
            { 0.4, 0.56, amber },
            {
                0.33,
                0.58,
                gasket,
            },
            {
                0,
                0.6,
                graphite,
            },
        },
        8,
        function(row, u)
            local a = u * 2 * pi
            return p + (t * cos(a) + q * sin(a)) * r * row[1] + normal * row[2],
                shade(row[3], 0.86 + 0.15 * cos(a))
        end
    )
end
local function curve(x, n)
    if math.abs(x) < 1e-10 then
        return 0
    end
    return (x < 0 and -1 or 1) * math.abs(x) ^ n
end
local function door(emit)
    inset(emit, pi / 2 - 0.267, 48.15, 1.14, 0.42, 0.12, { { 0, 0.025, amber }, { 0.43, 0.34, amber } })
    -- The four lugs are part of the rigid hatch. Their inner ends ride
    -- on short sliding pins attached to the top and bottom rails.
    for _, row in ipairs(rollerRows) do
        for _, sign in ipairs({ -1, 1 }) do
            local a = math.rad(90 + sign * row.angle)
            local z = row.z
            -- A capped bridge seats on the door, clears the seal and
            -- meets a shoe above the channel lips. Only the pin slides.
            local dir = row.edge > z and 1 or -1
            local bridge = {
                { z, 0.94, 1.14, 0 },
                { z, 0.94, 1.14, 1 },
                { z + dir * 1.1, 0.87, 1.15, 1 },
                { row.edge - dir * 0.68, 0.51, 0.88, 1 },
                { row.edge - dir * 0.30, 0.025, 0.82, 1 },
                { row.edge, 0.025, 0.69, 0.86 },
                { row.edge, 0.025, 0.69, 0 },
            }
            grid(emit, bridge, 8, function(layer, u)
                local angle = u * 2 * pi
                local z0, base, top, w = unpack(layer)
                local dx = 1.09 * w * curve(cos(angle), 0.38)
                local depth = 0.5 * (base + top + (top - base) * w * curve(sin(angle), 0.38))
                return skin(a + dx / shellRadius(z0), z0, depth), shade(graphite, 1 + 0.22 * cos(angle))
            end)
            inset(emit, a, z, 2.1, 1.29, 0.53, {
                { 2.1, 0.86, gasket },
                { 0, 0.86, graphite },
                { 0.28, 1.34, steel },
                { 1.32, 1.38, graphite },
            })
            fastener(emit, skin(a, z, 1.30), (radial(a) + Z * slopeRatio):GetNormalized(), 0.83)
        end
    end
    -- The interior latch moves with the curved panel.
    local latch = pi / 2 - 0.229
    inset(
        emit,
        latch,
        39.6,
        2.45,
        7.0,
        0.62,
        { { 0, -1.53, graphite }, { 0.3, -1.89, steel }, { 0.7, -2.06, gasket }, { 2.46, -2.04, gasket } }
    )
    inset(
        emit,
        latch,
        39.6,
        1.14,
        5.02,
        0.81,
        { { 0, -1.96, steel }, { 0.54, -2.86, nickel }, { 1.18, -2.91, steel } }
    )
    inset(emit, latch, 45.42, 1.28, 0.45, 0.11, { { 0, -1.96, amber }, { 0.45, -2.2, amber } })
    local rows = outline(doorEdge, -1.52)
    surfaceBand(emit, rows, 18, function(row, u)
        return pi / 2 + row[2] * (2 * u - 1)
    end, -1.63, lining)
    surfaceBand(emit, rows, 18, function(row, u)
        return pi / 2 + row[2] * (2 * u - 1)
    end, 0.06)
    frame(emit, pi / 2, doorEdge, {
        { -1.52, -1.63, lining },
        { -0.90, -1.64, gasket },
        { -0.90, 0.38, graphite },
        { -1.36, 0.43, steel },
        { -1.52, 0.06, ivory },
    }, 18)
    inset(emit, pi / 2 - 0.267, 41.3, 1.68, 5.55, 0.38, {
        { 0, 0.00, ivory },
        { 0.23, 0.3, steel },
        { 0.38, 0.25, gasket },
        { 0.78, 0.32, throat },
        { 0.98, 0.72, nickel },
        { 1.68, 0.71, steel },
    })
end

-- Lateral thrust is still signed along the original body axes. The center
-- of each twin ferrule now lies on the sloping skin above the seal.
local vents = {}
for i = 5, 8 do
    local along = i <= 6 and X or Y
    local across = i <= 6 and Y or X
    for _, side in ipairs({ -1, 1 }) do
        local dir = along * side
        local r = dir + across * (i % 2 == 1 and 1 or -1)
        local az = math.atan2(r.y * 0.433, r.x)
        local a = az + r.x * r.y * (i <= 6 and -0.049 or 0.049)
        vents[#vents + 1] = { index = i, sign = -side, pos = skin(a, 16.02, 1.51), dir = dir, az = a, socket = az }
    end
end
local bells = {}
for i = 1, 4 do
    bells[i] = radial(math.rad(i * 90 - 45)) * 19.7 - Z * 33.25
end

local function details(emit)
    for _, z in ipairs({ 10.55, 75 }) do
        for _, deg in ipairs({ 65, 169 }) do
            fastener(
                emit,
                skin(math.rad(deg), z, 0.12),
                (radial(math.rad(deg)) + Z * slopeRatio):GetNormalized(),
                0.96
            )
        end
    end
    -- Recessed service ports, one pair below each side of the belt.
    for _, sign in ipairs({ -1, 1 }) do
        local n = (Y * sign - Z * 0.49):GetNormalized()
        local v = n:Cross(X)
        local origin = Y * sign * 55.38 - Z * 4.05
        grid(emit, { { -5.67, 0 }, { -5.39, 0.84 }, { 5.39, 0.84 }, { 5.67, 0 } }, 8, function(row, u)
            local a = 2 * pi * u
            return origin
                + X * row[1]
                + (n * curve(cos(a), 0.3) * 0.88 + v * curve(sin(a), 0.3) * 2.81) * (0.94 + row[2] * 0.06)
                + n * row[2],
                shade(graphite, 0.9 + 0.2 * sin(a))
        end)
        for _, k in ipairs({ -1, 1 }) do
            grid(
                emit,
                {
                    { 2.23, 1.44, gasket },
                    { 2.18, 2.1, nickel },
                    { 1.6, 2.15, steel },
                    { 1.47, 1.97, gasket },
                    {
                        0,
                        1.79,
                        throat,
                    },
                },
                18,
                function(row, u)
                    local a = 2 * pi * u
                    return origin + X * k * 2.52 + (X * cos(a) + v * sin(a)) * row[1] + n * row[2],
                        shade(row[3], 0.95 + 0.19 * sin(a))
                end
            )
        end
    end
    for _, v in ipairs(vents) do
        if v.index <= 6 then
            inset(emit, v.socket, 15.5, 6.25, 3.27, 0.65, {
                { 0, -0.06, ivory },
                { 0.37, 0.26, shadow },
                { 0.58, 0.24, gasket },
                { 1.19, 0.24, graphite },
                { 3.8, 0.24, graphite },
            })
        end
        local a = v.az
        local p = skin(a, 15.5, 0.26)
        local n = (radial(a) + Z * slopeRatio):GetNormalized()
        local across = Z:Cross(n):GetNormalized()
        local up = n:Cross(across)
        grid(
            emit,
            {
                { 2.24, -0.18, gasket },
                { 2.18, 0.45, steel },
                { 2.05, 1.13, nickel },
                { 1.9, 1.31, ivory },
                { 1.58, 1.31, nickel },
                { 1.43, 1.15, gasket },
                { 1.33, 0.23, throat },
                { 0, 0.22, throat },
            },
            20,
            function(row, u)
                local t = 2 * pi * u
                return p + (across * cos(t) + up * sin(t)) * row[1] + n * row[2],
                    shade(row[3], 0.84 + 0.24 * sin(t) + 0.20 * cos(t - 0.2))
            end
        )
    end
end

-- Upholstery built around the invisible vehicle seat. The upper bolster and
-- the head restraint lean back behind the pilot's eye.
local function chair(emit)
    local leather = Color(106, 101, 96)
    local function pad(x, y, z, dx, dy, dz, lean, material)
        local rows = {
            { 0, -1, 0.32 },
            { 0.73, -1, 0.48 },
            { 0.94, -0.88, 0.65 },
            { 1, -0.59, 0.86 },
            { 1, 0.49, 0.95 },
            { 0.96, 0.79, 1.02 },
            { 0.86, 0.95, 1.1 },
            { 0.68, 1, 1.08 },
            { 0, 1, 0.97 },
        }
        grid(emit, rows, 32, function(row, u)
            local t = u * 2 * pi
            local h = dz * row[2]
            local p = vec(
                x - lean * h + dx * row[1] * curve(cos(t), 0.56),
                y + dy * row[1] * curve(sin(t), 0.56) * (1 - 0.085 * row[2]),
                z + h
            )
            return p, shade(material or leather, row[3] * (0.82 + 0.19 * cos(t + 0.8)))
        end)
    end
    -- The seat pan ends behind the calves. A narrow pedestal frees the
    -- floor between the feet and the boarding hatch.
    pad(-22.8, 0, 40, 4.25, 14.8, 15, 0.12, graphite)
    pad(-20.9, 0, 41, 3.8, 11.7, 12.5, 0.1)
    pad(-20.1, 0, 58.4, 4.75, 9.3, 6.65, 0.04, Color(131, 126, 122))
    pad(-5.4, 0, 20, 13.2, 12.6, 2.38, 0, steel)
    pad(-4.9, 0, 23.7, 12.7, 12.2, 4.25, -0.04)
    for _, sign in ipairs({ -1, 1 }) do
        pad(-16.1, sign * 13.9, 41.5, 4.1, 2.4, 11.9, 0.17)
        pad(-5.4, sign * 14.4, 30.5, 11.4, 2.22, 5.19, 0.12, graphite)
        pad(-5.2, sign * 14.42, 35.6, 10.94, 2.1, 1.05, 0)
        fastener(emit, vec(4.05, sign * 16.36, 30.5), Y * sign, 1.62)
        -- Stowed webbing follows the shoulder cushion, with a low-profile cam lock.
        grid(
            emit,
            {
                { -1.11, 0, Color(128, 58, 26) },
                { -0.94, 0.18, amber },
                { -0.78, 0.22, Color(214, 87, 28) },
                { 0.84, 0.22, Color(183, 71, 26) },
                { 1, 0.17, amber },
                { 1.08, 0, graphite },
            },
            16,
            function(row, u)
                local z = 28.6 + 25 * u
                local x = -16.98 - 0.095 * (z - 41) - 1.9 * math.abs(u * 2 - 1) ^ 6
                return vec(x + row[2], sign * (5.6 + u * 1.28) + row[1], z), row[3]
            end
        )
        pad(-16.68, sign * 6.33, 41.6, 0.6, 1.36, 1.33, 0.12, graphite)
        pad(-16.08, sign * 6.33, 41.6, 0.11, 1.15, 0.42, 0.12, steel)
    end
end

-- Recessed liner panels, tie-down sockets and narrow indirect lighting.
-- Static cabin trim is baked once, independently of the moving display.
-- The entire footprint sits on the flat inner disk. Keep the tread in
-- the Nova boot plane and make only the side walls vary in height.
local function footrest(emit)
    local pitch = Angle(-10.4, 0, 0)
    local forward, up = pitch:Forward(), pitch:Up()
    local top = vec(18, 0, 11.44) + up * 2.96
    local function slab(center, dx, dy, height, color)
        local corners = {}
        for i, sign in ipairs({ { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } }) do
            local p = center + forward * (sign[1] * dx) + Y * (sign[2] * dy)
            local q = height and p - up * height or vec(p.x, p.y, 8.23)
            corners[i] = { { p, color }, { q, shade(color, 0.72) } }
        end
        emit(corners[1][1], corners[2][1], corners[3][1], corners[4][1])
        for i, a in ipairs(corners) do
            local b = corners[i % 4 + 1]
            emit(a[1], b[1], b[2], a[2])
        end
    end
    slab(top, 9.2, 11, nil, graphite)
    for i = -3, 3 do
        slab(top + forward * (i * 2.35) + up * 0.20, 0.31, 10.6, 0.20, gasket)
    end
end
local function furniture(emit)
    footrest(emit)
    local thread = Color(83, 90, 98)
    local lamp = Color(243, 227, 201)
    local function strip(a, b, z, d, w, col, n)
        grid(
            emit,
            { { -w, graphite }, { -0.66 * w, col }, { 0.67 * w, col }, { w, gasket } },
            n or 32,
            function(row, u)
                return skin(math.rad(Lerp(u, a, b)), z + row[1], d), row[2]
            end
        )
    end
    for _, side in ipairs({ -1, 1 }) do
        strip(side * 50, side * 63, 73.75, -1.84, 0.53, lamp, 10)
        if side > 0 then
            strip(123, 158, 73.75, -1.84, 0.53, lamp, 20)
            strip(162, 177, 73.75, -1.84, 0.53, lamp, 10)
        else
            strip(-116, -140, 73.75, -1.84, 0.53, lamp, 14)
            strip(-144, -177, 73.75, -1.84, 0.53, lamp, 18)
        end
        strip(side * 1, side * 46, 13.8, -1.9, 0.35, thread)
        strip(side * 51, side * 65, 13.8, -1.9, 0.35, thread, 10)
        strip(side * 6, side * 37, 16.9, -2.1, 0.38, lamp)
        -- Two dark defogger vents beneath the windshield.
        for i = 0, 13 do
            local a = side * (8 + 1.94 * i)
            strip(a, a + side * 1.18, 19.3, -1.86, 0.94, gasket, 2)
        end
    end
    for _, a in ipairs({ -142, -112, -80, -49, 48, 121, 160 }) do
        grid(
            emit,
            {
                { -1.44, 0.0, lining },
                { -1.01, 0.92, thread },
                { -0.71, 1.17, graphite },
                { 0.75, 1.17, graphite },
                { 1.01, 0.92, thread },
                { 1.44, 0, lining },
            },
            7,
            function(row, u)
                return skin(math.rad(a + row[1]), 10 + 65 * u, -1.48 - row[2]), row[3]
            end
        )
    end
    -- Circular cabin floor, service panels, crown seal and diffused ceiling light.
    local function disk(z, rows)
        local angles = z == 8 and floorSeam or roofSeam
        grid(emit, rows, #angles - 1, function(row, u)
            local a = angles[1 + math.Round(u * (#angles - 1))]
            return radial(a) * row[1] + Z * (z + row[2]), row[3]
        end)
    end
    disk(8, {
        { 0, 0.23, graphite },
        { 29, 0.23, lining },
        { 29.4, 0.15, gasket },
        { 30, 0.22, steel },
        { 30.4, 0.21, graphite },
        { 48, 0.18, lining },
        { 50, 0.25, gasket },
        { 51, 0.66, graphite },
        { 56, 1.15, lining },
        { 56.36, 1.17, gasket },
        { shellRadius(7.6) - 1.45, -0.4, gasket },
    })
    disk(brow, {
        { 0, -0.8, lining },
        { 7.8, -0.81, graphite },
        { 8, -1.12, steel },
        { 8.5, -1.14, lamp },
        { 9.24, -1.14, lamp },
        { 9.55, -1.04, steel },
        { 10, -0.72, gasket },
        { 23, -0.52, graphite },
        { 24, -1.28, gasket },
        { shellRadius(brow) - 1.45, 0, gasket },
    })
    for j = 0, 7 do
        local a = j * pi / 4
        fastener(emit, radial(a) * 41 + Z * 8.15, Z, 0.88)
        grid(emit, { { 30.6, 0 }, { 47.9, 0 } }, 1, function(row, u)
            return radial(a + 0.005 * u) * row[1] + Z * 8.35, gasket
        end)
    end
end

local function hatch(b, dt)
    local p = LocalPlayer()
    if not IsValid(p) then
        return
    end
    local q = b:WorldToLocal(p:EyePos())
    local board = b:GetNWString("v1_phase") == "READY"
        and not p:InVehicle()
        and q:Length() < 145
        and q.y > math.abs(q.x) * 0.6
        and not b:GetNWBool("v1_test")
    b.v1open = math.Approach(b.v1open or 0, board and 1 or 0, dt / 0.74)
end
local function glazing(b)
    if #windows == 0 or C.seated() == b then
        return
    end
    local eye = b:WorldToLocal(EyePos())
    local az = math.atan2(eye.y, eye.x)
    local shift = 0.50 * az - 0.39
    local function sample(v)
        local p, a = v[1], v[2]
        local h = (p.z - 28) / 52
        local outer = 1 - math.max(0, cos(a - az))
        local band = (a - shift + h * 0.097)
        local gloss = math.exp(-((band / 0.111) ^ 2)) * 0.5 + math.exp(-(((band - 0.132) / 0.026) ^ 2)) * 0.13
        local glow = math.min(1, gloss + 0.13 * outer + 0.075 * h)
        local alpha = math.min(210, 54 + 95 * outer + glow * 104)
        return Color(22 + 205 * glow, 29 + 202 * glow, 37 + 194 * glow, alpha)
    end
    render.SetMaterial(panes)
    local m = Matrix()
    m:SetTranslation(b:GetPos())
    m:SetAngles(b:GetAngles())
    cam.PushModelMatrix(m)
    mesh.Begin(MATERIAL_TRIANGLES, #windows * 2)
    for _, w in ipairs(windows) do
        for _, v in ipairs(w) do
            if v.epoch ~= eye then
                v.epoch = eye
                v.tint = sample(v)
            end
        end
        panel(w[1][1], w[2][1], w[3][1], w[4][1], w[1].tint, w[2].tint, w[3].tint, w[4].tint)
    end
    mesh.End()
    cam.PopModelMatrix()
end
-- Soft contact shading follows the brush directly under the capsule and shoes.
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
            local plate = b:GetNWEntity("v1_pad" .. (i + 1))
            if IsValid(plate) then
                contactShadow(plate:GetPos(), 17.5, 13, 189)
            end
        end
    end
end
hook.Add("PostDrawTranslucentRenderables", "VOne.Glass", function(depth, sky)
    if depth or sky or C.mapping or not IsValid(C.body) or EyePos():DistToSqr(C.body:GetPos()) > 7000 ^ 2 then
        return
    end
    if C.feed then
        return
    end
    contacts(C.body)
    glazing(C.body)
end)
-- Profiles are in part coordinates. The bell includes the throat and the
-- inside return of the rolled lip. Its exit stays at the old plume origin.
local function turned(rows, n, exponent)
    return bake(function(emit)
        grid(emit, rows, n, function(row, u)
            local a = u * 2 * pi
            local x, y = cos(a), sin(a)
            if exponent then
                x, y = curve(x, exponent), curve(y, exponent)
            end
            local spec = math.max(0, cos(a - 0.18)) ^ 20 + 0.54 * math.max(0, cos(a + 1.93)) ^ 26
            local f = 0.845 + 0.22 * cos(a + 0.7) + spec * (row[4] or 0.48)
            if row[1] == 0 then
                f = 0.84
            end
            return vec(x * row[1], y * row[1], row[2]), shade(row[3], f)
        end)
    end)
end
local function nozzle()
    local bronze = Color(95, 81, 69)
    return turned({
        { 0, 20.7, gasket },
        { 12.3, 20.7, shadow },
        { 12.1, 17, shadow },
        { 10.4, 16.58, steel },
        { 9.1, 16.45, gasket },
        { 7.8, 16.39, gasket },
        { 7.7, 15.92, steel },
        { 7.46, 15.52, nickel },
        { 7.46, 12.25, steel },
        { 7.6, 11.9, graphite },
        { 7.9, 11.62, nickel },
        { 8.38, 10.6, bronze },
        { 9.72, 7.8, bronze },
        { 11.06, 4.55, bronze },
        { 12.06, 1.3, bronze },
        { 12.15, 0.78, graphite },
        { 12.42, 0.66, nickel },
        { 12.42, 0.16, steel },
        { 12.15, 0, ivory },
        { 11.7, 0, steel },
        { 11.46, 0.28, gasket },
        { 11.17, 1.18, graphite, 0.12 },
        { 9.61, 6.45, gasket },
        { 6.81, 11.5, throat },
        { 5.82, 14.4, throat },
        { 0, 14.4, throat },
    }, 48)
end
local function mechanism()
    local tire = Color(33, 31, 29)
    local metal = Color(77, 81, 86)
    local satin = Color(206, 201, 188)
    local function shaft(color)
        return turned({
            { 0, 0, gasket },
            { 0.85, 0, steel },
            { 1, 0.03, color },
            { 1, 0.94, color },
            { 0.91, 1, steel },
            { 0, 1, gasket },
        }, 18)
    end
    return {
        bell = nozzle(),
        foot = turned({
            { 0, -1.72, gasket },
            { 7.08, -1.72, tire },
            { 7.43, -1.44, tire },
            { 7.48, -0.73, tire },
            { 7.56, -0.63, nickel },
            { 7.49, -0.19, steel },
            { 5.52, 1.54, metal },
            { 5.24, 1.88, satin },
            { 3.15, 1.91, steel },
            { 2.67, 2.13, graphite },
            { 2.59, 3.54, metal },
            { 0, 3.54, gasket },
        }, 8),
        lock = turned({
            { 0, -1, graphite },
            { 0.36, -1, graphite },
            { 0.43, -0.995, amber },
            { 0.94, -0.99, amber },
            { 1, -0.94, steel },
            { 1, 0.94, steel },
            { 0.94, 0.99, amber },
            { 0.43, 0.995, amber },
            { 0.36, 1, graphite },
            { 0, 1, graphite },
        }, 8),
        -- Short shoulders stop the forks before the finished pin ends.
        spindle = turned({
            { 0, -1, nickel },
            { 0.35, -1, nickel },
            { 0.44, -0.98, steel },
            { 0.51, -0.98, gasket },
            { 0.78, -0.98, metal },
            { 0.89, -0.95, steel },
            { 0.89, -0.91, graphite },
            { 0.62, -0.90, gasket },
            { 0.62, 0.90, gasket },
            { 0.89, 0.91, graphite },
            { 0.89, 0.95, steel },
            { 0.78, 0.98, metal },
            { 0.51, 0.98, gasket },
            { 0.44, 0.98, steel },
            { 0.35, 1, nickel },
            { 0, 1, nickel },
        }, 24),
        bearing = turned({
            { 0.56, -1, gasket },
            { 0.82, -1, steel },
            { 0.96, -0.92, graphite },
            { 1, -0.75, metal },
            { 1, 0.75, metal },
            { 0.96, 0.92, graphite },
            { 0.82, 1, steel },
            { 0.56, 1, gasket },
        }, 24),
        pin = turned({
            { 0, -1, nickel },
            { 0.5, -1, nickel },
            { 0.61, -0.96, graphite },
            { 0.66, -0.93, gasket },
            { 0.88, -0.93, metal },
            { 1, -0.82, steel },
            { 1, 0.82, metal },
            { 0.88, 0.93, graphite },
            { 0.66, 0.93, gasket },
            { 0.61, 0.96, steel },
            { 0.5, 1, satin },
            { 0, 1, nickel },
        }, 28),
        rail = turned({
            { 0, 0, graphite },
            { 0.89, 0, steel },
            { 1, 0.04, metal },
            { 1, 0.14, metal },
            { 0.81, 0.93, graphite },
            { 0.79, 1, metal },
            { 0, 1, gasket },
        }, 24, 0.28),
        cylinder = turned({
            { 0, 0, gasket },
            { 0.74, 0, steel },
            { 0.94, 0.047, graphite },
            { 0.94, 0.098, steel },
            { 1, 0.11, satin },
            { 1, 0.135, steel },
            { 1, 0.16, satin },
            { 1, 0.84, nickel },
            { 1, 0.87, steel },
            { 0.96, 0.92, satin },
            { 0.71, 0.97, steel },
            { 0.65, 1, gasket },
            { 0, 1, gasket },
        }, 24),
        shaft = shaft(satin),
        link = shaft(graphite),
        socket = turned({
            { 0, 0, gasket },
            { 0.96, 0, graphite },
            { 1, 0.05, metal },
            { 0.63, 0.92, metal },
            { 0.57, 1, graphite },
            { 0, 1, gasket },
        }, 24, 0.42),
    }
end
local function component(b, parts, p, a, scale)
    local m = Matrix()
    m:SetTranslation(b:LocalToWorld(p))
    m:SetAngles(b:LocalToWorldAngles(a))
    if scale then
        m:Scale(scale)
    end
    cam.PushModelMatrix(m)
    for _, obj in ipairs(parts) do
        obj:Draw()
    end
    cam.PopModelMatrix()
end
local function rod(b, part, p, q, width, depth)
    local d = q - p
    local a = d:Angle()
    a.p = a.p + 90
    component(b, part, p, a, vec(depth or width, width, d:Length()))
end
local knuckle = 4.55
-- The brace root follows the actual turned profile. A straight blend
-- between the two seats can leave the root hanging clear of the belly.
local function braceSeat(anchor, rise)
    local z = math.Clamp(anchor.z + rise, belly[2][2], belly[#belly][2])
    local i = 3
    while belly[i][2] < z do
        i = i + 1
    end
    local a, b = belly[i - 1], belly[i]
    local radius = Lerp((z - a[2]) / (b[2] - a[2]), a[1], b[1])
    local scale = (radius - 1.53) / anchor:Length2D()
    return vec(anchor.x * scale, anchor.y * scale, z)
end
local function leg(b, parts, i, extension)
    local az = i * 90 - 45
    local r = radial(math.rad(az))
    local t = Z:Cross(r)
    local folded = 1 - extension
    local hub = r * (63.8 - 0.5 * folded) + Z * (-0.85 + 6 * folded)
    local reach = b:GetNWFloat("v1_span", 98) - 63.8
    -- Hold the last actual stroke during retraction. The next terrain
    -- solution is applied progressively as the gear unfolds for landing.
    local trim = b.v1trim or {}
    b.v1trim = trim
    if b:GetNWBool("v1_down") then
        trim[i] = b:GetNWFloat("v1_leg" .. i, 0)
    end
    local drop = 48.25 - 0.85 - knuckle - (trim[i] or 0) * extension
    -- Swing outward first, then telescope along the slope of the cabin.
    -- Cant each stowed shoe away from the perimeter of the windscreen.
    local sign = i % 2 == 1 and 1 or -1
    local yaw = az + sign * 5 * folded
    local endDir = radial(math.rad(yaw))
    local stowed = endDir * (shellRadius(76) + 5.26) + Z * 76
    local rise = stowed - hub
    local theta = Lerp(extension, math.atan2(rise:Dot(r), rise.z), pi - math.atan2(reach, drop))
    local length = Lerp(extension, math.sqrt(rise:Dot(r) ^ 2 + rise.z ^ 2), math.sqrt(reach ^ 2 + drop ^ 2))
    local foot = hub + (r * sin(theta) + Z * cos(theta)) * length + t * rise:Dot(t) * folded
    local contact = Angle(0, yaw, 0)
    contact:RotateAroundAxis(Z:Cross(endDir), -114.84 * folded)
    local pad = b:GetNWEntity("v1_pad" .. i)
    if extension > 0.999 and IsValid(pad) then
        local padAngle = b:WorldToLocalAngles(pad:GetAngles())
        local anchor = b:WorldToLocal(pad:GetPos()) + padAngle:Up() * knuckle
        if anchor:DistToSqr(foot) < 38 ^ 2 then
            foot, contact = anchor, padAngle
        end
    end
    local axis = (foot - hub):GetNormalized()
    local side = (t - axis * t:Dot(axis)):GetNormalized()
    local function pivot(p, size, half, lock)
        local a = side:Angle()
        a.p = a.p + 90
        component(b, lock and parts.lock or parts.pin, p, a, vec(size, size, half))
    end
    local base = r * (49.6 + 5 * folded) + Z * (-6.8 + 10.1 * folded)
    rod(b, parts.socket, base, hub, 5.27, 5.42)
    -- The outer tube stays on the shoulder. The inner rail travels
    -- through the collar to the articulated foot.
    local collar = hub + axis * math.min(34, (foot - hub):Length() - 7)
    rod(b, parts.rail, hub + axis * 1.35, collar, 2.48, 2.88)
    rod(b, parts.shaft, collar, foot, 1.92)
    rod(b, parts.cylinder, collar - axis * 1.25, collar + axis * 1.25, 3.14)
    pivot(hub, 3.53, 5.63)
    pivot(hub, 2.65, 6.08, true)
    pivot(foot, 2.33, 3.15)
    pivot(foot, 1.64, 3.62, true)
    component(b, parts.foot, foot - contact:Up() * knuckle, contact)
    -- Separate the ram, telescoping beam and folding brace into three
    -- lanes in the hinge frame. The cross-pin stays above the collar
    -- even when the terrain calls for a very long stroke.
    local lane = side * (sign * 4.64)
    local joint = hub + axis * 28.6
    local shoulder = hub + axis * 6.6
    local root = shoulder + lane
    local piston = joint + lane
    local head = LerpVector(0.61, root, piston)
    pivot(shoulder + lane * 0.50, 1.44, 3.54)
    rod(b, parts.cylinder, root, head, 1.55)
    rod(b, parts.shaft, LerpVector(0.565, root, piston), piston, 0.87)
    pivot(joint, 1.87, 5.94)
    -- Keep the lower attachment out at the shoulder until the brace
    -- clears the belt. Then it follows the belly to its deployed seat.
    local slide = ease(math.Clamp((extension - 0.60) / 0.40, 0, 1))
    local start = hub - r * 0.46 - Z * 4.85
    local corner = r * 61.8 - Z * 13.9
    local bottom = r * 46.1 - Z * 16.8
    local center = LerpVector(slide, LerpVector(slide, start, corner), LerpVector(slide, corner, bottom))
    local anchor = center - lane
    local elbow = joint - lane
    local sleeve = LerpVector(0.5, anchor, elbow)
    local socket = braceSeat(anchor, 1.9 + 1.2 * slide)
    rod(b, parts.link, socket, anchor, 1.53)
    rod(b, parts.link, anchor, sleeve, 1.17)
    rod(b, parts.shaft, LerpVector(0.48, anchor, elbow), elbow, 0.74)
    pivot(anchor, 1.75, 1.57)
end
-- Continuous perimeter, from the glass to the rear cover. The first
-- contour is the complete active area, including the camera column.
local function console(emit, point, wHalf, hHalf)
    local ink = Color(13, 17, 21)
    local bezel = Color(37, 42, 46)
    local trim = Color(126, 127, 124)
    local rows = {
        { false, 0.036, 0, ink },
        { 0, 0.036, 0, ink },
        { 0, 0.005, 0, ink },
        { 0.064, -0.047, 0.06, bezel },
        { 0.105, -0.047, 0.10, ink },
        { 0.318, -0.038, 0.304, ink },
        { 0.359, -0.012, 0.35, trim },
        { 0.397, 0.025, 0.39, steel },
        { 0.413, 0.085, 0.406, graphite },
        { 0.413, 0.191, 0.406, bezel },
        { 0.39, 0.216, 0.386, ink },
        { 0.39, 0.274, 0.386, ink },
        { 0.40, 0.301, 0.39, graphite },
        { 0.355, 0.49, 0.35, graphite },
        { 0.236, 0.62, 0.32, bezel },
        { 0, 0.67, 0.31, bezel },
        { -0.3, 0.67, 0.25, bezel },
        { -0.38, 0.715, 0.18, graphite },
        { -0.54, 0.75, 0.15, bezel },
        { false, 0.75, 0, bezel },
    }
    grid(emit, rows, 36, function(row, u)
        -- Cap each face at its own perimeter, including the rear bevel.
        if not row[1] then
            return point(0, 0, row[2]), row[4]
        end
        local j = math.Round(u * 36) % 36
        local k = math.floor(j / 9)
        local a = (k + (j % 9) / 8) * pi / 2
        local r = row[3]
        local x = (k == 0 or k == 3) and 1 or -1
        local y = k < 2 and 1 or -1
        local w = wHalf + row[1] - r
        local h = hHalf + row[1] - r
        local cap = row[2] == 0.036 or row[2] == 0.75
        local light = cap and 1 or 0.93 - 0.25 * sin(a) - 0.07 * cos(a)
        return point(x * w + r * cos(a), y * h + r * sin(a), row[2]), shade(row[4], light)
    end)
end
-- The base clears the forward edge of the footrest. Its skirt seats on
-- the floor at z=8.2 and the two forks straddle the central bearing.
local function pedestal(emit)
    local rows = {
        { 4.54, 8.13, gasket },
        { 4.54, 8.42, graphite },
        { 4.26, 8.62, steel },
        { 4.17, 8.76, lining },
        { 3.04, 8.76, lining },
        { 2.58, 9.17, graphite },
        { 2.52, 9.61, gasket },
        { 2.44, 9.86, steel },
        { 2.21, 10.1, graphite },
        { 1.66, 15.55, graphite },
        { 1.63, 15.69, steel },
        { 1.55, 15.88, gasket },
        { 1.36, 16.96, lining },
        { 0, 16.96, lining },
    }
    grid(emit, rows, 36, function(row, u)
        local a = 2 * pi * u
        return vec(floorPivot.x, 0, row[2]) + radial(a) * row[1], shade(row[3], 0.86 + 0.22 * cos(a + 0.9))
    end)
    for i = 1, 4 do
        fastener(emit, vec(floorPivot.x, 0, 8.72) + radial(i * pi / 2 + pi / 4) * 3.57, Z, 0.42)
    end
end
local function suspension(b, parts)
    local elbow, endPoint = screen.elbow, screen.wrist
    local axis = Angle(90, 90, 0)
    local function bearing(p, radius, half)
        component(b, parts.bearing, p, axis, vec(radius, radius, half))
    end
    local function pin(p, radius)
        component(b, parts.spindle, p, axis, vec(radius, radius, 3.8))
    end
    local lower = (elbow - floorPivot):GetNormalized()
    local upper = (endPoint - elbow):GetNormalized()
    component(b, parts.pedestal, vector_origin, angle_zero)
    bearing(floorPivot, 1.66, 1.53)
    pin(floorPivot, 1.6)
    pin(elbow, 1.41)
    pin(endPoint, 1.23)
    for _, sign in ipairs({ -1, 1 }) do
        local outer, inner = Y * (sign * 2.56), Y * (sign * 0.94)
        local ear = endPoint + outer
        -- Four non-overlapping lanes. Each rail ends inside a rounded
        -- boss, leaving the shaft free to turn between paired bushings.
        rod(b, parts.rail, floorPivot + outer + lower * 0.88, elbow + outer - lower * 0.82, 0.58, 1.03)
        rod(b, parts.rail, elbow + inner + upper * 0.82, endPoint + inner - upper * 0.68, 0.55, 0.90)
        rod(b, parts.socket, ear - back * 1.41, ear - back * 0.47, 0.735, 1.02)
        bearing(floorPivot + outer, 1.64, 0.73)
        bearing(elbow + outer, 1.48, 0.73)
        bearing(elbow + inner, 1.48, 0.72)
        bearing(endPoint + inner, 1.25, 0.72)
        bearing(ear, 1.25, 0.76)
    end
end

local function interior(b, parts)
    local function block(p, half, color, a)
        render.DrawBox(b:LocalToWorld(p), b:LocalToWorldAngles(a or angle_zero), -half, half, color)
    end
    component(b, parts.console, screen.offset, angle_zero)
    suspension(b, parts)
    render.SetColorMaterial()
    block(vec(-8, 0, 14.25), vec(8.8, 8, 6.5), graphite)
    for _, sign in ipairs({ -1, 1 }) do
        block(vec(-8, 8.35 * sign, 11.43), vec(9.8, 0.72, 1.68), steel)
        block(vec(-8, 8.35 * sign, 12.86), vec(10.21, 0.85, 0.39), gasket)
    end
end

local shell, doorPanel, seatMesh, cabinTrim, parts
local function drawBells(b)
    for i = 1, 4 do
        component(b, parts.bell, bells[i], Angle(0, i * 90 - 45, 0), vec(0.73, 0.73, 0.85))
    end
end
local function paint(b)
    local deployed = b:GetNWBool("v1_down")
    local now = CurTime()
    local dt = math.max(0, now - (b.v1frame or now))
    b.v1frame = now
    if deployed then
        b.v1gear = math.Approach(b.v1gear or 1, 1, dt * 1.32)
    else
        b.v1gear = math.Clamp((b:GetNWFloat("v1_foldEnd", 0) - now) / 0.75, 0, 1)
    end
    local extension = b.v1gear ^ 2 * (3 - 2 * b.v1gear)
    if not shell then
        parts = mechanism()
        parts.console = bake(function(emit)
            console(emit, onPanel, halfW, halfH)
        end)
        parts.pedestal = bake(pedestal)
        seatMesh = bake(chair)
        cabinTrim = bake(furniture)
        doorPanel = bake(door)
        shell = bake(function(emit)
            cabin(emit)
            details(emit)
        end)
    end
    -- Each fixed lens sees only a subset of the exterior. In particular
    -- the starboard lens at the aft belt sees the aft starboard leg.
    if C.feed then
        render.SetMaterial(paintMat)
        if C.feed == "ENGINES" then
            drawBells(b)
        elseif C.feed == "STARBOARD" then
            component(b, shell, vector_origin, angle_zero)
            leg(b, parts, 3, extension)
        end
        return
    end
    hatch(b, dt)
    screen.pose(b, C.seated() == b, dt)
    render.SetMaterial(paintMat)
    component(b, shell, vector_origin, angle_zero)
    local yaw, lift = hatchMotion(b.v1open)
    component(b, doorPanel, lift, Angle(0, yaw, 0))
    for _, row in ipairs(rollerRows) do
        for _, sign in ipairs({ -1, 1 }) do
            local a = math.rad(90 + yaw + sign * row.angle)
            local base = skin(a, row.z, 0.33)
            rod(b, parts.shaft, base, skin(a, row.z, 1.05) + lift, 0.74)
        end
    end
    component(b, cabinTrim, vector_origin, angle_zero)
    component(b, seatMesh, vector_origin, angle_zero)
    interior(b, parts)
    if C.seated() == b then
        return
    end
    render.SetMaterial(paintMat)
    drawBells(b)
    for i = 1, 4 do
        leg(b, parts, i, extension)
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
    if C.feed ~= "NOSE" then
        exhaust(b)
    end
end)
hook.Add("PostDrawOpaqueRenderables", "VOne.Frame", function(depth, sky)
    if depth or sky or C.mapping or not IsValid(C.body) or EyePos():DistToSqr(C.body:GetPos()) > 7000 ^ 2 then
        return
    end
    if C.feed ~= "NOSE" then
        paint(C.body)
    end
end)
