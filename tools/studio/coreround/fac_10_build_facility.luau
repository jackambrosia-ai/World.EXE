--!nonstrict
-- Destruction and Class Kit Test Facility v1 (Session 4): builds Workspace.Facility in the facility place (Edit mode).
-- Native parts only, no assets. Re-running replaces Workspace.Facility. Refuses places whose name lacks
-- "DestructionFacility" or "DestructionFX" (the facility is built from a copy of the DFX place).
--
-- Layout (studs, ground top Y = 0): hub at (-400, 0, 0); six areas around it; teleport pads use S1's CC_Teleport
-- tag + CC_To attribute (ClassCombat moves the character). Every area is a Folder under Facility.Areas with
-- FAC_Area (id), FAC_Name, FAC_Spawn. In-world consoles carry ProximityPrompts handled by FacilityServer.
--   A1 Materials   stone / concrete / wood / glass / metal: single panel + 3x3 tile wall (DFX_Group) per material
--   A2 Breaching   closed room with segmented walls, wooden doors, barricaded windows, metal shutter
--   A3 Vertical    two breakable floors + roof hatch over pillars; ramp up; shaft of stacked floors
--   A4 Range       five lanes, distance marks 10/25/50/100, material backstops + breakable plates
--   A5 Building    furnished three-storey building, breakable walls / doors / windows / floor tiles
--   A6 Collapse    physical bridge, digital-corruption wall, simulation-collapse tower (manual trigger only)
-- Breakables are TEST-ONLY (FAC_TestOnly = true). Kinds/HP are ClassKit's existing ones (no new numbers).
local CollectionService = game:GetService("CollectionService")
assert(string.find(game.Name, "DestructionFacility", 1, true) or string.find(game.Name, "DestructionFX", 1, true), "facility place only")

local old = workspace:FindFirstChild("Facility")
if old then
	old:Destroy()
end

local H = Vector3.new(-400, 0, 0)
local fac = Instance.new("Model")
fac.Name = "Facility"
local areasF = Instance.new("Folder")
areasF.Name = "Areas"
areasF.Parent = fac

-- palette
local C = {
	ground = Color3.fromRGB(64, 66, 70), hub = Color3.fromRGB(46, 50, 58), curb = Color3.fromRGB(110, 112, 116),
	frame = Color3.fromRGB(78, 74, 70), sign = Color3.fromRGB(24, 26, 30), pad = Color3.fromRGB(90, 200, 230),
	padHome = Color3.fromRGB(240, 190, 80), stone = Color3.fromRGB(150, 144, 132), concrete = Color3.fromRGB(168, 168, 163),
	wood = Color3.fromRGB(132, 92, 58), glass = Color3.fromRGB(170, 212, 230), metal = Color3.fromRGB(112, 114, 118),
	plaster = Color3.fromRGB(196, 190, 178), trim = Color3.fromRGB(58, 56, 54), fabric = Color3.fromRGB(70, 82, 104),
}

local function part(parent, name, size, cf, color, mat, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or Enum.Material.Concrete
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props or {} do
		p[k] = v
	end
	p.Parent = parent
	return p
end

local MAT = {
	stone = { Enum.Material.Cobblestone, C.stone, "weak_wall" },
	concrete = { Enum.Material.Concrete, C.concrete, "weak_wall" },
	wood = { Enum.Material.WoodPlanks, C.wood, "door" },
	glass = { Enum.Material.Glass, C.glass, "barricade" },
	metal = { Enum.Material.DiamondPlate, C.metal, "cover" },
}

local function tagBreakable(p, kind, dfxMat)
	p:SetAttribute("CC_Kind", kind)
	p:SetAttribute("DFX_Material", dfxMat)
	p:SetAttribute("FAC_TestOnly", true)
	CollectionService:AddTag(p, "CC_Breakable")
	return p
end

local function breakable(parent, name, kind, dfxMat, size, cf, color, enumMat, props)
	local m = MAT[dfxMat]
	local p = part(parent, name, size, cf, color or m[2], enumMat or m[1], props)
	if dfxMat == "glass" then
		p.Transparency = 0.45
	end
	return tagBreakable(p, kind, dfxMat)
end

-- a group container: one HP pool in the "Group pool" durability preset, per-part HP in the baseline preset
local function group(parent, name, gid, kind, dfxMat, style)
	local g = Instance.new("Model")
	g.Name = name
	g:SetAttribute("DFX_Group", gid)
	g:SetAttribute("CC_Kind", kind)
	if dfxMat then
		g:SetAttribute("DFX_Material", dfxMat)
	end
	if style then
		g:SetAttribute("DFX_Style", style)
	end
	g.Parent = parent
	return g
end

local function sign(parent, name, cf, w, h, title, body, color)
	local p = part(parent, name, Vector3.new(w, h, 0.4), cf, color or C.sign, Enum.Material.SmoothPlastic, { CanCollide = false, CastShadow = false })
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 40
	sg.LightInfluence = 0
	sg.Parent = p
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, body and 0.42 or 1)
	t.Font = Enum.Font.GothamBold
	t.TextScaled = true
	t.TextColor3 = Color3.new(1, 1, 1)
	t.Text = title
	t.Parent = sg
	if body then
		local b = Instance.new("TextLabel")
		b.BackgroundTransparency = 1
		b.Position = UDim2.fromScale(0.04, 0.44)
		b.Size = UDim2.fromScale(0.92, 0.52)
		b.Font = Enum.Font.Gotham
		b.TextScaled = true
		b.TextWrapped = true
		b.TextColor3 = Color3.fromRGB(205, 215, 225)
		b.Text = body
		b.Parent = sg
	end
	return p
