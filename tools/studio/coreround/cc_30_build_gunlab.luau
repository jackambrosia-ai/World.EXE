--!nonstrict
-- Three-Class Combat v1.3: build the isolated GUNPLAY LAB (Edit mode, Studio MCP or command bar). Native parts only.
-- Refuses any place whose name does not contain "CoreRound". Idempotent: rebuilds Workspace.CC_GunLab, replaces only
-- dummies named "GL_*" in Workspace.CoreRoundYard.Dummies, and one teleport pad (ClassYard.Teleports.TP_ToGunLab).
-- Location: SOUTH of the Class Test Yard, centred on L = (800, 0, 720); ground x 560..1040, z 640..960 (checked empty
-- before building). The Class Test Yard and Movement Yard are not otherwise changed.
--
-- Zones (relative to L; the shooter faces NORTH = -Z from the firing line at z = +150):
--   RANGE   (x -30..30)   stationary L / M / H dummies at 10, 25, 50, 75, 100, 150 studs, distance lines + signs
--   MOVERS  (x 45..105)   crossing / ADAD-strafe / hopping / circling dummies at 20-100 studs, speeds 16-36 studs/s
--   HEIGHT  (x -110..-40) platforms 12 / 24 / 45 high with dummies, a strafer on a 24-high catwalk, a 16-high
--                         shooter balcony (ramp) looking DOWN at ground dummies
--   SPRAY   (x -240..-140) two recoil walls with degree grids: 28.65 studs (1 grid square = 2 deg) and 57.3 studs
--                         (1 square = 1 deg); stand on the yellow spot, aim at the centre cross, hold fire
--   ROUTE   mobility loop around the range: south sprint strip, east vault boxes + slide hill + wall-run walls, north
--           ramp to a 12-high catwalk with two jump gaps, west down-ramp and low cover back to the start
local CollectionService = game:GetService("CollectionService")
assert(string.find(game.Name, "CoreRound") ~= nil, "refusing: place name must contain CoreRound (got " .. game.Name .. ")")

local L = Vector3.new(800, 0, 720)
local C = {
	ground = Color3.fromRGB(54, 58, 64),
	line = Color3.fromRGB(90, 200, 230),
	concrete = Color3.fromRGB(150, 150, 146),
	dark = Color3.fromRGB(26, 30, 36),
	wall = Color3.fromRGB(120, 124, 130),
	accent = Color3.fromRGB(255, 200, 80),
	dummy = Color3.fromRGB(200, 200, 200),
	orange = Color3.fromRGB(255, 140, 40),
	route = Color3.fromRGB(120, 255, 160),
	spray = Color3.fromRGB(225, 228, 232),
	grid = Color3.fromRGB(150, 156, 166),
}
local count = 0

-- empty-site check (ignores our own previous lab and dummies)
do
	local old = workspace:FindFirstChild("CC_GunLab")
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	local ex = {}
	if old then
		table.insert(ex, old)
	end
	local dum = workspace:FindFirstChild("CoreRoundYard") and workspace.CoreRoundYard:FindFirstChild("Dummies")
	if dum then
		for _, m in dum:GetChildren() do
			if string.sub(m.Name, 1, 3) == "GL_" then
				table.insert(ex, m)
			end
		end
	end
	op.FilterDescendantsInstances = ex
	local hits = workspace:GetPartBoundsInBox(CFrame.new(L + Vector3.new(0, 60, 80)), Vector3.new(500, 160, 340), op)
	for _, h in hits do
		if not h:IsA("Terrain") then
			error("refusing: site not empty, found " .. h:GetFullName())
		end
	end
	if old then
		old:Destroy()
	end
end

local lab = Instance.new("Model")
lab.Name = "CC_GunLab"
lab:SetAttribute("Version", "v1.3")

local function folder(name: string, parent: Instance?)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent or lab
	return f
end

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, props: { [string]: any }?)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.Concrete
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props or {} do
		p[k] = v
	end
	p.Parent = parent
	count += 1
	return p
end

local function box(parent, name, x0, y0, z0, x1, y1, z1, color, material, props)
	local size = Vector3.new(math.abs(x1 - x0), math.abs(y1 - y0), math.abs(z1 - z0))
	local c = L + Vector3.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
	return part(parent, name, size, CFrame.new(c), color or C.concrete, material, props)
end

