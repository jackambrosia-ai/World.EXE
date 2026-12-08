--!nonstrict
-- CCDestruct (server): controlled destruction of AUTHORED breakables only. Owner: Session 4 (destruction / VFX).
--   * A breakable is a BasePart with the CollectionService tag "CC_Breakable" and attribute CC_Kind (weak_wall / door /
--     barricade / floor / cover); optional CC_Hp overrides the kind's health (ClassKit.Breakable.Hp).
--   * Damage = amount x ClassKit.Breakable.Resist[kind][category]. Nothing else in the place can be damaged.
--   * Deterministic states, published as attributes: CC_State "intact" -> "damaged" (<= 50 % health) -> "broken"
--     (CanCollide / CanQuery / CanTouch off, hidden). Collision and visuals change in the same server step.
--   * Debris is CLIENT-ONLY cosmetic. No server physics, no chains. A broken part never damages anything.
--
-- Destruction FX v1 (Session 4, 2026-12-07) additions - all backwards compatible:
--   * EXACT reset: Prepare() snapshots every property it may change (part: Transparency, Color, Material, CanCollide,
--     CanQuery, CanTouch, CastShadow; descendants: Decal/Texture Transparency, SurfaceGui/Light/ParticleEmitter/Beam/
--     Trail Enabled; authored state folders). Reset() restores the snapshot - never generic defaults. Verify() lists
--     every property that differs from the snapshot.
--   * Presentation attributes: DFX_Material (stone/concrete/wood/glass/metal; derived from Material when missing),
--     DFX_Style (physical/corruption), DFX_Group (+ DFX_Order) for authored collapse sections.
--   * Authored fracture states: optional child Folders "DFX_Damaged" / "DFX_Broken" whose parts are shown (with their
--     authored collision) only in that state.
--   * When Workspace.WORLD_EXE_DFX == true the server fires "dfx_state" (material-aware presentation, Session 4's
--     client) instead of the legacy "cc_break" / "cc_crack", and does not darken the part on the server.
--   * Damage(p, amount, cat, by, origin?) - optional origin gives the client the blast direction.
local CollectionService = game:GetService("CollectionService")
local CoreRound = game:GetService("ReplicatedStorage"):WaitForChild("WORLD_EXE"):WaitForChild("CoreRound")
local ClassKit = require(CoreRound:WaitForChild("ClassKit"))
local DFXProfiles = require(CoreRound:WaitForChild("DFXProfiles"))
local B = ClassKit.Breakable

local D = {}
local TAG = "CC_Breakable"
local fire = function(_kind: string, _data: any) end
local log = function(_e: any) end

-- server-only snapshot of everything Reset must restore, keyed by part
local snap: { [BasePart]: any } = {}

local function dfxOn(): boolean
	return workspace:GetAttribute("WORLD_EXE_DFX") == true
end

local DESC_PROPS = {
	Decal = { "Transparency" },
	Texture = { "Transparency" },
	SurfaceGui = { "Enabled" },
	PointLight = { "Enabled" },
	SpotLight = { "Enabled" },
	SurfaceLight = { "Enabled" },
	ParticleEmitter = { "Enabled" },
	Beam = { "Enabled" },
	Trail = { "Enabled" },
}
local PART_PROPS = { "Transparency", "Color", "Material", "CanCollide", "CanQuery", "CanTouch", "CastShadow" }

local function snapPart(p: BasePart)
	local s = {}
	for _, k in PART_PROPS do
		s[k] = p[k]
	end
	return s
end

local function stateFolders(p: BasePart)
	return p:FindFirstChild("DFX_Damaged"), p:FindFirstChild("DFX_Broken")
end

local function takeSnapshot(p: BasePart)
	local s = { part = snapPart(p), desc = {}, folders = {} }
	local dmgF, brkF = stateFolders(p)
	for _, d in p:GetDescendants() do
		local inFolder = (dmgF ~= nil and d:IsDescendantOf(dmgF)) or (brkF ~= nil and d:IsDescendantOf(brkF))
		if inFolder then
			if d:IsA("BasePart") then
				-- authored state part: remember its AUTHORED (shown) values; it stays hidden until its state arrives
				s.folders[d] = snapPart(d)
			end
		else
			local props = DESC_PROPS[d.ClassName]
			if props then
				local v = {}
				for _, k in props do
					v[k] = d[k]
				end
				s.desc[d] = v
			end
		end
	end
	snap[p] = s
	return s
end

-- show (authored values) or hide an authored state folder
local function applyFolder(p: BasePart, f: Instance?, on: boolean)
	local s = snap[p]
	if not f or not s then
		return
	end
	for _, d in f:GetDescendants() do
		if d:IsA("BasePart") then
			local a = s.folders[d]
			if a then
				if on then
					for k, v in a do
						d[k] = v
					end
				else
					d.Transparency = 1
					d.CanCollide = false
					d.CanQuery = false
					d.CanTouch = false
					d.CastShadow = false
				end
			end
		end
	end
end

