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
--
-- Interfaces v2 (2026-12-07, docs: dfx-interfaces-S4-v2.md):
--   * GROUPS (PROPOSED GAMEPLAY RULE, owner approval needed): tagged parts that share a DFX_Group (on the part or on an
--     ancestor container) form ONE breakable: one HP pool = ClassKit.Breakable.Hp[kind] (CC_Hp ignored), one CC_Kind,
--     damaged / broken applied to every member in the same server step. Area / Box hits count once per group (nearest
--     member). Container child folders DFX_Damaged / DFX_Broken are the group's authored stage geometry.
--     CC_State / CC_HpNow / CC_Hp are mirrored on the container and every member. Parts without DFX_Group: unchanged.
--   * DFX_Material may be "main+secondary" on a group; each member resolves to one material (own attribute, else its
--     own Material if listed, else the main one).
local CollectionService = game:GetService("CollectionService")
local CoreRound = game:GetService("ReplicatedStorage"):WaitForChild("WORLD_EXE"):WaitForChild("CoreRound")
local ClassKit = require(CoreRound:WaitForChild("ClassKit"))
local DFXProfiles = require(CoreRound:WaitForChild("DFXProfiles"))
local B = ClassKit.Breakable
-- S1 tuning lab: resistance is read through CombatTuning at damage time (identical to ClassKit outside a tune-lab place)
local CombatTuning = require(CoreRound:WaitForChild("CombatTuning"))
local function resist(kind: string, cat: string): number
	local row = CombatTuning.Breakable().Resist[kind]
	return row and row[cat] or 0
end

local D = {}
local TAG = "CC_Breakable"
local fire = function(_kind: string, _data: any) end
local log = function(_e: any) end

-- server-only snapshot of everything Reset must restore, keyed by part
local snap: { [BasePart]: any } = {}
-- groups (v2): id -> { id, box (container or nil), members = { BasePart }, kind, max, hp, state, folders = { [BasePart]: props } }
local groups: { [string]: any } = {}
local groupOfPart: { [BasePart]: any } = {}
local resetGen = 0 -- fix 2: a pending CollapseGroup sequence stops when Reset() runs
-- facility v1 test presets (NOT approved rules): groups = true -> one HP pool per DFX_Group (proposed rule);
-- groups = false -> every tagged part keeps its own HP (original per-part baseline). hpScale multiplies max HP.
local cfg = { groups = true, hpScale = 1 }

local function dfxOn(): boolean
	-- facility v1: presentation preset "legacy" = the original placeholder events (cc_break / cc_crack) for A/B
	return workspace:GetAttribute("WORLD_EXE_DFX") == true and workspace:GetAttribute("FAC_PresentationPreset") ~= "legacy"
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
local function applyFolderT(folders: { [BasePart]: any }?, f: Instance?, on: boolean)
	if not f or not folders then
		return
	end
	for _, d in f:GetDescendants() do
		if d:IsA("BasePart") then
			local a = folders[d]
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

local function applyFolder(p: BasePart, f: Instance?, on: boolean)
	local s = snap[p]
	applyFolderT(s and s.folders, f, on)
end

---------------------------------------------------------------------------------------------------- groups (v2)
-- the group id of a part: the nearest ancestor container with DFX_Group (container returned), else its own attribute
local function groupKey(p: Instance): (string?, Instance?)
	local own = p:GetAttribute("DFX_Group")
	local a = p.Parent
	while a and a ~= workspace and a ~= game do
		local g = a:GetAttribute("DFX_Group")
		if typeof(g) == "string" and g ~= "" and (own == nil or own == g) then
			return g, a
		end
		a = a.Parent
	end
	if typeof(own) == "string" and own ~= "" then
		return own, nil
	end
	return nil, nil
end

local function boxFolders(box: Instance?)
	if not box then
		return nil, nil
	end
	return box:FindFirstChild("DFX_Damaged"), box:FindFirstChild("DFX_Broken")
end

