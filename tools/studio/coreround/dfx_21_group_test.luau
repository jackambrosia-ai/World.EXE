-- dfx_21_group_test.luau (Session 4, Edit datamodel, run after dfx_20_build_bay). TEST-ONLY.
-- Adds Row E to DFX_Bay: two groups laid out the way interfaces v2 asks Session 2 to author Abbey elements.
--   T01 "wall bay": Model container with DFX_Group, CC_Kind weak_wall, DFX_Material "stone+wood", DFX_Alt;
--       intact members = 3 stone blocks + 1 wood lintel (CC_Breakable, marked DFX_TestOnly);
--       DFX_Damaged folder = a crack-line panel; DFX_Broken folder = a rubble heap with authored collision.
--   T02 "floor bay": 3 wood planks, CC_Kind floor, no stage folders.
-- Re-running replaces Row E only.
local CollectionService = game:GetService("CollectionService")
local bay = workspace:FindFirstChild("DFX_Bay")
assert(bay, "run dfx_20_build_bay first")
local O: Vector3 = bay:GetAttribute("Origin")
local old = bay:FindFirstChild("RowE_Groups")
if old then
	old:Destroy()
end
local row = Instance.new("Folder")
row.Name = "RowE_Groups"

local function part(parent, name, size, pos, color, mat, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = CFrame.new(O + pos)
	p.Color = color
	p.Material = mat
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props or {} do
		p[k] = v
	end
	p.Parent = parent
	return p
end
local function member(p)
	CollectionService:AddTag(p, "CC_Breakable")
	p:SetAttribute("DFX_TestOnly", true)
	return p
end

local STONE, WOOD = Color3.fromRGB(150, 144, 132), Color3.fromRGB(120, 84, 52)
-- T01 wall bay (x 70, z -70), 12 wide, 10 high, doorway-sized gap is NOT authored: the whole bay opens
local t1 = Instance.new("Model")
t1.Name = "T01_WallBay"
t1:SetAttribute("DFX_Group", "T01")
t1:SetAttribute("CC_Kind", "weak_wall")
t1:SetAttribute("DFX_Material", "stone+wood")
t1:SetAttribute("DFX_Desc", "test wall bay: 3 stone blocks under a wood lintel")
t1:SetAttribute("DFX_Alt", "test only: the ordinary route is the open lane at x 90")
t1:SetAttribute("DFX_TestOnly", true)
t1.Parent = row
member(part(t1, "Block_L", Vector3.new(4, 8, 1.4), Vector3.new(66, 4, -70), STONE, Enum.Material.Cobblestone))
member(part(t1, "Block_M", Vector3.new(4, 8, 1.4), Vector3.new(70, 4, -70), STONE:Lerp(Color3.new(1, 1, 1), 0.05), Enum.Material.Cobblestone))
member(part(t1, "Block_R", Vector3.new(4, 8, 1.4), Vector3.new(74, 4, -70), STONE, Enum.Material.Cobblestone))
member(part(t1, "Lintel", Vector3.new(12, 1.4, 1.6), Vector3.new(70, 8.7, -70), WOOD, Enum.Material.WoodPlanks))
local dF = Instance.new("Folder")
dF.Name = "DFX_Damaged"
dF.Parent = t1
part(dF, "CrackPanel", Vector3.new(11.6, 7.6, 0.05), Vector3.new(70, 4, -70.73), Color3.fromRGB(40, 36, 32), Enum.Material.SmoothPlastic, { Transparency = 0.55, CanCollide = false, CanQuery = false, CanTouch = false })
local bF = Instance.new("Folder")
bF.Name = "DFX_Broken"
bF.Parent = t1
part(bF, "RubbleHeap", Vector3.new(11, 1.6, 3), Vector3.new(70, 0.8, -70), STONE:Lerp(Color3.new(0, 0, 0), 0.2), Enum.Material.Cobblestone)
part(bF, "RubbleStub_L", Vector3.new(2, 2.6, 1.4), Vector3.new(65, 1.3, -70), STONE, Enum.Material.Cobblestone)

-- T02 floor bay (raised 6 studs at x 70, z -84): three planks, one HP pool
local t2 = Instance.new("Model")
t2.Name = "T02_FloorBay"
t2:SetAttribute("DFX_Group", "T02")
t2:SetAttribute("CC_Kind", "floor")
t2:SetAttribute("DFX_Material", "wood")
t2:SetAttribute("DFX_Desc", "test floor bay: three planks")
t2:SetAttribute("DFX_Alt", "test only: stairs at x 80")
t2:SetAttribute("DFX_TestOnly", true)
t2.Parent = row
for i = -1, 1 do
	member(part(t2, "Plank_" .. (i + 2), Vector3.new(3.8, 0.6, 10), Vector3.new(70 + i * 4, 6, -84), WOOD, Enum.Material.WoodPlanks))
end
part(row, "T02_Support_L", Vector3.new(1, 6, 10), Vector3.new(64, 3, -84), Color3.fromRGB(78, 74, 70), Enum.Material.Concrete):SetAttribute("DFX_Anchor", true)
part(row, "T02_Support_R", Vector3.new(1, 6, 10), Vector3.new(76, 3, -84), Color3.fromRGB(78, 74, 70), Enum.Material.Concrete):SetAttribute("DFX_Anchor", true)

row.Parent = bay
return "RowE ok"