function D.Init(ctx)
	fire = ctx.fire
	log = ctx.log
	for _, p in CollectionService:GetTagged(TAG) do
		D.Prepare(p)
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(D.Prepare)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(p)
		snap[p] = nil
	end)
end

function D.Prepare(p: Instance)
	if not p:IsA("BasePart") then
		return
	end
	local kind = p:GetAttribute("CC_Kind")
	if typeof(kind) ~= "string" or not B.Resist[kind] then
		kind = "weak_wall"
		p:SetAttribute("CC_Kind", kind)
	end
	local max = p:GetAttribute("CC_Hp")
	if typeof(max) ~= "number" or max <= 0 then
		max = B.Hp[kind]
		p:SetAttribute("CC_Hp", max)
	end
	local m = p:GetAttribute("DFX_Material")
	if typeof(m) ~= "string" or not DFXProfiles.Materials[m] then
		p:SetAttribute("DFX_Material", DFXProfiles.FromEnum(p.Material))
	end
	if not snap[p] then
		takeSnapshot(p)
		-- legacy attributes kept for older tools
		p:SetAttribute("CC_T0", snap[p].part.Transparency)
		p:SetAttribute("CC_C0", snap[p].part.Color)
		p:SetAttribute("CC_Collide0", snap[p].part.CanCollide)
		local dmgF, brkF = stateFolders(p)
		applyFolder(p, dmgF, false)
		applyFolder(p, brkF, false)
	end
	if p:GetAttribute("CC_HpNow") == nil then
		p:SetAttribute("CC_HpNow", max)
		p:SetAttribute("CC_State", "intact")
	end
end

-- after an authored change to an INTACT tagged part at runtime, take a fresh snapshot
function D.Resnapshot(p: BasePart)
	snap[p] = nil
	p:SetAttribute("CC_HpNow", nil)
	D.Prepare(p)
end

function D.IsBreakable(p: Instance?): boolean
	return p ~= nil and CollectionService:HasTag(p, TAG)
end

function D.Broken(p: Instance?): boolean
	return p ~= nil and p:GetAttribute("CC_State") == "broken"
end

local function payload(p: BasePart, state: string, cat: string?, origin: Vector3?)
	local s = snap[p]
	return {
		part = p,
		state = state,
		pos = p.Position,
		size = p.Size,
		cf = p.CFrame,
		color = s and s.part.Color or p.Color,
		material = s and s.part.Material or p.Material,
		mat = p:GetAttribute("DFX_Material"),
		style = p:GetAttribute("DFX_Style") or "physical",
		kind = p:GetAttribute("CC_Kind"),
		cat = cat,
		origin = origin,
		group = p:GetAttribute("DFX_Group"),
	}
end

local function breakPart(p: BasePart, cat: string, by: string?, origin: Vector3?)
	p:SetAttribute("CC_State", "broken")
	p:SetAttribute("CC_HpNow", 0)
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.CastShadow = false
	local s = snap[p]
	if s then
		for d in s.desc do
			if d.Parent then
				if d:IsA("Decal") or d:IsA("Texture") then
					d.Transparency = 1
				else
					d.Enabled = false
				end
			end
		end
		local dmgF, brkF = stateFolders(p)
		applyFolder(p, dmgF, false)
		applyFolder(p, brkF, true)
	end
	if dfxOn() then
		fire("dfx_state", payload(p, "broken", cat, origin))
	else
		fire("cc_break", { part = p, pos = p.Position, size = p.Size, cf = p.CFrame, color = s and s.part.Color or p.Color, kind = p:GetAttribute("CC_Kind"), cat = cat })
	end
	log({ kind = "break", part = p.Name, cat = cat, by = by })
end

-- returns the damage applied (after resistance)
function D.Damage(p: Instance?, amount: number, cat: string, by: string?, origin: Vector3?): number
	if not p or not D.IsBreakable(p) or not p:IsA("BasePart") or D.Broken(p) then
		return 0
	end
	if not snap[p] then
		D.Prepare(p)
	end
	local kind = p:GetAttribute("CC_Kind")
	local res = B.Resist[kind] and B.Resist[kind][cat] or 0
	local dmg = amount * res
	if dmg <= 0 then
		return 0
	end
	local hp = (p:GetAttribute("CC_HpNow") or 0) - dmg
	local max = p:GetAttribute("CC_Hp") or 1
	if hp <= 0 then
		breakPart(p, cat, by, origin)
	else
		p:SetAttribute("CC_HpNow", hp)
		if hp <= max * 0.5 and p:GetAttribute("CC_State") ~= "damaged" then
			p:SetAttribute("CC_State", "damaged")
			applyFolder(p, p:FindFirstChild("DFX_Damaged"), true)
			if dfxOn() then
				fire("dfx_state", payload(p, "damaged", cat, origin))
			else
				local c0 = snap[p] and snap[p].part.Color or p.Color
				p.Color = c0:Lerp(Color3.new(0.12, 0.1, 0.1), 0.45)
				fire("cc_crack", { part = p, pos = p.Position })
			end
		end
	end
	return dmg
