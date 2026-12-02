--!nonstrict
-- Movement Foundation v1: build the isolated MOVEMENT YARD (Edit mode, command bar or Studio MCP). Native parts only.
-- Refuses any place whose name does not contain "CoreRound" (use WorldEXE_CoreRound_MoveYard_v1.rbxlx).
-- Sets BOTH gates (Workspace.WORLD_EXE_CoreRound, Workspace.WORLD_EXE_MoveFoundation) and turns off the Roblox
-- shift-lock option (Left Shift sprints). Rebuilds Workspace.MoveYard from scratch (idempotent).
-- Units: studs. Scale basis 1 m = 3.4896 studs. Storey = 13 studs (~3.7 m floor to floor).
--
-- Zones (see the signs in the yard):
--   A  speed lane (flat, markers every 10 studs, 300 long)          B  slopes 10 / 20 / 30 deg + platforms
--   C  standard stair (rise 1, run 1.6) + headroom gates 6 / 6.5 / 7 / 8
--   D  vault row (thin walls 1..5 high) + mantle row (deep blocks 4..10 high) + air-mantle ledges 8..14
--   E  3-storey building: windows (sill 3, 7 tall), balconies with railings, interior stairs, ladder shaft, exterior
--      ladder, roof with parapet, combat-sized ground-floor room with cover
--   F  rooftop gap run (roofs at 26, gaps 8 / 14 / 20 / 26 / 32)
--   G  grapple tower (70 tall, gallery at 45), overhang (underside test), recessed target, NO-GRAPPLE glass panel
local HS = game:GetService("HttpService")
assert(string.find(game.Name, "CoreRound", 1, true), "core round test place only")

local old = workspace:FindFirstChild("MoveYard")
if old then
	old:Destroy()
end
local yard = Instance.new("Folder")
yard.Name = "MoveYard"
yard.Parent = workspace

local count = 0
local C = {
	ground = Color3.fromRGB(92, 98, 108),
	concrete = Color3.fromRGB(150, 152, 156),
	wall = Color3.fromRGB(178, 170, 160),
	dark = Color3.fromRGB(60, 64, 72),
	accent = Color3.fromRGB(40, 200, 235),
	warn = Color3.fromRGB(255, 170, 40),
	red = Color3.fromRGB(220, 60, 60),
	green = Color3.fromRGB(70, 200, 110),
}

local function folder(name, parent)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent or yard
	return f
end