end

-- facing helper: a sign at pos whose front faces toward `look`
local function facing(pos, look)
	return CFrame.lookAt(pos, Vector3.new(look.X, pos.Y, look.Z))
end

local function pad(parent, name, pos, dest, label, home)
	local p = part(parent, name, Vector3.new(7, 0.4, 7), CFrame.new(pos + Vector3.new(0, 0.2, 0)), home and C.padHome or C.pad, Enum.Material.Neon, { CanCollide = false, CastShadow = false })
	p:SetAttribute("CC_To", dest)
	CollectionService:AddTag(p, "CC_Teleport")
	if label then
		local bb = Instance.new("BillboardGui")
		bb.Size = UDim2.fromOffset(170, 34)
		bb.StudsOffset = Vector3.new(0, 3.2, 0)
		bb.MaxDistance = 140
		bb.LightInfluence = 0
		bb.Parent = p
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1)
		t.BackgroundColor3 = Color3.fromRGB(16, 18, 22)
		t.BackgroundTransparency = 0.25
		t.TextColor3 = Color3.new(1, 1, 1)
		t.Font = Enum.Font.GothamBold
		t.TextScaled = true
		t.Text = label
		t.Parent = bb
	end
	return p
end

-- in-world console: ProximityPrompt read by FacilityServer (FAC_Action = "reset_area" | "collapse"; FAC_Arg)
local function console(parent, name, pos, look, action, arg, text)
	local c = part(parent, name, Vector3.new(2.4, 3.6, 1.2), facing(pos + Vector3.new(0, 1.8, 0), look), Color3.fromRGB(40, 44, 52), Enum.Material.Metal)
	part(c, "Screen", Vector3.new(2, 1.2, 0.1), c.CFrame * CFrame.new(0, 0.9, -0.62), action == "collapse" and Color3.fromRGB(230, 90, 60) or Color3.fromRGB(90, 200, 230), Enum.Material.Neon, { CanCollide = false })
	c:SetAttribute("FAC_Action", action)
	c:SetAttribute("FAC_Arg", arg)
	local pp = Instance.new("ProximityPrompt")
	pp.ActionText = text
	pp.ObjectText = name
	pp.HoldDuration = action == "collapse" and 0.6 or 0.25
	pp.MaxActivationDistance = 10
	pp.RequiresLineOfSight = false
	pp.KeyboardKeyCode = Enum.KeyCode.H -- E / F / Q / R / G / B belong to combat and movement
	pp.Parent = c
	return c
end

local AREAS = {
	{ id = "A1", name = "Materials", c = Vector3.new(-400, 0, -220), s = Vector3.new(0, 0, 50) },
	{ id = "A2", name = "Breaching", c = Vector3.new(-610, 0, -220), s = Vector3.new(0, 0, 50) },
	{ id = "A3", name = "Floors & vertical", c = Vector3.new(-610, 0, 0), s = Vector3.new(50, 0, 0) },
	{ id = "A4", name = "Firing range", c = Vector3.new(-610, 0, 220), s = Vector3.new(0, 0, 70) },
	{ id = "A5", name = "Combat building", c = Vector3.new(-400, 0, 220), s = Vector3.new(0, 0, 60) },
	{ id = "A6", name = "Controlled collapse", c = Vector3.new(-190, 0, 0), s = Vector3.new(-60, 0, 0) },
}
local function areaFolder(a)
	local f = Instance.new("Folder")
	f.Name = a.id .. "_" .. string.gsub(a.name, "[^%w]", "")
	f:SetAttribute("FAC_Area", a.id)
	f:SetAttribute("FAC_Name", a.name)
	f:SetAttribute("FAC_Center", a.c)
	f.Parent = areasF
	return f
end

---------------------------------------------------------------------------------------------------- ground + hub
part(fac, "Ground", Vector3.new(660, 2, 680), CFrame.new(-400, -1, 0), C.ground, Enum.Material.Concrete)
local hub = Instance.new("Folder")
hub.Name = "Hub"
hub.Parent = fac
part(hub, "Plaza", Vector3.new(70, 0.4, 70), CFrame.new(H + Vector3.new(0, 0.2, 0)), C.hub, Enum.Material.SmoothPlastic)
local spawn = Instance.new("SpawnLocation")
spawn.Name = "FAC_Spawn"
spawn.Anchored = true
spawn.Neutral = true
spawn.Enabled = true
spawn.Size = Vector3.new(8, 0.4, 8)
spawn.CFrame = CFrame.new(H + Vector3.new(0, 0.6, 0))
spawn.Color = Color3.fromRGB(80, 84, 92)
spawn.Material = Enum.Material.SmoothPlastic
spawn.Duration = 0
spawn.Parent = hub
sign(hub, "HubBoard", facing(H + Vector3.new(0, 7, -30), H), 26, 10, "DESTRUCTION + CLASS KIT TEST FACILITY",
	"Step on a pad to travel. Yellow pads return here. F8 test panel (class, reset, inspect, presets, collapse, quality). H at a console. F6 effects quality, F7 sound A/B.")
