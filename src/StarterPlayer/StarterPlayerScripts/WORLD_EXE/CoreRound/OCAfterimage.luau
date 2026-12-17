--!strict
-- OCAfterimage (Killstreak & Overclock v1, client): the Overclock look = the ORIGINAL Super Dash afterimages
-- (owner addendum 2026-12-16: "the same visual after effect from the original super dash").
-- Reference implementation: the wrist-hacking prototype's super-speed chain (MovementController, Rev 15e / 15f,
-- commits bbd4bee + d4dc165): FULL-DETAIL copies of the character in its current pose (clothes, hair, accessories,
-- held items), tinted by a Highlight, held nearly solid and then faded fast, colours cycling cyan -> green -> violet.
-- Kept from the original, unchanged: pool of 16 copies per character, 0.65 s life, the cubic part fade
-- (0.04 + 0.96 f^3), the tint fade (fill 0.25 -> 1, outline 0.35 -> 1), the three colours, 0.042 s shortest gap.
-- New for Overclock (it is a state, not a 1 s burst):
--   * drawn for every Overclocked player (Player attribute OC_Active), on every client, presentation only;
--   * one copy per OcAfterimage.Spacing studs travelled, so the rate follows the speed, never faster than the
--     original's 0.042 s; nothing below MinSpeed (standing still = no copies);
--   * the local player's own copies are skipped in first person (they would sit in front of the camera);
--   * a global cap on live copies (each uses one Highlight; Roblox draws a limited number of them);
--   * the pool is rebuilt when the character's parts change (weapon swap, cosmetics), at most every 2 s;
--   * emission stops at once on death or loss of Overclock; Reduced Effects = no copies (as in the original).
-- Copies are anchored, CanQuery / CanTouch = false, in collision group OC_Afterimage (touches nothing; registered by
-- CCOverclock on the server), in the client-only effects folder.
local Players = game:GetService("Players")

local CoreRound = game:GetService("ReplicatedStorage"):WaitForChild("WORLD_EXE"):WaitForChild("CoreRound")
local ClassKit = require(CoreRound:WaitForChild("ClassKit"))

local A = {}

local CYAN = Color3.fromRGB(110, 225, 255)
local VIOLET = Color3.fromRGB(150, 110, 255)
local NEON_GREEN = Color3.fromRGB(110, 255, 150)
local STOPS = { CYAN, NEON_GREEN, VIOLET }

type ClonePair = { c: BasePart, live: BasePart, base: number }
type Clone = { model: Model, pairs: { ClonePair }, decals: { { d: Decal, base: number } }, hl: Highlight, born: number }
type Chain = { clones: { Clone }, nextI: number, sig: number, built: number, conn: RBXScriptConnection? }
type Track = { pos: Vector3, dist: number, last: number }

local folder: () -> Instance
local reduced: () -> boolean
local chains: { [Model]: Chain } = {}
local tracks: { [Model]: Track } = {}
local activeClones: { Clone } = {}
local stats = { spawned = 0, built = 0 }

local function tune(): any
	return ClassKit.OcAfterimage
end

local function stripForClone(d: Instance): boolean
	return d:IsA("LuaSourceContainer") or d:IsA("Sound") or d:IsA("Trail") or d:IsA("ParticleEmitter") or d:IsA("Beam")
		or d:IsA("Highlight") or d:IsA("ForceField") or d:IsA("BillboardGui") or d:IsA("Constraint") or d:IsA("JointInstance")
		or d:IsA("WeldConstraint") or d:IsA("NoCollisionConstraint") or d:IsA("AnimationController") or d:IsA("Animator")
		or d:IsA("Light") or d:IsA("Fire") or d:IsA("Smoke") or d:IsA("Sparkles")
end

local function signature(live: Model): number
	local n = 0
	for _, x in live:GetDescendants() do
		if x:IsA("BasePart") then
			n += 1
		end
	end
	return n
