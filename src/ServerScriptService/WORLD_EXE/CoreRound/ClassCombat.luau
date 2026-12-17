--!nonstrict
-- ClassCombat (Three-Class Combat Prototype v1, server core, 2026-12-02). Active only when CoreConfig.ClassCombat()
-- (the class combat yard). The server is authoritative for: health and damage, ammunition, ability / gadget
-- eligibility, cooldowns and charges, gadget placement and detonation, destructible state, tracking reveals and status
-- effects (disruption, damage immunity, knockback immunity). Character physics stay client-owned (Roblox default):
-- knockback and launches are applied by the owning client's Movement (one velocity writer) on the server's command,
-- and the speed monitor accepts them only inside a server-opened window (SpeedWindow).
--
-- Modules: ClassCombat (this: actors, health, status, damage, explosions, knockback, reveal, routing, cleanup)
--          CCWeapons (fire / reload / ADS)  CCKit (Shockwave, Rampage, six gadgets)  CCDestruct (breakables)
-- Requests (client -> server, CoreNet.Request; routed here BEFORE the generic rate bucket, with their own limits):
--   cc_fire { n, origin, dir, stamp }   cc_reload {}   cc_ads { on }
--   cc_spec { n, dir, mode }            cc_spec_end { n, why }
--   cc_gadget { slot, n, origin, dir, hold }   cc_pad_use { id }   cc_dev { op }
-- Events (server -> clients, CoreNet.Event): cc_shot, cc_hit, cc_hurt, cc_kill, cc_knock, cc_boom, cc_break, cc_crack,
--   cc_reset, cc_reveal (thrower's team ONLY), cc_scanned (the revealed player only), cc_status, cc_fx, cc_end, cc_refuse
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local CoreRound = game:GetService("ReplicatedStorage"):WaitForChild("WORLD_EXE"):WaitForChild("CoreRound")
local CoreConfig = require(CoreRound:WaitForChild("CoreConfig"))
local ClassKit = require(CoreRound:WaitForChild("ClassKit"))
local TuneLab = require(CoreRound:WaitForChild("TuneLab"))
local CCHit = require(CoreRound:WaitForChild("CCHit"))
local MoveKits = require(CoreRound:WaitForChild("MoveKits"))
local CoreCombat = require(script.Parent:WaitForChild("CoreCombat"))
local MoveFoundation = require(script.Parent:WaitForChild("MoveFoundation"))
local CCDestruct = require(script.Parent:WaitForChild("CCDestruct"))
local CCWeapons = require(script.Parent:WaitForChild("CCWeapons"))
local CCKit = require(script.Parent:WaitForChild("CCKit"))
local CCOverclock = require(script.Parent:WaitForChild("CCOverclock")) -- Killstreak & Overclock v1

local CC = {}
local ENABLED = false

local ctx = {
	log = function(_e) end,
	latency = function(_p): number
		return 0
	end,
	fireAll = function(_k, _d) end,
	fireTo = function(_p, _k, _d) end,
}

local function now(): number
	return workspace:GetServerTimeNow()
end
CC.Now = now

---------------------------------------------------------------------------------------------------------- actors
-- one actor per character model (players and the yard's dummies)
local actors: { [Model]: any } = {}
CC.Actors = actors

local function classOf(model: Model, player: Player?): string
	if player then
		local s = MoveFoundation.Get(player)
		return s.class
	end
	local c = model:GetAttribute("CC_Class")
	return if ClassKit.IsClass(c) then c else "Medium"
end

-- the kit a player may use right now: only the owner-selected base kit (preset K) has weapons / gadgets
function CC.Kit(a): any
	if not a.player then
		return nil
	end
	local s = MoveFoundation.Get(a.player)
	if s.preset ~= "K" then
		return nil
	end
	return ClassKit.Kits[s.class]
end

local function publishHp(a)
	if a.player then
		local hum = a.model:FindFirstChildOfClass("Humanoid")
		if hum then
			if hum.MaxHealth ~= a.max then
				hum.MaxHealth = a.max
			end
			hum.Health = math.clamp(a.hp, 0, a.max)
		end
	end
	a.model:SetAttribute("CC_Hp", math.floor(a.hp + 0.5))
	a.model:SetAttribute("CC_MaxHp", a.max)
	a.model:SetAttribute("CC_Class", a.class)
end

function CC.Register(model: Model, player: Player?)
	local class = classOf(model, player)
	local a = {
		model = model,
		player = player,
		name = if player then player.Name else model.Name,
		class = class,
		max = ClassKit.Health[class],
		hp = ClassKit.Health[class],
		alive = true,
		lastDamage = -100,
		disruptUntil = 0,
		immuneUntil = 0,
		reDisruptUntil = 0,
		heldUntil = 0,
		knockUntil = 0,
		chain = {} :: { { t: number, d: number } },
		launches = {}, -- open speed windows { untilT, h, v } (v1.1: each window keeps its own cap and expiry)
		home = nil,
	}
	actors[model] = a
	CCWeapons.Reset(a)
	CCKit.ResetActor(a)
	publishHp(a)
	model.Destroying:Connect(function()
		if actors[model] == a then
			CCKit.Cleanup(a, "destroyed")
			actors[model] = nil
		end
	end)
	return a
end

function CC.Get(model: Model?)
	return model and actors[model]
end

function CC.ByPlayer(p: Player)
	return p.Character and actors[p.Character]
end

function CC.Alive(a): boolean
	if not a or not a.alive or not a.model.Parent then
		return false
	end
	if a.player then
		local hum = a.model:FindFirstChildOfClass("Humanoid")
		return hum ~= nil and hum.Health > 0
	end
	return true
end

function CC.Root(a): BasePart?
	return a.model:FindFirstChild("HumanoidRootPart") :: BasePart?
end

function CC.Team(a): string
	return CoreCombat.TeamOf(a.model)
end

function CC.Enemies(a, b): boolean
	if a == b then
		return false
	end
	local ta, tb = CC.Team(a), CC.Team(b)
	return ta == "" or tb == "" or ta ~= tb
end

-- hit volumes at a server time (Core Round's recorded pose; Combat Lab hit model)
function CC.Volumes(a, t: number?)
	local root = CC.Root(a)
	if not root then
		return nil
	end
	local e = CoreCombat.Get(a.model)
	local cf, head, sw = root.CFrame, nil, 0
	if e and t then
		local scf, shead, _, _, sstate, ssw = CoreCombat.Sample(e, t)
		if scf and shead then
			cf, head = scf, shead
			sw = ssw or (if sstate == "slide" then 1 else 0)
		end
	end
	if not head then
		local h = a.model:FindFirstChild("Head") :: BasePart?
		head = if h then h.Position else cf.Position + Vector3.new(0, 1.7, 0)
		if e and e.moveState == "slide" then
			sw = 1
		end
	end
	return CCHit.Volumes(cf, head, sw)
end

---------------------------------------------------------------------------------------------------------- status
function CC.Disrupted(a): boolean
	return a ~= nil and now() < a.disruptUntil
end

function CC.DisruptedPlayer(p: Player): boolean
	local a = CC.ByPlayer(p)
	return a ~= nil and CC.Disrupted(a)
end

local function publishStatus(a)
	a.model:SetAttribute("CC_DisruptUntil", a.disruptUntil)
	a.model:SetAttribute("CC_ImmuneUntil", a.immuneUntil)
end

-- disruption (Stun Gun / Shockwave Glitch): blocks weapon (Stun Gun only), spec and gadgets; movement stays.
-- Returns false when the target is still inside its re-disruption immunity (no chains).
function CC.Disrupt(a, seconds: number, immuneSeconds: number, blockWeapon: boolean, src, cause: string): boolean
	if not CC.Alive(a) or seconds <= 0 then
		return false
	end
	local t = now()
	if t < a.reDisruptUntil then
		ctx.log({ kind = "disrupt_immune", target = a.name, cause = cause, left = a.reDisruptUntil - t })
		return false
	end
	a.disruptUntil = t + seconds
	a.disruptWeapon = blockWeapon
	a.immuneUntil = if immuneSeconds > 0 then t + immuneSeconds else a.immuneUntil
	a.reDisruptUntil = t + seconds + ClassKit.StunGun.ReDisruptImmune
	a.model:SetAttribute("CC_DisruptWeapon", blockWeapon)
	publishStatus(a)
	CCKit.OnDisrupted(a)
	if a.player then
		ctx.fireTo(a.player, "cc_status", { kind = "disrupted", untilT = a.disruptUntil, immuneUntil = a.immuneUntil, cause = cause })
	end
	ctx.log({ kind = "disrupt", target = a.name, by = src and src.name, cause = cause, secs = seconds, immune = immuneSeconds })
	return true
end

-- Nullifier hold (owner 2026-12-12): the target is held in place. Players: the owning client pins horizontal movement
-- and refuses jump / vault / grapple / dash until CC_HeldUntil (character attribute, server time); dummies stop their
-- patrol. Only after a successful (non-immune) Disrupt.
function CC.Hold(a, seconds: number, src, cause: string): boolean
	if not CC.Alive(a) or seconds <= 0 then
		return false
	end
	a.heldUntil = now() + seconds
	a.model:SetAttribute("CC_HeldUntil", a.heldUntil)
	if a.player then
		ctx.fireTo(a.player, "cc_status", { kind = "held", untilT = a.heldUntil, cause = cause })
	end
	ctx.log({ kind = "held", target = a.name, by = src and src.name, cause = cause, secs = seconds })
	return true
end

-- knockback: the owning client applies it through Movement (players); dummies are displaced by the server
function CC.Knock(a, vel: Vector3, src, cause: string): boolean
	if not CC.Alive(a) then
		return false
	end
	local t = now()
	if t < a.knockUntil then
		ctx.log({ kind = "knock_immune", target = a.name, cause = cause })
		return false
	end
	a.knockUntil = t + ClassKit.Shockwave.KnockImmune
	local h = Vector3.new(vel.X, 0, vel.Z)
	CC.OpenLaunch(a, h.Magnitude + 8, math.max(0, vel.Y) + 8, 1.5)
	if a.player then
		ctx.fireTo(a.player, "cc_knock", { v = vel, cause = cause })
	else
		local root = CC.Root(a)
		if root and not a.model:GetAttribute("CR_MoveA") then
			-- static dummy: slide it along the push (bounded), then home again after 1.6 s
			a.home = a.home or a.model:GetPivot()
			local off = h * 0.35
			a.model:PivotTo(a.model:GetPivot() + Vector3.new(off.X, 0, off.Z))
			local token = {}
			a.homeToken = token
			task.delay(1.6, function()
				if a.homeToken == token and a.home and a.model.Parent then
					a.model:PivotTo(a.home)
					a.home = nil
				end
			end)
		end
	end
	ctx.fireAll("cc_fx", { kind = "knock", model = a.model, v = vel })
	ctx.log({ kind = "knock", target = a.name, by = src and src.name, cause = cause, h = h.Magnitude, up = vel.Y })
	return true
end

-- a server-opened speed window (launches / knockbacks): the speed monitor accepts these caps until untilT
-- v1.1 fix (directive 2026-12-02): v1 extended launchUntil BEFORE testing whether the old window was still open, so
-- the test was always true and a new, weaker launch inherited a stale higher cap (and, extended, kept it for its whole
-- window). Rules now: every launch is its own window { untilT, h, v }; expired windows are dropped; while windows
-- overlap the monitor allows the LARGEST cap among the windows still open, and each cap ends at its own expiry (a strong
-- window never lives on inside a later weak one). Nothing raises the normal caps.
local function pruneLaunches(a, t: number)
	local keep = {}
	for _, w in a.launches do
		if t < w.untilT then
			table.insert(keep, w)
		end
	end
	a.launches = keep
end

function CC.OpenLaunch(a, hcap: number, vcap: number, seconds: number)
	local t = now()
	pruneLaunches(a, t)
	table.insert(a.launches, { untilT = t + seconds, h = hcap, v = vcap })
end

-- (Studio tests) the launch caps the monitor would use right now: h, v, number of open windows
function CC.LaunchCaps(a): (number?, number?, number)
	local t = now()
	pruneLaunches(a, t)
	local h, v = nil, nil
	for _, w in a.launches do
		h = math.max(h or 0, w.h)
		v = math.max(v or 0, w.v)
	end
	return h, v, #a.launches
end

function CC.SpeedWindow(p: Player): (number?, number?)
	local a = CC.ByPlayer(p)
	if not a then
		return nil, nil
	end
	local h, v = CCKit.SpeedCaps(a)
	local oh, ov = CCOverclock.SpeedCaps(a) -- Overclock run / jump buffs, slot 2 tether
	if oh then
		h = math.max(h or 0, oh)
		v = math.max(v or 0, ov)
	end
	local lh, lv = CC.LaunchCaps(a)
	if lh then
		h = math.max(h or 0, lh)
		v = math.max(v or 0, lv)
	end
	return h, v
end

---------------------------------------------------------------------------------------------------------- damage
local function eliminate(a, src, cause: string)
	a.alive = false
	a.hp = 0
	a.heldUntil = 0
	a.model:SetAttribute("CC_HeldUntil", nil)
	publishHp(a)
	CCKit.Cleanup(a, "eliminated")
	CCOverclock.OnElim(a, src, cause) -- killstreak credit / reset (after the victim is marked dead)
	ctx.fireAll("cc_kill", { victim = a.model, by = src and src.model, cause = cause })
	ctx.log({ kind = "elim", target = a.name, by = src and src.name, cause = cause })
	if not a.player then
		-- dummies come back after a short pause (test targets)
		task.delay(2.5, function()
			if actors[a.model] == a and a.model.Parent then
				a.alive = true
				a.hp = a.max
				CCOverclock.OnRevive(a)
				a.disruptUntil, a.immuneUntil, a.reDisruptUntil = 0, 0, 0
				a.heldUntil = 0
				a.model:SetAttribute("CC_HeldUntil", nil)
				publishStatus(a)
				publishHp(a)
			end
		end)
	end
end

-- the ONE damage path. opts: { head: bool, explosive: bool, self: bool, at: Vector3? }. Returns the applied damage.
function CC.Damage(a, amount: number, src, cause: string, opts): number
	opts = opts or {}
	if not CC.Alive(a) or amount <= 0 or amount ~= amount then
		return 0
	end
	if src and src ~= a and not CC.Enemies(src, a) then
		return 0 -- no friendly fire
	end
	local t = now()
	if t < a.immuneUntil then
		if src and src.player then
			ctx.fireTo(src.player, "cc_hit", { target = a.model, dmg = 0, immune = true })
		end
		ctx.log({ kind = "dmg_immune", target = a.name, cause = cause, amount = amount })
		return 0
	end
	if opts.explosive then
		-- explosive stacking cap: total explosive damage within ChainWindow is capped per target
		local X = ClassKit.Explosion
		local sum = 0
		local keep = {}
		for _, c in a.chain do
			if t - c.t <= X.ChainWindow then
				sum += c.d
				table.insert(keep, c)
			end
		end
		a.chain = keep
		local room = math.max(0, X.ChainCap - sum)
		if amount > room then
			ctx.log({ kind = "chain_cap", target = a.name, cause = cause, want = amount, got = room })
			amount = room
		end
		if amount <= 0 then
			return 0
		end
		table.insert(a.chain, { t = t, d = amount })
	end
	amount *= CCOverclock.DamageScale(a) -- Overclock damage resistance (5 %)
	local before = a.hp
	a.hp = math.max(0, a.hp - amount)
	a.lastDamage = t
	publishHp(a)
	local applied = before - a.hp
	local killed = a.hp <= 0
	if src and src.player and src ~= a then
		ctx.fireTo(src.player, "cc_hit", { target = a.model, dmg = math.floor(applied + 0.5), head = opts.head == true, kill = killed, cause = cause })
	end
	if a.player then
		ctx.fireTo(a.player, "cc_hurt", { dmg = applied, from = opts.at or (src and CC.Root(src) and CC.Root(src).Position), cause = cause })
	end
	ctx.log({ kind = "dmg", target = a.name, by = src and src.name, cause = cause, dmg = applied, head = opts.head == true, hp = a.hp, explosive = opts.explosive == true })
	if killed then
		eliminate(a, src, cause)
	end
	return applied
end

-- line-of-sight blocker for explosions: anchored solid world geometry between the blast and the body point
local losParams = RaycastParams.new()
losParams.FilterType = Enum.RaycastFilterType.Exclude
local function blastClear(from: Vector3, to: Vector3, ignore: { Instance }): boolean
	losParams.FilterDescendantsInstances = ignore
	local d = to - from
	if d.Magnitude < 1.5 then
		return true
	end
	local hit = workspace:Raycast(from, d.Unit * (d.Magnitude - 0.5), losParams)
	return hit == nil
end

function CC.IgnoreList(): { Instance }
	local list = { CCKit.Folder() }
	for m in actors do
		table.insert(list, m)
	end
	local fx = workspace:FindFirstChild("CoreRoundFx")
	if fx then
		table.insert(list, fx)
	end
	return list
end

-- an explosion: damage with linear falloff + line of sight, knockback, structure damage, gadget destruction (no chains)
-- opts: { minFrac, selfScale, direct: actor?, directBonus, structCat, structDamage, gadgetSource }
function CC.Explode(pos: Vector3, radius: number, damage: number, src, cause: string, opts)
	opts = opts or {}
	local X = ClassKit.Explosion
	local ignore = CC.IgnoreList()
	local hits = 0
	for _, a in actors do
		if CC.Alive(a) and (a == src or not src or CC.Enemies(src, a)) then
			local v = CC.Volumes(a, nil)
			if v then
				local bp, d = CCHit.Nearest(pos, v)
				if d <= radius and blastClear(pos, bp, ignore) then
					local k = 1 - (1 - (opts.minFrac or 0.2)) * math.clamp(d / radius, 0, 1)
					local dmg = damage * k
					if a == opts.direct then
						dmg += opts.directBonus or 0
					end
					if a == src then
						dmg *= opts.selfScale or 0
					end
					if dmg > 0 then
						local got = CC.Damage(a, dmg, src, cause, { explosive = true, self = a == src, at = pos })
						if got > 0 then
							hits += 1
						end
						local root = CC.Root(a)
						if root and a ~= src then
							local away = root.Position - pos
							local flat = Vector3.new(away.X, 0, away.Z)
							local dir = if flat.Magnitude > 0.1 then flat.Unit else Vector3.zero
							local mag = math.min(X.MaxKnock, dmg * X.KnockPerDamage)
							if mag > 6 then
								CC.Knock(a, dir * mag + Vector3.new(0, X.KnockUp, 0), src, cause)
							end
						end
					end
				end
			end
		end
	end
	local structs = CCDestruct.Area(pos, radius, opts.structDamage or damage * 2, opts.structCat or "explosive", src and src.name)
	local gadgets = CCKit.Blast(pos, radius, src, cause)
	ctx.fireAll("cc_boom", { pos = pos, radius = radius, cause = cause })
	ctx.log({ kind = "explode", cause = cause, by = src and src.name, hits = hits, structs = structs, gadgets = gadgets, pos = pos })
	return hits
end

---------------------------------------------------------------------------------------------------------- reveal
-- tracking reveals go ONLY to players on the thrower's team, and a warning goes to each revealed player
function CC.Reveal(src, targets: { any }, seconds: number)
	local team = CC.Team(src)
	local models = {}
	local untilT = now() + seconds
	for _, a in targets do
		table.insert(models, a.model)
		if a.player then
			ctx.fireTo(a.player, "cc_scanned", { untilT = untilT })
		end
	end
	for _, p in Players:GetPlayers() do
		local pa = CC.ByPlayer(p)
		if p == src.player or (pa and team ~= "" and CC.Team(pa) == team) then
			ctx.fireTo(p, "cc_reveal", { models = models, untilT = untilT })
		end
	end
	ctx.log({ kind = "reveal", by = src.name, team = team, n = #models })
end

---------------------------------------------------------------------------------------------------------- lifecycle
function CC.OnCharacter(p: Player, c: Model)
	if not ENABLED then
		return
	end
	local old = CC.ByPlayer(p)
	if old and old.model ~= c then
		CCKit.Cleanup(old, "respawn")
	end
	CC.Register(c, p)
	CCOverclock.OnCharacter(p)
	ctx.log({ kind = "cc_spawn", player = p.Name, class = classOf(c, p) })
end

function CC.OnDied(p: Player)
	local a = CC.ByPlayer(p)
	if a then
		a.alive = false
		CCKit.Cleanup(a, "died")
		CCOverclock.CleanupActor(a, "died")
	end
	CCOverclock.OnDied(p) -- any death ends the streak and Overclock
end

function CC.OnLeave(p: Player)
	for m, a in actors do
		if a.player == p then
			CCKit.Cleanup(a, "left")
			CCOverclock.CleanupActor(a, "left")
			actors[m] = nil
		end
	end
	CCKit.ForgetOwner(p)
	CCOverclock.OnLeave(p)
end

-- class / preset change (yard only): new health pool and weapon, gadgets cleaned up
local function onClassChange(p: Player)
	local a = CC.ByPlayer(p)
	if not a then
		return
	end
	CCKit.Cleanup(a, "class_change")
	CCOverclock.OnClassChange(p) -- a kit change does not keep a streak
	a.class = classOf(a.model, p)
	a.max = ClassKit.Health[a.class]
	a.hp = a.max
	CCWeapons.Reset(a)
	CCKit.ResetActor(a)
	publishHp(a)
	ctx.log({ kind = "cc_class", player = p.Name, class = a.class })
end

function CC.OnPlayerAdded(p: Player)
	if not ENABLED then
		return
	end
	p:GetAttributeChangedSignal("MF_Class"):Connect(function()
		onClassChange(p)
	end)
	p:GetAttributeChangedSignal("MF_Preset"):Connect(function()
		onClassChange(p)
	end)
end

---------------------------------------------------------------------------------------------------------- requests
type Bucket = { n: number, t: number }
local buckets: { [Player]: Bucket } = {}
local function allow(p: Player, cost: number): boolean
	local b = buckets[p]
	local t = os.clock()
	if not b then
		b = { n = 0, t = t }
		buckets[p] = b
	end
	b.n = math.max(0, b.n - (t - b.t) * 40)
	b.t = t
	if b.n + cost > 40 then
		return false
	end
	b.n += cost
	return true
end

function CC.Refuse(p: Player, op: string, n: any, why: string)
	ctx.fireTo(p, "cc_refuse", { op = op, n = n, why = why })
	ctx.log({ kind = "cc_refuse", player = p.Name, op = op, why = why })
end

local function vec(v: any): Vector3?
	if typeof(v) == "Vector3" and v.X == v.X and v.Y == v.Y and v.Z == v.Z and v.Magnitude < 1e5 then
		return v
	end
	return nil
end
CC.Vec = vec

function CC.Handle(p: Player, op: string, payload: { [string]: any }): boolean
	if not ENABLED then
		return false
	end
	if not allow(p, if op == "cc_fire" then 1 else 2) then
		ctx.log({ kind = "cc_rate", player = p.Name, op = op })
		return true
	end
	local a = CC.ByPlayer(p)
	if op == "cc_dev" then
		if not MoveFoundation.DevAuthorized(p) then
			CC.Refuse(p, op, nil, "not_authorized")
			return true
		end
		if CCOverclock.Dev(p, payload) then
			return true
		end
		if payload.op == "reset" then
			CC.ResetYard()
		elseif payload.op == "heal" and a then
			a.hp = a.max
			publishHp(a)
		elseif payload.op == "tune" and TuneLab.Enabled() then
			-- Combat Tuning Lab: set (value) or reset (no value) one catalogued value; unknown names / bad values refused
			local r = typeof(payload.attr) == "string" and TuneLab.Index()[payload.attr]
			if not r then
				CC.Refuse(p, op, nil, "tune_unknown")
				return true
			end
			local v = if payload.value == nil then nil else TuneLab.Clean(r, payload.value)
			if payload.value ~= nil and v == nil then
				CC.Refuse(p, op, nil, "tune_value")
				return true
			end
			workspace:SetAttribute(r.attr, if v ~= nil and v ~= r.default then v else nil)
			ctx.log({ kind = "tune", player = p.Name, attr = r.attr, value = v or "default" })
		elseif payload.op == "tune_reset_all" and TuneLab.Enabled() then
			for attr in TuneLab.Index() do
				workspace:SetAttribute(attr, nil)
			end
			ctx.log({ kind = "tune_reset_all", player = p.Name })
		elseif payload.op == "tune_ads" then
			-- v1.3 gunplay lab A/B: ADS transition time per weapon (nil / out of range clears the override)
			local w = typeof(payload.weapon) == "string" and ClassKit.Weapons[payload.weapon]
			local s = payload.seconds
			if w then
				local ok = typeof(s) == "number" and s == s and s >= 0.05 and s <= 0.5
				workspace:SetAttribute("CC_TuneAds_" .. w.id, if ok then math.floor(s * 1000 + 0.5) / 1000 else nil)
				ctx.log({ kind = "tune_ads", player = p.Name, weapon = w.id, seconds = if ok then s else "default" })
			end
		end
		return true
	end
	if not a or not CC.Alive(a) then
		CC.Refuse(p, op, payload.n, "dead")
		return true
	end
	if op == "cc_oc" then
		CCOverclock.Handle(a, payload)
	elseif op == "cc_fire" and CCOverclock.Crashing(a) then
		CC.Refuse(p, op, payload.n, "crash") -- no weapon during the committed Seismic crash
	elseif op == "cc_fire" or op == "cc_reload" or op == "cc_ads" then
		CCWeapons.Handle(a, op, payload)
	else
		CCKit.Handle(a, op, payload)
	end
	return true
end

function CC.ResetYard()
	local n = CCDestruct.Reset()
	CCOverclock.ResetAll("round") -- a round transition keeps no streak
	CCKit.ClearAll("reset")
	for _, a in actors do
		a.hp = a.max
		a.alive = true
		a.disruptUntil, a.immuneUntil, a.reDisruptUntil, a.knockUntil = 0, 0, 0, 0
		a.chain = {}
		if a.home then
			a.model:PivotTo(a.home)
			a.home = nil
		end
		CCWeapons.Reset(a)
		CCKit.ResetActor(a)
		publishStatus(a)
		publishHp(a)
	end
	ctx.log({ kind = "reset_yard", breakables = n })
	return n
end

---------------------------------------------------------------------------------------------------------- update
local teleTimer, teleAt = 0, {} :: { [Player]: number }
function CC.Update(dt: number)
	if not ENABLED then
		return
	end
	local t = now()
	-- dummies join as actors (class from CC_Class; health per class)
	for m, e in CoreCombat.All() do
		if not e.player and not actors[m] and m:GetAttribute("CR_Dummy") == true then
			CC.Register(m, nil)
		end
	end
	for _, a in actors do
		-- regeneration after a delay without damage
		if CC.Alive(a) and a.hp < a.max and t - a.lastDamage >= ClassKit.Regen.Delay then
			a.hp = math.min(a.max, a.hp + ClassKit.Regen.PerSecond * dt)
			publishHp(a)
		elseif a.player then
			-- the Humanoid is the player's visible health: keep it equal to the server value (no default regen script)
			local hum = a.model:FindFirstChildOfClass("Humanoid")
			if hum and hum.Health > 0 and math.abs(hum.Health - a.hp) > 0.5 then
				hum.Health = a.hp
			end
		end
	end
	CCWeapons.Update(dt)
	CCKit.Update(dt)
	CCOverclock.Update(dt)
	-- Class Test Yard teleport pads (CollectionService tag CC_Teleport, attribute CC_To): server moves the character
	teleTimer += dt
	if teleTimer >= 0.2 then
		teleTimer = 0
		for _, pad in game:GetService("CollectionService"):GetTagged("CC_Teleport") do
			local dest = pad:GetAttribute("CC_To")
			if pad:IsA("BasePart") and typeof(dest) == "Vector3" then
				for _, p in Players:GetPlayers() do
					local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
					if root and (teleAt[p] or 0) < t then
						local rel = pad.CFrame:PointToObjectSpace(root.Position)
						if math.abs(rel.X) <= pad.Size.X / 2 and math.abs(rel.Z) <= pad.Size.Z / 2 and rel.Y >= -1 and rel.Y <= 6 then
							teleAt[p] = t + 2
							root.AssemblyLinearVelocity = Vector3.zero
							p.Character:PivotTo(CFrame.new(dest) * (root.CFrame - root.CFrame.Position))
							ctx.log({ kind = "cc_teleport", player = p.Name, to = pad.Name })
						end
					end
				end
			end
		end
	end
	for p in buckets do
		if not p.Parent then
			buckets[p] = nil
		end
	end
end

function CC.Init(c)
	ENABLED = CoreConfig.ClassCombat()
	if not ENABLED then
		return
	end
	ctx = c
	CCDestruct.Init({ fire = ctx.fireAll, log = ctx.log })
	CCWeapons.Init(CC, ctx)
	CCKit.Init(CC, ctx)
	CCOverclock.Init(CC, ctx)
	CC.OC = CCOverclock
	-- players who joined before Init (the Core Round entry connects players first)
	for _, p in Players:GetPlayers() do
		CC.OnPlayerAdded(p)
		if p.Character then
			CC.OnCharacter(p, p.Character)
		end
	end
	ctx.log({ kind = "cc_boot" })
	print("[ClassCombat] Three-Class Combat Prototype v1 server running")
end

function CC.Enabled(): boolean
	return ENABLED
end

-- Studio-only test API (ServerStorage.ClassCombatTest)
function CC.Test(op: string, a1: any, a2: any, a3: any): any
	if op == "Actors" then
		local out = {}
		for _, a in actors do
			out[a.name] = { class = a.class, hp = a.hp, max = a.max, alive = CC.Alive(a), disrupted = CC.Disrupted(a), immune = now() < a.immuneUntil, team = CC.Team(a), weapon = CCWeapons.State(a), kit = CCKit.State(a) }
		end
		return out
	elseif op == "Reset" then
		return CC.ResetYard()
	elseif op == "Breakables" then
		return CCDestruct.Stats()
	elseif op == "SetHp" then
		for _, a in actors do
			if a.name == a1 then
				a.hp = a2
				publishHp(a)
				return true
			end
		end
		return false
	elseif op == "Shots" then
		return CCWeapons.ShotLog(a1)
	elseif op == "Kit" then
		return CCKit.Test(a1, a2, a3)
	elseif op == "OC" then -- Killstreak & Overclock: OC <op> <a> <b> (packed in a table for a third value)
		return CCOverclock.Test(a1, a2, a3 and a3.a, a3 and a3.b)
	elseif op == "Launch" then -- v1.1 speed-window test: Launch(name, hcap, vcap, seconds) opens one; Launch(name) reads
		for _, a in actors do
			if a.name == a1 then
				if a2 then
					CC.OpenLaunch(a, a2, a3 and a3.v or a2, a3 and a3.s or 1)
				end
				local h, v, n = CC.LaunchCaps(a)
				local sh, sv
				if a.player then
					sh, sv = CC.SpeedWindow(a.player)
				end
				return { h = h, v = v, n = n, windowH = sh, windowV = sv }
			end
		end
		return false
	end
	return "unknown"
end

return CC