local spawnOf = {}
for i, a in AREAS do
	local ang = math.rad((i - 1) * 45 - 157.5)
	local pos = H + Vector3.new(math.cos(ang) * 22, 0, math.sin(ang) * 22)
	local dest = a.c + a.s * 0.75 + Vector3.new(0, 4, 0) -- arrive beside the area sign, outside any structure
	spawnOf[a.id] = dest
	pad(hub, "Pad_" .. a.id, pos, dest, a.id .. "  " .. a.name)
end
-- S1's existing yards stay reachable
do
	local a1 = math.rad(5 * 45 - 157.5 + 22.5)
	local a2 = math.rad(6 * 45 - 157.5 + 22.5)
	pad(hub, "Pad_ClassYard", H + Vector3.new(math.cos(a1) * 22, 0, math.sin(a1) * 22), Vector3.new(800, 4, 234), "Class Test Yard")
	pad(hub, "Pad_GunLab", H + Vector3.new(math.cos(a2) * 22, 0, math.sin(a2) * 22), Vector3.new(800, 4, 916), "Gun Lab")
end

-- per-area: sign, return pad, reset console
local function areaFrame(f, a, signAt)
	local c = a.c
	f:SetAttribute("FAC_Spawn", spawnOf[a.id])
	sign(f, "AreaSign", facing(c + signAt + Vector3.new(0, 6, 0), c), 18, 6, a.id .. "  " .. string.upper(a.name), nil)
	pad(f, "Pad_Hub", c + signAt + Vector3.new(signAt.X > 0 and -10 or (signAt.X < 0 and 10 or 10), 0, 0), H + Vector3.new(0, 4, 8), "Hub", true)
	console(f, "ResetConsole", c + signAt + Vector3.new(signAt.X > 0 and -18 or 18, 0, 0), c, "reset_area", a.id, "Reset " .. a.id)
end

---------------------------------------------------------------------------------------------------- A1 materials
do
	local a = AREAS[1]
	local f = areaFolder(a)
	areaFrame(f, a, Vector3.new(0, 0, 50))
	local order = { "stone", "concrete", "wood", "glass", "metal" }
	for i, m in order do
		local x = a.c.X + (i - 3) * 22
		local z = a.c.Z - 10
		local d = MAT[m]
		local bay = Instance.new("Folder")
		bay.Name = "Bay_" .. m
		bay.Parent = f
		-- permanent frame around the single panel
		part(bay, "FrameL", Vector3.new(1, 12, 2), CFrame.new(x - 5.5 - 4, 6, z), C.frame)
		part(bay, "FrameR", Vector3.new(1, 12, 2), CFrame.new(x + 5.5 - 4, 6, z), C.frame)
		part(bay, "FrameT", Vector3.new(12, 1, 2), CFrame.new(x - 4, 12.5, z), C.frame)
		breakable(bay, "Panel_" .. m, d[3], m, Vector3.new(10, 12, 1), CFrame.new(x - 4, 6, z), nil, nil)
		-- 3x3 tile wall: per-part tiles in the baseline preset, one HP pool in the group preset
		local g = group(bay, "TileWall_" .. m, "fac_a1_tiles_" .. m, d[3], m)
		for r = 0, 2 do
			for k = 0, 2 do
				breakable(g, string.format("Tile_%d_%d", r, k), d[3], m, Vector3.new(2.6, 3.8, 1), CFrame.new(x + 4 + (k - 1) * 2.6, 1.9 + r * 3.8, z), nil, nil)
			end
		end
		sign(bay, "Label", facing(Vector3.new(x, 15.2, z), a.c + Vector3.new(0, 0, 60)), 14, 3.4, string.upper(m) .. "  (" .. d[3] .. ")",
			"left: one panel  |  right: 3x3 tiles (group preset = one pool)")
	end
	-- impact strip: permanent material plates for bullet-impact feedback without breaking anything
	for i, m in order do
		local d = MAT[m]
		local p = part(f, "ImpactPlate_" .. m, Vector3.new(8, 8, 1), CFrame.new(a.c.X + (i - 3) * 22, 4, a.c.Z - 40), d[2], d[1])
		if m == "glass" then
			p.Transparency = 0.45
		end
		p:SetAttribute("DFX_Material", m)
	end
	sign(f, "ImpactSign", facing(Vector3.new(a.c.X, 11, a.c.Z - 40.8), a.c), 30, 3, "IMPACT PLATES (not breakable): bullet impacts per material", nil)
end
task.wait()