end

-- closest point of a part's box to a world point
local function closest(p: BasePart, pt: Vector3): Vector3
	local lo = p.CFrame:PointToObjectSpace(pt)
	local h = p.Size / 2
	return p.CFrame:PointToWorldSpace(Vector3.new(math.clamp(lo.X, -h.X, h.X), math.clamp(lo.Y, -h.Y, h.Y), math.clamp(lo.Z, -h.Z, h.Z)))
end
D.Closest = closest

-- area damage (explosions, slam): linear falloff from the blast to the part's nearest point (min 30 % inside radius)
function D.Area(pos: Vector3, radius: number, amount: number, cat: string, by: string?): number
	local n = 0
	for _, p in CollectionService:GetTagged(TAG) do
		if p:IsA("BasePart") and not D.Broken(p) and p:IsDescendantOf(workspace) then
			local d = (closest(p, pos) - pos).Magnitude
			if d <= radius then
				local k = 1 - 0.7 * (d / radius)
				if D.Damage(p, amount * k, cat, by, pos) > 0 then
					n += 1
				end
			end
		end
	end
	return n
end

-- box damage (Rampage charge front, Shockwave cone approximation): every breakable touching the oriented box
function D.Box(cf: CFrame, size: Vector3, amount: number, cat: string, by: string?): number
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Include
	op.FilterDescendantsInstances = CollectionService:GetTagged(TAG)
	local n = 0
	for _, p in workspace:GetPartBoundsInBox(cf, size, op) do
		if D.Damage(p, amount, cat, by, cf.Position) > 0 then
			n += 1
		end
	end
	return n
end

-- authored collapse section: every breakable with DFX_Group == group breaks in DFX_Order (then top-down), spaced by
-- `stagger` seconds after a short readable warning. Each piece changes server state exactly like a normal break.
function D.CollapseGroup(group: string, cat: string?, stagger: number?, origin: Vector3?): number
	local list = {}
	for _, p in CollectionService:GetTagged(TAG) do
		if p:IsA("BasePart") and p:GetAttribute("DFX_Group") == group and not D.Broken(p) and p:IsDescendantOf(workspace) then
			table.insert(list, p)
		end
	end
	table.sort(list, function(a, b)
		local oa, ob = a:GetAttribute("DFX_Order") or 0, b:GetAttribute("DFX_Order") or 0
		if oa ~= ob then
			return oa < ob
		end
		return a.Position.Y > b.Position.Y
	end)
	local st = stagger or 0.12
	if dfxOn() and #list > 0 then
		local parts = {}
		for _, p in list do
			table.insert(parts, p)
		end
		fire("dfx_collapse_warn", { group = group, parts = parts, style = list[1]:GetAttribute("DFX_Style") or "physical", warn = 0.45, lead = st * #list })
	end
	task.spawn(function()
		task.wait(0.45) -- readable warning before the first piece goes
		for _, p in list do
			if p.Parent and not D.Broken(p) then
				breakPart(p, cat or "collapse", "collapse", origin)
			end
			task.wait(st)
		end
	end)
	return #list
end

function D.Reset()
	local n = 0
	for _, p in CollectionService:GetTagged(TAG) do
		if p:IsA("BasePart") then
			local s = snap[p]
			if s then
				for k, v in s.part do
					p[k] = v
				end
				for d, v in s.desc do
					if d.Parent then
						for k, val in v do
							d[k] = val
						end
					end
				end
				local dmgF, brkF = stateFolders(p)
				applyFolder(p, dmgF, false)
				applyFolder(p, brkF, false)
			end
			p:SetAttribute("CC_HpNow", p:GetAttribute("CC_Hp"))
			p:SetAttribute("CC_State", "intact")
			n += 1
		end
	end
	fire("cc_reset", {})
	if dfxOn() then
		fire("dfx_reset", {})
	end
	return n
end

-- test helper: every property that differs from the snapshot (empty list = exact restore)
function D.Verify(): { string }
	local bad = {}
	for p, s in snap do
		if p.Parent then
			for k, v in s.part do
				if p[k] ~= v then
					table.insert(bad, p:GetFullName() .. "." .. k)
				end
			end
			for d, v in s.desc do
				if d.Parent then
					for k, val in v do
						if d[k] ~= val then
							table.insert(bad, d:GetFullName() .. "." .. k)
						end
					end
				end
			end
			for d, a in s.folders do
				if d.Parent and (d.Transparency ~= 1 or d.CanCollide or d.CanQuery) then
					table.insert(bad, d:GetFullName() .. " (state part visible at intact)")
				end
			end
		end
	end
	return bad
end

function D.Stats(): { [string]: number }
	local out = { intact = 0, damaged = 0, broken = 0 }
	for _, p in CollectionService:GetTagged(TAG) do
		local s = p:GetAttribute("CC_State") or "intact"
		out[s] = (out[s] or 0) + 1
	end
	return out
end

return D