-- ramp rising from (x, y0, zLow) to (x, y1, zHigh) (z may decrease or increase), width w
local function ramp(parent, name, x, w, zLow, zHigh, y0, y1)
	local len = math.abs(zHigh - zLow)
	local h = y1 - y0
	local p = Instance.new("WedgePart")
	p.Name = name
	p.Anchored = true
	p.Size = Vector3.new(w, h, len)
	p.Color = C.concrete
	p.Material = Enum.Material.Concrete
	-- a WedgePart is full height at +Z and zero at -Z (local); turn it so the high end is at zHigh
	local yaw = if zHigh > zLow then 0 else math.pi
	p.CFrame = CFrame.new(L + Vector3.new(x, y0 + h / 2, (zLow + zHigh) / 2)) * CFrame.Angles(0, yaw, 0)
	p.Parent = parent
	count += 1
	return p
end

local function sign(parent, text: string, pos: Vector3, facing: Vector3, w: number?, hgt: number?)
	w = w or (#text * 0.9 + 2)
	hgt = hgt or 2.2
	local p = part(parent, "Sign", Vector3.new(w, hgt, 0.3), CFrame.lookAt(L + pos, L + pos + facing), C.dark, Enum.Material.SmoothPlastic, { CanCollide = false, CanQuery = false })
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.CanvasSize = Vector2.new(w * 40, hgt * 40)
	sg.Parent = p
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.TextColor3 = Color3.new(1, 1, 1)
	t.Font = Enum.Font.GothamBold
	t.TextScaled = true
	t.Text = text
	t.Parent = sg
	return p
end
local SOUTH = Vector3.new(0, 0, 1) -- signs face the shooter (south)

------------------------------------------------------------------------------------------------ ground + arrival
local Z0, Z1, X0, X1 = -80, 240, -240, 240
part(lab, "Ground", Vector3.new(X1 - X0, 2, Z1 - Z0), CFrame.new(L + Vector3.new((X0 + X1) / 2, -1, (Z0 + Z1) / 2)), C.ground, Enum.Material.Asphalt)
for _, s in { { 0, Z0, X1 - X0, 1 }, { 0, Z1, X1 - X0, 1 }, { X0, (Z0 + Z1) / 2, 1, Z1 - Z0 }, { X1, (Z0 + Z1) / 2, 1, Z1 - Z0 } } do
	part(lab, "Edge", Vector3.new(s[3], 0.08, s[4]), CFrame.new(L + Vector3.new(s[1], 0.04, s[2])), C.line, Enum.Material.Neon, { CanCollide = false })
end
sign(lab, "GUNPLAY LAB v1.3  -  G gun tuning panel   F4 dev panel   LMB fire  RMB aim  R reload", Vector3.new(0, 6.5, 236), SOUTH, 58)
sign(lab, "<- SPRAY WALLS    HEIGHT    RANGE    MOVERS ->    route: follow the green strip", Vector3.new(0, 4, 236), SOUTH, 50)
local spawnMark = part(lab, "Arrival", Vector3.new(6, 0.06, 6), CFrame.new(L + Vector3.new(0, 0.03, 200)), C.accent, Enum.Material.Neon, { CanCollide = false })

-- teleports: back to the class yard (here) and to the lab (in the class yard, beside its arrival)
local tp = folder("Teleports")
local back = part(tp, "TP_ToClassYard", Vector3.new(8, 0.4, 8), CFrame.new(L + Vector3.new(16, 0.2, 210)), Color3.fromRGB(120, 200, 255), Enum.Material.Neon, { CanCollide = false })
sign(tp, "TO CLASS TEST YARD", Vector3.new(16, 4, 214), SOUTH, 10)
back:SetAttribute("CC_To", Vector3.new(800, 4, 234))
CollectionService:AddTag(back, "CC_Teleport")
local cy = workspace:FindFirstChild("ClassYard")
local cyTp = cy and cy:FindFirstChild("Teleports")
if cyTp then
	local oldPad = cyTp:FindFirstChild("TP_ToGunLab")
	if oldPad then
		oldPad:Destroy()
	end
	local oldSign = cyTp:FindFirstChild("Sign_ToGunLab")
	if oldSign then
		oldSign:Destroy()
	end
	local to = Instance.new("Part")
	to.Name = "TP_ToGunLab"
	to.Anchored, to.CanCollide = true, false
	to.Size = Vector3.new(8, 0.4, 8)
	to.CFrame = CFrame.new(784, 0.2, 240)
	to.Color = Color3.fromRGB(255, 200, 80)
	to.Material = Enum.Material.Neon
	to:SetAttribute("CC_To", L + Vector3.new(0, 4, 196))
	CollectionService:AddTag(to, "CC_Teleport")
	to.Parent = cyTp
	local s = sign(cyTp, "TO GUNPLAY LAB", Vector3.new(784, 4, 244) - L, SOUTH, 10)
	s.Name = "Sign_ToGunLab"
end

------------------------------------------------------------------------------------------------ dummies
local cry = workspace:FindFirstChild("CoreRoundYard") or Instance.new("Folder")
cry.Name = "CoreRoundYard"
cry.Parent = workspace
local D = cry:FindFirstChild("Dummies") or Instance.new("Folder")
D.Name = "Dummies"
D.Parent = cry
for _, m in D:GetChildren() do
	if string.sub(m.Name, 1, 3) == "GL_" then
		m:Destroy()
	end
end
local classCol = { Light = Color3.fromRGB(120, 210, 255), Medium = Color3.fromRGB(150, 230, 120), Heavy = Color3.fromRGB(255, 150, 90) }
local nd = 0
local function dummy(name: string, rel: Vector3, class: string, yawDeg: number?, extra: { [string]: any }?)
	nd += 1
	local m = Instance.new("Model")
	m.Name = "GL_" .. name
	local col = classCol[class]
	local cf = CFrame.new(L + rel) * CFrame.Angles(0, math.rad(yawDeg or 180), 0)
	local function dp(n, s, c, color, mat, props)
		local p = Instance.new("Part")
		p.Name = n
		p.Anchored = true
		p.Size = s
		p.CFrame = c
		p.Color = color
		p.Material = mat or Enum.Material.SmoothPlastic
		for k, v in props or {} do
			p[k] = v
		end
		p.Parent = m
		count += 1
		return p
	end
	local hrp = dp("HumanoidRootPart", Vector3.new(2, 2, 1), cf * CFrame.new(0, 3, 0), C.dummy, nil, { Transparency = 1, CanCollide = false })
	dp("Torso", Vector3.new(2, 2, 1), cf * CFrame.new(0, 3, 0), C.dummy)
	dp("Head", Vector3.new(1.2, 1.2, 1.2), cf * CFrame.new(0, 4.6, 0), C.dummy)
	dp("Visor", Vector3.new(1.0, 0.3, 0.1), cf * CFrame.new(0, 4.75, -0.62), C.orange, Enum.Material.Neon, { CanCollide = false, CanQuery = false })
	dp("Left Arm", Vector3.new(1, 2, 1), cf * CFrame.new(-1.5, 3, 0), C.dummy)
	dp("Right Arm", Vector3.new(1, 2, 1), cf * CFrame.new(1.5, 3, 0), C.dummy)
	dp("Left Leg", Vector3.new(1, 2, 1), cf * CFrame.new(-0.5, 1, 0), C.dummy)
	dp("Right Leg", Vector3.new(1, 2, 1), cf * CFrame.new(0.5, 1, 0), C.dummy)
	dp("ClassBand", Vector3.new(2.05, 0.4, 1.05), cf * CFrame.new(0, 3.6, 0), col, Enum.Material.Neon, { CanCollide = false, CanQuery = false })
	m.PrimaryPart = hrp
	m:SetAttribute("CR_Dummy", true)
	m:SetAttribute("CR_Team", "Orange")
	m:SetAttribute("CC_Class", class)
	for k, v in extra or {} do
		m:SetAttribute(k, if typeof(v) == "Vector3" then L + v else v)
	end
	local bb = Instance.new("BillboardGui")
	bb.Name = "Diag"
	bb.Size = UDim2.fromOffset(170, 30)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 3.6, 0)
	bb.MaxDistance = 35
	bb.Parent = hrp
	local t = Instance.new("TextLabel")
	t.Name = "Text"
	t.BackgroundTransparency = 0.4
	t.BackgroundColor3 = Color3.fromRGB(12, 16, 22)
	t.Size = UDim2.fromScale(1, 1)
	t.TextColor3 = Color3.new(1, 1, 1)
	t.Font = Enum.Font.Code
	t.TextScaled = true
	t.Text = class .. "  " .. name
	t.Parent = bb
	m.Parent = D
	return m