---------------------------------------------------------------------------------------------------- A2 breaching
do
	local a = AREAS[2]
	local f = areaFolder(a)
	areaFrame(f, a, Vector3.new(0, 0, 50))
	local c = a.c
	local W, D, Hh = 42, 32, 12 -- wall runs are whole multiples of the 5-stud panel
	part(f, "RoomFloor", Vector3.new(W, 0.4, D), CFrame.new(c + Vector3.new(0, 0.2, 0)), C.concrete)
	part(f, "RoomRoof", Vector3.new(W + 2, 1, D + 2), CFrame.new(c + Vector3.new(0, Hh + 0.5, 0)), C.trim)
	for _, s in { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } } do
		part(f, "Corner", Vector3.new(2, Hh, 2), CFrame.new(c + Vector3.new(s[1] * (W / 2), Hh / 2, s[2] * (D / 2))), C.frame)
	end
	-- a wall side made of 5-stud panels; consecutive panels pair into one segment group
	local function wallSide(name, from, to, mat, special)
		local dir = (to - from)
		local len = dir.Magnitude
		local n = math.floor(len / 5)
		local u = dir.Unit
		local cf0 = CFrame.lookAt(from, to)
		local seg
		for i = 0, n - 1 do
			local mid = from + u * (5 * i + 2.5)
			local cf = CFrame.lookAt(mid + Vector3.new(0, Hh / 2, 0), mid + Vector3.new(0, Hh / 2, 0) + u) * CFrame.Angles(0, math.rad(90), 0)
			local sp = special and special[i + 1]
			if sp == "door" then
				part(f, name .. "_Lintel" .. i, Vector3.new(5, 3, 1.2), cf * CFrame.new(0, Hh / 2 - 1.5, 0), C.concrete, Enum.Material.Concrete)
				breakable(f, name .. "_Door" .. i, "door", "wood", Vector3.new(4.6, Hh - 3, 0.6), cf * CFrame.new(0, -1.5, 0), nil, nil)
			elseif sp == "window" then
				local m = MAT[mat]
				breakable(f, name .. "_Sill" .. i, m[3], mat, Vector3.new(5, 4, 1.2), cf * CFrame.new(0, -Hh / 2 + 2, 0), nil, nil)
				breakable(f, name .. "_Head" .. i, m[3], mat, Vector3.new(5, 3, 1.2), cf * CFrame.new(0, Hh / 2 - 1.5, 0), nil, nil)
				local wg = group(f, name .. "_Barricade" .. i, "fac_a2_" .. name .. "_bar" .. i, "barricade", "wood")
				for k = 0, 2 do
					breakable(wg, "Plank" .. k, "barricade", "wood", Vector3.new(4.8, 1.2, 0.4), cf * CFrame.new(0, -1.5 + k * 1.6, -0.5) * CFrame.Angles(0, 0, math.rad((k - 1) * 8)), nil, nil)
				end
				breakable(f, name .. "_Glass" .. i, "barricade", "glass", Vector3.new(4.8, 5, 0.2), cf * CFrame.new(0, 0.5, 0.2), nil, nil)
			elseif sp == "shutter" then
				part(f, name .. "_Lintel" .. i, Vector3.new(5, 3, 1.2), cf * CFrame.new(0, Hh / 2 - 1.5, 0), C.concrete, Enum.Material.Concrete)
				breakable(f, name .. "_Shutter" .. i, "cover", "metal", Vector3.new(4.8, Hh - 3, 0.4), cf * CFrame.new(0, -1.5, 0), nil, nil)
			else
				if i % 2 == 0 then
					seg = group(f, name .. "_Seg" .. i, "fac_a2_" .. name .. "_seg" .. i, MAT[mat][3], mat)
				end
				breakable(seg, "Panel" .. i, MAT[mat][3], mat, Vector3.new(5, Hh, 1.2), cf, nil, nil)
			end
		end
		return cf0
	end
	local x0, x1, z0, z1 = c.X - W / 2 + 1, c.X + W / 2 - 1, c.Z - D / 2, c.Z + D / 2
	wallSide("North", Vector3.new(x0, 0, z0), Vector3.new(x1, 0, z0), "concrete", { [4] = "door" })
	wallSide("South", Vector3.new(x0, 0, z1), Vector3.new(x1, 0, z1), "stone", { [2] = "window", [7] = "window" })
	wallSide("West", Vector3.new(x0 - 1, 0, z0 + 1), Vector3.new(x0 - 1, 0, z1 - 1), "concrete", { [2] = "shutter" })
	wallSide("East", Vector3.new(x1 + 1, 0, z0 + 1), Vector3.new(x1 + 1, 0, z1 - 1), "stone", { [4] = "door" })
	-- interior: a breakable wooden partition and cover crates
	local pg = group(f, "Partition", "fac_a2_partition", "door", "wood")
	for k = 0, 3 do
		breakable(pg, "Board" .. k, "door", "wood", Vector3.new(0.6, 10, 3.4), CFrame.new(c + Vector3.new(4, 5, -9 + k * 3.4)), nil, nil)
	end
	for k = 0, 2 do
		breakable(f, "Crate" .. k, "cover", "wood", Vector3.new(3.4, 3.4, 3.4), CFrame.new(c + Vector3.new(-10 + k * 5, 1.7, 6)), C.wood, Enum.Material.Wood)
	end
	sign(f, "Hint", facing(c + Vector3.new(-30, 5, 30), c), 14, 4, "BREACH THE ROOM",
		"walls = 2-panel segments; doors (wood), barricaded windows, metal shutter. New openings change routes.")
end
task.wait()

