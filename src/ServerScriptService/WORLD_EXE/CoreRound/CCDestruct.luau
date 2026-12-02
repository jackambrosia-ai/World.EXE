--!nonstrict
-- CCDestruct (Three-Class Combat Prototype v1, server): controlled destruction of AUTHORED breakables only.
--   * A breakable is a BasePart with the CollectionService tag "CC_Breakable" and attribute CC_Kind (weak_wall / door /
--     barricade / floor / cover); optional CC_Hp overrides the kind's health (ClassKit.Breakable.Hp).
--   * Damage = amount x ClassKit.Breakable.Resist[kind][category] (bullet / explosive / rpg / rampage / slam /
--     shockwave). Nothing else in the place can be damaged (no arbitrary parts, no terrain).
--   * Deterministic states, published as attributes: CC_State "intact" -> "damaged" (<= 50 % health, darker) ->
--     "broken" (CanCollide / CanQuery / CanTouch off, hidden). Collision and visuals change in the same server step.
--   * Debris is CLIENT-ONLY cosmetic (event "cc_break"; CCKitClient spawns a capped number of local pieces): no server
--     physics, no chains. A broken part never damages anything.
--   * Reset() restores every breakable (Studio dev panel / test hook).
local CollectionService = game:GetService("CollectionService")
local CoreRound = game:GetService("ReplicatedStorage"):WaitForChild("WORLD_EXE"):WaitForChild("CoreRound")
local ClassKit = require(CoreRound:WaitForChild("ClassKit"))
local B = ClassKit.Breakable

local D = {}
local TAG = "CC_Breakable"
local fire = function(_kind: string, _data: any) end
local log = function(_e: any) end

function D.Init(ctx)
	fire = ctx.fire
	log = ctx.log
	for _, p in CollectionService:GetTagged(TAG) do
		D.Prepare(p)
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(D.Prepare)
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
	if p:GetAttribute("CC_T0") == nil then
		p:SetAttribute("CC_T0", p.Transparency)
		p:SetAttribute("CC_C0", p.Color)
		p:SetAttribute("CC_Collide0", p.CanCollide)
	end
	if p:GetAttribute("CC_HpNow") == nil then
		p:SetAttribute("CC_HpNow", max)
		p:SetAttribute("CC_State", "intact")
	end
end

function D.IsBreakable(p: Instance?): boolean
	return p ~= nil and CollectionService:HasTag(p, TAG)
end

function D.Broken(p: Instance?): boolean
	return p ~= nil and p:GetAttribute("CC_State") == "broken"
end

local function breakPart(p: BasePart, cat: string, by: string?)
	p:SetAttribute("CC_State", "broken")
	p:SetAttribute("CC_HpNow", 0)
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	for _, d in p:GetDescendants() do
		if d:IsA("Decal") or d:IsA("SurfaceGui") then
			d:SetAttribute("CC_Hidden", true)
			if d:IsA("Decal") then
				d.Transparency = 1
			else
				d.Enabled = false
			end
		end
	end
	fire("cc_break", { part = p, pos = p.Position, size = p.Size, cf = p.CFrame, color = p:GetAttribute("CC_C0") or p.Color, kind = p:GetAttribute("CC_Kind"), cat = cat })
	log({ kind = "break", part = p.Name, cat = cat, by = by })
end

-- returns the damage applied (after resistance)
function D.Damage(p: Instance?, amount: number, cat: string, by: string?): number
	if not p or not D.IsBreakable(p) or not p:IsA("BasePart") or D.Broken(p) then
		return 0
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
		breakPart(p, cat, by)
	else
		p:SetAttribute("CC_HpNow", hp)
		if hp <= max * 0.5 and p:GetAttribute("CC_State") ~= "damaged" then
			p:SetAttribute("CC_State", "damaged")
			local c0 = p:GetAttribute("CC_C0") or p.Color
			p.Color = c0:Lerp(Color3.new(0.12, 0.1, 0.1), 0.45)
			fire("cc_crack", { part = p, pos = p.Position })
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
				if D.Damage(p, amount * k, cat, by) > 0 then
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
		if D.Damage(p, amount, cat, by) > 0 then
			n += 1
		end
	end
	return n
end

function D.Reset()
	local n = 0
	for _, p in CollectionService:GetTagged(TAG) do
		if p:IsA("BasePart") then
			local t0, c0, col0 = p:GetAttribute("CC_T0"), p:GetAttribute("CC_C0"), p:GetAttribute("CC_Collide0")
			if typeof(t0) == "number" then
				p.Transparency = t0
			end
			if typeof(c0) == "Color3" then
				p.Color = c0
			end
			p.CanCollide = if col0 == nil then true else col0
			p.CanQuery = true
			p.CanTouch = true
			p:SetAttribute("CC_HpNow", p:GetAttribute("CC_Hp"))
			p:SetAttribute("CC_State", "intact")
			for _, d in p:GetDescendants() do
				if d:GetAttribute("CC_Hidden") then
					if d:IsA("Decal") then
						d.Transparency = 0
					elseif d:IsA("SurfaceGui") then
						d.Enabled = true
					end
					d:SetAttribute("CC_Hidden", nil)
				end
			end
			n += 1
		end
	end
	fire("cc_reset", {})
	return n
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
