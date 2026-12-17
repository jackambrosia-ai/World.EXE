--!nonstrict
-- CCKit (Three-Class Combat Prototype v1, server): specializations (Shockwave, Rampage; the Grappling Hook stays in
-- MoveFoundation, unchanged) and the six gadgets. Every placed object / projectile is a server object in
-- Workspace.CC_Gadgets with an owner, health, arming time and lifetime; it is removed on the owner's death, respawn,
-- class change and disconnect. Tuning: ClassKit.
local Players = game:GetService("Players")
local CoreRound = game:GetService("ReplicatedStorage"):WaitForChild("WORLD_EXE"):WaitForChild("CoreRound")
local ClassKit = require(CoreRound:WaitForChild("ClassKit"))
local CCHit = require(CoreRound:WaitForChild("CCHit"))
local CCDestruct = require(script.Parent:WaitForChild("CCDestruct"))

local K = {}
local CC, ctx
local folder: Folder
local objs = {} -- every live gadget object
local nextId = 0

local function now(): number
	return workspace:GetServerTimeNow()
end

function K.Folder(): Folder
	return folder
end

local function teamColor(a): Color3
	local t = a and CC.Team(a) or ""
	return if t == "Cyan" then Color3.fromRGB(40, 220, 255) elseif t == "Orange" then Color3.fromRGB(255, 140, 40) else Color3.fromRGB(235, 235, 235)
end

---------------------------------------------------------------------------------------------------------- per-actor state
function K.ResetActor(a)
	local kit = CC.Kit(a)
	a.k = {
		specReady = 0,
		specN = 0,
		rp = nil, -- active Rampage
		sw = nil, -- pending Shockwave
		g = {},
	}
	if kit then
		for slot, id in kit.gadgets do
			local cfg = K.Cfg(id)
			a.k.g[slot] = { id = id, stock = cfg and cfg.Stock or 1, regenAt = 0, readyAt = 0, padUse = 0 }
		end
	end
	K.Publish(a)
end

function K.Cfg(id: string)
	return ({
		stun_gun = ClassKit.StunGun,
		remote_det = ClassKit.RemoteDet,
		jump_pad = ClassKit.JumpPad,
		tracking_grenade = ClassKit.Tracking,
		explosive_mine = ClassKit.Mine,
		rpg = ClassKit.Rpg,
	})[id]
end

local function placedOf(a, kind: string): { any }
	local out = {}
	for _, o in objs do
		if o.owner == a.model and o.kind == kind and not o.dead then
			table.insert(out, o)
		end
	end
	return out
end