---------------------------------------------------------------------------------------------------- A3 floors / vertical
do
	local a = AREAS[3]
	local f = areaFolder(a)
	areaFrame(f, a, Vector3.new(50, 0, 0))
	local c = a.c
	local S = 32 -- deck size
	-- pillars + edge beams (permanent)
	for _, s in { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } } do
		part(f, "Pillar", Vector3.new(2, 24, 2), CFrame.new(c + Vector3.new(s[1] * (S / 2 + 1), 12, s[2] * (S / 2 + 1))), C.frame)
	end
	local function deck(y, label, kind, mat, gidPrefix)
		for _, s in { { 0, -1 }, { 0, 1 }, { -1, 0 }, { 1, 0 } } do
			local sz = s[1] == 0 and Vector3.new(S + 4, 1, 2) or Vector3.new(2, 1, S)
			part(f, label .. "_Beam", sz, CFrame.new(c + Vector3.new(s[1] * (S / 2 + 1), y, s[2] * (S / 2 + 1))), C.trim)
		end
		-- 4x4 tiles of 8 studs; 2x2 tiles per group
		for gx = 0, 1 do
			for gz = 0, 1 do
				local g = group(f, string.format("%s_Grp%d%d", label, gx, gz), string.format("%s_%d%d", gidPrefix, gx, gz), kind, mat)
				for tx = 0, 1 do
					for tz = 0, 1 do
						local ix, iz = gx * 2 + tx, gz * 2 + tz
						breakable(g, string.format("Tile%d%d", ix, iz), kind, mat, Vector3.new(8, 1, 8), CFrame.new(c + Vector3.new(-S / 2 + 4 + ix * 8, y, -S / 2 + 4 + iz * 8)), nil, nil)
					end
				end
			end
		end
	end
	deck(12, "Floor2", "floor", "concrete", "fac_a3_f2")
	deck(24, "Roof", "floor", "wood", "fac_a3_roof")
	-- ramp from the west up to floor 2 (rises toward +X), stairs from floor 2 to the roof on the east (permanent)
	local rampLen = 30
	local ang = math.atan2(12, rampLen)
	part(f, "Ramp", Vector3.new(math.sqrt(rampLen * rampLen + 144), 1, 8), CFrame.new(c + Vector3.new(-S / 2 - 2 - rampLen / 2, 6, 0)) * CFrame.Angles(0, 0, ang), C.curb)
	part(f, "StepBase", Vector3.new(8, 1, 6), CFrame.new(c + Vector3.new(S / 2 + 4, 12, -S / 2 + 1)), C.curb)
	for k = 1, 8 do
		part(f, "Step" .. k, Vector3.new(6, 1, 2.5), CFrame.new(c + Vector3.new(S / 2 + 5, 12 + k * 1.5, -S / 2 + 3 + k * 2.5)), C.curb)
	end
	-- vertical shaft: three stacked thin floors in a cage, outside the deck
	local sc = c + Vector3.new(0, 0, -S / 2 - 18)
	for _, s in { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } } do
		part(f, "ShaftPost", Vector3.new(1, 30, 1), CFrame.new(sc + Vector3.new(s[1] * 5, 15, s[2] * 5)), C.frame)
	end
	for k = 1, 3 do
		breakable(f, "ShaftFloor" .. k, "floor", k == 2 and "wood" or "concrete", Vector3.new(9, 1, 9), CFrame.new(sc + Vector3.new(0, k * 8, 0)), nil, nil)
	end
	part(f, "ShaftTop", Vector3.new(11, 1, 11), CFrame.new(sc + Vector3.new(0, 30.5, 0)), C.trim)
	-- straight stair along +X up to the top shaft floor (16 steps x 1.5 studs)
	for k = 1, 16 do
		part(f, "ShaftStep" .. k, Vector3.new(2.5, 1, 4), CFrame.new(sc + Vector3.new(6 + (16 - k) * 2.5, k * 1.5, 0)), C.curb)
	end
	sign(f, "Hint", facing(c + Vector3.new(30, 5, 30), c), 16, 4, "FLOORS, CEILINGS, VERTICAL",
		"floor 2 (concrete) and roof (wood) = 2x2 tile groups. Slam / explosives from above or below. Shaft: three stacked floors.")
end
task.wait()

