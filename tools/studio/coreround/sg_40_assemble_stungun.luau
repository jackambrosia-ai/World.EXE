--!nonstrict
-- Stun Gun real model (owner 2026-12-12, Edit mode via cr_serve + loadstring): build ReplicatedStorage.WeaponModels
-- .StunGun and .StunGunDart from the owner-approved upload (never re-uploaded). Source: "Taser" by Paris
-- (https://sketchfab.com/AAAAAAAAAbla), CC BY 4.0, modified (cleaned, rescaled to 0.19 m, dart split) -- credit in
-- C:\WORLD.EXE-Art\CoreRound\StunGunModel\CREDITS.txt. Upload log: CoreRound\StunGunModel\UPLOAD_LOG.md.
-- The importer brings the meshes in at 1 stud per metre and turned 180 deg about Y, so each part is scaled by
-- 3.4896 studs/m and turned back: weapon frame -Z muzzle, +Y up, pivot = body bounding-box centre.
local RS = game:GetService("ReplicatedStorage")
local IS = game:GetService("InsertService")
local K = 3.4896
local CONTAINER = 71743772507655
local MAPS = { color = 110488840632953, normal = 70680592822204, metal = 81995596686865, rough = 138700559879018 }
-- measured in Blender (sg_12 SOCK): front face 0.095 m ahead of centre, dart/wire exits 0.0442 m above centre
local MUZZLE = Vector3.new(0, 0.0442 * K, -0.095 * K)
local src = IS:LoadAsset(CONTAINER)
local found = {}
for _, x in src:GetDescendants() do
	if x:IsA("MeshPart") then
		found[x.Name] = x
	end
end
assert(found.StunGun and found.StunGunDart, "container missing a mesh")
local folder = RS:FindFirstChild("WeaponModels")
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "WeaponModels"
	folder.Parent = RS
end
local turn = CFrame.Angles(0, math.pi, 0)
local function part(s: MeshPart, name: string): MeshPart
	local mp = s:Clone()
	for _, c in mp:GetChildren() do
		c:Destroy()
	end
	mp.Name = name
	mp.Size = s.Size * K
	mp.CFrame = turn
	mp.PivotOffset = turn -- model pivot = weapon frame (-Z muzzle / needle), the part itself stays turned
	mp.Anchored, mp.CanCollide, mp.CanQuery, mp.CanTouch, mp.Massless, mp.CastShadow = true, false, false, false, true, false
	return mp
end
for _, n in { "StunGun", "StunGunDart" } do
	local old = folder:FindFirstChild(n)
	if old then
		old:Destroy()
	end
end
-- gun
local gun = Instance.new("Model")
gun.Name = "StunGun"
local body = part(found.StunGun, "Body")
body.Color = Color3.new(1, 1, 1)
local sa = Instance.new("SurfaceAppearance")
sa.ColorMap = "rbxassetid://" .. MAPS.color
sa.NormalMap = "rbxassetid://" .. MAPS.normal
sa.MetalnessMap = "rbxassetid://" .. MAPS.metal
sa.RoughnessMap = "rbxassetid://" .. MAPS.rough
sa.Parent = body
body.Parent = gun
gun.PrimaryPart = body
local mz = Instance.new("Attachment")
mz.Name = "Muzzle"
mz.CFrame = body.CFrame:ToObjectSpace(CFrame.new(MUZZLE))
mz.Parent = body
gun:SetAttribute("Credit", 'Based on "Taser" by Paris (sketchfab.com/AAAAAAAAAbla), CC BY 4.0, modified')
gun.Parent = folder
-- dart (pivot = its own centre, needle along -Z)
local dart = Instance.new("Model")
dart.Name = "StunGunDart"
local d = part(found.StunGunDart, "Dart")
d.Color = Color3.fromRGB(205, 170, 70)
d.Material = Enum.Material.Metal
d.Parent = dart
dart.PrimaryPart = d
dart:SetAttribute("Credit", gun:GetAttribute("Credit"))
dart.Parent = folder
src:Destroy()
return { gun = tostring(body.Size), dart = tostring(d.Size), muzzle = tostring(mz.Position) }