function K.Publish(a)
	local p = a.player
	if not p then
		return
	end
	if a.k.swCharges ~= nil or (CC.Kit(a) and CC.Kit(a).spec == "shockwave" and ClassKit.Shockwave.Projectile >= 0.5) then
		K.SwRefill(a)
		p:SetAttribute("CC_SpecCharges", a.k.swCharges)
		p:SetAttribute("CC_SpecNextAt", a.k.swNextAt)
	else
		p:SetAttribute("CC_SpecCharges", nil)
		p:SetAttribute("CC_SpecNextAt", nil)
	end
	p:SetAttribute("CC_SpecReadyAt", a.k.specReady)
	p:SetAttribute("CC_SpecState", if a.k.rp then a.k.rp.mode elseif a.k.sw then "windup" else "")
	for slot = 1, 2 do
		local g = a.k.g[slot]
		p:SetAttribute("CC_G" .. slot .. "Id", g and g.id or "")
		p:SetAttribute("CC_G" .. slot .. "Ready", g and g.readyAt or 0)
		p:SetAttribute("CC_G" .. slot .. "Stock", g and g.stock or 0)
		p:SetAttribute("CC_G" .. slot .. "Regen", g and g.regenAt or 0)
		p:SetAttribute("CC_G" .. slot .. "Placed", g and #placedOf(a, g.id) or 0)
	end
end

---------------------------------------------------------------------------------------------------------- objects
local function newPart(name: string, size: Vector3, cf: CFrame, color: Color3, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CastShadow = false
	if shape then
		p.Shape = shape
	end
	return p
end

local function addObj(o)
	nextId += 1
	o.id = nextId
	o.t0 = now()
	o.dead = false
	if o.part then
		o.part:SetAttribute("CC_Id", o.id)
		o.part:SetAttribute("CC_Kind", o.kind)
		o.part:SetAttribute("CC_ArmAt", o.armAt or 0)
		o.part:SetAttribute("CC_OwnerTeam", CC.Team(CC.Get(o.owner) or { model = o.owner }))
		o.part.Parent = folder
	end
	objs[o.id] = o
	return o
end

local function removeObj(o, why: string)
	if o.dead then
		return
	end
	o.dead = true
	objs[o.id] = nil
	if o.part then
		ctx.fireAll("cc_fx", { kind = "gadget_gone", pos = o.part.Position, what = o.kind, why = why })
		o.part:Destroy()
	end
	ctx.log({ kind = "gadget_removed", what = o.kind, id = o.id, why = why })
	local a = CC.Get(o.owner)
	if a then
		K.Publish(a)
	end
end

-- v1.2a: cancel a pending server-owned airborne-slam re-check (the client gets a refusal for that slam request)
local SLAM_STATS = { scheduled = 0, cancelled = 0, ran = 0 }
local function cancelSlamRetry(a, why: string)
	local r = a.k and a.k.slamRetry
	if r then
		a.k.slamRetry = nil
		SLAM_STATS.cancelled += 1
		if a.player then
			CC.Refuse(a.player, "cc_spec", r.n, "slam_cancelled_" .. tostring(why))
		end
		ctx.log({ kind = "slam_retry_cancelled", player = a.name, why = why, tries = r.tries })
	end
end

function K.Cleanup(a, why: string)
	for _, o in objs do
		if o.owner == a.model then
			removeObj(o, why)
		end
	end
	if a.k then
		cancelSlamRetry(a, why)
		if a.k.rp then
			a.k.rp = nil
			if a.player then
				ctx.fireTo(a.player, "cc_end", { what = "rampage", why = why })
			end
		end
		a.k.sw = nil
	end
end

function K.ForgetOwner(p: Player)
	for _, o in objs do
		if o.ownerPlayer == p then
			removeObj(o, "left")
		end
	end
end

function K.ClearAll(why: string)
	for _, o in objs do
		removeObj(o, why)
	end
end

-- shots can damage gadgets (enemy-owned only): the nearest gadget part on a ray
local gParams = RaycastParams.new()
gParams.FilterType = Enum.RaycastFilterType.Include
function K.GadgetOnRay(origin: Vector3, far: Vector3): (any, number?)
	gParams.FilterDescendantsInstances = { folder }
	local r = workspace:Raycast(origin, far, gParams)
	if not r then
		return nil, nil
	end
	local id = r.Instance:GetAttribute("CC_Id")
	local o = id and objs[id]
	if not o or o.hp == nil then
		return nil, nil
	end
	return o, (r.Position - origin).Magnitude
end

function K.DamageGadget(o, dmg: number, src)
	if o.dead or o.hp == nil then
		return
	end
	local owner = CC.Get(o.owner)
	if owner and src and not CC.Enemies(owner, src) then
		return -- own / team gadgets are not shot down by friends
	end
	o.hp -= dmg
	ctx.log({ kind = "gadget_hit", what = o.kind, id = o.id, hp = o.hp, by = src and src.name })
	if o.hp <= 0 then
		removeObj(o, "destroyed") -- destroyed gadgets never explode (no chains)
	end
end

-- an explosion destroys mines / charges / grenades in range WITHOUT setting them off (no chain explosions) and damages pads
function K.Blast(pos: Vector3, radius: number, src, cause: string): number
	local n = 0
	for _, o in objs do
		if not o.dead and o.part and o.kind ~= "rpg" and (o.part.Position - pos).Magnitude <= radius then
			if o.kind == "jump_pad" then
				K.DamageGadget(o, 120, src)
			else
				local owner = CC.Get(o.owner)
				if not owner or not src or CC.Enemies(owner, src) then
					removeObj(o, "blast_" .. cause)
					n += 1
				end
			end
		end
	end
	return n
end

---------------------------------------------------------------------------------------------------------- helpers
local wParams = RaycastParams.new()
wParams.FilterType = Enum.RaycastFilterType.Exclude
local function worldRay(origin: Vector3, far: Vector3): RaycastResult?
	wParams.FilterDescendantsInstances = CC.IgnoreList()
	return workspace:Raycast(origin, far, wParams)
end
K.WorldRay = worldRay

local function chestOf(a): Vector3?
	local r = CC.Root(a)
	return r and r.Position + Vector3.new(0, 1.2, 0)
end

-- the validated aim line: origin near the chest (3rd-person camera allowance), unit direction
local function aimLine(a, payload): (Vector3?, Vector3?)
	local origin, dir = CC.Vec(payload.origin), CC.Vec(payload.dir)
	local chest = chestOf(a)
	if not chest or not dir or dir.Magnitude < 0.5 then
		return nil, nil
	end
	if not origin or (origin - chest).Magnitude > 22 then
		origin = chest
	elseif (origin - chest).Magnitude > 0.5 and worldRay(chest, origin - chest) then
		origin = chest
	end
	return origin, dir.Unit
end

-- placement on a surface along the aim, within `range` of the chest
local function placeOn(a, payload, range: number, needUp: number?, noFeet: boolean?): (RaycastResult?, string?)
	local origin, dir = aimLine(a, payload)
	local chest = chestOf(a)
	if not origin or not dir or not chest then
		return nil, "bad"
	end
	local extra = (origin - chest).Magnitude
	local hit = worldRay(origin, dir * (range + extra + 2))
	if not hit and noFeet then
		return nil, "no_surface"
	end
	if not hit then
		-- aimed at nothing: drop at the feet
		local root = CC.Root(a)
		hit = root and worldRay(root.Position, Vector3.new(0, -8, 0))
		if not hit then
			return nil, "no_surface"
		end
	end
	if (hit.Position - chest).Magnitude > range + 1 then
		return nil, "range"
	end
	if needUp and hit.Normal.Y < needUp then
		return nil, "surface"
	end
	if CCDestruct.Broken(hit.Instance) then
		return nil, "surface"
	end
	return hit, nil
end

local function enemiesNear(a, pos: Vector3, radius: number): { any }
	local out = {}
	for _, o in CC.Actors do
		if o ~= a and CC.Alive(o) and CC.Enemies(a, o) then
			local r = CC.Root(o)
			if r and (r.Position - pos).Magnitude <= radius then
				table.insert(out, o)
			end
		end
	end
	return out
end

local losP = RaycastParams.new()
losP.FilterType = Enum.RaycastFilterType.Exclude
local function clear(from: Vector3, to: Vector3): boolean
	losP.FilterDescendantsInstances = CC.IgnoreList()
	local d = to - from
	if d.Magnitude < 1 then
		return true
	end
	return workspace:Raycast(from, d.Unit * (d.Magnitude - 0.5), losP) == nil
end

---------------------------------------------------------------------------------------------------------- Shockwave
-- v2 orb (ClassKit.Shockwave.Projectile = 1, owner 2026-12-12): 2 charges; Q down = "begin" (the hold starts), Q up =
-- "fire"; held >= EmpowerSeconds = empowered (Glitch). The orb flies straight from the chest toward the crosshair at
-- Speed (no gravity), detonating on the first world surface or ENEMY it touches (teammates are passed through). Blast:
-- knockback only away from the blast point (the user too = rocket-jump), Glitch if empowered, loose props pushed,
-- minor structure damage. Server-simulated; clients draw the orb from the same start, direction and speed.
local function swRefill(a)
	local S = ClassKit.Shockwave
	local max = math.floor(S.Charges + 0.5)
	if a.k.swCharges == nil then
		a.k.swCharges = max
		a.k.swNextAt = 0
	end
	local t = now()
	while a.k.swCharges < max and a.k.swNextAt > 0 and t >= a.k.swNextAt do
		a.k.swCharges += 1
		a.k.swNextAt = if a.k.swCharges < max then a.k.swNextAt + S.Cooldown else 0
	end
	if a.k.swCharges >= max then
		a.k.swCharges = max
		a.k.swNextAt = 0
	end
	a.k.specReady = if a.k.swCharges > 0 then 0 else a.k.swNextAt
end

K.SwRefill = swRefill

local function swBlast(a, pos: Vector3, empowered: boolean, orbId: number)
	local S = ClassKit.Shockwave
	local R = S.BlastRadius
	local hits, self = 0, false
	for _, o in CC.Actors do
		if CC.Alive(o) and (o == a or CC.Enemies(a, o)) then
			local orr = CC.Root(o)
			if orr then
				local rel = orr.Position - pos
				local d = rel.Magnitude
				if d <= R and clear(pos, orr.Position) then
					local k = 1 - (1 - S.BlastEdgeFrac) * math.clamp(d / R, 0, 1)
					local away = if d > 0.5 then rel.Unit else Vector3.yAxis
					local flat = Vector3.new(away.X, 0, away.Z)
					local vel = flat * S.BlastPushOut * k + Vector3.new(0, S.BlastPushUp * k + math.max(0, away.Y) * S.BlastPushOut * 0.6 * k, 0)
					if o == a then
						if S.SelfScale > 0 then
							a.knockUntil = 0 -- your own blast always launches you
							CC.Knock(a, vel * S.SelfScale, a, "shockwave_self")
							self = true
						end
					else
						hits += 1
						if S.BlastDamage > 0 then
							CC.Damage(o, S.BlastDamage * k, a, "shockwave", { at = pos })
						end
						-- Overclock (Gravity Lock): the enemy is suspended where it is instead of being knocked away
						if not CC.OC.ShockwaveHit(a, o) then
							CC.Knock(o, vel, a, "shockwave")
						end
						if empowered and S.EmpowerGlitch > 0 then
							CC.Disrupt(o, S.EmpowerGlitch, 0, false, a, "shockwave_glitch")
						end
					end
				end
			end
		end
	end
	local props = 0
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = CC.IgnoreList()
	for _, part in workspace:GetPartBoundsInRadius(pos, R, op) do
		if not part.Anchored and part:IsA("BasePart") and part.AssemblyRootPart == part then
			local rel = part.Position - pos
			local away = if rel.Magnitude > 0.5 then rel.Unit else Vector3.yAxis
			part.AssemblyLinearVelocity += away * S.PropImpulse + Vector3.new(0, S.PropImpulse * 0.4, 0)
			props += 1
		end
	end
	local structs = CCDestruct.Area(pos, R * 0.6, ClassKit.Breakable.ShockwaveDamage, "shockwave", a.name)
	CC.OC.ShockwaveField(a, pos, R)
	ctx.fireAll("cc_fx", { kind = "sw_blast", id = orbId, model = a.model, pos = pos, radius = R, empowered = empowered })
	ctx.log({ kind = "shockwave_blast", player = a.name, hits = hits, self = self, props = props, structs = structs, empowered = empowered })
end

local swOrbN = 0
local function swOrb(a, payload)
	local S = ClassKit.Shockwave
	swRefill(a)
	local t = now()
	if payload.phase == "begin" then
		if a.k.swCharges <= 0 then
			return CC.Refuse(a.player, "cc_spec", payload.n, "cooldown")
		end
		a.k.swHoldT = t
		a.k.sw = {}
		K.Publish(a)
		return
	end
	local heldT = a.k.swHoldT
	a.k.swHoldT = nil
	a.k.sw = nil
	if a.k.swCharges <= 0 then
		K.Publish(a)
		return CC.Refuse(a.player, "cc_spec", payload.n, "cooldown")
	end
	if t - (a.k.swLastT or -10) < S.MinGap then
		K.Publish(a)
		return CC.Refuse(a.player, "cc_spec", payload.n, "too_soon")
	end
	local origin, dir = aimLine(a, payload)
	local chest = chestOf(a)
	if not origin or not dir or not chest then
		K.Publish(a)
		return CC.Refuse(a.player, "cc_spec", payload.n, "bad")
	end
	-- held time measured by the server between "begin" and "fire" (a fire with no begin = a tap)
	local held = if heldT and t - heldT < 6 then t - heldT else 0
	local empowered = held >= S.EmpowerSeconds - 0.05
	-- the orb starts just in front of the chest and flies toward what the crosshair points at
	local aimHit = worldRay(origin, dir * 1000)
	local target = if aimHit then aimHit.Position else origin + dir * 1000
	local start = chest + dir * 1.5
	local fly = target - start
	fly = if fly.Magnitude > 1 then fly.Unit else dir
	a.k.swCharges -= 1
	if a.k.swNextAt == 0 then
		a.k.swNextAt = t + S.Cooldown
	end
	a.k.swLastT = t
	swRefill(a)
	K.Publish(a)
	local refillAt = a.k.swNextAt
	if refillAt > 0 then
		task.delay(refillAt - t + 0.05, function()
			if a.k and a.k.swNextAt == refillAt then
				swRefill(a)
				K.Publish(a)
			end
		end)
	end
	swOrbN += 1
	local id = swOrbN
	ctx.fireAll("cc_fx", { kind = "sw_orb", id = id, model = a.model, origin = start, dir = fly, speed = S.Speed, range = S.MaxRange, empowered = empowered })
	ctx.log({ kind = "shockwave_throw", player = a.name, n = payload.n, held = held, empowered = empowered, charges = a.k.swCharges })
	-- flight (server Heartbeat): world sphere-cast + enemy body test each step
	task.spawn(function()
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = CC.IgnoreList()
		local pos, travelled = start, 0
		local r = S.OrbRadius
		local RunService = game:GetService("RunService")
		while travelled < S.MaxRange do
			local dt = RunService.Heartbeat:Wait()
			local step = math.min(S.Speed * dt, S.MaxRange - travelled)
			local seg = fly * step
			local hitD = math.huge
			local wh = workspace:Spherecast(pos, r, seg, params)
			if wh then
				hitD = wh.Distance
			end
			for _, o in CC.Actors do
				if o ~= a and CC.Alive(o) and CC.Enemies(a, o) then
					local orr = CC.Root(o)
					if orr then
						-- closest approach of this step to the enemy body axis (feet to head, radius 1.4)
						local rel = orr.Position - pos
						local along = math.clamp(rel:Dot(fly), 0, step)
						local p = pos + fly * along
						local axisY = math.clamp(p.Y, orr.Position.Y - 3, orr.Position.Y + 2)
						local q = Vector3.new(orr.Position.X, axisY, orr.Position.Z)
						if (p - q).Magnitude <= r + 1.4 and along < hitD then
							hitD = along
						end
					end
				end
			end
			if hitD < math.huge then
				pos += fly * hitD
				break
			end
			pos += seg
			travelled += step
		end
		swBlast(a, pos, empowered, id)
	end)
end

local function shockwave(a, payload)
	if ClassKit.Shockwave.Projectile >= 0.5 then
		return swOrb(a, payload)
	end
	if payload.phase == "begin" then
		return -- v1 cone: fires on the press only
	end
	local S = ClassKit.Shockwave
	local t = now()
	if t < a.k.specReady then
		return CC.Refuse(a.player, "cc_spec", payload.n, "cooldown")
	end
	local root = CC.Root(a)
	local dir = CC.Vec(payload.dir)
	local flat = dir and Vector3.new(dir.X, 0, dir.Z)
	if not flat or flat.Magnitude < 0.2 then
		flat = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	end
	flat = flat.Unit
	a.k.specReady = t + S.Cooldown
	local token = {}
	a.k.sw = token
	K.Publish(a)
	ctx.fireAll("cc_fx", { kind = "shockwave_windup", model = a.model, dir = flat, windup = S.Windup })
	ctx.log({ kind = "shockwave_start", player = a.name, n = payload.n })
	task.delay(S.Windup, function()
		if a.k.sw ~= token or not CC.Alive(a) then
			ctx.log({ kind = "shockwave_cancel", player = a.name })
			return
		end
		a.k.sw = nil
		K.Publish(a)
		local r = CC.Root(a)
		if not r then
			return
		end
		local origin = r.Position
		local cosHalf = math.cos(math.rad(S.HalfAngle))
		local hits = 0
		for _, o in CC.Actors do
			if o ~= a and CC.Alive(o) and CC.Enemies(a, o) then
				local orr = CC.Root(o)
				if orr then
					local rel = orr.Position - origin
					local fl = Vector3.new(rel.X, 0, rel.Z)
					local d = fl.Magnitude
					local inCone = d <= S.Range and math.abs(rel.Y) <= 10 and (d < 0.5 or fl.Unit:Dot(flat) >= cosHalf)
					if (inCone or rel.Magnitude <= S.SelfRadius) and clear(origin, orr.Position) then
						hits += 1
						local k = 1 - 0.4 * math.clamp(d / S.Range, 0, 1)
						local away = if d > 0.5 then fl.Unit else flat
						CC.Damage(o, S.Damage, a, "shockwave", { at = origin })
						CC.Knock(o, away * S.PushOut * k + Vector3.new(0, S.PushUp, 0), a, "shockwave")
						if S.GlitchSeconds > 0 then
							CC.Disrupt(o, S.GlitchSeconds, 0, false, a, "shockwave_glitch")
						end
					end
				end
			end
		end
		-- loose props in the cone
		local props = 0
		local op = OverlapParams.new()
		op.FilterType = Enum.RaycastFilterType.Exclude
		op.FilterDescendantsInstances = CC.IgnoreList()
		for _, part in workspace:GetPartBoundsInRadius(origin + flat * S.Range * 0.5, S.Range * 0.6, op) do
			if not part.Anchored and part:IsA("BasePart") and part.AssemblyRootPart == part then
				local rel = part.Position - origin
				local fl = Vector3.new(rel.X, 0, rel.Z)
				if fl.Magnitude <= S.Range and (fl.Magnitude < 1 or fl.Unit:Dot(flat) >= cosHalf) then
					part.AssemblyLinearVelocity += (if fl.Magnitude > 0.5 then fl.Unit else flat) * S.PropImpulse + Vector3.new(0, S.PropImpulse * 0.4, 0)
					props += 1
				end
			end
		end
		local structs = CCDestruct.Box(CFrame.lookAt(origin + flat * (S.Range * 0.5), origin + flat * S.Range), Vector3.new(S.Range * 0.9, 8, S.Range), ClassKit.Breakable.ShockwaveDamage, "shockwave", a.name)
		ctx.fireAll("cc_fx", { kind = "shockwave", model = a.model, origin = origin, dir = flat, range = S.Range, half = S.HalfAngle, travel = S.TravelSeconds })
		ctx.log({ kind = "shockwave", player = a.name, hits = hits, props = props, structs = structs })
	end)
end

---------------------------------------------------------------------------------------------------------- Rampage
local function groundBelow(root: BasePart): number?
	local r = worldRay(root.Position, Vector3.new(0, -60, 0))
	return r and (root.Position.Y - r.Position.Y)
end

local function endRampage(a, why: string, cooldownScale: number?)
	local rp = a.k.rp
	if not rp then
		return
	end
	a.k.rp = nil
	a.k.specReady = now() + ClassKit.Rampage.Cooldown * (cooldownScale or 1)
	K.Publish(a)
	if a.player and why ~= "client" then
		ctx.fireTo(a.player, "cc_end", { what = "rampage", why = why, n = rp.n })
	end
	ctx.log({ kind = "rampage_end", player = a.name, mode = rp.mode, why = why, hits = rp.hits, structs = rp.structs, secs = now() - rp.t0 })
end

-- airborne-slam server re-check (v1.2 fix, made server-owned in v1.2a): 4 checks, 0.05 s apart, within 0.25 s
local SLAM_RETRY_MAX = 4
local SLAM_RETRY_STEP = 0.05
local SLAM_RETRY_WINDOW = 0.25

local function rampage(a, payload, retry)
	local R = ClassKit.Rampage
	local t = now()
	local root = CC.Root(a)
	local hum = a.model:FindFirstChildOfClass("Humanoid")
	if not root or not hum then
		return
	end
	local mode = payload.mode
	local rp = a.k.rp
	if mode == "slam" and rp and rp.mode == "charge" then
		-- slam from a charge: hop + slam (the charge's own cooldown is replaced by the slam's)
		a.k.rp = { mode = "slam", n = payload.n, t0 = t, hits = rp.hits, structs = rp.structs, hit = {}, fromCharge = true }
		K.Publish(a)
		ctx.fireAll("cc_fx", { kind = "slam_start", model = a.model })
		ctx.log({ kind = "slam_start", player = a.name, from = "charge" })
		return
	end
	if retry and a.k.slamRetry == retry and (rp or t < a.k.specReady) then
		a.k.slamRetry = nil -- a re-check that finds the ability busy / on cooldown ends here (refused below)
	end
	if rp then
		return CC.Refuse(a.player, "cc_spec", payload.n, "active")
	end
	if t < a.k.specReady then
		return CC.Refuse(a.player, "cc_spec", payload.n, "cooldown")
	end
	local h = groundBelow(root)
	local hip = hum.HipHeight + root.Size.Y / 2
	local airborne = hum.FloorMaterial == Enum.Material.Air and (h == nil or h > hip + 1.5)
	if mode == "slam" then
		if not airborne or (h ~= nil and h < hip + R.SlamMinHeight * 0.5) then
			-- v1.2 fix: the client checks "airborne" on its own (current) position, the server on the replicated one,
			-- which lags. A slam pressed ~0.1 s after stepping off a ledge was accepted and driven down on the client
			-- but refused here (no damage). Re-check a few times over ~0.2 s before refusing; the same airborne + height
			-- rule still decides.
			-- v1.2a: the retry state is SERVER-OWNED. It lives in a.k.slamRetry and is passed only as rampage()'s third
			-- argument, which no client request can supply (K.Handle calls rampage(a, payload)); nothing in the payload
			-- is read for it. One pending retry per actor; at most SLAM_RETRY_MAX checks before SLAM_RETRY_WINDOW ends.
			-- Any newer ability / gadget request, disruption, death, respawn or class change clears a.k.slamRetry (or
			-- replaces a.k), and a scheduled check that no longer owns the slot does nothing.
			local r = retry
			if r == nil then
				r = { n = payload.n, tries = 0, expires = t + SLAM_RETRY_WINDOW }
				a.k.slamRetry = r
			end
			if a.k.slamRetry == r and r.tries < SLAM_RETRY_MAX and t < r.expires then
				r.tries += 1
				local k = a.k
				SLAM_STATS.scheduled += 1
				task.delay(SLAM_RETRY_STEP, function()
					local kit = CC.Kit(a)
					if a.k ~= k or k.slamRetry ~= r or not CC.Alive(a) or CC.Disrupted(a) or not kit or kit.spec ~= "rampage" then
						return -- cancelled: superseded, disrupted, dead, respawned or class changed
					end
					SLAM_STATS.ran += 1
					rampage(a, { mode = "slam", n = r.n }, r)
				end)
				return
			end
			if a.k.slamRetry == r then
				a.k.slamRetry = nil
			end
			ctx.log({ kind = "slam_refused", player = a.name, why = "too_low", tries = r.tries })
			return CC.Refuse(a.player, "cc_spec", payload.n, "too_low")
		end
		a.k.slamRetry = nil
		if retry then
			ctx.log({ kind = "slam_retry_ok", player = a.name, tries = retry.tries })
		end
		a.k.rp = { mode = "slam", n = payload.n, t0 = t, hits = 0, structs = 0, hit = {} }
		a.k.specReady = t + 600
		K.Publish(a)
		ctx.fireAll("cc_fx", { kind = "slam_start", model = a.model })
		ctx.log({ kind = "slam_start", player = a.name, from = "air", h = h })
		return
	end
	-- ground charge
	local dir = CC.Vec(payload.dir)
	local flat = dir and Vector3.new(dir.X, 0, dir.Z)
	if not flat or flat.Magnitude < 0.2 then
		flat = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	end
	a.k.rp = { mode = "charge", n = payload.n, t0 = t, untilT = t + R.ChargeSeconds + R.ServerSlack, dir = flat.Unit, hit = {}, hits = 0, structs = 0 }
	a.k.specReady = t + 600
	K.Publish(a)
	ctx.fireAll("cc_fx", { kind = "rampage_start", model = a.model, dir = flat.Unit })
	ctx.log({ kind = "rampage_start", player = a.name, n = payload.n })
end

local function rampageStep(a)
	local R = ClassKit.Rampage
	local rp = a.k.rp
	local root = CC.Root(a)
	local hum = a.model:FindFirstChildOfClass("Humanoid")
	if not rp or not root or not hum then
		return
	end
	local t = now()
	if rp.mode == "charge" then
		if t > rp.untilT then
			return endRampage(a, "time")
		end
		local v = root.AssemblyLinearVelocity
		local fl = Vector3.new(v.X, 0, v.Z)
		if fl.Magnitude > 8 then
			rp.dir = fl.Unit
		end
		local front = root.Position + rp.dir * 2
		for _, o in enemiesNear(a, front, R.HitRadius) do
			if not rp.hit[o] then
				rp.hit[o] = true
				rp.hits += 1
				CC.Damage(o, R.HitDamage, a, "rampage", { at = root.Position })
				-- v1 solo test fix: push forward AND aside (away from the charge line) so the target leaves the lane; a
				-- straight-ahead push left the target in front of the charge and stopped it
				local orr = CC.Root(o)
				local side = Vector3.new(-rp.dir.Z, 0, rp.dir.X)
				if orr and (orr.Position - root.Position):Dot(side) < 0 then
					side = -side
				end
				local push = (rp.dir * 0.55 + side * 0.85).Unit * R.HitPushOut
				CC.Knock(o, push + Vector3.new(0, R.HitPushUp, 0), a, "rampage")
			end
		end
		local cf = CFrame.lookAt(root.Position + rp.dir * (R.StructureReach * 0.5 + 1), root.Position + rp.dir * 10)
		rp.structs += CCDestruct.Box(cf, Vector3.new(5, 6.5, R.StructureReach), ClassKit.Breakable.RampageDamage, "rampage", a.name)
	elseif rp.mode == "slam" then
		if t - rp.t0 > R.SlamTimeout then
			return endRampage(a, "no_landing", 0.5)
		end
		if t - rp.t0 > 0.15 and hum.FloorMaterial ~= Enum.Material.Air then
			-- landed: resolve the slam once
			local pos = root.Position - Vector3.new(0, hum.HipHeight + root.Size.Y / 2, 0)
			for _, o in CC.Actors do
				if o ~= a and CC.Alive(o) and CC.Enemies(a, o) then
					local orr = CC.Root(o)
					if orr then
						local rel = orr.Position - pos
						local fl = Vector3.new(rel.X, 0, rel.Z)
						local d = fl.Magnitude
						if d <= R.SlamRadius and clear(pos + Vector3.new(0, 2, 0), orr.Position) then
							local away = if d > 0.5 then fl.Unit else Vector3.new(1, 0, 0)
							local k = 1 - math.clamp(d / R.SlamRadius, 0, 1)
							-- v1.1 fix (elevated-slam test): v1 compared the target ROOT with the slammer's FEET using a fixed
							-- +3 allowance on both sides, so targets up to 10.5 studs BELOW passed (a slam on a 6-high ledge
							-- damaged the ground dummies under it). Now feet are compared with feet, symmetric band.
							local oh = o.model:FindFirstChildOfClass("Humanoid")
							local feetY = orr.Position.Y - (if oh then oh.HipHeight + orr.Size.Y / 2 else 3)
							local grounded = math.abs(feetY - pos.Y) <= R.SlamGroundBand
							if grounded then
								rp.hits += 1
								CC.Damage(o, R.SlamMinDamage + (R.SlamDamage - R.SlamMinDamage) * k, a, "slam", { at = pos })
							end
							CC.Knock(o, away * R.SlamPushOut * (0.5 + 0.5 * k) + Vector3.new(0, R.SlamPushUp, 0), a, "slam")
						end
					end
				end
			end
			rp.structs += CCDestruct.Area(pos, R.SlamRadius * 0.55, ClassKit.Breakable.SlamDamage, "slam", a.name)
			ctx.fireAll("cc_fx", { kind = "slam", model = a.model, pos = pos, radius = R.SlamRadius })
			endRampage(a, "landed")
		end
	end
end

---------------------------------------------------------------------------------------------------------- gadgets
local function stunGun(a, g, payload)
	local S = ClassKit.StunGun
	local t = now()
	if t < g.readyAt then
		return CC.Refuse(a.player, "cc_gadget", payload.n, "cooldown")
	end
	local origin, dir = aimLine(a, payload)
	if not origin then
		return CC.Refuse(a.player, "cc_gadget", payload.n, "bad")
	end
	g.readyAt = t + S.Cooldown
	local lat = ctx.latency(a.player)
	local viewT = t - 2 * lat - ClassKit.Weapon.ViewDelay
	local far = dir * (S.Range + (origin - chestOf(a)).Magnitude)
	local best, bestD
	for _, o in CC.Actors do
		if o ~= a and CC.Alive(o) and CC.Enemies(a, o) then
			local v = CC.Volumes(o, viewT)
			local d = v and CCHit.Test(origin, far, v)
			if d and (not bestD or d < bestD) then
				best, bestD = o, d
			end
		end
	end
	local w = worldRay(origin, far)
	local wd = w and (w.Position - origin).Magnitude
	if best and wd and wd < bestD then
		best = nil
	end
	local endPos = origin + dir * (if best then bestD elseif wd then wd else far.Magnitude)
	local applied = false
	if best then
		local null = S.Nullifier >= 0.5
		applied = CC.Disrupt(best, if null then S.NullifySeconds else S.DisruptSeconds, S.DamageImmuneSeconds, true, a, "stun_gun")
		if applied and null and S.HoldSeconds > 0 then
			CC.Hold(best, S.HoldSeconds, a, "stun_gun")
		end
		if a.player then
			ctx.fireTo(a.player, "cc_hit", { target = best.model, dmg = 0, stun = true, applied = applied })
		end
	end
	ctx.fireAll("cc_fx", { kind = "stun_beam", model = a.model, from = chestOf(a), to = endPos, hit = best ~= nil, target = best and best.model,
		applied = applied, glitch = if applied then (if S.Nullifier >= 0.5 then S.NullifySeconds else S.DisruptSeconds) else 0 })
	ctx.log({ kind = "stun_gun", player = a.name, target = best and best.name, applied = applied })
	K.Publish(a)
end

local function spend(g, cfg)
	if g.stock >= (cfg.Stock or 1) then
		g.regenAt = now() + cfg.Regen
	end
	g.stock -= 1
end

local function remoteDet(a, g, payload)
	local C = ClassKit.RemoteDet
	local placed = placedOf(a, "remote_det")
	-- hold = detonate every armed charge (Combat Dev 2026-12-11: right click while equipped; a throw with no stock no
	-- longer detonates)
	if payload.hold == true then
		local t = now()
		local n = 0
		-- owner 2026-12-12 "all three detonators should go off at once": DetonateAll = 1 sets off EVERY charge out,
		-- including one still arming or in the air (where it is); 0 = the old rule (armed + stuck only, the rest stayed)
		local all = C.DetonateAll >= 0.5
		for _, o in placed do
			if all or (t >= o.armAt and not o.flying) then
				local pos = o.part.Position
				removeObj(o, "detonated")
				CC.Explode(pos, C.Radius, C.Damage, a, "remote_det", { minFrac = C.MinDamageFrac, selfScale = C.SelfScale, structCat = "explosive", structDamage = C.Damage * 2.6 })
				n += 1
			end
		end
		ctx.log({ kind = "detonate", player = a.name, n = n, placed = #placed })
		if n == 0 then
			CC.Refuse(a.player, "cc_gadget", payload.n, "not_armed")
		end
		K.Publish(a)
		return
	end
	if g.stock <= 0 then
		return CC.Refuse(a.player, "cc_gadget", payload.n, "no_stock")
	end
	if #placed >= C.MaxPlaced then
		return CC.Refuse(a.player, "cc_gadget", payload.n, "max_placed")
	end
	-- Combat Dev (owner 2026-12-11): thrown from the chest along the validated aim; sticks where it lands
	-- (projectileStep), arms ArmSeconds after sticking
	local _, dir = aimLine(a, payload)
	local chest = chestOf(a)
	if not dir or not chest then
		return CC.Refuse(a.player, "cc_gadget", payload.n, "bad")
	end
	spend(g, C)
	local cf = CFrame.new(chest + dir * 1.5)
	local part = newPart("RemoteCharge", Vector3.new(1.1, 1.1, 0.4), cf, Color3.fromRGB(70, 74, 82))
	part.Material = Enum.Material.Metal
	local light = newPart("Light", Vector3.new(0.35, 0.35, 0.1), cf * CFrame.new(0, 0, -0.25), teamColor(a))
	light.Material = Enum.Material.Neon
	light.Parent = part
	addObj({ kind = "remote_det", owner = a.model, ownerPlayer = a.player, part = part, armAt = math.huge, hp = C.Hp, vel = dir * C.ThrowSpeed + Vector3.new(0, C.ThrowUp, 0), flying = true, expire = now() + C.MaxFlight })
	ctx.log({ kind = "throw", what = "remote_det", player = a.name })
	K.Publish(a)
end

local function jumpPad(a, g, payload)
	local J = ClassKit.JumpPad
	local t = now()
	if g.stock <= 0 then
		return CC.Refuse(a.player, "cc_gadget", payload.n, "no_stock")
	end
	if t < g.readyAt then
		return CC.Refuse(a.player, "cc_gadget", payload.n, "cooldown")
	end
	local ahead = J.DropAhead >= 0.5
	local hit, why = placeOn(a, payload, J.PlaceRange, 0.7, ahead)
	if not hit and ahead and (why == "range" or why == "surface" or why == "no_surface") then
		-- owner 2026-12-12: tossed ahead while running. Nothing usable on the aim line within range: the pad lands on the
		-- ground PlaceRange ahead of the chest (flat aim direction), if there is open floor there.
		local _, dir = aimLine(a, payload)
		local chest = chestOf(a)
		local flat = dir and Vector3.new(dir.X, 0, dir.Z)
		if chest and flat and flat.Magnitude > 0.05 then
			local spot = chest + flat.Unit * (J.PlaceRange - 1)
			local wall = worldRay(chest, spot - chest)
			if wall then
				spot = wall.Position - flat.Unit * (J.Radius * 0.6)
			end
			local down = worldRay(spot + Vector3.new(0, 1, 0), Vector3.new(0, -14, 0))
			if down and down.Normal.Y >= 0.7 and not CCDestruct.Broken(down.Instance) then
				hit, why = down, nil
			end
		end
		if not hit then
			hit, why = placeOn(a, payload, J.PlaceRange, 0.7) -- no open floor ahead: the old rule (aim point, else the feet)
		end
	end
	if not hit then
		return CC.Refuse(a.player, "cc_gadget", payload.n, why)
	end
	-- at most MaxPlaced pads out: the oldest goes
	local out = placedOf(a, "jump_pad")
	table.sort(out, function(x, y)
		return x.id < y.id
	end)
	for i = 1, #out - math.max(1, math.floor(J.MaxPlaced + 0.5)) + 1 do
		removeObj(out[i], "replaced")
	end
	spend(g, J)
	g.readyAt = t + J.UseDelay
	local cf = CFrame.new(hit.Position + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0, math.rad(90))
	local part = newPart("JumpPad", Vector3.new(0.6, J.Radius * 2, J.Radius * 2), cf, Color3.fromRGB(60, 64, 72), Enum.PartType.Cylinder)
	part.CanCollide = true
	part.CanQuery = true
	local ring = newPart("Ring", Vector3.new(0.62, J.Radius * 1.6, J.Radius * 1.6), cf, teamColor(a), Enum.PartType.Cylinder)
	ring.Material = Enum.Material.Neon
	ring.Parent = part
	addObj({ kind = "jump_pad", owner = a.model, ownerPlayer = a.player, part = part, armAt = t + J.ArmSeconds, hp = J.Hp, host = hit.Instance, expire = t + J.Lifetime, uses = 0 })
	ctx.log({ kind = "place", what = "jump_pad", player = a.name })
	K.Publish(a)
end

local function throwGrenade(a, g, payload)
	local T = ClassKit.Tracking
	local t = now()
	if g.stock <= 0 then
		return CC.Refuse(a.player, "cc_gadget", payload.n, "no_stock")
	end
	if t < g.readyAt then
		return CC.Refuse(a.player, "cc_gadget", payload.n, "cooldown")
	end
	local _, dir = aimLine(a, payload)
	local chest = chestOf(a)
	if not dir or not chest then
		return CC.Refuse(a.player, "cc_gadget", payload.n, "bad")
	end
	spend(g, T)
	g.readyAt = t + T.UseDelay
	local part = newPart("TrackingGrenade", Vector3.new(0.9, 0.9, 0.9), CFrame.new(chest + dir * 1.5), Color3.fromRGB(80, 220, 160), Enum.PartType.Ball)
	part.Material = Enum.Material.Neon
	addObj({ kind = "tracking_grenade", owner = a.model, ownerPlayer = a.player, part = part, armAt = 0, hp = T.Hp, vel = dir * T.ThrowSpeed + Vector3.new(0, 12, 0), flying = true, pulses = 0, expire = t + T.MaxFlight + T.FirstPulse + T.PulseEvery * T.Pulses + 1 })
	ctx.log({ kind = "throw", what = "tracking_grenade", player = a.name })
	K.Publish(a)
end

local function placeMine(a, g, payload)
	local M = ClassKit.Mine
	if g.stock <= 0 then
		return CC.Refuse(a.player, "cc_gadget", payload.n, "no_stock")
	end
	if #placedOf(a, "explosive_mine") >= M.MaxPlaced then
		return CC.Refuse(a.player, "cc_gadget", payload.n, "max_placed")
	end
	local hit, why = placeOn(a, payload, M.PlaceRange, nil)
	if not hit then
		return CC.Refuse(a.player, "cc_gadget", payload.n, why)
	end
	-- no stacking: no mine within MinSpacing of another live mine (any owner)
	for _, o in objs do
		if o.kind == "explosive_mine" and not o.dead and (o.part.Position - hit.Position).Magnitude < M.MinSpacing then
			return CC.Refuse(a.player, "cc_gadget", payload.n, "too_close")
		end
	end
	spend(g, M)
	local cf = CFrame.lookAt(hit.Position + hit.Normal * 0.25, hit.Position + hit.Normal * 2)
	local part = newPart("ExplosiveMine", Vector3.new(1.6, 1.6, 0.5), cf, Color3.fromRGB(58, 60, 66))
	part.Material = Enum.Material.Metal
	part.CanQuery = true
	local light = newPart("Light", Vector3.new(0.45, 0.45, 0.1), cf * CFrame.new(0, 0, -0.3), Color3.fromRGB(255, 60, 50))
	light.Material = Enum.Material.Neon
	light.Parent = part
	addObj({ kind = "explosive_mine", owner = a.model, ownerPlayer = a.player, part = part, armAt = now() + M.ArmSeconds, hp = M.Hp, host = hit.Instance, expire = now() + M.Lifetime })
	ctx.log({ kind = "place", what = "explosive_mine", player = a.name })
	K.Publish(a)
end

local function fireRpg(a, g, payload)
	local R = ClassKit.Rpg
	local t = now()
	if t < g.readyAt then
		return CC.Refuse(a.player, "cc_gadget", payload.n, "cooldown")
	end
	local origin, dir = aimLine(a, payload)
	local chest = chestOf(a)
	if not origin or not chest then
		return CC.Refuse(a.player, "cc_gadget", payload.n, "bad")
	end
	-- aim at what the camera line hits, launched from the shoulder
	local aimHit = worldRay(origin, dir * R.MaxRange)
	local target = if aimHit then aimHit.Position else origin + dir * R.MaxRange
	local start = chest + Vector3.new(0, 0.4, 0)
	local launch = (target - start)
	launch = if launch.Magnitude > 1 then launch.Unit else dir
	g.readyAt = t + R.Cooldown
	local part = newPart("Rocket", Vector3.new(0.5, 0.5, 2), CFrame.lookAt(start, start + launch), Color3.fromRGB(230, 230, 220))
	part.Material = Enum.Material.Neon
	addObj({ kind = "rpg", owner = a.model, ownerPlayer = a.player, part = part, armAt = 0, vel = launch * R.Speed, flying = true, travelled = 0, start = start, expire = t + R.MaxRange / R.Speed + 0.5 })
	ctx.fireAll("cc_fx", { kind = "rpg_launch", model = a.model, pos = start, dir = launch })
	ctx.log({ kind = "rpg", player = a.name })
	K.Publish(a)
end

-- jump pad use (the owning client launches itself; the server checks proximity and opens the speed window)
local function padUse(a, payload)
	local J = ClassKit.JumpPad
	local o = typeof(payload.id) == "number" and objs[payload.id]
	local root = CC.Root(a)
	if not o or o.kind ~= "jump_pad" or o.dead or not root then
		return CC.Refuse(a.player, "cc_pad_use", nil, "no_pad")
	end
	local t = now()
	if t < o.armAt then
		return CC.Refuse(a.player, "cc_pad_use", nil, "not_armed")
	end
	a.k.padUse = a.k.padUse or 0
	if t - a.k.padUse < J.ReuseDelay then
		return CC.Refuse(a.player, "cc_pad_use", nil, "reuse")
	end
	local rel = root.Position - o.part.Position
	local slack = 4 + root.AssemblyLinearVelocity.Magnitude * math.min(0.3, ctx.latency(a.player) * 2 + 0.05)
	if Vector3.new(rel.X, 0, rel.Z).Magnitude > J.Radius + slack or rel.Y < -2 or rel.Y > 8 + slack then
		return CC.Refuse(a.player, "cc_pad_use", nil, "far")
	end
	a.k.padUse = t
	o.uses += 1
	CC.OpenLaunch(a, J.MaxHorizontal + 12, J.LaunchUp + 8, J.LaunchWindow)
	ctx.fireAll("cc_fx", { kind = "pad", pos = o.part.Position, model = a.model })
	ctx.log({ kind = "pad_use", player = a.name, id = o.id, owner = o.ownerPlayer and o.ownerPlayer.Name })
end

---------------------------------------------------------------------------------------------------------- routing
function K.Handle(a, op: string, payload)
	local kit = CC.Kit(a)
	if not kit then
		return CC.Refuse(a.player, op, payload.n, "no_kit")
	end
	if a.k then
		cancelSlamRetry(a, "superseded") -- v1.2a: any newer kit request supersedes a pending airborne-slam re-check
	end
	if op == "cc_pad_use" then
		return padUse(a, payload)
	end
	if op == "cc_spec_end" then
		local rp = a.k.rp
		if rp and rp.mode == "charge" and payload.n == rp.n then
			endRampage(a, "client")
		end
		return
	end
	if CC.Disrupted(a) then
		return CC.Refuse(a.player, op, payload.n, "disrupted")
	end
	if op == "cc_spec" then
		if kit.spec == "shockwave" then
			return shockwave(a, payload)
		elseif kit.spec == "rampage" then
			if CC.OC.Leaping(a) then
				return CC.Refuse(a.player, op, payload.n, "leaping") -- Seismic Leap owns the body
			end
			return rampage(a, payload)
		end
		return CC.Refuse(a.player, op, payload.n, "not_this_spec")
	elseif op == "cc_gadget" then
		local slot = payload.slot
		if slot ~= 1 and slot ~= 2 then
			return CC.Refuse(a.player, op, payload.n, "slot")
		end
		local g = a.k.g[slot]
		if not g or g.id ~= kit.gadgets[slot] then
			return CC.Refuse(a.player, op, payload.n, "ineligible")
		end
		if g.id == "stun_gun" then
			stunGun(a, g, payload)
		elseif g.id == "remote_det" then
			remoteDet(a, g, payload)
		elseif g.id == "jump_pad" then
			jumpPad(a, g, payload)
		elseif g.id == "tracking_grenade" then
			throwGrenade(a, g, payload)
		elseif g.id == "explosive_mine" then
			placeMine(a, g, payload)
		elseif g.id == "rpg" then
			fireRpg(a, g, payload)
		end
	end
end

function K.OnDisrupted(a)
	if a.k then
		cancelSlamRetry(a, "disrupted")
	end
	if a.k and a.k.rp and a.k.rp.mode == "charge" then
		endRampage(a, "disrupted")
	end
	if a.k and a.k.sw then
		a.k.sw = nil -- a winding-up Shockwave is cancelled (cooldown stays spent)
		K.Publish(a)
	end
end

function K.SpeedCaps(a): (number?, number?)
	local rp = a.k and a.k.rp
	if rp and rp.mode == "charge" then
		return ClassKit.Rampage.ChargeSpeed + 12, nil
	elseif rp and rp.mode == "slam" then
		return ClassKit.Rampage.ChargeSpeed + 12, ClassKit.Rampage.SlamHop + 10
	end
	return nil, nil
end

---------------------------------------------------------------------------------------------------------- update
local function projectileStep(o, dt: number)
	local part = o.part
	local pos = part.Position
	local g = if o.kind == "rpg" then ClassKit.Rpg.Gravity elseif o.kind == "remote_det" then ClassKit.RemoteDet.Gravity else ClassKit.Tracking.Gravity
	o.vel -= Vector3.new(0, g * dt, 0)
	local step = o.vel * dt
	local owner = CC.Get(o.owner)
	-- actors (enemies only; the RPG ignores its owner until ArmDistance)
	local hitA, hitAD
	if o.kind == "rpg" then
		for _, a in CC.Actors do
			if CC.Alive(a) and (a ~= owner or o.travelled > ClassKit.Rpg.ArmDistance) and (not owner or a == owner or CC.Enemies(owner, a)) then
				local v = CC.Volumes(a, nil)
				local d = v and CCHit.Test(pos, step, v)
				if d and (not hitAD or d < hitAD) then
					hitA, hitAD = a, d
				end
			end
		end
	end
	local w = worldRay(pos, step)
	local wd = w and (w.Position - pos).Magnitude
	if hitA and (not wd or hitAD <= wd) then
		local at = pos + step.Unit * hitAD
		local R = ClassKit.Rpg
		removeObj(o, "impact")
		CC.Explode(at, R.Radius, R.Damage, owner, "rpg", { minFrac = R.MinDamageFrac, selfScale = R.SelfScale, direct = hitA, directBonus = R.DirectBonus, structCat = "rpg", structDamage = R.Damage * 3 })
		return
	end
	if w then
		if o.kind == "rpg" then
			local R = ClassKit.Rpg
			removeObj(o, "impact")
			-- direct structure hit: full RPG structure damage on that part, then the blast
			CCDestruct.Damage(w.Instance, R.Damage * 3, "rpg", owner and owner.name)
			CC.Explode(w.Position + w.Normal * 0.5, R.Radius, R.Damage, owner, "rpg", { minFrac = R.MinDamageFrac, selfScale = R.SelfScale, structCat = "rpg", structDamage = R.Damage * 2 })
		elseif o.kind == "remote_det" then
			-- Combat Dev: a thrown remote charge sticks flat on the surface it hits, then arms
			local C = ClassKit.RemoteDet
			part.CFrame = CFrame.lookAt(w.Position + w.Normal * 0.2, w.Position + w.Normal * 2)
			local light = part:FindFirstChild("Light")
			if light then
				light.CFrame = part.CFrame * CFrame.new(0, 0, -0.25) -- anchored child: moved with the charge
			end
			o.flying = false
			o.host = w.Instance
			o.armAt = now() + C.ArmSeconds
			o.expire = now() + C.Lifetime
			ctx.log({ kind = "det_stick", on = w.Instance.Name })
			if owner then
				K.Publish(owner)
			end
		else
			-- tracking grenade sticks where it lands, then pulses
			part.CFrame = CFrame.new(w.Position + w.Normal * 0.45)
			o.flying = false
			o.host = w.Instance
			o.nextPulse = now() + ClassKit.Tracking.FirstPulse
			ctx.log({ kind = "grenade_stick", on = w.Instance.Name })
		end
		return
	end
	o.travelled = (o.travelled or 0) + step.Magnitude
	part.CFrame = CFrame.lookAt(pos + step, pos + step + o.vel)
	local light = o.kind == "remote_det" and part:FindFirstChild("Light")
	if light then
		light.CFrame = part.CFrame * CFrame.new(0, 0, -0.25)
	end
end

function K.Update(dt: number)
	local t = now()
	-- per-actor: stock regen, rampage
	for _, a in CC.Actors do
		if a.k then
			local changed = false
			for _, g in a.k.g do
				local cfg = K.Cfg(g.id)
				local max = cfg and cfg.Stock
				-- every charge comes back, one Regen after the other, until the stock is full (owner 2026-12-12: applies to
				-- every multi-charge gadget on every class). A missing timer below full stock is restarted.
				if max and g.stock < max then
					if g.regenAt <= 0 then
						g.regenAt = t + cfg.Regen
						changed = true
					elseif t >= g.regenAt then
						g.stock += 1
						g.regenAt = if g.stock < max then t + cfg.Regen else 0
						changed = true
					end
				end
			end
			if a.k.rp then
				rampageStep(a)
			end
			if changed then
				K.Publish(a)
			end
		end
	end
	for _, o in objs do
		if o.dead then
			continue
		end
		if not o.part or not o.part.Parent then
			removeObj(o, "lost")
			continue
		end
		if o.expire and t > o.expire then
			removeObj(o, "expired")
			continue
		end
		-- the surface it sits on broke / vanished: the gadget falls off and is removed
		if o.host and (not o.host:IsDescendantOf(workspace) or CCDestruct.Broken(o.host)) then
			removeObj(o, "host_gone")
			continue
		end
		local owner = CC.Get(o.owner)
		if o.flying then
			projectileStep(o, dt)
		elseif o.kind == "tracking_grenade" then
			local T = ClassKit.Tracking
			if o.nextPulse and t >= o.nextPulse then
				o.pulses += 1
				o.nextPulse = t + T.PulseEvery
				local pos = o.part.Position
				local found = if owner then enemiesNear(owner, pos, T.Radius) else {}
				ctx.fireAll("cc_fx", { kind = "pulse", pos = pos, radius = T.Radius })
				if owner and #found > 0 then
					CC.Reveal(owner, found, T.RevealSeconds)
				end
				ctx.log({ kind = "pulse", n = o.pulses, found = #found })
				if o.pulses >= T.Pulses then
					removeObj(o, "done")
				end
			end
		elseif o.kind == "explosive_mine" and owner then
			local M = ClassKit.Mine
			if t >= o.armAt then
				if not o.triggerAt then
					local near = enemiesNear(owner, o.part.Position, M.TriggerRadius)
					if #near > 0 then
						o.triggerAt = t + M.TriggerDelay
						o.part:SetAttribute("CC_TriggerAt", o.triggerAt)
						ctx.fireAll("cc_fx", { kind = "mine_trigger", pos = o.part.Position })
						ctx.log({ kind = "mine_trigger", by = near[1].name })
					end
				elseif t >= o.triggerAt then
					local pos = o.part.Position
					removeObj(o, "exploded")
					CC.Explode(pos, M.Radius, M.Damage, owner, "explosive_mine", { minFrac = M.MinDamageFrac, selfScale = 0, structCat = "explosive", structDamage = M.Damage * 2 })
				end
			end
		elseif o.kind == "jump_pad" then
			-- dummies do not use pads; players launch themselves (cc_pad_use)
		end
	end
end

function K.State(a)
	if not a.k then
		return nil
	end
	local g = {}
	for slot, s in a.k.g do
		g[slot] = { id = s.id, stock = s.stock, readyIn = math.max(0, s.readyAt - now()), placed = #placedOf(a, s.id) }
	end
	return { specReadyIn = math.max(0, a.k.specReady - now()), rp = a.k.rp and a.k.rp.mode, g = g }
end

function K.Test(op: string, _a: any, _b: any)
	if op == "Objects" then
		local out = {}
		for _, o in objs do
			table.insert(out, { id = o.id, kind = o.kind, hp = o.hp, armed = now() >= (o.armAt or 0), flying = o.flying == true, pos = o.part and o.part.Position, owner = o.owner and o.owner.Name, pulses = o.pulses })
		end
		return out
	elseif op == "SlamRetry" then -- v1.2a validation: the pending server-owned slam re-check of actor _a (by name)
		local p = game:GetService("Players"):FindFirstChild(tostring(_a))
		local a = p and p:IsA("Player") and CC.ByPlayer(p)
		local r = a and a.k and a.k.slamRetry
		return { pending = r and { n = r.n, tries = r.tries, left = r.expires - now() } or false, stats = table.clone(SLAM_STATS) }
	end
	return "unknown"
end

function K.Init(cc, c)
	CC, ctx = cc, c
	folder = workspace:FindFirstChild("CC_Gadgets") :: Folder
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "CC_Gadgets"
		folder.Parent = workspace
	end
	folder:ClearAllChildren()
	CC.GadgetOnRay = K.GadgetOnRay
	CC.DamageGadget = K.DamageGadget
end

return K