-- damaged-stage part -> its group (fix 1: a direct hit on damaged-stage geometry damages the group)
local stageOf: { [BasePart]: any } = {}

local function snapBoxFolders(G)
	if G.folders then
		for d in G.folders do
			stageOf[d] = nil
		end
	end
	G.folders = {}
	G.dmgParts = {}
	local dF, bF = boxFolders(G.box)
	for _, f in { dF or false, bF or false } do
		if f then
			for _, d in f:GetDescendants() do
				if d:IsA("BasePart") then
					G.folders[d] = snapPart(d)
					if f == dF then
						stageOf[d] = G
						table.insert(G.dmgParts, d)
					end
				end
			end
		end
	end
	applyFolderT(G.folders, dF, false)
	applyFolderT(G.folders, bF, false)
end

local function newGroup(gid: string, box: Instance?, kind: any, where: string)
	if typeof(kind) ~= "string" or not B.Resist[kind] then
		-- fix 4: never fall back silently
		local msg = string.format("[CCDestruct] group %s: CC_Kind %s missing or unknown on %s; using weak_wall (%d HP)", gid, tostring(kind), where, B.Hp.weak_wall)
		warn(msg)
		log({ kind = "dfx_warn", msg = msg, group = gid })
		kind = "weak_wall"
	end
	local mode = box and box:GetAttribute("DFX_DamagedMode")
	local G = { id = gid, box = box, members = {}, parts = {}, gen = 0, kind = kind, max = B.Hp[kind] * cfg.hpScale, state = "intact", overlay = mode == "overlay" }
	G.hp = G.max
	groups[gid] = G
	snapBoxFolders(G)
	return G
end

-- state attributes on the container, every member and every damaged-stage part (only for groups with tagged members:
-- an untagged group must not look breakable to S1's client checks)
local function mirror(G)
	if #G.members == 0 then
		return
	end
	local list = table.clone(G.members)
	if G.box then
		table.insert(list, G.box)
	end
	for _, d in G.dmgParts do
		table.insert(list, d)
		d:SetAttribute("CC_Kind", G.kind)
	end
	for _, x in list do
		x:SetAttribute("CC_State", G.state)
		x:SetAttribute("CC_HpNow", G.hp)
		x:SetAttribute("CC_Hp", G.max)
	end
end

-- hide a member without changing its state attributes (replacement damaged stage; broken)
local function hideMember(p: BasePart)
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
	end
end

-- one presentation material per member ("stone+wood" groups: own attribute > own Material if listed > main)
local function resolveMaterial(p: BasePart, gm: any): string
	local own = p:GetAttribute("DFX_Material")
	if typeof(own) == "string" and DFXProfiles.Materials[own] then
		return own
	end
	local fromEnum = DFXProfiles.FromEnum(p.Material)
	if typeof(gm) == "string" and gm ~= "" then
		local list = string.split(gm, "+")
		if table.find(list, fromEnum) then
			return fromEnum
		end
		if DFXProfiles.Materials[list[1]] then
			return list[1]
		end
	end
	return fromEnum
end

function D.Init(ctx)
	fire = ctx.fire
	log = ctx.log
	-- (v2) every group container is registered FIRST, tagged members or not: its stage folders are snapshotted at their
	-- authored values and hidden. Untagged (not yet approved) groups therefore never show overlapping stages, and the
	-- snapshot is taken while every stage is still in Workspace (before any map-side state switch could move it).
	for _, d in workspace:GetDescendants() do
		if not d:IsA("BasePart") then
			local gid = d:GetAttribute("DFX_Group")
			if typeof(gid) == "string" and gid ~= "" and not groups[gid] then
				newGroup(gid, d, d:GetAttribute("CC_Kind"), d:GetFullName())
			end
		end
	end
	for _, p in CollectionService:GetTagged(TAG) do
		D.Prepare(p)
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(D.Prepare)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(p)
		snap[p] = nil
		local G = groupOfPart[p]
		if G then
			groupOfPart[p] = nil
			local i = table.find(G.members, p)
			if i then
				table.remove(G.members, i)
			end
		end
	end)