end
-- a moving dummy: path endpoints a / b are ground positions (HRP is 3 above them)
local function mover(name, class, a: Vector3, b: Vector3, speed, pattern, extra)
	local e = { CR_MoveA = a + Vector3.new(0, 3, 0), CR_MoveB = b + Vector3.new(0, 3, 0), CR_MoveSpeed = speed, CR_MovePattern = pattern }
	for k, v in extra or {} do
		e[k] = v
	end
	return dummy(name, a, class, 180, e)
end

local FL = 150 -- firing line z
------------------------------------------------------------------------------------------------ RANGE
local R = folder("Range")
part(R, "FiringLine", Vector3.new(60, 0.06, 0.5), CFrame.new(L + Vector3.new(0, 0.03, FL)), C.accent, Enum.Material.Neon, { CanCollide = false })
sign(R, "RANGE  stationary L / M / H", Vector3.new(0, 3, FL + 6), SOUTH, 18)
for _, d in { 10, 25, 50, 75, 100, 150 } do
	part(R, "Dist" .. d, Vector3.new(60, 0.06, 0.4), CFrame.new(L + Vector3.new(0, 0.03, FL - d)), C.line, Enum.Material.Neon, { CanCollide = false, Transparency = 0.3 })
	sign(R, tostring(d), Vector3.new(-33, 1.4, FL - d), SOUTH, 4)
