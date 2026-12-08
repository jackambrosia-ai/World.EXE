--!nonstrict
-- Destruction FX v1 (Session 4): builds the isolated destruction demo bay in the DFX place copy (Edit mode).
-- Native parts only, no assets. Refuses any place whose name lacks "DestructionFX". Re-running replaces the bay.
--   Row A  five framed material panels (stone, concrete, wood, glass, metal) with permanent anchor frames
--   Row B  reality-corruption panels (stone, concrete)
--   Row C  authored collapse sections: physical stone balcony, simulation-collapse tower crown
--   Row D  scalability field: 24 mixed-material walls for simultaneous explosions
-- Reset-contract probes: a Decal at Transparency 0.3, a SurfaceGui sign, a disabled PointLight, a panel with
-- CanTouch = false and one with CastShadow = false (the old Reset() forced these to defaults).
local CollectionService = game:GetService("CollectionService")
assert(string.find(game.Name, "DestructionFX", 1, true), "Destruction FX place only")

local old = workspace:FindFirstChild("DFX_Bay")
if old then
	old:Destroy()
end

-- place the bay beyond everything already in the workspace
local maxX = -math.huge
for _, d in workspace:GetDescendants() do
	if d:IsA("BasePart") and d.Name ~= "Terrain" then
		maxX = math.max(maxX, d.Position.X + d.Size.X / 2)
	end
end
local O = Vector3.new(math.floor((maxX + 120) / 10) * 10, 0, 0)

local bay = Instance.new("Model")
bay.Name = "DFX_Bay"
bay:SetAttribute("Origin", O)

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
local function at(x, y, z)
	return CFrame.new(O + Vector3.new(x, y, z))
end
local function anchorPart(...)
	local p = part(...)
	p:SetAttribute("DFX_Anchor", true)
	return p
end
local function breakable(parent, name, kind, mat, dfxMat, size, cf, color, extra)
	local p = part(parent, name, size, cf, color, mat, extra)
	p:SetAttribute("CC_Kind", kind)
	p:SetAttribute("DFX_Material", dfxMat)
	CollectionService:AddTag(p, "CC_Breakable")
	return p
end

part(bay, "Ground", Vector3.new(220, 2, 200), at(0, -1, 0), Color3.fromRGB(70, 72, 76), Enum.Material.Concrete)
local spawnPad = part(bay, "DFX_Spawn", Vector3.new(6, 0.2, 6), at(0, 0.1, 40), Color3.fromRGB(90, 200, 230), Enum.Material.Neon, { CanCollide = false })
spawnPad:SetAttribute("Note", "test harness teleports the character here")

------------------------------------------------------------------------------------------------ Row A: materials
local rowA = Instance.new("Folder")
rowA.Name = "RowA_Materials"
rowA.Parent = bay
local MATS = {
	{ "Stone", "weak_wall", Enum.Material.Cobblestone, "stone", Color3.fromRGB(150, 144, 132) },
	{ "Concrete", "weak_wall", Enum.Material.Concrete, "concrete", Color3.fromRGB(168, 168, 163) },
	{ "Wood", "door", Enum.Material.WoodPlanks, "wood", Color3.fromRGB(132, 92, 58) },
	{ "Glass", "barricade", Enum.Material.Glass, "glass", Color3.fromRGB(170, 212, 230) },
	{ "Metal", "cover", Enum.Material.DiamondPlate, "metal", Color3.fromRGB(112, 114, 118) },
}
local frameCol = Color3.fromRGB(78, 74, 70)
for i, m in MATS do
	local x = (i - 3) * 16
	local z = 0
	anchorPart(rowA, m[1] .. "_PostL", Vector3.new(1.6, 11, 1.8), at(x - 5.8, 5.5, z), frameCol, Enum.Material.Slate)
	anchorPart(rowA, m[1] .. "_PostR", Vector3.new(1.6, 11, 1.8), at(x + 5.8, 5.5, z), frameCol, Enum.Material.Slate)
	anchorPart(rowA, m[1] .. "_Lintel", Vector3.new(13.2, 1.4, 1.8), at(x, 11.7, z), frameCol, Enum.Material.Slate)
	local props = nil
	if m[1] == "Glass" then
		props = { Transparency = 0.45, Reflectance = 0.1 }
	elseif m[1] == "Metal" then
		props = { CanTouch = false } -- reset probe: original CanTouch false
	elseif m[1] == "Wood" then
		props = { CastShadow = false } -- reset probe
	end
	local thick = if m[1] == "Glass" then 0.35 elseif m[1] == "Metal" then 0.5 else 1.2
	local p = breakable(rowA, "BK_" .. m[1], m[2], m[3], m[4], Vector3.new(10, 11, thick), at(x, 5.5, z), m[5], props)
	if m[1] == "Stone" then
		local dcl = Instance.new("Decal")
		dcl.Name = "ResetProbe_Decal"
		dcl.Face = Enum.NormalId.Front
		dcl.Transparency = 0.3 -- old Reset forced 0
		dcl.Parent = p
	elseif m[1] == "Concrete" then
		local sg = Instance.new("SurfaceGui")
		sg.Name = "ResetProbe_Sign"
		sg.Face = Enum.NormalId.Back
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 0.25)
		t.BackgroundTransparency = 1
		t.Text = "BLOCK C"
		t.TextScaled = true
		t.TextColor3 = Color3.fromRGB(40, 40, 40)
		t.Parent = sg
		sg.Parent = p
	elseif m[1] == "Glass" then
		local l = Instance.new("PointLight")
		l.Name = "ResetProbe_LightOff"
		l.Enabled = false -- old Reset never touched lights; new snapshot keeps it OFF
		l.Parent = p
	end
	local lbl = part(rowA, m[1] .. "_Label", Vector3.new(6, 1, 0.2), at(x, 13.2, z + 0.9), Color3.fromRGB(20, 20, 24), Enum.Material.SmoothPlastic, { CanCollide = false })
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Back
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 40
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = string.upper(m[1])
	t.TextScaled = true
	t.TextColor3 = Color3.new(1, 1, 1)
	t.Font = Enum.Font.GothamBold
	t.Parent = sg
	sg.Parent = lbl