end

local function dropChain(live: Model)
	local chain = chains[live]
	if not chain then
		return
	end
	chains[live] = nil
	if chain.conn then
		chain.conn:Disconnect()
	end
	for _, cl in chain.clones do
		local i = table.find(activeClones, cl)
		if i then
			table.remove(activeClones, i)
		end
		cl.model:Destroy()
	end
end

local function buildChain(live: Model): Chain?
	local was = live.Archivable
	live.Archivable = true
	local ok, made = pcall(function()
		return live:Clone()
	end)
	live.Archivable = was
	if not ok or not made then
		return nil
	end
	local template = made :: Model
	for _, x in template:GetDescendants() do
		if stripForClone(x) then
			x:Destroy()
		end
	end
	for name in template:GetAttributes() do
		template:SetAttribute(name, nil)
	end
	local hum = template:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		hum.EvaluateStateMachine = false
		hum.RequiresNeck = false
		hum.BreakJointsOnDeath = false
	end
	for _, p in template:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.CastShadow = false
			p.Massless = true
			p.Transparency = 1
			p.LocalTransparencyModifier = 0
			-- the copy's Humanoid (kept so Shirt / Pants draw) forces torso parts collidable; this group touches nothing
			pcall(function()
				p.CollisionGroup = "OC_Afterimage"
			end)
		elseif p:IsA("Decal") then
			p.Transparency = 1
		end
	end
	template.Name = "SuperAfterimage"
	local chain: Chain = { clones = {}, nextI = 1, sig = signature(live), built = os.clock(), conn = nil }
	local pool = math.clamp(math.floor(tune().Pool + 0.5), 1, 24)
	for i = 1, pool do
		local m = if i == 1 then template else template:Clone()
		local pairsList: { ClonePair } = {}
		local decals = {}
		for _, lp in live:GetDescendants() do
			if lp:IsA("BasePart") and lp.Name ~= "HumanoidRootPart" then
				local names = {}
				local cur: Instance? = lp
				while cur and cur ~= live do
					table.insert(names, 1, cur.Name)
					cur = cur.Parent
				end
				local cp: Instance? = m
				for _, n in names do
					cp = if cp then cp:FindFirstChild(n) else nil
				end
				if cp and cp:IsA("BasePart") then
					table.insert(pairsList, { c = cp, live = lp, base = lp.Transparency })
					for _, dc in cp:GetChildren() do
						if dc:IsA("Decal") then
							local liveDecal = lp:FindFirstChild(dc.Name)
							table.insert(decals, { d = dc, base = if liveDecal and liveDecal:IsA("Decal") then liveDecal.Transparency else 0 })
						end
					end
				end
			end
		end
		local hl = Instance.new("Highlight")
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
		hl.FillTransparency = 1
		hl.OutlineTransparency = 1
		hl.Enabled = false
		hl.Adornee = m
		hl.Parent = m
		m.Parent = folder()
		table.insert(chain.clones, { model = m, pairs = pairsList, decals = decals, hl = hl, born = -1 })
	end
	chains[live] = chain
	chain.conn = live.AncestryChanged:Connect(function(_, parent)
		if not parent then
			dropChain(live)
			tracks[live] = nil
		end
	end)
	stats.built += 1
	return chain
end

local function spawnAfterimage(live: Model, tint: Color3)
	local chain = chains[live]
	if chain and os.clock() - chain.built > 2 and chain.sig ~= signature(live) then
		dropChain(live) -- the character changed (weapon swap, cosmetics): copies must match what it wears now
		chain = nil
	end
	chain = chain or buildChain(live)
	if not chain then
		return
	end
	local cl = chain.clones[chain.nextI]
	chain.nextI = chain.nextI % #chain.clones + 1
	for _, pr in cl.pairs do
		if pr.live.Parent then
			pr.c.CFrame = pr.live.CFrame
			pr.base = pr.live.Transparency
		end
	end
	cl.born = os.clock()
	cl.hl.FillColor = tint
	cl.hl.OutlineColor = tint
	cl.hl.Enabled = true
	if not table.find(activeClones, cl) then
		table.insert(activeClones, cl)
	end
	stats.spawned += 1