local function part(parent, name, size, cf, color, material, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color or C.concrete
	p.Material = material or Enum.Material.Concrete
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props then
		for k, v in props do
			p[k] = v
		end
	end
	p.Parent = parent
	count += 1
	return p
end

-- box from min corner (x0,y0,z0) to max corner
local function box(parent, name, x0, y0, z0, x1, y1, z1, color, material, props)
	local size = Vector3.new(math.abs(x1 - x0), math.abs(y1 - y0), math.abs(z1 - z0))
	local c = Vector3.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
	return part(parent, name, size, CFrame.new(c), color, material, props)
end

local function sign(parent, text, pos, facing, w)
	w = w or 10
	local p = part(parent, "Sign", Vector3.new(w, 2.2, 0.3), CFrame.lookAt(pos, pos + facing), C.dark, Enum.Material.SmoothPlastic, { CanCollide = false, CanQuery = false })
	p:SetAttribute("MF_NoGrapple", true)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 40
	sg.LightInfluence = 0
	sg.Parent = p
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.TextColor3 = Color3.fromRGB(240, 245, 255)
	l.TextScaled = true
	l.Font = Enum.Font.GothamBold
	l.Text = text
	l.Parent = sg
	return p
end

local function truss(parent, name, x, z, y0, y1)
	local h = y1 - y0
	local t = Instance.new("TrussPart")
	t.Name = name
	t.Anchored = true
	t.Size = Vector3.new(2, math.max(2, math.floor(h / 2 + 0.5) * 2), 2)
	t.CFrame = CFrame.new(x, y0 + t.Size.Y / 2, z)
	t.Color = C.warn
	t.Parent = parent
	count += 1
	return t
end

-- a wall along X (axis "x") or Z with rectangular openings {c = centre along the wall, w, b = bottom, t = top}
local function wall(parent, name, axis, a0, a1, fixed, y0, y1, thick, openings, color)
	local cuts = {}
	for _, o in openings do
		table.insert(cuts, { o.c - o.w / 2, o.c + o.w / 2, o.b, o.t })
	end
	table.sort(cuts, function(p, q)
		return p[1] < q[1]
	end)
	local function seg(s0, s1, h0, h1)
		if s1 - s0 < 0.01 or h1 - h0 < 0.01 then
			return
		end
		if axis == "x" then
			box(parent, name, s0, h0, fixed - thick / 2, s1, h1, fixed + thick / 2, color or C.wall)
		else
			box(parent, name, fixed - thick / 2, h0, s0, fixed + thick / 2, h1, s1, color or C.wall)
		end
	end
	local cur = a0
	for _, ct in cuts do
		seg(cur, ct[1], y0, y1)
		seg(ct[1], ct[2], y0, ct[3])
		seg(ct[1], ct[2], ct[4], y1)
		cur = ct[2]
	end
	seg(cur, a1, y0, y1)
end

-- a horizontal slab x0..x1, z0..z1 at top y with rectangular holes {x0,z0,x1,z1}
local function slab(parent, name, x0, z0, x1, z1, y, thick, holes, color)
	local xs = { x0, x1 }
	for _, h in holes do
		table.insert(xs, math.clamp(h[1], x0, x1))
		table.insert(xs, math.clamp(h[3], x0, x1))
	end
	table.sort(xs)
	for i = 1, #xs - 1 do
		local a, b = xs[i], xs[i + 1]
		if b - a > 0.01 then
			local zs = { { z0, z1 } }
			for _, h in holes do
				if h[1] < b - 0.01 and h[3] > a + 0.01 then
					local nz = {}
					for _, iv in zs do
						if h[4] <= iv[1] or h[2] >= iv[2] then
							table.insert(nz, iv)
						else
							if h[2] > iv[1] then
								table.insert(nz, { iv[1], h[2] })
							end
							if h[4] < iv[2] then
								table.insert(nz, { h[4], iv[2] })
							end
						end
					end
					zs = nz
				end
			end
			for _, iv in zs do
				if iv[2] - iv[1] > 0.01 then
					box(parent, name, a, y - thick, iv[1], b, y, iv[2], color or C.concrete)
				end
			end
		end
	end
end

-- stairs: n steps of rise r, run u, width w, starting at (x, y, z) climbing along dir (unit X or Z vector)
local function stairs(parent, name, x, y, z, dir, n, r, u, w)
	for i = 1, n do
		local along = (i - 0.5) * u
		local c = Vector3.new(x, 0, z) + dir * along
		local h = y + i * r
		local size = if math.abs(dir.X) > 0.5 then Vector3.new(u, i * r, w) else Vector3.new(w, i * r, u)
		part(parent, name, size, CFrame.new(c.X, y + i * r / 2, c.Z), C.concrete)
		local _ = h
	end
end

------------------------------------------------------------------------------------------------ ground + spawn
local base = part(yard, "Ground", Vector3.new(900, 2, 900), CFrame.new(0, -1, 0), C.ground, Enum.Material.Asphalt)
-- v2.3: the ground IS grappleable (owner footage: ground pulls). It was no-grapple in v1.
base:SetAttribute("MF_NoGrapple", nil)
local spawn = Instance.new("SpawnLocation")
spawn.Name = "Spawn"
spawn.Anchored = true
spawn.Size = Vector3.new(10, 1, 10)
spawn.CFrame = CFrame.new(0, 0.5, 0)
spawn.Neutral = true
spawn.Duration = 0
spawn.Color = C.accent
spawn.Material = Enum.Material.SmoothPlastic
spawn.Parent = yard
sign(yard, "MOVEMENT YARD v1  -  F4 dev panel", Vector3.new(0, 4, 12), Vector3.new(0, 0, -1), 16)

------------------------------------------------------------------------------------------------ A speed lane
local A = folder("A_SpeedLane")
for i = 0, 30 do
	local z = -20 - i * 10
	part(A, "Mark" .. i * 10, Vector3.new(20, 0.06, if i % 5 == 0 then 0.6 else 0.25), CFrame.new(0, 0.03, z), if i % 5 == 0 then C.accent else C.wall, Enum.Material.Neon, { CanCollide = false })
	if i % 5 == 0 then
		sign(A, tostring(i * 10), Vector3.new(-12, 2, z), Vector3.new(0, 0, 1), 4)
	end
end
sign(A, "A  SPEED LANE (studs)", Vector3.new(0, 4, -16), Vector3.new(0, 0, 1), 12)

------------------------------------------------------------------------------------------------ B slopes
local B = folder("B_Slopes")
for i, ang in { 10, 20, 30 } do
	local x = 30 + i * 18
	local H = 14
	local th = math.rad(ang)
	local L = H / math.sin(th)
	local z0 = -20
	local topC = Vector3.new(x, H / 2, z0 - L * math.cos(th) / 2)
	local n = Vector3.new(0, math.cos(th), math.sin(th))
	part(B, "Slope" .. ang, Vector3.new(12, 1, L), CFrame.new(topC - n * 0.5) * CFrame.Angles(th, 0, 0), C.concrete)
	local zt = z0 - L * math.cos(th)
	box(B, "Top" .. ang, x - 6, 0, zt - 12, x + 6, H, zt + 0.2, C.concrete)
	truss(B, "Ladder" .. ang, x, zt - 13, 0, H)
	sign(B, ang .. " DEG", Vector3.new(x, 3, z0 + 2), Vector3.new(0, 0, 1), 6)
end

------------------------------------------------------------------------------------------------ C stairs + headroom
local Cz = folder("C_Stairs")
stairs(Cz, "Stair", 110, 0, -20, Vector3.new(0, 0, -1), 13, 1, 1.6, 8)
box(Cz, "Landing", 106, 0, -20 - 13 * 1.6 - 10, 114, 13, -20 - 13 * 1.6, C.concrete)
sign(Cz, "C  STAIR rise 1 / run 1.6 (13 = 1 storey)", Vector3.new(110, 3, -17), Vector3.new(0, 0, 1), 12)
for i, hgt in { 6, 6.5, 7, 8 } do
	local x = 130 + i * 12
	box(Cz, "GateL" .. hgt, x - 4, 0, -21, x - 3, hgt + 1, -20)
	box(Cz, "GateR" .. hgt, x + 3, 0, -21, x + 4, hgt + 1, -20)
	box(Cz, "GateTop" .. hgt, x - 4, hgt, -21, x + 4, hgt + 1, -20, C.warn)
	sign(Cz, "clear " .. hgt, Vector3.new(x, hgt + 2.2, -20.4), Vector3.new(0, 0, 1), 5)
end

------------------------------------------------------------------------------------------------ D vault / mantle
local D = folder("D_VaultMantle")
sign(D, "D  VAULT (thin, 1..5)   MANTLE (deep, 4..10)   AIR MANTLE (8..14)", Vector3.new(-30, 4, 26), Vector3.new(0, 0, -1), 30)
for i, hgt in { 1, 2, 3, 3.5, 4, 4.5, 5 } do
	local x = -90 + i * 12
	box(D, "Vault" .. hgt, x - 4, 0, 40, x + 4, hgt, 40.8, C.warn)
	sign(D, "v " .. hgt, Vector3.new(x, hgt + 1.6, 39.6), Vector3.new(0, 0, -1), 3)
end
for i, hgt in { 4, 5, 6, 7, 7.5, 8, 9, 10 } do
	local x = -100 + i * 12
	box(D, "Mantle" .. hgt, x - 4, 0, 70, x + 4, hgt, 80, C.concrete)
	sign(D, "m " .. hgt, Vector3.new(x, hgt + 1.6, 69.6), Vector3.new(0, 0, -1), 3)
end
for i, hgt in { 8, 10, 12, 14 } do
	local x = 20 + i * 12
	box(D, "Ledge" .. hgt, x - 4, 0, 70, x + 4, hgt, 80, C.dark)
	sign(D, "jump+m " .. hgt, Vector3.new(x, hgt + 1.6, 69.6), Vector3.new(0, 0, -1), 4)
end

------------------------------------------------------------------------------------------------ E building
local E = folder("E_Building")
local bx0, bx1, bz0, bz1 = -170, -122, -110, -74 -- 48 x 36
local S = 13 -- storey
local T = 1 -- wall thickness
local function windows(door)
	local o = {}
	for _, c in { -14, 0, 14 } do
		if door and c == 0 then
			table.insert(o, { c = c, w = 6, b = 0, t = 8.5 })
		else
			table.insert(o, { c = c, w = 6, b = 3, t = 10 })
		end
	end
	return o
end
local cx, cz = (bx0 + bx1) / 2, (bz0 + bz1) / 2
for f = 0, 2 do
	local y0, y1 = f * S, (f + 1) * S
	local front, back = windows(f == 0), windows(false)
	local fo, bo = {}, {}
	for _, o in front do
		table.insert(fo, { c = cx + o.c, w = o.w, b = y0 + o.b, t = y0 + o.t })
	end
	for _, o in back do
		table.insert(bo, { c = cx + o.c, w = o.w, b = y0 + o.b, t = y0 + o.t })
	end
	wall(E, "WallFront" .. f, "x", bx0, bx1, bz1 - T / 2, y0, y1, T, fo)
	wall(E, "WallBack" .. f, "x", bx0, bx1, bz0 + T / 2, y0, y1, T, bo)
	local side = { { c = cz, w = 6, b = y0 + 3, t = y0 + 10 } }
	wall(E, "WallW" .. f, "z", bz0 + T, bz1 - T, bx0 + T / 2, y0, y1, T, side)
	wall(E, "WallE" .. f, "z", bz0 + T, bz1 - T, bx1 - T / 2, y0, y1, T, if f == 0 then { { c = cz, w = 6, b = 0, t = 8.5 } } else side)
end
-- floors (holes: stair flight 1 under floor 1, flight 2 under floor 2, ladder shaft through floor 2 and the roof)
local stair1 = { bx0 + 2, bz0 + 2, bx0 + 2 + 22, bz0 + 8 } -- x0,z0,x1,z1
local stair2 = { bx0 + 2, bz0 + 9, bx0 + 2 + 22, bz0 + 15 }
local shaft = { bx1 - 6, bz1 - 6, bx1 - 2, bz1 - 2 }
slab(E, "Floor1", bx0, bz0, bx1, bz1, S, 1, { stair1 })
slab(E, "Floor2", bx0, bz0, bx1, bz1, 2 * S, 1, { stair2, shaft })
slab(E, "Roof", bx0, bz0, bx1, bz1, 3 * S, 1, { shaft })
-- parapet (3 high) on the roof
box(E, "ParapetF", bx0, 3 * S, bz1 - 1, bx1, 3 * S + 3, bz1)
box(E, "ParapetB", bx0, 3 * S, bz0, bx1, 3 * S + 3, bz0 + 1)
box(E, "ParapetW", bx0, 3 * S, bz0 + 1, bx0 + 1, 3 * S + 3, bz1 - 1)
box(E, "ParapetE", bx1 - 1, 3 * S, bz0 + 1, bx1, 3 * S + 3, bz1 - 1)
-- interior stairs, both climbing along +X and exiting past the hole's east end (flight 1: ground -> floor 1;
-- flight 2: floor 1 -> floor 2, reached around its west end on floor 1)
stairs(E, "Stair1", bx0 + 2.8, 0, (stair1[2] + stair1[4]) / 2, Vector3.new(1, 0, 0), 13, 1, 1.6, 5.6)
stairs(E, "Stair2", bx0 + 2.8, S, (stair2[2] + stair2[4]) / 2, Vector3.new(1, 0, 0), 13, 1, 1.6, 5.6)
-- ladder shaft (floor 1 -> roof) and an exterior ladder on the east wall (ground -> roof, parapet above)
truss(E, "LadderShaft", bx1 - 4, bz1 - 4, S, 3 * S + 1)
truss(E, "LadderOutside", bx1 + 1, cz + 8, 0, 3 * S)
-- balconies (floor 1 and 2, front, centre window) with railings 3.5 high
for f = 1, 2 do
	local y = f * S
	box(E, "Balcony" .. f, cx - 7, y - 1, bz1, cx + 7, y, bz1 + 5)
	box(E, "RailF" .. f, cx - 7, y, bz1 + 4.6, cx + 7, y + 3.5, bz1 + 5, C.dark)
	box(E, "RailW" .. f, cx - 7, y, bz1, cx - 6.6, y + 3.5, bz1 + 4.6, C.dark)
	box(E, "RailE" .. f, cx + 6.6, y, bz1, cx + 7, y + 3.5, bz1 + 4.6, C.dark)