end

------------------------------------------------------------------------------------------------ Row B: corruption
local rowB = Instance.new("Folder")
rowB.Name = "RowB_Corruption"
rowB.Parent = bay
for i, m in { MATS[1], MATS[2] } do
	local x = -60 + (i - 1) * 16
	local z = -30
	anchorPart(rowB, "CPostL" .. i, Vector3.new(1.6, 11, 1.8), at(x - 5.8, 5.5, z), frameCol, Enum.Material.Slate)
	anchorPart(rowB, "CPostR" .. i, Vector3.new(1.6, 11, 1.8), at(x + 5.8, 5.5, z), frameCol, Enum.Material.Slate)
	anchorPart(rowB, "CLintel" .. i, Vector3.new(13.2, 1.4, 1.8), at(x, 11.7, z), frameCol, Enum.Material.Slate)
	local p = breakable(rowB, "BK_Corrupt_" .. m[1], "weak_wall", m[3], m[4], Vector3.new(10, 11, 1.2), at(x, 5.5, z), m[5])
	p:SetAttribute("DFX_Style", "corruption")
end

------------------------------------------------------------------------------------------------ Row C: collapse
local rowC = Instance.new("Folder")
rowC.Name = "RowC_Collapse"
rowC.Parent = bay
-- physical: a stone balcony (6 slabs) on two permanent piers; the piers stay
do
	local x0, z = -5, -30
	anchorPart(rowC, "Balcony_PierL", Vector3.new(2, 10, 2), at(x0 - 9, 5, z), frameCol, Enum.Material.Slate)
	anchorPart(rowC, "Balcony_PierR", Vector3.new(2, 10, 2), at(x0 + 9, 5, z), frameCol, Enum.Material.Slate)
	for i = 1, 6 do
		local p = breakable(rowC, "BK_Balcony_" .. i, "floor", Enum.Material.Cobblestone, "stone", Vector3.new(3, 1.2, 6), at(x0 - 7.5 + (i - 1) * 3, 10.6, z), Color3.fromRGB(146, 138, 124))
		p:SetAttribute("DFX_Group", "balcony_phys")
		p:SetAttribute("DFX_Order", math.abs(i - 3.5)) -- middle first, ends last
	end
	for i = 1, 3 do
		local p = breakable(rowC, "BK_BalconyRail_" .. i, "cover", Enum.Material.Cobblestone, "stone", Vector3.new(5.6, 2.4, 0.6), at(x0 - 6 + (i - 1) * 6, 12.4, z + 2.7), Color3.fromRGB(160, 150, 136))
		p:SetAttribute("DFX_Group", "balcony_phys")
		p:SetAttribute("DFX_Order", 3)
	end
end
-- simulation collapse: tower crown (8 blocks) on a permanent shaft
do
	local x0, z = 30, -30
	anchorPart(rowC, "Tower_Shaft", Vector3.new(8, 16, 8), at(x0, 8, z), Color3.fromRGB(96, 98, 104), Enum.Material.Concrete)
	local n = 0
	for ix = 0, 1 do
		for iz = 0, 1 do
			for iy = 0, 1 do
				n += 1
				local p = breakable(rowC, "BK_Crown_" .. n, "weak_wall", Enum.Material.Concrete, "concrete", Vector3.new(4, 3, 4), at(x0 - 2 + ix * 4, 17.5 + iy * 3, z - 2 + iz * 4), Color3.fromRGB(150, 156, 166))
				p:SetAttribute("DFX_Group", "crown_sim")
				p:SetAttribute("DFX_Style", "simulation")
				p:SetAttribute("DFX_Order", -iy * 10 + n * 0.1) -- top layer first
			end
		end
	end
end

------------------------------------------------------------------------------------------------ Row D: scalability
local rowD = Instance.new("Folder")
rowD.Name = "RowD_Scale"
rowD.Parent = bay
local n = 0
for gx = 0, 5 do
	for gz = 0, 3 do
		n += 1
		local m = MATS[(n - 1) % 5 + 1]
		local props = if m[1] == "Glass" then { Transparency = 0.45 } else nil
		breakable(rowD, "BK_Field_" .. n, m[2], m[3], m[4], Vector3.new(8, 8, if m[1] == "Glass" then 0.35 else 1), at(-40 + gx * 16, 4, -70 - gz * 14), m[5], props)
	end
end

bay.Parent = workspace
workspace:SetAttribute("WORLD_EXE_DFX", true)
local count = 0
for _, p in CollectionService:GetTagged("CC_Breakable") do
	if p:IsDescendantOf(bay) then
		count += 1
	end
end
return game:GetService("HttpService"):JSONEncode({ origin = tostring(O), breakables = count, parts = #bay:GetDescendants() })