end

function D.Prepare(p: Instance)
	if not p:IsA("BasePart") then
		return
	end
	-- facility v1: remember the authored CC_Hp override once (group mode overwrites CC_Hp with the pool size)
	if p:GetAttribute("CC_HpBase") == nil then
		local a = p:GetAttribute("CC_Hp")
		p:SetAttribute("CC_HpBase", (typeof(a) == "number" and a > 0) and a or 0)
	end
	local gid, box = groupKey(p)
	if gid then
		local G = groups[gid]
		if not G then
			G = newGroup(gid, box, (box and box:GetAttribute("CC_Kind")) or p:GetAttribute("CC_Kind"), (box or p):GetFullName())
		end
		if not table.find(G.parts, p) then
			table.insert(G.parts, p)
		end
		local mk = p:GetAttribute("CC_Kind")
		if mk ~= nil and mk ~= G.kind then
			log({ kind = "dfx_warn", msg = "member CC_Kind differs from its group; group kind used", part = p:GetFullName(), group = gid })
		end
		p:SetAttribute("CC_Kind", G.kind)
		p:SetAttribute("DFX_Group", gid)
		p:SetAttribute("DFX_Material", resolveMaterial(p, box and box:GetAttribute("DFX_Material")))
		if box and p:GetAttribute("DFX_Style") == nil and box:GetAttribute("DFX_Style") ~= nil then
			p:SetAttribute("DFX_Style", box:GetAttribute("DFX_Style"))
		end
		if cfg.groups then
			if not groupOfPart[p] then
				groupOfPart[p] = G
				table.insert(G.members, p)
			end
			if not snap[p] then
				takeSnapshot(p)
				local dmgF, brkF = stateFolders(p)
				applyFolder(p, dmgF, false)
				applyFolder(p, brkF, false)
			end
			mirror(G)
			return
		end
		-- per-part baseline: the member falls through and gets its own HP (container stages stay hidden)
	end
	local kind = p:GetAttribute("CC_Kind")
	if typeof(kind) ~= "string" or not B.Resist[kind] then
		kind = "weak_wall"
		p:SetAttribute("CC_Kind", kind)
	end
	local base = p:GetAttribute("CC_HpBase")
	local max = ((typeof(base) == "number" and base > 0) and base or B.Hp[kind]) * cfg.hpScale
	if p:GetAttribute("CC_Hp") ~= max then
		p:SetAttribute("CC_Hp", max)
	end
	local m = p:GetAttribute("DFX_Material")
	if typeof(m) ~= "string" or not DFXProfiles.Materials[m] then
		p:SetAttribute("DFX_Material", resolveMaterial(p, m))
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
-- (v2) also accepts a group container: every member and the group's stage folders are re-snapshotted
function D.Resnapshot(p: Instance)
	if not p:IsA("BasePart") then
		local gid = p:GetAttribute("DFX_Group")
		local G = gid and groups[gid]
		if G then
			for _, m in table.clone(G.members) do
				snap[m] = nil
				D.Prepare(m)
			end
			snapBoxFolders(G)
		end
		return
	end
	snap[p] = nil
	if groupOfPart[p] then
		D.Prepare(p)
		return
	end
	p:SetAttribute("CC_HpNow", nil)
	D.Prepare(p)
end

function D.GroupOf(p: Instance?): string?
	local G = p and groupOfPart[p]
	return G and G.id
end

-- damaged-stage parts of a group with tagged members count as breakable (they resolve to the group)
local function stageGroup(p: Instance?)
	local G = p and stageOf[p :: any]
	if G and #G.members > 0 then
		return G
	end
	return nil
end

function D.IsBreakable(p: Instance?): boolean
	return p ~= nil and (CollectionService:HasTag(p, TAG) or stageGroup(p) ~= nil)
end

