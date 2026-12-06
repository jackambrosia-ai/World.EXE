--!nonstrict
-- Lobby display character (CLIENT ONLY). Builds Neto as textured meshes on this client at run time from the data
-- modules in ReplicatedStorage.LobbyNeto_Data (EditableMesh + EditableImage): NOTHING is uploaded, no asset IDs.
-- The data modules are the unchanged 2026-11-25 export used by the owner-approved Neto Studio test
-- (Characters/Neto_Studio_Test/data); this lobby does NOT re-export the purchased model.
-- Credit: Neto model created by @evanciao. Local prototype only - do not publish or share this place.
-- API: local neto = NetoDisplay.build(parentFolder) ; neto:Apply(partCFrames) ; neto:Destroy()
local AS = game:GetService("AssetService")
local HS = game:GetService("HttpService")
local RS = game:GetService("ReplicatedStorage")

local NetoDisplay = {}
NetoDisplay.__index = NetoDisplay

local function load(data, prefix)
	local mods = {}
	for _, m in data:GetChildren() do
		if m:IsA("ModuleScript") and string.sub(m.Name, 1, #prefix) == prefix then table.insert(mods, m) end
	end
	table.sort(mods, function(a, b) return a.Name < b.Name end)
	local parts = {}
	for _, m in mods do table.insert(parts, require(m)) end
	return HS:JSONDecode(table.concat(parts))
end

local V3, V2 = Vector3.new, Vector2.new

local function buildAtlas(tex)
	local N = tex.atlas
	local buf = buffer.create(N * N * 4)
	buffer.fill(buf, 0, 255)
	local function blit(t, x0, y0, scale)
		local w, h = t.w, t.h
		local idx = table.create(w * h)
		local k = 1
		for i = 1, #t.runs, 2 do
			local c, id = t.runs[i], t.runs[i + 1]
			for _ = 1, c do idx[k] = id; k += 1 end
		end
		local pal = table.create(#t.palette)
		for i, p in ipairs(t.palette) do pal[i] = p[1] + p[2] * 256 + p[3] * 65536 + p[4] * 16777216 end
		for y = 0, h - 1 do
			for x = 0, w - 1 do
				local v = pal[idx[y * w + x + 1] + 1]
				for sy = 0, scale - 1 do
					local row = ((y0 + y * scale + sy) * N + x0 + x * scale) * 4
					for sx = 0, scale - 1 do buffer.writeu32(buf, row + sx * 4, v) end
				end
			end
		end
	end
	blit(tex.base, 0, 0, tex.base_px // tex.base.w)
	for i, name in ipairs(tex.face_order) do
		blit(tex.faces[name], tex.base_px, (i - 1) * tex.face_px, tex.face_px // tex.faces[name].w)
	end
	local atlas = AS:CreateEditableImage({Size = V2(N, N)})
	atlas:WritePixelsBuffer(Vector2.zero, V2(N, N), buf)
	return atlas
end

function NetoDisplay.build(parent: Instance, flatShade: number?)
	local data = RS:WaitForChild("LobbyNeto_Data")
	local geo = load(data, "NetoMeshData_")
	local tex = load(data, "NetoTexData_")
	local atlas = buildAtlas(tex)
	local flat = flatShade or 0.85
	local UP = V3(0, 1, 0)
	local self = setmetatable({parts = {}, centres = {}, folder = nil, atlas = atlas}, NetoDisplay)
	local folder = Instance.new("Model")
	folder.Name = "LobbyNeto_Display"
	folder:SetAttribute("Credit", "Neto model created by @evanciao")
	self.folder = folder
	for _, name in ipairs(geo.order) do
		local d = geo.parts[name]
		local n = #d.p // 9
		if n > 0 then
			local mn, mx = V3(1e9, 1e9, 1e9), V3(-1e9, -1e9, -1e9)
			for i = 1, #d.p, 3 do
				local p = V3(d.p[i], d.p[i + 1], d.p[i + 2]); mn, mx = mn:Min(p), mx:Max(p)
			end
			local c = (mn + mx) / 2
			local em = AS:CreateEditableMesh()
			for i = 0, n - 1 do
				local v, u, nn = {}, {}, {}
				for k = 0, 2 do
					local b = i * 9 + k * 3
					v[k + 1] = em:AddVertex(V3(d.p[b + 1], d.p[b + 2], d.p[b + 3]) - c)
					local nv = V3(d.n[b + 1], d.n[b + 2], d.n[b + 3]):Lerp(UP, flat)
					nn[k + 1] = em:AddNormal(if nv.Magnitude > 1e-4 then nv.Unit else UP)
					u[k + 1] = em:AddUV(V2(d.uv[i * 6 + k * 2 + 1], d.uv[i * 6 + k * 2 + 2]))
				end
				local f = em:AddTriangle(v[1], v[2], v[3])
				em:SetFaceUVs(f, u)
				em:SetFaceNormals(f, nn)
			end
			local fixed = AS:CreateEditableMeshAsync(Content.fromObject(em), {FixedSize = true})
			em:Destroy()
			local mp = AS:CreateMeshPartAsync(Content.fromObject(fixed), {CollisionFidelity = Enum.CollisionFidelity.Box, RenderFidelity = Enum.RenderFidelity.Precise})
			mp.Name = "Neto_" .. name
			mp.Anchored = true
			mp.Material = Enum.Material.SmoothPlastic
			mp.Color = Color3.fromRGB(235, 240, 240)
			mp.DoubleSided = true
			mp.CanCollide, mp.CanQuery, mp.CanTouch = false, false, false
			mp.CastShadow = true
			mp.TextureContent = Content.fromObject(atlas)
			mp.Parent = folder
			self.parts[name] = mp
			self.centres[name] = CFrame.new(c)
			task.wait()
		end
	end
	folder.Parent = parent
	return self
end

-- partCFrames: {R15 part name = CFrame} from NetoRig.solve / blend
function NetoDisplay:Apply(partCFrames)
	self.last = partCFrames
	for name, mp in pairs(self.parts) do
		local cf = partCFrames[name]
		if cf then mp.CFrame = cf * self.centres[name] end
	end
	if self.onApply then self.onApply(partCFrames) end -- followers (cosmetic parts) move with the rig
end

function NetoDisplay:Destroy()
	if self.folder then self.folder:Destroy() end
end

return NetoDisplay