---------------------------------------------------------------------------------------------------- A4 range
do
	local a = AREAS[4]
	local f = areaFolder(a)
	areaFrame(f, a, Vector3.new(0, 0, 70))
	local c = a.c
	local order = { "stone", "concrete", "wood", "glass", "metal" }
	local zFire = c.Z + 55
	part(f, "FiringLine", Vector3.new(70, 0.3, 1), CFrame.new(c.X, 0.15, zFire), Color3.fromRGB(240, 190, 80), Enum.Material.Neon, { CanCollide = false })
	for _, dist in { 10, 25, 50, 100 } do
		local z = zFire - dist
		part(f, "Mark" .. dist, Vector3.new(70, 0.2, 0.5), CFrame.new(c.X, 0.1, z), Color3.fromRGB(200, 200, 200), Enum.Material.SmoothPlastic, { CanCollide = false })
		sign(f, "MarkSign" .. dist, facing(Vector3.new(c.X - 38, 2, z), Vector3.new(c.X - 38, 2, zFire + 10)), 5, 2.5, dist .. " st", nil)
	end
	for i, m in order do
		local x = c.X + (i - 3) * 13
		local d = MAT[m]
		-- lane dividers + permanent material backstop for impact effects at 100 studs
		part(f, "Divider" .. i, Vector3.new(0.6, 3, 110), CFrame.new(x - 6.5, 1.5, zFire - 55), C.curb)
		local back = part(f, "Backstop_" .. m, Vector3.new(12, 12, 2), CFrame.new(x, 6, zFire - 108), d[2], d[1])
		back:SetAttribute("DFX_Material", m)
		if m == "glass" then
			back.Transparency = 0.45
		end
		-- breakable plates at 25 and 50
		breakable(f, "Plate25_" .. m, d[3], m, Vector3.new(6, 6, 0.8), CFrame.new(x, 3, zFire - 25), nil, nil)
		breakable(f, "Plate50_" .. m, d[3], m, Vector3.new(6, 6, 0.8), CFrame.new(x, 3, zFire - 50), nil, nil)
		sign(f, "LaneSign" .. i, facing(Vector3.new(x, 1.4, zFire + 2), Vector3.new(x, 1.4, zFire + 20)), 6, 1.6, string.upper(m), nil)
	end
	part(f, "Berm", Vector3.new(76, 16, 4), CFrame.new(c.X, 8, zFire - 112), C.trim)
	sign(f, "Hint", facing(Vector3.new(c.X + 45, 5, zFire), Vector3.new(c.X, 5, zFire)), 14, 4, "FIRING RANGE",
		"plates at 25 / 50 break; backstops at 100 do not. Bullets, RPG, mines and detonators per material.")
end
task.wait()