function D.Broken(p: Instance?): boolean
	return p ~= nil and p:GetAttribute("CC_State") == "broken"
end

local function payload(p: BasePart, state: string, cat: string?, origin: Vector3?, quiet: boolean?)
	local s = snap[p]
	return {
		quiet = quiet, -- (v2) later members of one group break: present, but do not repeat the break sound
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
		group = groupOfPart[p] and groupOfPart[p].id, -- nil in the per-part preset (each part presents alone)
	}
end

local function breakPart(p: BasePart, cat: string, by: string?, origin: Vector3?, quiet: boolean?)
	p:SetAttribute("CC_State", "broken")
	p:SetAttribute("CC_HpNow", 0)
	hideMember(p)
	local s = snap[p]
	if s then
		local dmgF, brkF = stateFolders(p)
		applyFolder(p, dmgF, false)
		applyFolder(p, brkF, true)
	end
	if dfxOn() then
		fire("dfx_state", payload(p, "broken", cat, origin, quiet))
	else
		-- fix 5: legacy payload carries the group and quiet flag so S1's placeholder plays once per group
		fire("cc_break", { part = p, pos = p.Position, size = p.Size, cf = p.CFrame, color = s and s.part.Color or p.Color, kind = p:GetAttribute("CC_Kind"), cat = cat, group = groupOfPart[p] and groupOfPart[p].id, quiet = quiet })
	end
	log({ kind = "break", part = p.Name, cat = cat, by = by })
end

-- replaced = true: the group's DFX_Damaged stage REPLACES this member (member hidden; client plays the crack burst only)
local function crackPart(p: BasePart, cat: string, origin: Vector3?, quiet: boolean?, replaced: boolean?)
	p:SetAttribute("CC_State", "damaged")
	applyFolder(p, p:FindFirstChild("DFX_Damaged"), true)
	if replaced then
		hideMember(p)
	end
	if dfxOn() then
		local e = payload(p, "damaged", cat, origin, quiet)
		e.replaced = replaced
		fire("dfx_state", e)
	else
		if not replaced then
			local c0 = snap[p] and snap[p].part.Color or p.Color
			p.Color = c0:Lerp(Color3.new(0.12, 0.1, 0.1), 0.45)
		end
		local G = groupOfPart[p]
		fire("cc_crack", { part = p, pos = p.Position, group = G and G.id, quiet = quiet })
	end
end

