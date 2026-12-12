--!nonstrict
-- Weapon Stage C (Edit mode, via cr_serve + loadstring): assemble the four Stage C guns into ReplicatedStorage.WeaponModels
-- from their owner-approved Model containers (loaded by id, never re-uploaded) and WeaponModelDataC.
-- Each container is turned 180 deg about Y (the importer turns these files), so the parts keep a 180 deg orientation;
-- joints carry that rotation (FPWeaponView keeps joint rotation since Stage C fixes).
-- Moving parts: the group leader gets a Motor6D named after its joint about the pivot; the others weld to the leader
-- and carry JointGroup. Refuses on any part more than 0.003 studs off S4's data.
local RS = game:GetService("ReplicatedStorage")
local IS = game:GetService("InsertService")
local D = require(RS.WORLD_EXE.CoreRound.WeaponModelDataC:Clone())
local folder = RS:FindFirstChild("WeaponModels")
local turn = CFrame.Angles(0, math.pi, 0)
local rep = {}
for _, name in D.Order do
	local d = D[name]
	local src = IS:LoadAsset(d.sourceAsset)
	local found = {}
	for _, x in src:GetDescendants() do
		if x:IsA("MeshPart") then
			found[x.Name] = x
		end
	end
	local model = Instance.new("Model")
	model.Name = name
	local maxPos, n, parts = 0, 0, {}
	for pn, p in d.parts do
		if p.mesh then
			local s = assert(found[p.mesh], "missing " .. pn)
			local mp = s:Clone()
			for _, c in mp:GetChildren() do
				c:Destroy()
			end
			mp.CFrame = turn * s.CFrame
			maxPos = math.max(maxPos, (mp.Position - p.centre).Magnitude, (mp.Size - p.size).Magnitude)
			mp.Name = pn
			mp.Anchored, mp.CanCollide, mp.CanQuery, mp.CanTouch, mp.Massless, mp.CastShadow = false, false, false, false, true, false
			mp.Color = Color3.fromHex(p.color)
			mp.Material = Enum.Material[p.material]
			mp.Reflectance = 0
			pcall(function()
				mp.RenderFidelity = Enum.RenderFidelity.Precise
			end)
			if p.hideWithOptic then
				mp:SetAttribute("HideWithOptic", true)
			end
			if p.ammo then
				mp:SetAttribute("Ammo", true)
			end
			if p.joint then
				mp:SetAttribute("JointGroup", p.joint)
			end
			mp:SetAttribute("Tris", p.tris)
			mp.Parent = model
			parts[pn] = mp
			n += 1
		end
	end
	assert(maxPos < 0.003, name .. " off S4 data by " .. maxPos)
	local body = parts[d.anchor]
	body.Anchored = true
	model.PrimaryPart = body
	for an, pos in d.attachments do
		local a = Instance.new("Attachment")
		a.Name = an
		a.CFrame = body.CFrame:ToObjectSpace(CFrame.new(pos))
		a.Parent = body
	end
	local leaders = {}
	for pn, p in d.parts do
		if p.mesh and p.joint and p.lead then
			leaders[p.joint] = parts[pn]
		end
	end
	for pn, mp in parts do
		local p = d.parts[pn]
		if mp ~= body then
			local j
			if p.joint and p.lead then
				local pivot = CFrame.new(p.pivot)
				j = Instance.new("Motor6D")
				j.Name = p.joint
				j.Part0, j.Part1 = body, mp
				j.C0 = body.CFrame:ToObjectSpace(pivot)
				j.C1 = mp.CFrame:ToObjectSpace(pivot)
				j.Parent = body
			else
				local p0 = (p.joint and leaders[p.joint]) or body
				j = Instance.new("Weld")
				j.Name = pn
				j.Part0, j.Part1 = p0, mp
				j.C0 = p0.CFrame:ToObjectSpace(mp.CFrame)
				j.Parent = p0
			end
		end
	end
	body.PivotOffset = body.CFrame:ToObjectSpace(CFrame.new())
	model:SetAttribute("Triangles", d.triangles)
	model:SetAttribute("SourceAsset", d.sourceAsset)
	local old = folder:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	model.Parent = folder
	src:Destroy()
	table.insert(rep, string.format("%s parts %d maxErr %.4f", name, n, maxPos))
end
return table.concat(rep, " | ")