---------------------------------------------------------------------------------------------------- A5 building
do
	local a = AREAS[5]
	local f = areaFolder(a)
	areaFrame(f, a, Vector3.new(0, 0, 60))
	local c = a.c
	local W, D, FH = 44, 32, 12
	local x0, z0 = c.X - W / 2, c.Z - D / 2
	-- frame: corner + mid columns, slab edges (permanent)
	for _, px in { 0, W / 2, W } do
		for _, pz in { 0, D } do
			part(f, "Column", Vector3.new(2, FH * 3, 2), CFrame.new(x0 + px, FH * 1.5, z0 + pz), C.frame)
		end
	end
	for lvl = 0, 3 do
		local y = lvl * FH
		if lvl == 0 then
			part(f, "Slab0", Vector3.new(W, 0.4, D), CFrame.new(c.X, 0.2, c.Z), C.concrete)
		else
			-- permanent slab ring with a breakable centre (two tile groups); stair void at the east end
			part(f, "SlabN" .. lvl, Vector3.new(W, 1, 8), CFrame.new(c.X, y, z0 + 4), C.concrete)
			part(f, "SlabS" .. lvl, Vector3.new(W, 1, 8), CFrame.new(c.X, y, z0 + D - 4), C.concrete)
			part(f, "SlabW" .. lvl, Vector3.new(10, 1, D - 16), CFrame.new(x0 + 5, y, c.Z), C.concrete)
			if lvl < 3 then
				part(f, "SlabE" .. lvl, Vector3.new(4, 1, D - 16), CFrame.new(x0 + W - 2, y, c.Z), C.concrete)
			else
				part(f, "SlabE" .. lvl, Vector3.new(14, 1, D - 16), CFrame.new(x0 + W - 7, y, c.Z), C.concrete)
			end
			local gA = group(f, "Floor" .. lvl .. "_A", "fac_a5_f" .. lvl .. "a", "floor", "concrete")
			local gB = group(f, "Floor" .. lvl .. "_B", "fac_a5_f" .. lvl .. "b", "floor", lvl == 2 and "wood" or "concrete")
			for ix = 0, 3 do
				for iz = 0, 1 do
					local g = ix < 2 and gA or gB
					breakable(g, string.format("Tile%d%d", ix, iz), "floor", g == gB and lvl == 2 and "wood" or "concrete", Vector3.new(5, 1, 8), CFrame.new(x0 + 12.5 + ix * 5, y, c.Z - 4 + iz * 8), nil, nil)
				end
			end
		end
	end
	-- stairs in the east void (permanent), floor 0 -> 1 -> 2
	-- two side-by-side flights in the void (x0+W-14 .. x0+W-4) so the lower one keeps head room
	for lvl = 0, 1 do
		local up = lvl % 2 == 0
		local sx = up and (x0 + W - 11.5) or (x0 + W - 6.5)
		for k = 1, 8 do
			part(f, string.format("Stair%d_%d", lvl, k), Vector3.new(4.5, 1, 2), CFrame.new(sx, lvl * FH + k * 1.5, (up and (z0 + 8 + k * 1.9) or (z0 + D - 8 - k * 1.9))), C.curb)
		end
	end
	-- exterior walls per storey: 4-stud panels; windows on floors 1-2; main door on ground south
	local function facade(lvl)
		local y = lvl * FH + FH / 2
		local sides = {
			{ "S", Vector3.new(x0, 0, z0 + D), Vector3.new(1, 0, 0), W },
			{ "N", Vector3.new(x0, 0, z0), Vector3.new(1, 0, 0), W },
			{ "W", Vector3.new(x0, 0, z0), Vector3.new(0, 0, 1), D },
			{ "E", Vector3.new(x0 + W, 0, z0), Vector3.new(0, 0, 1), D },
		}
		for _, s in sides do
			local n = math.floor(s[4] / 4)
			local seg
			for i = 0, n - 1 do
				local mid = s[2] + s[3] * (4 * i + 2)
				local cf = CFrame.lookAt(Vector3.new(mid.X, y, mid.Z), Vector3.new(mid.X, y, mid.Z) + s[3]) * CFrame.Angles(0, math.rad(90), 0)
				local isDoor = lvl == 0 and s[1] == "S" and (i == 5)
				local isWin = lvl > 0 and (i % 3 == 1)
				if isDoor then
					part(f, "DoorHead", Vector3.new(4, 3, 1), cf * CFrame.new(0, FH / 2 - 1.5, 0), C.plaster, Enum.Material.Plaster)
					breakable(f, "FrontDoor", "door", "wood", Vector3.new(3.8, FH - 3, 0.5), cf * CFrame.new(0, -1.5, 0), nil, nil)
				elseif isWin then
					breakable(f, string.format("Sill%d%s%d", lvl, s[1], i), "weak_wall", "concrete", Vector3.new(4, 4, 1), cf * CFrame.new(0, -FH / 2 + 2, 0), C.plaster, Enum.Material.Plaster)
					breakable(f, string.format("Head%d%s%d", lvl, s[1], i), "weak_wall", "concrete", Vector3.new(4, 3, 1), cf * CFrame.new(0, FH / 2 - 1.5, 0), C.plaster, Enum.Material.Plaster)
					breakable(f, string.format("Win%d%s%d", lvl, s[1], i), "barricade", "glass", Vector3.new(3.8, 5, 0.2), cf * CFrame.new(0, 0.5, 0), nil, nil)
				else
					if seg == nil or i % 2 == 0 then
						seg = group(f, string.format("Wall%d%s%d", lvl, s[1], i), string.format("fac_a5_w%d%s%d", lvl, s[1], i), "weak_wall", "concrete")
					end
					breakable(seg, "Panel" .. i, "weak_wall", "concrete", Vector3.new(4, FH, 1), cf, lvl == 0 and C.concrete or C.plaster, lvl == 0 and Enum.Material.Concrete or Enum.Material.Plaster)
				end
			end
		end
	end
	for lvl = 0, 2 do
		facade(lvl)
		task.wait()
	end
	-- interior partition with a door per storey (west room)
	for lvl = 0, 2 do
		local y = lvl * FH
		local g = group(f, "Partition" .. lvl, "fac_a5_part" .. lvl, "weak_wall", "concrete")
		for k = 0, 5 do
			if k == 2 then
				breakable(f, "InnerDoor" .. lvl, "door", "wood", Vector3.new(0.5, 8, 4), CFrame.new(x0 + 10, y + 4.5, z0 + 6 + k * 4), nil, nil)
				part(f, "InnerHead" .. lvl, Vector3.new(0.8, FH - 8.5, 4), CFrame.new(x0 + 10, y + 8.5 + (FH - 8.5) / 2, z0 + 6 + k * 4), C.plaster, Enum.Material.Plaster)
			else
				breakable(g, "Panel" .. k, "weak_wall", "concrete", Vector3.new(0.8, FH - 0.5, 4), CFrame.new(x0 + 10, y + FH / 2, z0 + 6 + k * 4), C.plaster, Enum.Material.Plaster)
			end
		end
		-- furniture: table + chairs (permanent), crates and a metal shelf (breakable cover), sofa
		local fy = y + (lvl == 0 and 0.4 or 0.5)
		part(f, "Table" .. lvl, Vector3.new(6, 0.4, 3), CFrame.new(x0 + 26, fy + 3, z0 + 10), C.wood, Enum.Material.Wood)
		for _, lx in { -2.6, 2.6 } do
			for _, lz in { -1.2, 1.2 } do
				part(f, "Leg", Vector3.new(0.4, 3, 0.4), CFrame.new(x0 + 26 + lx, fy + 1.5, z0 + 10 + lz), C.trim)
			end
		end
		breakable(f, "Crate" .. lvl, "cover", "wood", Vector3.new(3, 3, 3), CFrame.new(x0 + 18, fy + 1.5, z0 + D - 11), C.wood, Enum.Material.Wood)
		breakable(f, "Shelf" .. lvl, "cover", "metal", Vector3.new(6, 6, 1.5), CFrame.new(x0 + 4, fy + 3, z0 + D - 6), nil, nil)
		part(f, "Sofa" .. lvl, Vector3.new(7, 2.4, 3), CFrame.new(x0 + 30, fy + 1.2, z0 + D - 10), C.fabric, Enum.Material.Fabric)
		part(f, "SofaBack" .. lvl, Vector3.new(7, 2.4, 0.8), CFrame.new(x0 + 30, fy + 3, z0 + D - 8.6), C.fabric, Enum.Material.Fabric)
		part(f, "Lamp" .. lvl, Vector3.new(1, 1, 1), CFrame.new(c.X, y + FH - 1, c.Z), Color3.fromRGB(255, 236, 200), Enum.Material.Neon, { CanCollide = false })
	end
	part(f, "RoofParapet", Vector3.new(W + 2, 2, 1), CFrame.new(c.X, FH * 3 + 1, z0 - 0.5), C.concrete)
	sign(f, "Hint", facing(c + Vector3.new(34, 5, 34), c), 16, 4, "COMBAT BUILDING (3 storeys)",
		"walls = 2-panel segments, windows glass, doors wood, centre floor tiles break (2 groups per storey). Stairs east.")