end
dummy("R10_M", Vector3.new(-12, 0, FL - 10), "Medium")
for i, c in { "Light", "Medium", "Heavy" } do
	dummy("R25_" .. string.sub(c, 1, 1), Vector3.new(-26 + i * 6, 0, FL - 25), c)
	dummy("R50_" .. string.sub(c, 1, 1), Vector3.new(2 + i * 6, 0, FL - 50), c)
	dummy("R100_" .. string.sub(c, 1, 1), Vector3.new(-12 + i * 6, 0, FL - 100), c)
end
dummy("R75_M", Vector3.new(-18, 0, FL - 75), "Medium")
dummy("R150_H", Vector3.new(-10, 0, FL - 150), "Heavy")
dummy("R150_M", Vector3.new(10, 0, FL - 150), "Medium")

------------------------------------------------------------------------------------------------ MOVERS
local M = folder("Movers")
local MX = 75
part(M, "FiringSpot", Vector3.new(6, 0.06, 6), CFrame.new(L + Vector3.new(MX, 0.03, FL)), C.accent, Enum.Material.Neon, { CanCollide = false })
sign(M, "MOVERS  strafe / cross / hop / circle", Vector3.new(MX, 3, FL + 6), SOUTH, 20)
local function lane(d, half)
	part(M, "Track" .. d, Vector3.new(half * 2, 0.06, 0.4), CFrame.new(L + Vector3.new(MX, 0.03, FL - d)), C.line, Enum.Material.Neon, { CanCollide = false, Transparency = 0.5 })
	sign(M, tostring(d), Vector3.new(MX - half - 4, 1.4, FL - d), SOUTH, 4)
end
lane(20, 12)
mover("M20_Strafe", "Light", Vector3.new(MX - 12, 0, FL - 20), Vector3.new(MX + 12, 0, FL - 20), 18, "strafe")
lane(35, 18)
mover("M35_Cross", "Medium", Vector3.new(MX - 18, 0, FL - 35), Vector3.new(MX + 18, 0, FL - 35), 26, "line")
lane(50, 16)
mover("M50_Hop", "Light", Vector3.new(MX - 16, 0, FL - 50), Vector3.new(MX + 16, 0, FL - 50), 16, "hop", { CR_HopHeight = 7, CR_HopEvery = 1.3 })
lane(70, 20)
mover("M70_Strafe", "Medium", Vector3.new(MX - 20, 0, FL - 70), Vector3.new(MX + 20, 0, FL - 70), 22, "strafe")
lane(100, 30)
mover("M100_Fast", "Heavy", Vector3.new(MX - 30, 0, FL - 100), Vector3.new(MX + 30, 0, FL - 100), 36, "line")
part(M, "CircleMark", Vector3.new(0.06, 28, 28), CFrame.new(L + Vector3.new(MX, 0.04, FL - 85)) * CFrame.Angles(0, 0, math.rad(90)), C.line, Enum.Material.Neon, { Shape = Enum.PartType.Cylinder, CanCollide = false, Transparency = 0.8 })
mover("M85_Circle", "Light", Vector3.new(MX, 0, FL - 85), Vector3.new(MX + 14, 0, FL - 85), 20, "circle")