end
-- ground-floor combat room: cover blocks and pillars
for _, c in { { -158, -90 }, { -134, -90 }, { -146, -82 }, { -146, -98 } } do
	box(E, "Cover", c[1] - 4, 0, c[2] - 1, c[1] + 4, 4, c[2] + 1, C.dark)
end
for _, c in { { -158, -100 }, { -134, -80 } } do
	box(E, "Pillar", c[1] - 1, 0, c[2] - 1, c[1] + 1, S - 1, c[2] + 1, C.wall)
end
sign(E, "E  BUILDING  storey 13  windows sill 3 / 7 tall  railings 3.5  parapet 3", Vector3.new(cx, 4, bz1 + 8), Vector3.new(0, 0, 1), 30)

------------------------------------------------------------------------------------------------ F rooftop gaps
local F = folder("F_Rooftops")
local x = -120
local gaps = { 8, 14, 20, 26, 32 }
for i = 1, 6 do
	box(F, "Roof" .. i, x, 0, 130, x + 24, 26, 154, if i % 2 == 0 then C.wall else C.concrete)
	sign(F, if i <= 5 then ("gap " .. gaps[i]) else "end", Vector3.new(x + 12, 28, 129.6), Vector3.new(0, 0, -1), 5)
	if i == 1 then
		truss(F, "Ladder", x + 12, 128.9, 0, 26)
	end
	x += 24 + (gaps[i] or 0)
