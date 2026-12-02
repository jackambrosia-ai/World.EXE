--!nonstrict
-- Three-Class Combat Prototype v1: build the isolated CLASS TEST YARD (Edit mode, command bar or Studio MCP).
-- Native parts only. Refuses any place whose name does not contain "CoreRound".
-- Builds Workspace.ClassYard from scratch (idempotent) EAST of the Movement Yard (MoveYard ground ends at x = 450; the
-- class yard ground is x 520..1080), adds class dummies to Workspace.CoreRoundYard.Dummies (removes only dummies
-- whose name starts with "CC_"), adds two teleport pads (one beside the MoveYard spawn, one at the class yard
-- arrival) and sets Workspace.WORLD_EXE_ClassCombat = true. The MoveYard itself is not changed.
-- Units: studs (1 m = 3.4896 studs; storey 13).
--
-- Zones (signs in the yard), relative to O = (800, 0, 0):
--   L  shooting lanes: firing line z = +180; stationary Light / Medium / Heavy at 25, 70 and 150 studs, crossing
--      movers at each range, a 26-high rooftop with a target at 70 and a firing rooftop (stairs) behind the line
--   S  Shockwave course: a fan of dummies at 8 / 16 / 24 studs, loose crates, weak walls
--   J  Jump Pad area: ledges 20 / 35 / 50 high with height markers
--   R  Rampage course: 150-long charge lane through weak walls and barricades, dummies along it; slam pit with a
--      16-high drop platform, ground dummies and one dummy on a 6-high ledge (off-ground slam check)
--   B  destructible building: two storeys, weak-wall panels, doors, window barricades, breakable floor panels,
--      cover panels inside
--   T  tracking enclosure: walled 60 x 60 room with inner walls, hidden and patrolling dummies
--   M  mine / detonator zone: corridor with doorways and chokepoints, patrolling dummies
--   V  viewpoints: three 40-high spectator towers + named camera markers (ClassYard.Views)
local HS = game:GetService("HttpService")
local CollectionService = game:GetService("CollectionService")
assert(string.find(game.Name, "CoreRound") ~= nil, "refusing: place name must contain CoreRound (got " .. game.Name .. ")")

local O = Vector3.new(800, 0, 0)
local C = {
	ground = Color3.fromRGB(58, 62, 68),
	line = Color3.fromRGB(90, 200, 230),
	concrete = Color3.fromRGB(150, 150, 146),
	dark = Color3.fromRGB(26, 30, 36),
	wall = Color3.fromRGB(120, 124, 130),
	accent = Color3.fromRGB(255, 200, 80),
	dummy = Color3.fromRGB(200, 200, 200),
	orange = Color3.fromRGB(255, 140, 40),
	weak_wall = Color3.fromRGB(196, 170, 132),
	door = Color3.fromRGB(150, 98, 60),
	barricade = Color3.fromRGB(176, 128, 72),
	floor = Color3.fromRGB(170, 160, 140),
	cover = Color3.fromRGB(140, 150, 120),
	crate = Color3.fromRGB(160, 120, 70),
	pad = Color3.fromRGB(120, 255, 160),
}
local count = 0

local old = workspace:FindFirstChild("ClassYard")
if old then
	old:Destroy()
end
local yard = Instance.new("Model")
yard.Name = "ClassYard"
yard.Parent = workspace

local function folder(name: string, parent: Instance?)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent or yard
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

-- box from local min corner to max corner (relative to O)
local function box(parent, name, x0, y0, z0, x1, y1, z1, color, material, props)
	local size = Vector3.new(math.abs(x1 - x0), math.abs(y1 - y0), math.abs(z1 - z0))
	local c = O + Vector3.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
	return part(parent, name, size, CFrame.new(c), color or C.concrete, material, props)
end