end

-- holds briefly, then fades (cubic), tint fades with it: the original's curve
local function updateAfterimages(t: number)
	local life = math.max(0.1, tune().Life)
	for i = #activeClones, 1, -1 do
		local cl = activeClones[i]
		local f = (t - cl.born) / life
		if f >= 1 or not cl.model.Parent then
			for _, pr in cl.pairs do
				pr.c.Transparency = 1
			end
			for _, dc in cl.decals do
				dc.d.Transparency = 1
			end
			cl.hl.Enabled = false
			table.remove(activeClones, i)
		else
			local a = 0.04 + 0.96 * f * f * f
			for _, pr in cl.pairs do
				pr.c.Transparency = pr.base + (1 - pr.base) * a
			end
			for _, dc in cl.decals do
				dc.d.Transparency = dc.base + (1 - dc.base) * a
			end
			cl.hl.FillTransparency = 0.25 + 0.75 * f
			cl.hl.OutlineTransparency = 0.35 + 0.65 * f
		end
	end
end

-- the original cycled cyan -> green -> violet 1.5 times over its ~1 s burst; Overclock keeps that pace in time
local function tintAt(t: number): Color3
	local o = workspace:GetAttribute("WORLD_EXE_SuperTint")
	if typeof(o) == "Color3" then
		return o
	end
	local x = ((t * 1.5) % 1) * #STOPS
	local i = math.floor(x)
	return STOPS[i + 1]:Lerp(STOPS[(i + 1) % #STOPS + 1], x - i)
end

local function firstPerson(c: Model): boolean
	local cam = workspace.CurrentCamera
	local head = c:FindFirstChild("Head")
	return cam ~= nil and head ~= nil and head:IsA("BasePart") and (cam.CFrame.Position - head.Position).Magnitude < 2
end

function A.Step(dt: number)
	local t = os.clock()
	updateAfterimages(t)
	local T = tune()
	local off = reduced()
	local seen: { [Model]: boolean } = {}
	for _, p in Players:GetPlayers() do
		local c = p.Character
		local hum = c and c:FindFirstChildOfClass("Humanoid")
		local root = c and c:FindFirstChild("HumanoidRootPart")
		if c and hum and root and root:IsA("BasePart") and hum.Health > 0 and p:GetAttribute("OC_Active") == true and not off then
			seen[c] = true
			local tr = tracks[c]
			local pos = root.Position
			if not tr then
				tracks[c] = { pos = pos, dist = 0, last = 0 }
			else
				local step = (pos - tr.pos).Magnitude
				tr.pos = pos
				local speed = step / math.max(dt, 1 / 240)
				if speed < T.MinSpeed or step > 30 then
					tr.dist = 0 -- standing still (or a teleport): nothing
				else
					tr.dist += step
					if tr.dist >= T.Spacing and t - tr.last >= T.MinInterval then
						tr.dist = 0
						tr.last = t
						if #activeClones < T.MaxActive and not (p == Players.LocalPlayer and firstPerson(c)) then
							spawnAfterimage(c, tintAt(t))
						end
					end
				end
			end
		end
	end
	for c in tracks do
		if not seen[c] then
			tracks[c] = nil -- death or loss of Overclock: emission stops at once; live copies finish their fade
		end
	end
end

function A.Stats()
	local chainsN = 0
	for _ in chains do
		chainsN += 1
	end
	return { active = #activeClones, spawned = stats.spawned, built = stats.built, chains = chainsN }
end

function A.Start(deps: { folder: () -> Instance, reduced: () -> boolean })
	folder = deps.folder
	reduced = deps.reduced
end

return A