local function breakGroup(G, cat: string, by: string?, origin: Vector3?)
	G.state = "broken"
	G.hp = 0
	local dF, bF = boxFolders(G.box)
	applyFolderT(G.folders, dF, false)
	applyFolderT(G.folders, bF, true)
	for i, m in G.members do
		if m.Parent and m:GetAttribute("CC_State") ~= "broken" then
			breakPart(m, cat, by, origin, i > 1)
		end
	end
	mirror(G)
	log({ kind = "break_group", group = G.id, members = #G.members, cat = cat, by = by })
end

-- (v2) one HP pool per group; resistance and HP are the kind's existing ClassKit numbers
local function damageGroup(G, amount: number, cat: string, by: string?, origin: Vector3?): number
	if G.state == "broken" then
		return 0
	end
	local res = resist(G.kind, cat)
	local dmg = amount * res
	if dmg <= 0 then
		return 0
	end
	G.hp -= dmg
	if G.hp <= 0 then
		breakGroup(G, cat, by, origin)
	else
		if G.hp <= G.max * 0.5 and G.state ~= "damaged" then
			G.state = "damaged"
			local dF = boxFolders(G.box)
			applyFolderT(G.folders, dF, true)
			-- default: a DFX_Damaged stage REPLACES the intact members; DFX_DamagedMode = "overlay" keeps them visible
			local replaced = #G.dmgParts > 0 and not G.overlay
			for i, m in G.members do
				if m.Parent then
					crackPart(m, cat, origin, i > 1, replaced)
				end
			end
		end
		mirror(G)
	end
	return dmg
end

-- returns the damage applied (after resistance)
function D.Damage(p: Instance?, amount: number, cat: string, by: string?, origin: Vector3?): number
	local SG = stageGroup(p)
	if SG then
		return damageGroup(SG, amount, cat, by, origin) -- fix 1: hit on damaged-stage geometry
	end
	if not p or not D.IsBreakable(p) or not p:IsA("BasePart") or D.Broken(p) then
		return 0
	end
	if not snap[p] then
		D.Prepare(p)
	end
	local G = groupOfPart[p]
	if G then
		return damageGroup(G, amount, cat, by, origin)
	end
	local kind = p:GetAttribute("CC_Kind")
	local res = resist(kind, cat)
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
			crackPart(p, cat, origin)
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
	local nearest = {} -- (v2) one hit per group, falloff from its nearest member
	for _, p in CollectionService:GetTagged(TAG) do
		if p:IsA("BasePart") and not D.Broken(p) and p:IsDescendantOf(workspace) then
			if not snap[p] then
				D.Prepare(p) -- registers its group before the once-per-group pass
			end
			local d = (closest(p, pos) - pos).Magnitude
			if d <= radius then
				local G = groupOfPart[p]
				if G then
					local cur = nearest[G]
					if not cur or d < cur.d then
						nearest[G] = { p = p, d = d }
					end
				else
					local k = 1 - 0.7 * (d / radius)
					if D.Damage(p, amount * k, cat, by, pos) > 0 then
						n += 1
					end
				end
			end
		end
	end
	for _, c in nearest do
		local k = 1 - 0.7 * (c.d / radius)
		if D.Damage(c.p, amount * k, cat, by, pos) > 0 then
			n += 1
		end
	end
	return n
end

-- box damage (Rampage charge front, Shockwave cone approximation): every breakable touching the oriented box
function D.Box(cf: CFrame, size: Vector3, amount: number, cat: string, by: string?): number
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Include
	local filter = CollectionService:GetTagged(TAG)
	for _, G in groups do
		if #G.members > 0 and G.state == "damaged" then
			for _, d in G.dmgParts do
				table.insert(filter, d) -- a replacement damaged stage is what the box can touch now
			end
		end
	end
	op.FilterDescendantsInstances = filter
	local n = 0
	local seen = {} -- (v2) one hit per group
	for _, p in workspace:GetPartBoundsInBox(cf, size, op) do
		if not snap[p] and not stageOf[p] and p:IsA("BasePart") then
			D.Prepare(p)
		end
		local G = groupOfPart[p] or stageOf[p]
		if G then
			if seen[G] then
				continue
			end
			seen[G] = true
		end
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
	local G = groups[group]
	-- facility v1: G.parts = every tagged part of the group in both durability presets (members is empty per-part)
	for _, p in (G and G.parts or {}) do
		if not D.Broken(p) and p:IsDescendantOf(workspace) and p:GetAttribute("CC_State") ~= "collapsing" then
			table.insert(list, p)
		end
	end
	if G and #list > 0 then
		-- the group is spent from now on (no further damage); its members disappear in sequence
		if #G.members > 0 then
			G.state = "broken"
			G.hp = 0
			mirror(G)
		end
		for _, p in list do
			p:SetAttribute("CC_State", "collapsing")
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
	local gen = resetGen
	local ggen = G and G.gen or 0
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
			if gen ~= resetGen or (G and G.gen ~= ggen) then
				return -- full reset or area reset during the sequence
			end
			if p.Parent and p:GetAttribute("CC_State") == "collapsing" then
				breakPart(p, cat or "collapse", "collapse", origin)
			end
			task.wait(st)
		end
		if G and G.state == "broken" and #G.members > 0 and gen == resetGen and G.gen == ggen then
			local dF, bF = boxFolders(G.box)
			applyFolderT(G.folders, dF, false)
			applyFolderT(G.folders, bF, true)
		end
	end)
	return #list
end

local function resetPart(p: BasePart)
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
end

local function resetGroup(G)
	G.gen += 1
	G.state = "intact"
	G.hp = G.max
	local dF, bF = boxFolders(G.box)
	applyFolderT(G.folders, dF, false)
	applyFolderT(G.folders, bF, false)
	mirror(G)
end

function D.Reset()
	resetGen += 1
	local n = 0
	for _, p in CollectionService:GetTagged(TAG) do
		if p:IsA("BasePart") then
			resetPart(p)
			n += 1
		end
	end
	for _, G in groups do
		resetGroup(G)
	end
	fire("cc_reset", {})
	if dfxOn() then
		fire("dfx_reset", {})
	end
	return n
end

-- facility v1: exact reset of one area (every tagged part under root, every group with a container or part under root).
-- Collapse sequences of those groups stop; other areas keep their state.
function D.ResetIn(root: Instance): number
	local n = 0
	for _, p in CollectionService:GetTagged(TAG) do
		if p:IsA("BasePart") and p:IsDescendantOf(root) then
			resetPart(p)
			n += 1
		end
	end
	for _, G in groups do
		local inside = G.box ~= nil and (G.box == root or G.box:IsDescendantOf(root))
		if not inside then
			for _, p in G.parts do
				if p:IsDescendantOf(root) then
					inside = true
					break
				end
			end
		end
		if inside then
			resetGroup(G)
		end
	end
	fire("cc_reset", { root = root })
	if dfxOn() then
		fire("dfx_reset", { root = root })
	end
	return n
end

-- facility v1: switch durability preset (test-only). Restores everything exactly, then re-registers every tagged part
-- under the new mode / scale. c = { groups: boolean?, hpScale: number? }
function D.Configure(c: { groups: boolean?, hpScale: number? })
	D.Reset()
	if c.groups ~= nil then
		cfg.groups = c.groups
	end
	if typeof(c.hpScale) == "number" and c.hpScale > 0 then
		cfg.hpScale = c.hpScale
	end
	table.clear(groupOfPart)
	for _, G in groups do
		G.members = {}
		G.parts = {}
		G.max = B.Hp[G.kind] * cfg.hpScale
		G.hp = G.max
		G.state = "intact"
	end
	for _, p in CollectionService:GetTagged(TAG) do
		if p:IsA("BasePart") then
			p:SetAttribute("CC_HpNow", nil)
			D.Prepare(p)
			if p:GetAttribute("CC_HpNow") == nil or groupOfPart[p] then
				p:SetAttribute("CC_State", "intact")
			end
		end
	end
	for _, G in groups do
		if #G.members == 0 then
			-- per-part preset: clear stale pool attributes from the container and its damaged-stage parts
			local list = table.clone(G.dmgParts)
			if G.box then
				table.insert(list, G.box)
			end
			for _, x in list do
				x:SetAttribute("CC_State", nil)
				x:SetAttribute("CC_HpNow", nil)
				x:SetAttribute("CC_Hp", nil)
			end
		end
		mirror(G)
	end
	log({ kind = "dfx_config", groups = cfg.groups, hpScale = cfg.hpScale })
	return D.Config()
end

function D.Config(): { groups: boolean, hpScale: number }
	return { groups = cfg.groups, hpScale = cfg.hpScale }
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
	for _, G in groups do
		if G.state == "intact" then
			for d in G.folders do
				if d.Parent and (d.Transparency ~= 1 or d.CanCollide or d.CanQuery) then
					table.insert(bad, d:GetFullName() .. " (group stage part visible at intact)")
				end
			end
		end
	end
	return bad
end

function D.Groups(): { [string]: any }
	local out = {}
	for id, G in groups do
		local n = 0
		for _ in G.folders do
			n += 1
		end
		out[id] = { kind = G.kind, hp = G.hp, max = G.max, state = G.state, members = #G.members, parts = #G.parts, stageParts = n, pooled = #G.members > 0 }
	end
	return out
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
