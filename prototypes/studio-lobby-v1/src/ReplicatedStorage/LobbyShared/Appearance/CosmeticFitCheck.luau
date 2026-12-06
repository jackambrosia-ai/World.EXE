--!nonstrict
-- Cosmetic fit check (CLIENT test tool, read-only): tests every catalog piece against the display character's own
-- mesh in a set of poses. The mesh data is only sampled for positions; nothing is copied into a cosmetic.
--     local Fit = require(game.ReplicatedStorage.LobbyShared.Appearance.CosmeticFitCheck)
--     return Fit.run()            -- every item, poses STAND / SIT / RISE / IDLE / VR
-- Per item and pose it reports
--     depth = deepest a body surface sample sits inside any part of the item (studs) and the body part it belongs to
--     gap   = smallest distance from the item to the body surface (studs); a large gap = floating
-- Samples: every triangle's corners, edge midpoints and centre. A part buried wholly inside the body without touching
-- the surface is not detected (same limit as Session 3's checker).
local HS = game:GetService("HttpService")
local RS = game:GetService("ReplicatedStorage")
local NetoRig = require(script.Parent.Parent:WaitForChild("NetoRig"))
local Catalog = require(script.Parent:WaitForChild("CosmeticCatalog"))
local View = require(script.Parent:WaitForChild("CustomizeView"))

local Fit = {}

local function load(prefix)
	local data = RS:WaitForChild("LobbyNeto_Data")
	local mods = {}
	for _, m in data:GetChildren() do
		if m:IsA("ModuleScript") and string.sub(m.Name, 1, #prefix) == prefix then table.insert(mods, m) end
	end
	table.sort(mods, function(a, b) return a.Name < b.Name end)
	local parts = {}
	for _, m in mods do table.insert(parts, require(m)) end
	return HS:JSONDecode(table.concat(parts))
end

local samples -- { [R15 part] = { Vector3 (part frame) }, radius, centre }
local function getSamples()
	if samples then return samples end
	local geo = load("NetoMeshData_")
	samples = {}
	for _, name in ipairs(geo.order) do
		local d = geo.parts[name]
		local list = {}
		local lo, hi = Vector3.one * 1e9, Vector3.one * -1e9
		for i = 1, #d.p - 8, 9 do
			local a, b, c = Vector3.new(d.p[i], d.p[i + 1], d.p[i + 2]), Vector3.new(d.p[i + 3], d.p[i + 4], d.p[i + 5]), Vector3.new(d.p[i + 6], d.p[i + 7], d.p[i + 8])
			table.insert(list, a); table.insert(list, b); table.insert(list, c)
			table.insert(list, (a + b) / 2); table.insert(list, (b + c) / 2); table.insert(list, (c + a) / 2)
			table.insert(list, (a + b + c) / 3)
			lo = lo:Min(a):Min(b):Min(c); hi = hi:Max(a):Max(b):Max(c)
		end
		samples[name] = { list = list, centre = (lo + hi) / 2, radius = (hi - lo).Magnitude / 2 }
		task.wait()
	end
	return samples
end

function Fit.poses()
	local c = View.Config
	local seat = NetoRig.ROOT
	return {
		{ name = "STAND", seat = 0, frames = NetoRig.solve(CFrame.new(c.Stand), c.Pose) },
		{ name = "RISE", seat = 0.4, frames = NetoRig.solve(CFrame.new(10.35, 3.02, -2.57), c.Rise) },
		{ name = "SIT", seat = 1, frames = NetoRig.solve(seat + Vector3.new(0, 0.04, 0), c.Sit) },
		{ name = "IDLE", seat = 1, frames = NetoRig.blend(0) },
		{ name = "VR", seat = 1, frames = NetoRig.blend(1) },
	}
end

-- signed depth of a point (piece frame) inside the piece (> 0 inside), else -distance outside
local function inside(shape: string, half: Vector3, p: Vector3): number
	if shape == "Ball" then
		return half.X - p.Magnitude
	elseif shape == "Cylinder" then
		local r = math.sqrt(p.Y * p.Y + p.Z * p.Z)
		local dr, dx = half.Y - r, half.X - math.abs(p.X)
		if dr >= 0 and dx >= 0 then return math.min(dr, dx) end
		return -math.sqrt(math.max(-dr, 0) ^ 2 + math.max(-dx, 0) ^ 2)
	end
	local dx, dy, dz = half.X - math.abs(p.X), half.Y - math.abs(p.Y), half.Z - math.abs(p.Z)
	if dx >= 0 and dy >= 0 and dz >= 0 then return math.min(dx, dy, dz) end
	return -math.sqrt(math.max(-dx, 0) ^ 2 + math.max(-dy, 0) ^ 2 + math.max(-dz, 0) ^ 2)
end

function Fit.item(item, pose, sm)
	local depth, where, gap, piece = 0, "", 1e9, 0
	for index, p in ipairs(item.pieces) do
		local f = pose.frames[p.attach]
		if f and not (p.seatedHide and pose.seat > 0.5) then
			local cf = if p.seated and pose.seat > 0 then p.cf:Lerp(p.seated, pose.seat) else p.cf
			local world = f * cf
			local half = (if p.seatedSize and pose.seat > 0.5 then p.seatedSize else p.size) / 2
			local reach = half.Magnitude + 0.3
			for name, s in pairs(sm) do
				local bf = pose.frames[name]
				if bf and ((bf * s.centre) - world.Position).Magnitude < s.radius + reach then
					local toPiece = world:Inverse() * bf
					for _, v in ipairs(s.list) do
						local d = inside(p.shape, half, toPiece * v)
						if d > depth then depth, where, piece = d, name, index end
						if -d < gap then gap = math.max(-d, 0) end
					end
				end
			end
		end
	end
	return depth, where, gap, piece
end

-- ids = optional list of item ids (default: every item)
function Fit.run(ids: { string }?)
	local sm = getSamples()
	local poses = Fit.poses()
	local out = {}
	local list = {}
	for id in pairs(Catalog.Items) do
		if not ids or table.find(ids, id) then table.insert(list, id) end
	end
	table.sort(list)
	for _, id in ipairs(list) do
		local item = Catalog.Items[id]
		local row = { id = id, src = item.source }
		for _, pose in ipairs(poses) do
			local depth, where, gap, piece = Fit.item(item, pose, sm)
			row[pose.name] = string.format("%.3f %s#%d gap %.3f", depth, where, piece, gap)
			task.wait()
		end
		table.insert(out, row)
	end
	return out
end

return Fit