------------------------------------------------------------------------------------------------ HEIGHT
local H = folder("Height")
local HX = -75
part(H, "FiringSpot", Vector3.new(6, 0.06, 6), CFrame.new(L + Vector3.new(HX, 0.03, FL)), C.accent, Enum.Material.Neon, { CanCollide = false })
sign(H, "HEIGHT  12 / 24 / 45 high + balcony", Vector3.new(HX, 3, FL + 6), SOUTH, 20)
-- platforms (deck tops at the given height) with a pillar
local function platform(name, x, z, h, w)
	box(H, name .. "_Pillar", x - 2, 0, z - 2, x + 2, h - 1, z + 2, C.wall)
	box(H, name .. "_Deck", x - w / 2, h - 1, z - w / 2, x + w / 2, h, z + w / 2, C.concrete)
	sign(H, tostring(h) .. " high", Vector3.new(x, h - 2.5, z + w / 2 + 0.3), SOUTH, 6)
end
platform("P12", HX - 15, FL - 30, 12, 10)
dummy("H12_L", Vector3.new(HX - 15, 12, FL - 30), "Light")
platform("P24", HX + 15, FL - 55, 24, 10)
dummy("H24_M", Vector3.new(HX + 15, 24, FL - 55), "Medium")
-- 24-high catwalk with a strafing Light
box(H, "Catwalk24", HX - 30, 23, FL - 74, HX + 10, 24, FL - 66, C.concrete)
box(H, "Catwalk24_PillarW", HX - 29, 0, FL - 71, HX - 27, 23, FL - 69, C.wall)
box(H, "Catwalk24_PillarE", HX + 7, 0, FL - 71, HX + 9, 23, FL - 69, C.wall)
mover("H24_Strafe", "Light", Vector3.new(HX - 26, 24, FL - 70), Vector3.new(HX + 6, 24, FL - 70), 18, "strafe")
platform("P45", HX - 15, FL - 95, 45, 10)
dummy("H45_H", Vector3.new(HX - 15, 45, FL - 95), "Heavy")
-- shooter balcony 16 high behind the firing spot, reached by a ramp from the south; ground dummies below it
box(H, "Balcony", HX - 8, 15, FL + 12, HX + 8, 16, FL + 28, C.concrete)
box(H, "Balcony_Rail", HX - 8, 16, FL + 12, HX + 8, 17, FL + 12.6, C.wall)
box(H, "Balcony_Pillar", HX - 2, 0, FL + 18, HX + 2, 15, FL + 22, C.wall)
ramp(H, "BalconyRamp", HX, 8, FL + 68, FL + 28, 0, 16)
sign(H, "BALCONY: shoot down", Vector3.new(HX, 18.5, FL + 12), SOUTH, 12)
dummy("Below20_M", Vector3.new(HX + 4, 0, FL - 8), "Medium")
mover("Below35_Strafe", "Heavy", Vector3.new(HX - 12, 0, FL - 20), Vector3.new(HX + 12, 0, FL - 20), 16, "strafe")

------------------------------------------------------------------------------------------------ SPRAY WALLS
local S = folder("Spray")
local walls = folder("SprayWalls")
local EYE = 4.9 -- approximate first-person eye height of the standard character standing on the ground
local function sprayWall(x, dist, label, squareDeg)
	local z = FL - dist
	part(S, "Spot_" .. label, Vector3.new(3, 0.06, 3), CFrame.new(L + Vector3.new(x, 0.03, FL)), C.accent, Enum.Material.Neon, { CanCollide = false })
	sign(S, string.format("SPRAY %s: %.1f studs, 1 square = %d deg", label, dist, squareDeg), Vector3.new(x, 3, FL + 4), SOUTH, 22)
	local W, Hh = 40, 34
	local wall = part(walls, "SprayWall_" .. label, Vector3.new(W, Hh, 1), CFrame.new(L + Vector3.new(x, Hh / 2, z - 0.5)), C.spray, Enum.Material.SmoothPlastic)
	-- grid (1 stud spacing at 28.65 = 2 deg; at 57.3 one stud = 1 deg): thin lines every square, bold every 5
	local step = 1
	for i = -math.floor(W / 2 / step), math.floor(W / 2 / step) do
		local bold = i % 5 == 0
		part(S, "GridV", Vector3.new(if bold then 0.09 else 0.04, Hh, 0.05), CFrame.new(L + Vector3.new(x + i * step, Hh / 2, z + 0.03)), if i == 0 then C.orange else C.grid, Enum.Material.SmoothPlastic, { CanCollide = false, CanQuery = false })
	end
	for j = -math.floor(EYE / step), math.floor((Hh - EYE) / step) do
		local bold = j % 5 == 0
		part(S, "GridH", Vector3.new(W, if bold then 0.09 else 0.04, 0.05), CFrame.new(L + Vector3.new(x, EYE + j * step, z + 0.03)), if j == 0 then C.orange else C.grid, Enum.Material.SmoothPlastic, { CanCollide = false, CanQuery = false })
	end
	part(S, "Centre", Vector3.new(0.6, 0.6, 0.08), CFrame.new(L + Vector3.new(x, EYE, z + 0.06)), Color3.fromRGB(255, 40, 40), Enum.Material.Neon, { CanCollide = false, CanQuery = false })
	return wall