end
sign(F, "F  ROOFTOP GAPS (roofs at 26)", Vector3.new(-108, 30, 129), Vector3.new(0, 0, -1), 14)

------------------------------------------------------------------------------------------------ G grapple
local G = folder("G_Grapple")
local gx, gz = 120, 120
box(G, "Tower", gx - 8, 0, gz - 8, gx + 8, 70, gz + 8, C.concrete)
-- gallery ring at 45 (4 wide) with railings
slab(G, "Gallery", gx - 12, gz - 12, gx + 12, gz + 12, 45, 1, { { gx - 8, gz - 8, gx + 8, gz + 8 } })
for _, r in { { gx - 12, gz + 11.6, gx + 12, gz + 12 }, { gx - 12, gz - 12, gx + 12, gz - 11.6 }, { gx - 12, gz - 11.6, gx - 11.6, gz + 11.6 }, { gx + 11.6, gz - 11.6, gx + 12, gz + 11.6 } } do
	box(G, "GalleryRail", r[1], 45, r[2], r[3], 48.5, r[4], C.dark)
end
-- overhang: a 20 x 20 slab at 30 on a pillar (its underside cannot be grappled; its top can)
box(G, "OverhangPillar", gx - 50, 0, gz - 2, gx - 46, 29, gz + 2, C.wall)
box(G, "Overhang", gx - 58, 29, gz - 10, gx - 38, 31, gz + 10, C.concrete)
sign(G, "UNDERSIDE (no grapple)", Vector3.new(gx - 48, 27, gz - 10.4), Vector3.new(0, 0, -1), 8)
-- recessed target: a wall with a niche at 20 (the niche floor is a valid anchor)
box(G, "RecessWallL", gx + 30, 0, gz - 6, gx + 34, 34, gz - 3)
box(G, "RecessWallR", gx + 30, 0, gz + 3, gx + 34, 34, gz + 6)
box(G, "RecessBelow", gx + 30, 0, gz - 3, gx + 34, 20, gz + 3)
box(G, "RecessAbove", gx + 30, 26, gz - 3, gx + 34, 34, gz + 3)
box(G, "RecessBack", gx + 33, 20, gz - 3, gx + 34, 26, gz + 3, C.accent, Enum.Material.SmoothPlastic)
sign(G, "RECESS 20", Vector3.new(gx + 29.6, 28, gz), Vector3.new(-1, 0, 0), 5)
-- no-grapple panel (glass, MF_NoGrapple)
local glass = box(G, "NoGrappleGlass", gx - 8, 10, gz - 30, gx + 8, 40, gz - 29, Color3.fromRGB(160, 220, 255), Enum.Material.Glass, { Transparency = 0.4 })
glass:SetAttribute("MF_NoGrapple", true)
sign(G, "NO-GRAPPLE GLASS", Vector3.new(gx, 8, gz - 30.6), Vector3.new(0, 0, -1), 7)
sign(G, "G  GRAPPLE  tower 70  gallery 45  range 200", Vector3.new(gx, 4, gz - 14), Vector3.new(0, 0, -1), 18)
-- Grapple v2 (owner reference footage 2026-12-02): a loose cube hanging on a rope from a gantry - grapple it and
-- swing below it (the anchor follows the moving part)
box(G, "GantryPillarW", gx - 104, 0, gz + 38, gx - 102, 52, gz + 40, C.dark)
box(G, "GantryPillarE", gx - 78, 0, gz + 38, gx - 76, 52, gz + 40, C.dark)
local beam = box(G, "GantryBeam", gx - 104, 52, gz + 38, gx - 76, 54, gz + 40, C.dark)
local cube = part(G, "HangingCube", Vector3.new(4, 4, 4), CFrame.new(gx - 90, 36, gz + 39), C.warn, Enum.Material.SmoothPlastic)
cube.Anchored = false
local ca = Instance.new("Attachment")
ca.Position = Vector3.new(0, 2, 0)
ca.Parent = cube
local ba = Instance.new("Attachment")
ba.Position = Vector3.new(0, -1, 0)
ba.Parent = beam
local rope = Instance.new("RopeConstraint")
rope.Attachment0 = ba
rope.Attachment1 = ca
rope.Length = 15
rope.Visible = true
rope.Thickness = 0.15
rope.Parent = cube
sign(G, "HANGING CUBE (loose prop)", Vector3.new(gx - 90, 3, gz + 37.6), Vector3.new(0, 0, -1), 9)
-- distance rings on the ground from the tower face (grapple reach)
for _, d in { 25, 50, 75, 100, 125, 150, 175, 200 } do
	part(G, "Ring" .. d, Vector3.new(6, 0.06, 0.4), CFrame.new(gx, 0.03, gz - 8 - d), C.accent, Enum.Material.Neon, { CanCollide = false })
	sign(G, tostring(d), Vector3.new(gx + 5, 1.6, gz - 8 - d), Vector3.new(0, 0, -1), 2.5)
end

------------------------------------------------------------------------------------------------ settings + gates
for _, d in yard:GetDescendants() do
	if d:IsA("BasePart") and d.Name == "Sign" then
		d.CanCollide = false
	end
end
workspace:SetAttribute("WORLD_EXE_CoreRound", true)
workspace:SetAttribute("WORLD_EXE_MoveFoundation", true)
game:GetService("StarterPlayer").EnableMouseLockOption = false -- Left Shift sprints
-- the Core Round server warns without this folder (it has no dummies here)
local cry = workspace:FindFirstChild("CoreRoundYard") or Instance.new("Folder")
cry.Name = "CoreRoundYard"
cry.Parent = workspace
if not cry:FindFirstChild("Dummies") then
	local f = Instance.new("Folder")
	f.Name = "Dummies"
	f.Parent = cry
end
return HS:JSONEncode({ parts = count, folders = #yard:GetChildren() })