local function sign(parent, text: string, pos: Vector3, facing: Vector3, w: number?)
	w = w or (#text * 0.9 + 2)
	local p = part(parent, "Sign", Vector3.new(w, 2.2, 0.3), CFrame.lookAt(O + pos, O + pos + facing), C.dark, Enum.Material.SmoothPlastic, { CanCollide = false, CanQuery = false })
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.CanvasSize = Vector2.new(w * 40, 88)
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

-- a breakable (CollectionService tag CC_Breakable + CC_Kind); CCDestruct prepares it on the server
local function breakable(parent, kind: string, size: Vector3, cf: CFrame, name: string?)
	local p = part(parent, name or ("BK_" .. kind), size, cf, C[kind] or C.wall, if kind == "door" or kind == "barricade" then Enum.Material.WoodPlanks else Enum.Material.Brick)
	p:SetAttribute("CC_Kind", kind)
	CollectionService:AddTag(p, "CC_Breakable")
	return p
end

local function stairs(parent, n: number, r: number, u: number, w: number, x: number, y: number, z: number, dir: Vector3)
	for i = 1, n do
		local along = (i - 0.5) * u
		local c = O + Vector3.new(x, 0, z) + dir * along
		local size = if math.abs(dir.X) > 0.5 then Vector3.new(u, i * r, w) else Vector3.new(w, i * r, u)
		part(parent, "Step", size, CFrame.new(c.X, y + i * r / 2, c.Z), C.concrete)
	end
end

------------------------------------------------------------------------------------------------ ground + arrival
part(yard, "Ground", Vector3.new(560, 2, 560), CFrame.new(O + Vector3.new(0, -1, 0)), C.ground, Enum.Material.Asphalt)
-- ground border so the edge reads
for _, s in { { 0, -280, 560, 1 }, { 0, 280, 560, 1 }, { -280, 0, 1, 560 }, { 280, 0, 1, 560 } } do
	part(yard, "Edge", Vector3.new(s[3], 0.08, s[4]), CFrame.new(O + Vector3.new(s[1], 0.04, s[2])), C.line, Enum.Material.Neon, { CanCollide = false })
end
sign(yard, "CLASS TEST YARD v1  -  Q spec  E / F gadgets  LMB fire  RMB aim  R reload  F4 panel", Vector3.new(0, 5, 232), Vector3.new(0, 0, 1), 52)
sign(yard, "<- L lanes   S shockwave   J jump pad   R rampage   B building ->", Vector3.new(0, 2.6, 232), Vector3.new(0, 0, 1), 38)

local tp = folder("Teleports")
local arrival = O + Vector3.new(0, 0, 240)
local back = part(tp, "TP_ToMoveYard", Vector3.new(8, 0.4, 8), CFrame.new(arrival + Vector3.new(16, 0.2, 0)), Color3.fromRGB(120, 200, 255), Enum.Material.Neon)
sign(tp, "TO MOVEMENT YARD", arrival + Vector3.new(16, 4, -4) - O, Vector3.new(0, 0, 1), 10)
-- the MoveYard-side pad: first free 10 x 10 spot near the MoveYard spawn (checked against existing parts)
local spawnPos = Vector3.new(0, 0, 0)
local sp = workspace:FindFirstChild("SpawnLocation", true)
if sp and sp:IsA("BasePart") then
	spawnPos = Vector3.new(sp.Position.X, 0, sp.Position.Z)
end
local op = OverlapParams.new()
op.FilterType = Enum.RaycastFilterType.Exclude
op.FilterDescendantsInstances = { yard }
local padPos
for _, off in { Vector3.new(16, 0, 0), Vector3.new(-16, 0, 0), Vector3.new(0, 0, -16), Vector3.new(16, 0, 16), Vector3.new(-16, 0, 16), Vector3.new(24, 0, 0), Vector3.new(-24, 0, 0), Vector3.new(0, 0, 24) } do
	local c = spawnPos + off + Vector3.new(0, 4, 0)
	local hits = workspace:GetPartBoundsInBox(CFrame.new(c), Vector3.new(10, 7, 10), op)
	local blocked = false
	for _, h in hits do
		if h.Name ~= "Ground" and not h:IsA("Terrain") and h.CanCollide then
			blocked = true
			break
		end
	end
	if not blocked then
		padPos = spawnPos + off
		break
	end
end
padPos = padPos or (spawnPos + Vector3.new(16, 0, 0))
local to = part(tp, "TP_ToClassYard", Vector3.new(8, 0.4, 8), CFrame.new(padPos + Vector3.new(0, 0.2, 0)), C.pad, Enum.Material.Neon)
local toSign = sign(tp, "TO CLASS TEST YARD", padPos + Vector3.new(0, 4, 0) - O, Vector3.new(0, 0, 1), 10)
to:SetAttribute("CC_To", arrival + Vector3.new(0, 4, -6))
back:SetAttribute("CC_To", spawnPos + Vector3.new(0, 4, 6))
CollectionService:AddTag(to, "CC_Teleport")
CollectionService:AddTag(back, "CC_Teleport")
to.CanCollide = false
back.CanCollide = false
toSign.Parent = tp

------------------------------------------------------------------------------------------------ dummies
local cry = workspace:FindFirstChild("CoreRoundYard") or Instance.new("Folder")
cry.Name = "CoreRoundYard"
cry.Parent = workspace
local D = cry:FindFirstChild("Dummies") or Instance.new("Folder")
D.Name = "Dummies"
D.Parent = cry
for _, m in D:GetChildren() do
	if string.sub(m.Name, 1, 3) == "CC_" then
		m:Destroy()
	end
end
local classCol = { Light = Color3.fromRGB(120, 210, 255), Medium = Color3.fromRGB(150, 230, 120), Heavy = Color3.fromRGB(255, 150, 90) }
local nd = 0
local function dummy(name: string, rel: Vector3, class: string, yawDeg: number?, extra: { [string]: any }?)
	nd += 1
	local m = Instance.new("Model")
	m.Name = "CC_" .. name
	local col = classCol[class]
	local cf = CFrame.new(O + rel) * CFrame.Angles(0, math.rad(yawDeg or 0), 0)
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
		m:SetAttribute(k, if typeof(v) == "Vector3" then O + v else v)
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

------------------------------------------------------------------------------------------------ L  shooting lanes
local L = folder("L_Lanes")
local lineZ = 180
part(L, "FiringLine", Vector3.new(110, 0.06, 0.5), CFrame.new(O + Vector3.new(-200, 0.03, lineZ)), C.line, Enum.Material.Neon, { CanCollide = false })
sign(L, "L  SHOOTING LANES  25 / 70 / 150", Vector3.new(-200, 3, lineZ + 4), Vector3.new(0, 0, 1), 20)
local classes = { "Light", "Medium", "Heavy" }
for li, range in { 25, 70, 150 } do
	local z = lineZ - range
	part(L, "RangeMark" .. range, Vector3.new(110, 0.06, 0.4), CFrame.new(O + Vector3.new(-200, 0.03, z)), C.accent, Enum.Material.Neon, { CanCollide = false })
	sign(L, tostring(range), Vector3.new(-258, 2, z), Vector3.new(0, 0, 1), 4)
	for ci, class in classes do
		dummy(string.format("Lane%d_%s", range, class), Vector3.new(-240 + ci * 10, 0, z), class, 180)
	end
	-- a mover crossing each range
	dummy(string.format("Lane%d_Mover", range), Vector3.new(-170, 0, z - 2), classes[li], 180, { CR_MoveA = Vector3.new(-175, 3, z - 2), CR_MoveB = Vector3.new(-150, 3, z - 2), CR_MoveSpeed = 12 + li * 2 })
end
-- target rooftop at 70 (26 high) and a firing rooftop behind the line (stairs up)
box(L, "TargetRoof", -150, 0, lineZ - 82, -134, 26, lineZ - 66, C.wall)
dummy("Roof70", Vector3.new(-142, 26, lineZ - 74), "Medium", 180)
box(L, "FiringRoof", -240, 0, lineZ + 14, -220, 13, lineZ + 30, C.wall)
stairs(L, 13, 1, 1.6, 6, -217, 0, lineZ + 22, Vector3.new(1, 0, 0) * -1)
-- backstop
box(L, "Backstop", -258, 0, lineZ - 170, -142, 20, lineZ - 166, C.dark)

------------------------------------------------------------------------------------------------ S  shockwave course
local S = folder("S_Shockwave")
local sx, sz = -80, 170
part(S, "Origin", Vector3.new(4, 0.06, 4), CFrame.new(O + Vector3.new(sx, 0.03, sz)), C.accent, Enum.Material.Neon, { CanCollide = false })
sign(S, "S  SHOCKWAVE: stand on the yellow square, face north", Vector3.new(sx, 3, sz + 6), Vector3.new(0, 0, 1), 26)
for i, dist in { 8, 16, 24, 32 } do
	part(S, "Ring" .. dist, Vector3.new(0.06, dist * 2, dist * 2), CFrame.new(O + Vector3.new(sx, 0.04, sz)) * CFrame.Angles(0, 0, math.rad(90)), C.line, Enum.Material.Neon, { Shape = Enum.PartType.Cylinder, CanCollide = false, Transparency = 0.7 })
	if dist <= 24 then
		dummy("SW_" .. dist .. "_C", Vector3.new(sx, 0, sz - dist), classes[(i - 1) % 3 + 1], 180)
		dummy("SW_" .. dist .. "_E", Vector3.new(sx + dist * math.sin(math.rad(35)), 0, sz - dist * math.cos(math.rad(35))), classes[i % 3 + 1], 180)
	end
end
dummy("SW_Behind", Vector3.new(sx, 0, sz + 5), "Medium", 0)
dummy("SW_Wide", Vector3.new(sx - 16 * math.sin(math.rad(70)), 0, sz - 16 * math.cos(math.rad(70))), "Light", 180)
for i = 1, 6 do
	local c = part(S, "Crate", Vector3.new(3, 3, 3), CFrame.new(O + Vector3.new(sx - 18 + i * 5, 1.5, sz - 12)), C.crate, Enum.Material.WoodPlanks, { Anchored = false })
	c:SetAttribute("CC_Prop", true)
end
breakable(S, "weak_wall", Vector3.new(16, 10, 1), CFrame.new(O + Vector3.new(sx + 22, 5, sz - 14)) * CFrame.Angles(0, math.rad(-30), 0))
breakable(S, "barricade", Vector3.new(8, 6, 1), CFrame.new(O + Vector3.new(sx - 20, 3, sz - 10)) * CFrame.Angles(0, math.rad(30), 0))

------------------------------------------------------------------------------------------------ J  jump pad area
local J = folder("J_JumpPad")
local jx, jz = -10, 170
part(J, "PadSpot", Vector3.new(6, 0.06, 6), CFrame.new(O + Vector3.new(jx, 0.03, jz)), C.pad, Enum.Material.Neon, { CanCollide = false })
sign(J, "J  JUMP PAD: place on the green square", Vector3.new(jx, 3, jz + 6), Vector3.new(0, 0, 1), 20)
for i, h in { 20, 35, 50 } do
	box(J, "Ledge" .. h, jx - 30 + i * 16, 0, jz - 28, jx - 20 + i * 16, h, jz - 18, C.wall)
	sign(J, tostring(h), Vector3.new(jx - 25 + i * 16, h + 2, jz - 17.8), Vector3.new(0, 0, 1), 4)
end
-- height pole with marks every 10
box(J, "Pole", jx + 10, 0, jz - 1, jx + 11, 100, jz, C.dark)
for h = 10, 100, 10 do
	part(J, "Mark" .. h, Vector3.new(3, 0.3, 0.3), CFrame.new(O + Vector3.new(jx + 10.5, h, jz + 0.2)), if h % 50 == 0 then C.accent else C.line, Enum.Material.Neon, { CanCollide = false })
end

------------------------------------------------------------------------------------------------ R  rampage course
local R = folder("R_Rampage")
local rx = 70
part(R, "ChargeLane", Vector3.new(14, 0.06, 150), CFrame.new(O + Vector3.new(rx, 0.03, 120)), Color3.fromRGB(110, 80, 60), Enum.Material.SmoothPlastic, { CanCollide = false })
part(R, "Start", Vector3.new(14, 0.08, 1), CFrame.new(O + Vector3.new(rx, 0.05, 194)), C.accent, Enum.Material.Neon, { CanCollide = false })
sign(R, "R  RAMPAGE: charge north from the yellow line", Vector3.new(rx, 3, 199), Vector3.new(0, 0, 1), 22)
for d = 10, 140, 10 do
	part(R, "Mark" .. d, Vector3.new(14, 0.07, if d % 50 == 0 then 0.6 else 0.25), CFrame.new(O + Vector3.new(rx, 0.05, 194 - d)), if d % 50 == 0 then C.accent else C.line, Enum.Material.Neon, { CanCollide = false })
end
breakable(R, "weak_wall", Vector3.new(14, 10, 1), CFrame.new(O + Vector3.new(rx, 5, 194 - 45)))
breakable(R, "barricade", Vector3.new(10, 6, 1), CFrame.new(O + Vector3.new(rx, 3, 194 - 56))) -- inside the measured ~62-stud charge
box(R, "SolidWall", rx - 8, 0, 194 - 128, rx + 8, 10, 194 - 126, C.dark) -- unbreakable stop wall (charge must end)
dummy("Charge_30", Vector3.new(rx, 0, 194 - 30), "Light", 0)
dummy("Charge_50", Vector3.new(rx + 2, 0, 194 - 50), "Medium", 0)
dummy("Charge_100", Vector3.new(rx - 2, 0, 194 - 100), "Heavy", 0) -- beyond reach on purpose (reach marker)
-- slam pit: 16-high drop platform with stairs, ground dummies, a dummy on a 6-high ledge
local px, pz = 130, 150
box(R, "SlamPlatform", px - 6, 0, pz + 10, px + 6, 16, pz + 22, C.wall)
stairs(R, 16, 1, 1.6, 6, px + 9, 0, pz + 16, Vector3.new(1, 0, 0))
part(R, "SlamTarget", Vector3.new(0.06, 26, 26), CFrame.new(O + Vector3.new(px, 0.04, pz)) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(255, 170, 70), Enum.Material.Neon, { Shape = Enum.PartType.Cylinder, CanCollide = false, Transparency = 0.6 })
sign(R, "SLAM PIT: jump off the platform, press Q mid-air", Vector3.new(px, 18.5, pz + 22.2), Vector3.new(0, 0, 1), 24)
dummy("Slam_0", Vector3.new(px, 0, pz), "Medium", 0)
dummy("Slam_6", Vector3.new(px + 6, 0, pz - 2), "Light", 0)
dummy("Slam_11", Vector3.new(px - 11, 0, pz), "Heavy", 0)
box(R, "SlamLedge", px + 4, 0, pz - 12, px + 10, 6, pz - 6, C.wall)
dummy("Slam_Ledge6", Vector3.new(px + 7, 6, pz - 9), "Medium", 0)
for i = 1, 4 do
	breakable(R, "cover", Vector3.new(5, 4, 1), CFrame.new(O + Vector3.new(px - 8 + i * 4, 2, pz - 16)))
end

------------------------------------------------------------------------------------------------ B  destructible building
local B = folder("B_Building")
local bx0, bz0, bx1, bz1 = 170, 100, 234, 164 -- 64 x 64 footprint, two storeys of 13
sign(B, "B  DESTRUCTIBLE BUILDING (weak walls, doors, barricades, floor + cover panels)", Vector3.new(202, 3, bz1 + 6), Vector3.new(0, 0, 1), 40)
-- corner and mid pillars (unbreakable)
for _, x in { bx0, bx0 + 32, bx1 } do
	for _, z in { bz0, bz0 + 32, bz1 } do
		box(B, "Pillar", x - 1, 0, z - 1, x + 1, 26, z + 1, C.dark)
	end
end
-- wall panels: each 16 wide bay is a weak_wall panel, except the door bay (door + lintel) and window bays
local function bay(x0: number, z0: number, x1: number, z1: number, y0: number, kind: string)
	local alongX = math.abs(x1 - x0) > math.abs(z1 - z0)
	local len = if alongX then math.abs(x1 - x0) else math.abs(z1 - z0)
	local cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
	local function size(w, h)
		return if alongX then Vector3.new(w, h, 1) else Vector3.new(1, h, w)
	end
	local function at(offAlong, y)
		local v = if alongX then Vector3.new(cx + offAlong, y, cz) else Vector3.new(cx, y, cz + offAlong)
		return CFrame.new(O + v)
	end
	if kind == "wall" then
		breakable(B, "weak_wall", size(len - 2, 13), at(0, y0 + 6.5))
	elseif kind == "door" then
		-- 5 wide x 8 tall door, weak-wall panels either side, lintel above
		local side = (len - 2 - 5) / 2
		breakable(B, "weak_wall", size(side, 13), at(-(5 + side) / 2, y0 + 6.5))
		breakable(B, "weak_wall", size(side, 13), at((5 + side) / 2, y0 + 6.5))
		breakable(B, "weak_wall", size(5, 5), at(0, y0 + 10.5))
		breakable(B, "door", size(5, 8), at(0, y0 + 4), "Door")
	elseif kind == "window" then
		-- 7 wide window with a barricade, sill 3, head 10
		local side = (len - 2 - 7) / 2
		breakable(B, "weak_wall", size(side, 13), at(-(7 + side) / 2, y0 + 6.5))
		breakable(B, "weak_wall", size(side, 13), at((7 + side) / 2, y0 + 6.5))
		breakable(B, "weak_wall", size(7, 3), at(0, y0 + 1.5))
		breakable(B, "weak_wall", size(7, 3), at(0, y0 + 11.5))
		breakable(B, "barricade", size(7, 7), at(0, y0 + 6.5))
	end
end
local plan = {
	-- south face (z = bz1), north face (z = bz0), west (x = bx0), east (x = bx1); 4 bays of 16 per face
	{ "S", { "window", "door", "wall", "window" }, { "door", "window", "window", "wall" } },
	{ "N", { "wall", "window", "door", "wall" }, { "window", "wall", "wall", "window" } },
	{ "W", { "door", "wall", "window", "wall" }, { "wall", "window", "wall", "window" } },
	{ "E", { "wall", "window", "wall", "door" }, { "window", "wall", "window", "wall" } },
}
for _, f in plan do
	for storey = 1, 2 do
		local y0 = (storey - 1) * 13
		for i, kind in f[storey + 1] do
			local a0, a1 = -32 + (i - 1) * 16 + 1, -32 + i * 16 - 1
			if f[1] == "S" then
				bay(202 + a0, bz1, 202 + a1, bz1, y0, kind)
			elseif f[1] == "N" then
				bay(202 + a0, bz0, 202 + a1, bz0, y0, kind)
			elseif f[1] == "W" then
				bay(bx0, 132 + a0, bx0, 132 + a1, y0, kind)
			else
				bay(bx1, 132 + a0, bx1, 132 + a1, y0, kind)
			end
		end
	end
end
-- first floor slab: solid edges + a 4 x 4 grid of breakable floor panels (8 x 8) in the middle
box(B, "Slab_S", bx0, 12, bz1 - 16, bx1, 13, bz1, C.concrete)
box(B, "Slab_N", bx0, 12, bz0, bx1, 13, bz0 + 16, C.concrete)
box(B, "Slab_W", bx0, 12, bz0 + 16, bx0 + 16, 13, bz1 - 16, C.concrete)
box(B, "Slab_E", bx1 - 16, 12, bz0 + 16, bx1, 13, bz1 - 16, C.concrete)
for i = 0, 3 do
	for j = 0, 3 do
		breakable(B, "floor", Vector3.new(8, 1, 8), CFrame.new(O + Vector3.new(bx0 + 16 + 4 + i * 8, 12.5, bz0 + 16 + 4 + j * 8)))
	end
end
box(B, "Roof", bx0, 25, bz0, bx1, 26, bz1, C.concrete)
-- exterior stairs on the south face up to the first-floor door (south bay 1), and inner cover panels on both floors
stairs(B, 12, 1, 1.6, 5, 156, 0, bz1 + 4, Vector3.new(1, 0, 0))
box(B, "Landing", 175, 0, bz1 + 1, 183, 13, bz1 + 7, C.concrete)
for i = 1, 3 do
	breakable(B, "cover", Vector3.new(6, 4, 1), CFrame.new(O + Vector3.new(bx0 + 20 + i * 9, 2, bz1 - 22)))
	breakable(B, "cover", Vector3.new(6, 4, 1), CFrame.new(O + Vector3.new(bx0 + 20 + i * 9, 15, bz0 + 10)))
end
dummy("Bld_G1", Vector3.new(bx0 + 40, 0, bz0 + 12), "Medium", 180)
dummy("Bld_G2", Vector3.new(bx1 - 10, 0, bz1 - 10), "Heavy", 0)
dummy("Bld_F1", Vector3.new(bx0 + 30, 13, bz1 - 8), "Light", 0)
dummy("Bld_F2", Vector3.new(bx1 - 8, 13, bz0 + 30), "Medium", 90)

------------------------------------------------------------------------------------------------ T  tracking enclosure
local T = folder("T_Tracking")
local tx0, tz0, tx1, tz1 = -110, -90, -50, -30
sign(T, "T  TRACKING ENCLOSURE: throw over the wall, watch the outlines", Vector3.new(-80, 3, tz1 + 14), Vector3.new(0, 0, 1), 30)
box(T, "Wall_S_W", tx0, 0, tz1 - 1, -84, 12, tz1, C.wall)
box(T, "Wall_S_E", -76, 0, tz1 - 1, tx1, 12, tz1, C.wall)
box(T, "Wall_N", tx0, 0, tz0, tx1, 12, tz0 + 1, C.wall)
box(T, "Wall_W", tx0, 0, tz0, tx0 + 1, 12, tz1, C.wall)
box(T, "Wall_E", tx1 - 1, 0, tz0, tx1, 12, tz1, C.wall)
box(T, "Inner_1", -100, 0, -60, -86, 8, -59, C.wall)
box(T, "Inner_2", -74, 0, -76, -73, 8, -50, C.wall)
box(T, "Inner_3", -64, 0, -48, -54, 8, -47, C.wall)
dummy("Trk_Hidden1", Vector3.new(-95, 0, -70), "Light", 0)
dummy("Trk_Hidden2", Vector3.new(-62, 0, -82), "Heavy", 0)
dummy("Trk_Hidden3", Vector3.new(-90, 0, -40), "Medium", 0)
dummy("Trk_Patrol", Vector3.new(-80, 0, -55), "Medium", 0, { CR_MoveA = Vector3.new(-104, 3, -52), CR_MoveB = Vector3.new(-58, 3, -52), CR_MoveSpeed = 10 })
box(T, "ThrowStep", -84, 0, tz1 + 4, -76, 4, tz1 + 10, C.concrete)

------------------------------------------------------------------------------------------------ M  mine / detonator zone
local M = folder("M_Mines")
sign(M, "M  MINES / DETONATORS: corridor with doorways, patrols cross the chokepoints", Vector3.new(90, 3, -20), Vector3.new(0, 0, 1), 38)
box(M, "Corr_W", 60, 0, -110, 62, 10, -26, C.wall)
box(M, "Corr_E", 118, 0, -110, 120, 10, -26, C.wall)
-- two cross walls with 6-wide doorways (chokepoints)
box(M, "Cross1_A", 62, 0, -55, 86, 10, -54, C.wall)
box(M, "Cross1_B", 92, 0, -55, 118, 10, -54, C.wall)
box(M, "Cross2_A", 62, 0, -85, 100, 10, -84, C.wall)
box(M, "Cross2_B", 106, 0, -85, 118, 10, -84, C.wall)
breakable(M, "door", Vector3.new(6, 8, 1), CFrame.new(O + Vector3.new(103, 4, -84.5)))
dummy("Mine_Patrol1", Vector3.new(89, 0, -40), "Light", 0, { CR_MoveA = Vector3.new(89, 3, -36), CR_MoveB = Vector3.new(89, 3, -70), CR_MoveSpeed = 9 })
dummy("Mine_Patrol2", Vector3.new(103, 0, -70), "Heavy", 0, { CR_MoveA = Vector3.new(103, 3, -66), CR_MoveB = Vector3.new(103, 3, -100), CR_MoveSpeed = 7 })
dummy("Mine_Static", Vector3.new(75, 0, -100), "Medium", 0)

------------------------------------------------------------------------------------------------ V  viewpoints
local V = folder("V_Views")
local views = folder("Views", yard)
local function tower(name, x, z, lookAt: Vector3)
	box(V, name .. "_Leg", x - 2, 0, z - 2, x + 2, 40, z + 2, C.dark)
	box(V, name .. "_Deck", x - 5, 40, z - 5, x + 5, 41, z + 5, C.concrete)
	for _, s in { { 0, -5, 10, 0.4 }, { 0, 5, 10, 0.4 }, { -5, 0, 0.4, 10 }, { 5, 0, 0.4, 10 } } do
		part(V, name .. "_Rail", Vector3.new(s[3], 3.5, s[4]), CFrame.new(O + Vector3.new(x + s[1], 42.75, z + s[2])), C.wall)
	end
	-- ladder strip (climbable truss)
	local t = Instance.new("TrussPart")
	t.Anchored = true
	t.Size = Vector3.new(2, 40, 2)
	t.CFrame = CFrame.new(O + Vector3.new(x, 20, z + 3))
	t.Color = C.accent
	t.Parent = V
	count += 1
	local cam = part(views, "View_" .. name, Vector3.new(1, 1, 1), CFrame.lookAt(O + Vector3.new(x, 46, z), O + lookAt), C.accent, Enum.Material.Neon, { CanCollide = false, CanQuery = false, CanTouch = false, Transparency = 1 })
	return cam
end
tower("Lanes", -270, 200, Vector3.new(-200, 0, 100))
tower("Centre", 20, 230, Vector3.new(60, 0, 130))
tower("Building", 260, 200, Vector3.new(200, 8, 132))
part(views, "View_Tracking", Vector3.new(1, 1, 1), CFrame.lookAt(O + Vector3.new(-80, 50, -10), O + Vector3.new(-80, 0, -60)), C.accent, Enum.Material.Neon, { CanCollide = false, CanQuery = false, CanTouch = false, Transparency = 1 })
part(views, "View_Mines", Vector3.new(1, 1, 1), CFrame.lookAt(O + Vector3.new(90, 45, -10), O + Vector3.new(90, 0, -70)), C.accent, Enum.Material.Neon, { CanCollide = false, CanQuery = false, CanTouch = false, Transparency = 1 })
part(views, "View_Shockwave", Vector3.new(1, 1, 1), CFrame.lookAt(O + Vector3.new(-80, 22, 200), O + Vector3.new(-80, 0, 150)), C.accent, Enum.Material.Neon, { CanCollide = false, CanQuery = false, CanTouch = false, Transparency = 1 })
part(views, "View_Rampage", Vector3.new(1, 1, 1), CFrame.lookAt(O + Vector3.new(100, 30, 205), O + Vector3.new(80, 0, 110)), C.accent, Enum.Material.Neon, { CanCollide = false, CanQuery = false, CanTouch = false, Transparency = 1 })

------------------------------------------------------------------------------------------------ gates
for _, d in yard:GetDescendants() do
	if d:IsA("BasePart") and d.Name == "Sign" then
		d.CanCollide = false
	end
end
workspace:SetAttribute("WORLD_EXE_CoreRound", true)
workspace:SetAttribute("WORLD_EXE_MoveFoundation", true)
workspace:SetAttribute("WORLD_EXE_ClassCombat", true)
local nb = 0
for _, p in CollectionService:GetTagged("CC_Breakable") do
	if p:IsDescendantOf(yard) then
		nb += 1
	end
end
return HS:JSONEncode({ parts = count, dummies = nd, breakables = nb, padToClass = tostring(padPos), arrival = tostring(arrival) })