end
sprayWall(-165, 28.65, "NEAR", 2)
sprayWall(-215, 57.3, "FAR", 1)

------------------------------------------------------------------------------------------------ ROUTE
local Rt = folder("Route")
local function strip(x0, z0, x1, z1)
	box(Rt, "Strip", math.min(x0, x1) - 4, 0, math.min(z0, z1) - 4, math.max(x0, x1) + 4, 0.05, math.max(z0, z1) + 4, C.route, Enum.Material.Neon, { CanCollide = false, Transparency = 0.75 })
end
-- south sprint strip (start/finish beside the arrival)
strip(-125, 225, 125, 225)
sign(Rt, "ROUTE: sprint east -> vault -> slide hill -> wall-run -> catwalk -> back west", Vector3.new(60, 3, 218), SOUTH, 40)
-- east leg (x = 125) going north
strip(125, 225, 125, -45)
box(Rt, "Vault3", 119, 0, 168, 131, 3, 172, C.wall)
box(Rt, "Vault5", 119, 0, 148, 131, 5, 152, C.wall)
ramp(Rt, "SlideHill_Up", 125, 12, 140, 120, 0, 8)
box(Rt, "SlideHill_Top", 119, 7, 110, 131, 8, 120, C.concrete)
ramp(Rt, "SlideHill_Down", 125, 12, 80, 110, 0, 8) -- high end at z 110: descends going north (slide while firing west)
box(Rt, "WallA", 133, 0, 30, 134, 14, 70, C.wall) -- wall-run on the right (east) side
box(Rt, "WallB", 116, 0, -10, 117, 14, 22, C.wall) -- chain to the left (west) side
-- north ramp up to the catwalk
ramp(Rt, "NorthRamp", 125, 10, -15, -45, 0, 12)
box(Rt, "CatwalkCorner_E", 120, 11, -60, 130, 12, -45, C.concrete)
-- catwalk z -60..-50, height 12, west to x -125, with jump gaps (10 at x 40..50, 16 at x -48..-32)
local CW = { { 120, 50 }, { 40, -32 }, { -48, -120 } }
for i, seg in CW do
	box(Rt, "Catwalk" .. i, seg[2], 11, -60, seg[1], 12, -50, C.concrete)
end
box(Rt, "CatwalkCorner_W", -130, 11, -60, -120, 12, -45, C.concrete)
for _, x in { 110, 80, 0, -60, -100 } do
	box(Rt, "CatwalkLeg", x - 1, 0, -56, x + 1, 11, -54, C.wall)
end
sign(Rt, "GAP 10", Vector3.new(45, 14, -50), SOUTH, 5)
sign(Rt, "GAP 16", Vector3.new(-40, 14, -50), SOUTH, 5)
-- west leg: down-ramp then south with low cover
ramp(Rt, "WestRamp", -125, 10, -15, -45, 0, 12)
strip(-125, -45, -125, 225)
for i, z in { 40, 80, 120, 160 } do
	box(Rt, "Cover" .. i, -131, 0, z - 1, -119, 4, z + 1, C.wall)
end

------------------------------------------------------------------------------------------------ views (camera markers)
local views = folder("Views")
for name, v in { View_Range = { Vector3.new(0, 30, 230), Vector3.new(0, 0, 60) }, View_Route = { Vector3.new(200, 60, 230), Vector3.new(0, 0, 60) }, View_Spray = { Vector3.new(-190, 12, 175), Vector3.new(-190, 6, 100) } } do
	part(views, name, Vector3.new(1, 1, 1), CFrame.lookAt(L + v[1], L + v[2]), C.accent, Enum.Material.Neon, { CanCollide = false, CanQuery = false, CanTouch = false, Transparency = 1 })
end

lab.Parent = workspace
return { parts = count, dummies = nd, spawn = spawnMark.Position }
