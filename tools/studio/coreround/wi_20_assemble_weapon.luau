--!nonstrict
-- Weapon Integration v1 (Edit mode, Studio MCP / command bar): assemble one imported weapon into its game-ready Model.
-- Input : ReplicatedStorage.WX_<Gun>_import (the model container inserted ONCE by asset id; never re-imported)
-- Output: ReplicatedStorage.WeaponModels.<Gun>  (Body = PrimaryPart, pivot = GripR, weapon frame = model frame)
-- Measured 2026-12-04 (Kestrel): the Roblox importer already turns the glTF 180 deg about Y, so the imported parts'
-- shared local frame IS the weapon frame (+X gun right, -Z muzzle); every MeshPart sits at its bounds centre with no
-- rotation and scale 1 (1 unit = 1 stud). The handoff's "turn the pivot 180 deg" step is therefore NOT applied.
-- The script verifies every part's size and offset against WeaponModelData (tolerance TOL) and refuses on a mismatch.
return function(gunName: string)
	local RS = game:GetService("ReplicatedStorage")
	local CR = RS.WORLD_EXE.CoreRound
	local D = require(CR.WeaponModelData:Clone())[gunName]
	local A = require(CR.WeaponAssets:Clone())[gunName]
	local src = RS:FindFirstChild("WX_" .. gunName .. "_import")
	assert(D and A and src, "missing data / assets / import for " .. gunName)
	local TOL = 0.003
	local report = { gun = gunName, parts = 0, maxPosErr = 0, maxSizeErr = 0, notes = {} }

	-- find the imported MeshPart of each data part (wrapper Model names carry the full mesh name)
	local found = {}
	for _, d in src:GetDescendants() do
		if d:IsA("MeshPart") then
			local full = if string.find(d.Name, "WX_", 1, true) then d.Name else d.Parent.Name
			full = string.gsub(full, "_Node$", "")
			for short, p in D.parts do
				if p.mesh == full then
					assert(not found[short], "duplicate " .. short)
					found[short] = d
				end
			end
		end
	end
	local srcBody = found.Body
	assert(srcBody, "no Body")
	for short, p in D.parts do
		local d = found[short]
		assert(d, "missing part " .. short)
		local rel = srcBody.CFrame:ToObjectSpace(d.CFrame)
		local posErr = (rel.Position - (p.centre - D.bodyCentre)).Magnitude
		local sizeErr = (d.Size - p.size).Magnitude
		local rx, ry, rz = rel:ToOrientation()
		assert(math.abs(rx) + math.abs(ry) + math.abs(rz) < 1e-3, short .. " is rotated")
		report.maxPosErr = math.max(report.maxPosErr, posErr)
		report.maxSizeErr = math.max(report.maxSizeErr, sizeErr)
		assert(posErr < TOL, string.format("%s offset error %.4f", short, posErr))
		assert(sizeErr < TOL * 2, string.format("%s size error %.4f", short, sizeErr))
	end

	local folder = RS:FindFirstChild("WeaponModels") or Instance.new("Folder")
	folder.Name = "WeaponModels"
	folder.Parent = RS
	local old = folder:FindFirstChild(gunName)
	if old then
		old:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = gunName

	local function id(n)
		return if n and n ~= 0 then "rbxassetid://" .. n else ""
	end
	local parts = {}
	for short, p in D.parts do
		local mp = found[short]:Clone()
		for _, c in mp:GetChildren() do
			c:Destroy()
		end
		mp.Name = short
		mp.CFrame = CFrame.new(p.centre) -- weapon frame = world while assembling (GripR at the origin)
		mp.Anchored = false
		mp.CanCollide = false
		mp.CanQuery = false
		mp.CanTouch = false
		mp.Massless = true
		mp.CastShadow = false
		mp.Material = Enum.Material.Metal
		for prop, v in { DoubleSided = p.doubleSided, RenderFidelity = Enum.RenderFidelity.Precise, CollisionFidelity = Enum.CollisionFidelity.Box } do
			local ok = pcall(function()
				mp[prop] = v
			end)
			if not ok then
				report.notes[#report.notes + 1] = short .. ": could not set " .. prop
			end
		end
		if p.set == "Dot" then
			mp.Material = Enum.Material.Neon
			mp.Color = Color3.fromRGB(255, 5, 5)
		else
			local set = A[p.set]
			local sa = Instance.new("SurfaceAppearance")
			sa.ColorMap = id(set.ColorMap)
			sa.RoughnessMap = id(set.RoughnessMap)
			sa.MetalnessMap = id(set.MetalnessMap)
			if set.NormalMap then
				sa.NormalMap = id(set.NormalMap)
			end
			sa.Parent = mp
			if sa.ColorMap == "" then
				report.notes[#report.notes + 1] = short .. ": no ColorMap yet"
			end
		end
		mp:SetAttribute("Set", p.set)
		mp:SetAttribute("Tris", p.tris)
		mp.Parent = model
		parts[short] = mp
		report.parts += 1
	end
	local body = parts.Body
	body.Anchored = true
	model.PrimaryPart = body
	for name, pos in D.attachments do
		local a = Instance.new("Attachment")
		a.Name = name
		a.CFrame = body.CFrame:ToObjectSpace(CFrame.new(pos))
		a.Parent = body
	end
	for short, p in D.parts do
		if short ~= "Body" then
			local part = parts[short]
			local pivot = CFrame.new(p.pivot or p.centre)
			local j = Instance.new(if p.pivot then "Motor6D" else "Weld")
			j.Name = short
			j.Part0 = body
			j.Part1 = part
			j.C0 = body.CFrame:ToObjectSpace(pivot)
			j.C1 = part.CFrame:ToObjectSpace(pivot)
			j.Parent = body
			part:SetAttribute("Animated", p.pivot ~= nil)
		end
	end
	body.PivotOffset = body.CFrame:ToObjectSpace(CFrame.new()) -- the model pivot (PrimaryPart pivot) = GripR, weapon frame
	model:SetAttribute("Triangles", D.triangles)
	model:SetAttribute("SourceAsset", A.model)
	model.Parent = folder
	return game:GetService("HttpService"):JSONEncode(report)
end