end
task.wait()

---------------------------------------------------------------------------------------------------- A6 collapse
do
	local a = AREAS[6]
	local f = areaFolder(a)
	areaFrame(f, a, Vector3.new(-60, 0, 0))
	local c = a.c
	-- 1 physical: stone bridge between two permanent towers (members fall in DFX_Order)
	local bc = c + Vector3.new(0, 0, -110)
	for _, s in { -1, 1 } do
		part(f, "BridgeTower", Vector3.new(8, 16, 8), CFrame.new(bc + Vector3.new(s * 20, 8, 0)), C.stone, Enum.Material.Cobblestone)
	end
	local bg = group(f, "PhysicalBridge", "fac_collapse_physical", "weak_wall", "stone", "physical")
	for k = 0, 7 do
		local p = breakable(bg, "Span" .. k, "weak_wall", "stone", Vector3.new(4, 1.6, 6), CFrame.new(bc + Vector3.new(-14 + k * 4, 15.2, 0)), nil, nil)
		p:SetAttribute("DFX_Order", math.abs(k - 3.5))
		local r = breakable(bg, "Rail" .. k, "weak_wall", "stone", Vector3.new(4, 2, 0.8), CFrame.new(bc + Vector3.new(-14 + k * 4, 17, 2.6)), nil, nil)
		r:SetAttribute("DFX_Order", math.abs(k - 3.5) - 0.1)
	end
	-- stair up the west tower's south face (11 steps x 1.5 studs)
	for k = 1, 11 do
		part(f, "BridgeStep" .. k, Vector3.new(6, 1, 2.4), CFrame.new(bc + Vector3.new(-20, k * 1.5, 4 + (12 - k) * 2.4)), C.curb)
	end
	console(f, "CollapsePhysical", bc + Vector3.new(0, 0, 14), bc, "collapse", "fac_collapse_physical", "Collapse bridge (physical)")
	sign(f, "SignPhysical", facing(bc + Vector3.new(0, 4, 18), bc + Vector3.new(0, 4, 40)), 14, 3, "1  PHYSICAL COLLAPSE", "stone bridge; manual trigger only")
	-- 2 digital corruption: concrete wall block
	local cc = c
	local cg = group(f, "CorruptionWall", "fac_collapse_corruption", "weak_wall", "concrete", "corruption")
	for r = 0, 3 do
		for k = 0, 4 do
			local p = breakable(cg, string.format("Block%d%d", r, k), "weak_wall", "concrete", Vector3.new(4, 3, 2), CFrame.new(cc + Vector3.new(-8 + k * 4, 1.5 + r * 3, 0)), nil, nil)
			p:SetAttribute("DFX_Order", (3 - r) * 5 + k)
		end
	end
	console(f, "CollapseCorruption", cc + Vector3.new(0, 0, 12), cc, "collapse", "fac_collapse_corruption", "Corrupt wall (digital)")
	sign(f, "SignCorruption", facing(cc + Vector3.new(0, 15, 0.2), cc + Vector3.new(0, 15, 30)), 14, 3, "2  DIGITAL CORRUPTION", "reality glitch, separate from physical")
	-- 3 simulation collapse: tower crown on a permanent base
	local tc = c + Vector3.new(0, 0, 110)
	part(f, "TowerBase", Vector3.new(10, 14, 10), CFrame.new(tc + Vector3.new(0, 7, 0)), C.concrete)
	local tg = group(f, "SimulationCrown", "fac_collapse_simulation", "weak_wall", "concrete", "simulation")
	local n = 0
	for r = 0, 2 do
		for _, s in { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } } do
			n += 1
			local p = breakable(tg, "Crown" .. n, "weak_wall", "concrete", Vector3.new(4.5, 4, 4.5), CFrame.new(tc + Vector3.new(s[1] * 2.5, 16 + r * 4, s[2] * 2.5)), nil, nil)
			p:SetAttribute("DFX_Order", (2 - r) * 4 + n % 4)
		end
	end
	console(f, "CollapseSimulation", tc + Vector3.new(0, 0, -14), tc, "collapse", "fac_collapse_simulation", "Collapse tower (simulation)")
	sign(f, "SignSimulation", facing(tc + Vector3.new(0, 4, -18), tc + Vector3.new(0, 4, -40)), 14, 3, "3  SIMULATION COLLAPSE", "wireframe warning, blocks dissolve")
	sign(f, "Hint", facing(c + Vector3.new(-40, 5, 30), c), 16, 4, "CONTROLLED COLLAPSE", "manual triggers only (no final collapse trigger is approved). Reset restores exactly.")
end

fac:SetAttribute("FAC_Version", "v1")
fac.Parent = workspace
workspace:SetAttribute("FAC_Facility", true)
local n = 0
for _, p in CollectionService:GetTagged("CC_Breakable") do
	if p:IsDescendantOf(fac) then
		n += 1
	end
end
return string.format("facility built: %d breakables, %d parts", n, #fac:GetDescendants())
