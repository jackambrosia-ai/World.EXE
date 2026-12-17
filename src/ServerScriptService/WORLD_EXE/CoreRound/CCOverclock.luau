--!nonstrict
-- CCOverclock (KILLSTREAK & OVERCLOCK v1, server, owner directive 2026-12-16). Part of ClassCombat (same actors, the
-- same single damage path, the same "the owning client applies its own forced movement on the server's command, inside
-- a server-opened speed window" rule as CC.Knock). Tuning: ClassKit.Overclock / OcGrapple / GravityLock / SeismicLeap.
--
-- The server decides: streak credit, activation and removal, ability permission, cooldowns, targets, range and line of
-- sight, every damage number, the size and direction of every enemy displacement, and when a forced state ends.
--   Killstreak   N (default 6) credited eliminations of ENEMY PLAYERS in one life -> Overclock until death / round end.
--   Buffs        ground speed x1.10 and jump apex x1.15 (applied by the owner's Locomotion from Player.OC_Active; the
--                speed monitor's caps follow), incoming damage x0.95 (CC.Damage).
--   Light        Dual Grapple: slot 2 tether on a surface, and either slot on an enemy (pull + momentum transfer).
--   Medium       Gravity Lock: Overclocked Shockwave suspends the enemies it catches; one can be held and thrown.
--   Heavy        Seismic Leap: charged leap; a deliberate crash resolves one radial hit. Rampage is unchanged.
-- Requests: cc_oc { op = ... } (routed by ClassCombat.Handle; the actor is alive). Events: cc_oc { kind = ... } to one
-- player, cc_fx { kind = "oc_*" / "gl_*" / "leap_*" } to everyone (presentation only).
-- Published: Player OC_Streak, OC_Need, OC_Active, OC_G2ReadyAt, OC_LeapReadyAt, OC_LeapState, OC_GLFieldUntil,
--   OC_GLHoldUntil; Character OC_SuspendUntil, OC_SuspendBy, OC_HoldPt, OC_TetheredUntil; dummies OC_Forced.
-- Dummies are kinematic (CoreDummies pivots them), so their forced movement is a small server simulation here.
local RunService = game:GetService("RunService")

local CoreRound = game:GetService("ReplicatedStorage"):WaitForChild("WORLD_EXE"):WaitForChild("CoreRound")
local CoreConfig = require(CoreRound:WaitForChild("CoreConfig"))
local ClassKit = require(CoreRound:WaitForChild("ClassKit"))
local MoveFoundation = require(script.Parent:WaitForChild("MoveFoundation"))
local CCDestruct = require(script.Parent:WaitForChild("CCDestruct"))

local O = {}
local CC, ctx
local STUDIO = RunService:IsStudio()

local function now(): number
	return workspace:GetServerTimeNow()
end
local function vec(v: any): Vector3?
	if typeof(v) == "Vector3" and v.X == v.X and v.Y == v.Y and v.Z == v.Z and v.Magnitude < 1e5 then
		return v
	end
	return nil
end

---------------------------------------------------------------------------------------------------------- state
-- per player (one life): streak + the cooldowns that belong to Overclock
local st = {}
local function S(p)
	local s = st[p]
	if not s then
		s = { streak = 0, active = false, g2Ready = 0, leapReady = 0, t2EndT = -100 }
		st[p] = s
	end
	return s
end

-- per actor: tethers (as caster), suspension (as target), leap
local function ocOf(a)
	local o = a.oc
	if not o then
		o = { tether = {}, tetherImmune = 0, glImmune = 0 }
		a.oc = o
	end
	return o
end

local function need(): number
	return math.max(1, math.floor(ClassKit.Overclock.Kills + 0.5))
end

local function publish(p)
	if typeof(p) ~= "Instance" then
		return -- test stubs
	end
	local s = S(p)
	p:SetAttribute("OC_Streak", s.streak)
	p:SetAttribute("OC_Need", need())
	p:SetAttribute("OC_Active", s.active)
	p:SetAttribute("OC_G2ReadyAt", s.g2Ready)
	p:SetAttribute("OC_LeapReadyAt", s.leapReady)
end

function O.Active(a): boolean
	local p = a and a.player
	return p ~= nil and st[p] ~= nil and st[p].active == true
end

local losP = RaycastParams.new()
losP.FilterType = Enum.RaycastFilterType.Exclude
local function ray(from: Vector3, dir: Vector3): RaycastResult?
	losP.FilterDescendantsInstances = CC.IgnoreList()
	return workspace:Raycast(from, dir, losP)
end
local function clear(from: Vector3, to: Vector3): boolean
	local d = to - from
	if d.Magnitude < 1 then
		return true
	end
	return ray(from, d.Unit * (d.Magnitude - 0.5)) == nil
end

local function halfH(a): number
	local root = CC.Root(a)
	local hum = a.model:FindFirstChildOfClass("Humanoid")
	return if root and hum then hum.HipHeight + root.Size.Y / 2 else 3
end

local function jumpGravity(): number
	local tt = math.max(0.2, CoreConfig.Tune("Jump3", "Airtime"))
	return math.min(workspace.Gravity, 8 * CoreConfig.Tune("Jump3", "Height") / (tt * tt))
end

---------------------------------------------------------------------------------------------------------- forced bodies
-- Dummies: a kinematic body { v, flying, locked, home, restAt, onImpact }. Players: the owning client moves itself.
local bodies = {}
local thrown = {} -- players thrown by Gravity Lock, waiting for their impact: [actor] = { t0, speed, cb }

local function body(o)
	local b = bodies[o]
	if not b then
		b = { v = Vector3.zero, flying = false, locked = false, home = nil, restAt = nil }
		if not o.model:GetAttribute("CR_MoveA") then
			b.home = o.home or o.model:GetPivot()
		end
		bodies[o] = b
		o.model:SetAttribute("OC_Forced", true) -- CoreDummies pauses the patrol
	end
	b.restAt = nil
	return b
end

local function moveDummy(o, to: Vector3)
	local root = CC.Root(o)
	if root then
		o.model:PivotTo(o.model:GetPivot() + (to - root.Position))
	end
end

-- a one-off launch (throw / crash knockback). Bypasses the Shockwave knock immunity: these are Overclock effects with
-- their own bounds. onImpact runs once when the body next hits something (dummies: the sim; players: speed drop / floor).
function O.Launch(o, vel: Vector3, src, cause: string, onImpact)
	if not CC.Alive(o) then
		return
	end
	local h = Vector3.new(vel.X, 0, vel.Z).Magnitude
	if o.player then
		CC.OpenLaunch(o, h + 10, math.max(0, vel.Y) + 10, 2)
		ctx.fireTo(o.player, "cc_knock", { v = vel, cause = cause })
		if onImpact then
			thrown[o] = { t0 = now(), speed = vel.Magnitude, cb = onImpact }
		end
	else
		local b = body(o)
		b.v = vel
		b.flying = true
		b.onImpact = onImpact
	end
	ctx.fireAll("cc_fx", { kind = "knock", model = o.model, v = vel })
	ctx.log({ kind = "oc_launch", target = o.name, by = src and src.name, cause = cause, h = h, up = vel.Y })
end

local function stepBodies(dt: number)
	local t = now()
	local g = jumpGravity()
	for o, b in bodies do
		local root = CC.Root(o)
		if not root or not o.model.Parent then
			bodies[o] = nil
		elseif b.flying and not b.locked then
			b.v -= Vector3.new(0, g * dt, 0)
			local pos = root.Position
			local step = b.v * dt
			local hh = halfH(o)
			local hitSomething = false
			if step.Magnitude > 1e-3 then
				local r = ray(pos, step.Unit * (step.Magnitude + 1.4))
				if r and r.Normal.Y < 0.6 then
					-- wall / ceiling: stop the part of the motion that goes into it, lose half the rest
					local n = r.Normal
					b.v = (b.v - n * math.min(0, b.v:Dot(n))) * 0.5
					hitSomething = true
				else
					pos += step
				end
			end
			local down = ray(pos, Vector3.new(0, -(hh + 0.15), 0))
			if down and b.v.Y <= 0 then
				pos = down.Position + Vector3.new(0, hh, 0)
				b.flying = false
				b.v = Vector3.zero
				b.restAt = t + 2
				hitSomething = true
			elseif pos.Y < -200 then
				b.flying = false
				b.restAt = t
			end
			moveDummy(o, pos)
			if hitSomething and b.onImpact then
				local cb = b.onImpact
				b.onImpact = nil
				cb()
			end
		elseif not b.flying and not b.locked then
			b.restAt = b.restAt or (t + 2)
			if t >= b.restAt then
				if b.home and o.model.Parent then
					o.model:PivotTo(b.home)
				end
				o.model:SetAttribute("OC_Forced", nil)
				bodies[o] = nil
			end
		end
	end
	for o, th in thrown do
		local root = CC.Root(o)
		local hum = o.model:FindFirstChildOfClass("Humanoid")
		if not root or not hum or not CC.Alive(o) or t - th.t0 > 3 then
			thrown[o] = nil
		elseif t - th.t0 > 0.25 and (root.AssemblyLinearVelocity.Magnitude < th.speed * 0.45 or hum.FloorMaterial ~= Enum.Material.Air) then
			thrown[o] = nil
			th.cb()
		end
	end
end

---------------------------------------------------------------------------------------------------------- Light: tethers
local endTether

local function setSlotReady(a, slot: number, t: number)
	local p = a.player
	if slot == 1 then
		MoveFoundation.SetGrappleReady(p, t)
	else
		S(p).g2Ready = t
		publish(p)
	end
end

function endTether(a, slot: number, why: string)
	local oc = ocOf(a)
	local tw = oc.tether[slot]
	if not tw then
		return
	end
	oc.tether[slot] = nil
	local t = now()
	local G = ClassKit.OcGrapple
	if tw.kind == "enemy" then
		local o = tw.target
		local oo = ocOf(o)
		if oo.tetheredBy == a then
			oo.tetheredBy = nil
			oo.tetherImmune = t + G.EnemyImmune
			o.model:SetAttribute("OC_TetheredUntil", nil)
		end
		local b = bodies[o]
		if b then
			b.locked = false
			b.flying = true -- keeps the velocity the cable gave it
		end
		if a.player then
			setSlotReady(a, slot, t + G.EnemyCooldown)
		end
	else
		if a.player then
			S(a.player).t2EndT = t
			setSlotReady(a, slot, t + (if why == "miss" then G.MissCooldown2 else G.Cooldown2))
		end
	end
	ctx.fireAll("cc_fx", { kind = "oc_tether", model = a.model, slot = slot, on = false, why = why })
	ctx.log({ kind = "oc_tether_end", player = a.name, slot = slot, tether = tw.kind, why = why, secs = t - tw.t0, peak = tw.peak })
end

local function lightOk(a): boolean
	local kit = CC.Kit(a)
	return kit ~= nil and kit.spec == "grapple" and O.Active(a)
end

local function slotFree(a, slot: number, t: number): (boolean, string?)
	local oc = ocOf(a)
	if oc.tether[slot] then
		return false, "active"
	end
	if slot == 2 and t < S(a.player).g2Ready - 0.1 then
		return false, "cooldown"
	end
	return true, nil
end

local function tetherEnemy(a, payload)
	local t = now()
	local G = ClassKit.OcGrapple
	local slot = payload.slot
	if slot ~= 1 and slot ~= 2 then
		return "slot"
	end
	if not lightOk(a) then
		return "no_overclock"
	end
	local ok, why = slotFree(a, slot, t)
	if not ok then
		return why
	end
	local o = typeof(payload.target) == "Instance" and CC.Get(payload.target)
	if not o or o == a or not CC.Alive(o) or not CC.Enemies(a, o) then
		return "target"
	end
	local oo = ocOf(o)
	if oo.tetheredBy ~= nil then
		return "target_busy"
	end
	if t < oo.tetherImmune then
		return "target_immune"
	end
	local ra, ro = CC.Root(a), CC.Root(o)
	if not ra or not ro then
		return "target"
	end
	local dist = (ro.Position - ra.Position).Magnitude
	if dist > CoreConfig.Tune("Grapple", "Range") + CoreConfig.Tune("Grapple", "ServerRangeSlack") + 6 then
		return "range"
	end
	if not clear(ra.Position + Vector3.new(0, 1.2, 0), ro.Position) then
		return "blocked"
	end
	if slot == 1 and not MoveFoundation.TakeShot(a.player) then
		return "no_shot" -- slot 1 latches an enemy only out of a server-accepted grapple shot (its cooldown and checks)
	end
	ocOf(a).tether[slot] = { kind = "enemy", target = o, t0 = t, lastLos = t, acc = 1, peak = 0 }
	oo.tetheredBy = a
	o.model:SetAttribute("OC_TetheredUntil", t + G.EnemySeconds)
	setSlotReady(a, slot, t + 600) -- busy until the cable lets go (then the real cooldown)
	if not o.player then
		local b = body(o)
		b.locked = false
	else
		ctx.fireTo(o.player, "cc_oc", { kind = "tethered", by = a.model, untilT = t + G.EnemySeconds })
	end
	ctx.fireAll("cc_fx", { kind = "oc_tether", model = a.model, slot = slot, on = true, target = o.model })
	ctx.log({ kind = "oc_tether", player = a.name, slot = slot, tether = "enemy", target = o.name, dist = dist })
	return nil
end

local function tetherEnv(a, payload)
	local t = now()
	if payload.slot ~= 2 then
		return "slot"
	end
	if not lightOk(a) then
		return "no_overclock"
	end
	local ok, why = slotFree(a, 2, t)
	if not ok then
		return why
	end
	local point = vec(payload.point)
	local root = CC.Root(a)
	if not point or not root then
		return "bad"
	end
	local from = root.Position + Vector3.new(0, 1.2, 0)
	local d = point - from
	if d.Magnitude > CoreConfig.Tune("Grapple", "Range") + CoreConfig.Tune("Grapple", "ServerRangeSlack") + 6 then
		return "range"
	end
	-- the server's own ray must find a solid, anchored, grappleable surface at the point
	local r = if d.Magnitude > 0.5 then ray(from, d.Unit * (d.Magnitude + 2)) else nil
	if not r or (r.Position - point).Magnitude > CoreConfig.Tune("Grapple", "ServerPointTolerance") + 2 then
		return "no_surface"
	end
	local inst = r.Instance
	if not inst:IsA("BasePart") or not inst.CanCollide or not inst.Anchored or inst:GetAttribute("MF_NoGrapple") == true then
		return "surface"
	end
	ocOf(a).tether[2] = { kind = "env", point = r.Position, t0 = t, peak = 0 }
	setSlotReady(a, 2, t + 600)
	ctx.fireAll("cc_fx", { kind = "oc_tether", model = a.model, slot = 2, on = true, point = r.Position })
	ctx.log({ kind = "oc_tether", player = a.name, slot = 2, tether = "env", dist = d.Magnitude })
	return nil
end

local function stepTethers(dt: number)
	local t = now()
	local G = ClassKit.OcGrapple
	for _, a in CC.Actors do
		local oc = a.oc
		if oc and next(oc.tether) ~= nil then
			for slot, tw in oc.tether do
				if not CC.Alive(a) or not lightOk(a) then
					endTether(a, slot, "caster")
				elseif tw.kind == "env" then
					if t - tw.t0 > G.MaxSeconds2 + 0.5 then
						endTether(a, slot, "time")
					end
				else
					local o = tw.target
					local ra, ro = CC.Root(a), CC.Root(o)
					if not CC.Alive(o) or not ra or not ro then
						endTether(a, slot, "target_dead")
					elseif t - tw.t0 > G.EnemySeconds then
						endTether(a, slot, "time")
					else
						local rel = ra.Position - ro.Position
						local dist = rel.Magnitude
						if clear(ra.Position + Vector3.new(0, 1.2, 0), ro.Position) then
							tw.lastLos = t
						end
						if dist < G.EnemyNear then
							endTether(a, slot, "near")
						elseif dist > G.EnemyBreak then
							endTether(a, slot, "far")
						elseif t - tw.lastLos > G.EnemyLosGrace then
							endTether(a, slot, "blocked")
						else
							tw.acc += dt
							if tw.acc >= 1 / 15 then
								tw.acc = 0
								-- cable tension on the enemy: toward the Light. Base reel + the Light's speed AWAY from the
								-- enemy along the cable (momentum transfer), bounded.
								local dir = rel.Unit
								local sep = math.max(0, ra.AssemblyLinearVelocity:Dot(dir))
								local along = math.min(G.EnemyMaxSpeed, G.EnemyReel + G.EnemyTransfer * sep)
								tw.peak = math.max(tw.peak, along)
								tw.lastSep = sep
								if o.player then
									CC.OpenLaunch(o, along + 12, along + 12, 0.6)
									ctx.fireTo(o.player, "cc_oc", { kind = "pull", dir = dir, along = along, lift = G.EnemyLift })
								else
									local b = body(o)
									local cur = b.v:Dot(dir)
									if cur < along then
										b.v += dir * (along - cur)
									end
									if not b.flying then
										b.v += Vector3.new(0, G.EnemyLift, 0)
										b.flying = true
									end
								end
							end
						end
					end
				end
			end
		end
	end
end

---------------------------------------------------------------------------------------------------------- Medium: Gravity Lock
local function setSuspendAttrs(o, untilT: number?, by)
	o.model:SetAttribute("OC_SuspendUntil", untilT)
	o.model:SetAttribute("OC_SuspendBy", if untilT and by and by.player then by.player.UserId else nil)
	if not untilT then
		o.model:SetAttribute("OC_HoldPt", nil)
	end
end

local function glPublish(a)
	local p = a.player
	if not p then
		return
	end
	local gl = a.oc and a.oc.gl
	local fieldUntil, holdUntil = 0, 0
	if gl then
		for o in gl.targets do
			local sus = o.oc and o.oc.sus
			if sus and sus.by == a then
				fieldUntil = math.max(fieldUntil, sus.untilT)
				if sus.held then
					holdUntil = sus.untilT
				end
			end
		end
	end
	p:SetAttribute("OC_GLFieldUntil", fieldUntil)
	p:SetAttribute("OC_GLHoldUntil", holdUntil)
end

local function glRelease(o, why: string)
	local oo = ocOf(o)
	local sus = oo.sus
	if not sus then
		return
	end
	oo.sus = nil
	oo.glImmune = now() + ClassKit.GravityLock.Immune
	setSuspendAttrs(o, nil, nil)
	local b = bodies[o]
	if b then
		b.locked = false
		b.flying = true -- falls from where it hung (lands at once when it was on the floor)
	end
	local a = sus.by
	local gl = a.oc and a.oc.gl
	if gl then
		gl.targets[o] = nil
		if gl.held == o then
			gl.held = nil
		end
		glPublish(a)
	end
	ctx.fireAll("cc_fx", { kind = "gl_release", model = o.model, why = why })
	ctx.log({ kind = "gl_release", target = o.name, by = a.name, why = why, secs = now() - sus.t0, held = sus.held == true })
end

-- CCKit.swBlast asks for every enemy its blast reaches: true = suspended (no knockback for this target)
function O.ShockwaveHit(a, o): boolean
	if not O.Active(a) or not CC.Alive(o) then
		return false
	end
	local G = ClassKit.GravityLock
	local t = now()
	local oo = ocOf(o)
	if oo.sus or t < oo.glImmune then
		ctx.log({ kind = "gl_immune", target = o.name, by = a.name })
		return false
	end
	oo.sus = { by = a, t0 = t, untilT = t + G.Suspend, held = false }
	setSuspendAttrs(o, oo.sus.untilT, a)
	if o.player then
		ctx.fireTo(o.player, "cc_oc", { kind = "suspended", untilT = oo.sus.untilT, by = a.model })
	else
		local b = body(o)
		b.locked = true
		b.flying = false
		b.v = Vector3.zero
		b.onImpact = nil
	end
	local oc = ocOf(a)
	oc.gl = oc.gl or { targets = {}, held = nil, aim = Vector3.new(0, 0, -1) }
	oc.gl.targets[o] = true
	glPublish(a)
	ctx.fireAll("cc_fx", { kind = "gl_suspend", model = o.model, by = a.model, untilT = oo.sus.untilT })
	ctx.log({ kind = "gl_suspend", target = o.name, by = a.name })
	return true
end

function O.ShockwaveField(a, pos: Vector3, radius: number)
	if O.Active(a) then
		ctx.fireAll("cc_fx", { kind = "gl_field", model = a.model, pos = pos, radius = radius, seconds = ClassKit.GravityLock.Suspend })
	end
end

local function mediumOk(a): boolean
	local kit = CC.Kit(a)
	return kit ~= nil and kit.spec == "shockwave" and O.Active(a)
end

local function chest(a): Vector3?
	local root = CC.Root(a)
	return root and root.Position + Vector3.new(0, 1.2, 0)
end

local function glSelect(a, payload)
	if not mediumOk(a) then
		return "no_overclock"
	end
	local gl = a.oc and a.oc.gl
	if not gl then
		return "no_field"
	end
	if gl.held then
		return "holding"
	end
	local o = typeof(payload.target) == "Instance" and CC.Get(payload.target)
	local sus = o and o.oc and o.oc.sus
	local t = now()
	if not o or not sus or sus.by ~= a or t >= sus.untilT or not CC.Alive(o) then
		return "target"
	end
	local from, ro = chest(a), CC.Root(o)
	if not from or not ro or not clear(from, ro.Position) then
		return "blocked"
	end
	local G = ClassKit.GravityLock
	sus.held = true
	sus.untilT = t + G.HoldMax
	sus.lastLos = t
	setSuspendAttrs(o, sus.untilT, a)
	gl.held = o
	local dir = vec(payload.dir)
	gl.aim = if dir and dir.Magnitude > 0.5 then dir.Unit else (ro.Position - from).Unit
	glPublish(a)
	if o.player then
		ctx.fireTo(o.player, "cc_oc", { kind = "held", untilT = sus.untilT, by = a.model })
	end
	ctx.fireAll("cc_fx", { kind = "gl_hold", model = o.model, by = a.model, untilT = sus.untilT })
	ctx.log({ kind = "gl_select", target = o.name, by = a.name })
	return nil
end

local function glThrow(a, payload)
	local gl = a.oc and a.oc.gl
	local o = gl and gl.held
	if not o then
		return "not_holding"
	end
	local G = ClassKit.GravityLock
	local dir = vec(payload.dir)
	dir = if dir and dir.Magnitude > 0.5 then dir.Unit else gl.aim
	glRelease(o, "thrown")
	O.Launch(o, dir * G.ThrowSpeed + Vector3.new(0, G.ThrowUp, 0), a, "gravity_throw", function()
		if CC.Alive(o) and G.Stun > 0 then
			CC.Hold(o, G.Stun, a, "gravity_impact")
			ctx.fireAll("cc_fx", { kind = "gl_impact", model = o.model })
		end
	end)
	ctx.fireAll("cc_fx", { kind = "gl_throw", model = o.model, by = a.model, dir = dir })
	return nil
end

local function stepGravity(dt: number)
	local t = now()
	local G = ClassKit.GravityLock
	for _, a in CC.Actors do
		local gl = a.oc and a.oc.gl
		if gl then
			local casterOk = CC.Alive(a) and mediumOk(a)
			for o in gl.targets do
				local sus = o.oc and o.oc.sus
				if not sus or sus.by ~= a then
					gl.targets[o] = nil
				elseif not casterOk then
					glRelease(o, "caster")
				elseif not CC.Alive(o) then
					glRelease(o, "target_dead")
				elseif t >= sus.untilT then
					glRelease(o, "expired")
				elseif sus.held then
					-- the held enemy follows the Medium's aim: bounded speed, never through a wall
					local from, ro = chest(a), CC.Root(o)
					if from and ro then
						if clear(from, ro.Position) then
							sus.lastLos = t
						elseif t - sus.lastLos > 0.35 then
							glRelease(o, "blocked")
							continue
						end
						local reach = G.HoldDistance
						local r = ray(from, gl.aim * (reach + 2.5))
						if r then
							reach = math.max(3, (r.Position - from).Magnitude - 2.5)
						end
						local pt = from + gl.aim * reach
						if o.player then
							sus.acc = (sus.acc or 1) + dt
							if sus.acc >= 1 / 15 then
								sus.acc = 0
								o.model:SetAttribute("OC_HoldPt", pt)
								CC.OpenLaunch(o, G.HoldSpeed + 10, G.HoldSpeed + 10, 0.5)
							end
						else
							local d = pt - ro.Position
							local step = math.min(d.Magnitude, G.HoldSpeed * dt)
							if step > 1e-3 then
								local hit = ray(ro.Position, d.Unit * (step + 1.4))
								if not hit then
									moveDummy(o, ro.Position + d.Unit * step)
								end
							end
						end
					end
				end
			end
			if next(gl.targets) == nil then
				a.oc.gl = nil
				glPublish(a)
			end
		end
	end
end

---------------------------------------------------------------------------------------------------------- Heavy: Seismic Leap
-- Is the body standing on something, and has a leap landed? The server's view of a client-simulated character trails
-- the client: measured 2026-12-16, the Humanoid's FloorMaterial still read "floor" 0.3 s into a 30-stud leap, and the
-- root's replicated velocity read ~0 for a while after a launch (both ended the leap at once). So only the replicated
-- POSITION and the server's own geometry are used:
--   on the ground = floor under the root at standing height (server ray);
--   landed        = the server has SEEN the body leave the ground (>= 2.5 studs above the launch), and it is then on
--                   the ground, or has not moved for 0.2 s (resting on something the ray ignores, e.g. a character).
--   Never seen airborne within 1.2 s = the launch failed: the leap ends as a plain landing.
local function floorGap(a, root: BasePart): number?
	local hh = halfH(a)
	local r = ray(root.Position, Vector3.new(0, -(hh + 1.2), 0))
	return r and (root.Position.Y - r.Position.Y - hh)
end
local function leapGrounded(a, root: BasePart): boolean
	return floorGap(a, root) ~= nil
end
local function leapLanded(a, lp, root: BasePart, t: number): boolean
	local pos = root.Position
	-- measured: in the first ~0.35 s the server's interpolated view can rise a few studs and snap back to the launch
	-- point once before it follows the real flight, so nothing counts as a landing before 0.6 s
	if t - lp.t0 < 0.6 then
		return false
	end
	if not lp.sawAir then
		if lp.from and pos.Y > lp.from.Y + 2.5 then
			lp.sawAir = true
			lp.px, lp.pt = pos, t
		end
		return t - lp.t0 > 1.2
	end
	local gap = floorGap(a, root)
	if gap and gap < 0.6 then
		return true
	end
	if (pos - lp.px).Magnitude > 0.6 then
		lp.px, lp.pt = pos, t
	end
	return t - lp.pt > 0.2
end

local function heavyOk(a): boolean
	local kit = CC.Kit(a)
	return kit ~= nil and kit.spec == "rampage" and O.Active(a)
end

local function setLeap(a, state: string)
	if a.player then
		a.player:SetAttribute("OC_LeapState", state)
	end
end

local function endLeap(a, why: string, cooldown: boolean)
	local oc = a.oc
	local lp = oc and oc.leap
	if not lp then
		return
	end
	oc.leap = nil
	setLeap(a, "")
	if cooldown and a.player then
		S(a.player).leapReady = now() + ClassKit.SeismicLeap.Cooldown
		publish(a.player)
	end
	if a.player and why ~= "landed" and why ~= "impact" then
		ctx.fireTo(a.player, "cc_oc", { kind = "leap_end", why = why })
	end
	ctx.log({ kind = "leap_end", player = a.name, why = why, phase = lp.phase, charge = lp.charge })
end

function O.Leaping(a): boolean
	return a.oc ~= nil and a.oc.leap ~= nil
end
function O.Crashing(a): boolean
	return a.oc ~= nil and a.oc.leap ~= nil and a.oc.leap.phase == "crash"
end

O.LastImpact = nil
local function leapImpact(a, pos: Vector3)
	local L = ClassKit.SeismicLeap
	local report = { pos = pos, hits = {} }
	for _, o in CC.Actors do
		if o ~= a and CC.Alive(o) and CC.Enemies(a, o) then
			local ro = CC.Root(o)
			if ro then
				local rel = ro.Position - pos
				local d = rel.Magnitude
				if d <= L.Radius and clear(pos + Vector3.new(0, 2, 0), ro.Position) then
					local k = 1 - math.clamp(d / L.Radius, 0, 1) -- 1 at the centre, 0 at the edge
					local dmg = L.MinDamage + (L.Damage - L.MinDamage) * k
					local kk = L.EdgeFrac + (1 - L.EdgeFrac) * k
					local fl = Vector3.new(rel.X, 0, rel.Z)
					local away = if fl.Magnitude > 0.5 then fl.Unit else Vector3.new(1, 0, 0)
					local push = away * L.PushOut * kk + Vector3.new(0, L.PushUp * kk, 0)
					local applied = CC.Damage(o, dmg, a, "seismic_crash", { at = pos })
					O.Launch(o, push, a, "seismic_crash")
					table.insert(report.hits, { name = o.name, d = d, dmg = applied, push = push.Magnitude })
				end
			end
		end
	end
	report.structs = CCDestruct.Area(pos, L.StructRadius, L.StructDamage, "slam", a.name)
	O.LastImpact = report
	ctx.fireAll("cc_fx", { kind = "leap_impact", model = a.model, pos = pos, radius = L.Radius })
	ctx.log({ kind = "leap_impact", player = a.name, hits = #report.hits, structs = report.structs })
end

local function leapOp(a, op: string, payload)
	local L = ClassKit.SeismicLeap
	local t = now()
	local oc = ocOf(a)
	local lp = oc.leap
	if op == "leap_begin" then
		if not heavyOk(a) then
			return "no_overclock"
		end
		if lp then
			return "active"
		end
		if a.k and a.k.rp then
			return "rampage"
		end
		if t < S(a.player).leapReady - 0.05 then
			return "cooldown"
		end
		if t < a.heldUntil then
			return "held"
		end
		oc.leap = { phase = "charge", t0 = t }
		setLeap(a, "charge")
		ctx.fireAll("cc_fx", { kind = "leap_charge", model = a.model })
		return nil
	elseif op == "leap_cancel" then
		if lp and lp.phase == "charge" then
			endLeap(a, "cancel", false)
		end
		return nil
	elseif op == "leap_go" then
		if not lp or lp.phase ~= "charge" then
			return "not_charging"
		end
		if not heavyOk(a) then
			endLeap(a, "no_overclock", false)
			return "no_overclock"
		end
		local charge = math.clamp((t - lp.t0) / math.max(0.05, L.ChargeSeconds), 0, 1)
		local apex = L.MinApex + (L.MaxApex - L.MinApex) * charge
		local dist = L.MinDistance + (L.MaxDistance - L.MinDistance) * charge
		local g = jumpGravity()
		local up = math.sqrt(2 * g * apex)
		local T = 2 * up / g
		local h = dist / T
		local root = CC.Root(a)
		local hum = a.model:FindFirstChildOfClass("Humanoid")
		if not root or not hum or not leapGrounded(a, root) then
			endLeap(a, "airborne", false)
			return "airborne" -- the leap starts from the ground
		end
		local dir = vec(payload.dir)
		dir = dir and Vector3.new(dir.X, 0, dir.Z)
		if not dir or dir.Magnitude < 0.1 then
			local look = root.CFrame.LookVector
			dir = Vector3.new(look.X, 0, look.Z)
		end
		dir = dir.Unit
		lp.phase, lp.t0, lp.charge = "air", t, charge
		setLeap(a, "air")
		-- the SERVER sizes the leap from its own charge time; the owning client applies exactly this velocity
		local v = dir * h + Vector3.new(0, up, 0)
		CC.OpenLaunch(a, h + 10, up + 8, T + 1.5)
		lp.from = root.Position
		ctx.fireTo(a.player, "cc_oc", { kind = "leap", v = v, T = T, charge = charge })
		ctx.fireAll("cc_fx", { kind = "leap_launch", model = a.model, charge = charge })
		ctx.log({ kind = "leap_go", player = a.name, charge = charge, up = up, h = h, T = T })
		return nil
	elseif op == "leap_crash" then
		if not lp or lp.phase ~= "air" or t - lp.t0 < 0.12 then
			return "not_airborne"
		end
		local root = CC.Root(a)
		local hum = a.model:FindFirstChildOfClass("Humanoid")
		if not root or not hum then
			return "nochar"
		end
		local r = ray(root.Position, Vector3.new(0, -400, 0))
		local height = if r then (root.Position.Y - r.Position.Y) - halfH(a) else 400
		if height < L.CrashMinHeight * 0.5 then
			return "too_low"
		end
		lp.phase, lp.tc = "crash", t
		setLeap(a, "crash")
		CC.OpenLaunch(a, 90, L.CrashSpeed + 20, 3)
		ctx.fireTo(a.player, "cc_oc", { kind = "crash", speed = L.CrashSpeed, keep = L.CrashKeep })
		ctx.fireAll("cc_fx", { kind = "leap_crash_start", model = a.model })
		ctx.log({ kind = "leap_crash", player = a.name, height = height })
		return nil
	end
	return "unknown"
end

local function stepLeaps()
	local t = now()
	local L = ClassKit.SeismicLeap
	for _, a in CC.Actors do
		local lp = a.oc and a.oc.leap
		if lp then
			local root = CC.Root(a)
			local hum = a.model:FindFirstChildOfClass("Humanoid")
			if not CC.Alive(a) or not root or not hum then
				endLeap(a, "dead", lp.phase ~= "charge")
			elseif not heavyOk(a) then
				endLeap(a, "no_overclock", lp.phase ~= "charge")
			elseif lp.phase == "charge" then
				if t - lp.t0 > L.ChargeSeconds + 4 or CC.Disrupted(a) or t < a.heldUntil then
					endLeap(a, "charge_lost", false)
				end
			elseif t - lp.t0 > L.Timeout then
				endLeap(a, "timeout", true)
			elseif leapLanded(a, lp, root, t) then
				-- landed. Only a deliberate crash resolves the hit, and it resolves once (the leap ends here).
				local crash = lp.phase == "crash"
				local pos = root.Position - Vector3.new(0, halfH(a), 0)
				endLeap(a, if crash then "impact" else "landed", true)
				if crash then
					leapImpact(a, pos)
				else
					ctx.fireAll("cc_fx", { kind = "leap_land", model = a.model, pos = pos })
				end
			end
		end
	end
end

---------------------------------------------------------------------------------------------------------- streak
local function cleanupActor(a, why: string)
	local oc = a.oc
	if oc then
		for slot in oc.tether do
			endTether(a, slot, why)
		end
		if oc.gl then
			for o in oc.gl.targets do
				glRelease(o, "caster_" .. why)
			end
			oc.gl = nil
			glPublish(a)
		end
		if oc.leap then
			endLeap(a, why, oc.leap.phase ~= "charge")
		end
		if oc.sus then
			glRelease(a, why)
		end
		if oc.tetheredBy then
			local c = oc.tetheredBy
			for slot, tw in c.oc.tether do
				if tw.kind == "enemy" and tw.target == a then
					endTether(c, slot, "target_" .. why)
				end
			end
		end
	end
	thrown[a] = nil
end
O.CleanupActor = cleanupActor

local function activate(p)
	local s = S(p)
	s.active = true
	s.streak = need()
	s.g2Ready = 0
	publish(p)
	if typeof(p) == "Instance" then
		ctx.fireAll("cc_fx", { kind = "oc_on", model = p.Character, player = p })
	end
	ctx.log({ kind = "overclock_on", player = p.Name })
end

function O.Reset(p, why: string)
	local s = st[p]
	if not s then
		return
	end
	local was = s.active
	local had = s.streak
	s.streak = 0
	s.active = false
	if typeof(p) == "Instance" then
		local a = CC.ByPlayer(p)
		if a then
			cleanupActor(a, why)
		end
		p:SetAttribute("OC_LeapState", "")
		p:SetAttribute("OC_GLFieldUntil", 0)
		p:SetAttribute("OC_GLHoldUntil", 0)
	end
	publish(p)
	if was and typeof(p) == "Instance" then
		ctx.fireAll("cc_fx", { kind = "oc_off", model = p.Character, player = p, why = why })
	end
	if was or had > 0 then
		ctx.log({ kind = "overclock_reset", player = p.Name, why = why, streak = had, active = was })
	end
end

local function dummiesCount(): boolean
	return STUDIO and workspace:GetAttribute("OC_StudioDummiesCount") == true
end

-- ClassCombat.eliminate calls this once per elimination (CC.Damage is the one damage path, and it ignores dead
-- actors, so one life gives one call). victim / src are actors; src may be nil (no attribution).
function O.OnElim(victim, src, cause: string)
	-- the victim first: a player who dies in the same server step as their sixth kill is already dead (not alive in
	-- CC.Damage's order) and gets no credit below
	if victim.player then
		O.Reset(victim.player, "death")
	end
	cleanupActor(victim, "death")
	if not src or src == victim or not src.player then
		return "no_credit"
	end
	if victim.ocCounted then
		return "duplicate"
	end
	if not CC.Alive(src) then
		ctx.log({ kind = "streak_no_credit", player = src.name, why = "killer_dead" })
		return "killer_dead"
	end
	if victim.player == nil and not dummiesCount() then
		return "not_a_player" -- dummies, NPCs, guardians
	end
	if not CC.Enemies(src, victim) then
		return "not_enemy"
	end
	victim.ocCounted = true
	local s = S(src.player)
	if s.active then
		return "already_active" -- extra eliminations do not make Overclock stronger
	end
	s.streak = math.min(need(), s.streak + 1)
	publish(src.player)
	if typeof(src.player) == "Instance" then
		ctx.fireTo(src.player, "cc_oc", { kind = "streak", n = s.streak, need = need() })
	end
	ctx.log({ kind = "streak", player = src.name, n = s.streak, need = need(), victim = victim.name, cause = cause })
	if s.streak >= need() then
		activate(src.player)
	end
	return "credited"
end

function O.OnRevive(a)
	a.ocCounted = nil
end

function O.OnCharacter(p)
	O.Reset(p, "respawn") -- nothing survives a new life
	S(p).g2Ready, S(p).leapReady = 0, 0
	publish(p)
end
function O.OnDied(p)
	O.Reset(p, "death")
end
function O.OnLeave(p)
	O.Reset(p, "left")
	st[p] = nil
end
function O.OnClassChange(p)
	O.Reset(p, "class_change")
	S(p).g2Ready, S(p).leapReady = 0, 0
	publish(p)
end
-- round / match transition (ClassCombat.ResetYard is the yard's "round reset")
function O.ResetAll(why: string)
	for p in st do
		O.Reset(p, why)
	end
	for o in bodies do
		if o.model.Parent then
			local b = bodies[o]
			if b.home then
				o.model:PivotTo(b.home)
			end
			o.model:SetAttribute("OC_Forced", nil)
		end
	end
	table.clear(bodies)
	table.clear(thrown)
end

---------------------------------------------------------------------------------------------------------- buffs
function O.DamageScale(a): number
	return if O.Active(a) then 1 - math.clamp(ClassKit.Overclock.DamageResist, 0, 0.9) else 1
end

-- speed-monitor caps while Overclocked (the run and jump buffs) and around a slot 2 surface tether
function O.SpeedCaps(a): (number?, number?)
	if not O.Active(a) then
		return nil, nil
	end
	local h = CoreConfig.Tune("Net", "SpeedCapRun3") * ClassKit.Overclock.SpeedMult
	local v = CoreConfig.Tune("Net", "VerticalCapJump3") * math.sqrt(ClassKit.Overclock.JumpApexMult)
	local tw = a.oc and a.oc.tether[2]
	if (tw and tw.kind == "env") or now() - S(a.player).t2EndT < CoreConfig.Tune("Net", "CarrySeconds") then
		h = math.max(h, CoreConfig.Tune("Net", "SpeedCapGrapple"))
		v = math.max(v, CoreConfig.Tune("Net", "VerticalCapGrapple"))
	end
	return h, v
end

---------------------------------------------------------------------------------------------------------- requests
function O.Handle(a, payload)
	local op = payload.op
	if typeof(op) ~= "string" then
		return
	end
	local why
	if CC.Disrupted(a) and op ~= "tether_end" and op ~= "leap_cancel" then
		why = "disrupted"
	elseif op == "tether_enemy" then
		why = tetherEnemy(a, payload)
	elseif op == "tether_env" then
		why = tetherEnv(a, payload)
	elseif op == "tether_end" then
		if payload.slot == 1 or payload.slot == 2 then
			endTether(a, payload.slot, if payload.why == "miss" then "miss" else "client")
		end
	elseif op == "tether_miss" then
		-- slot 2 hook reached nothing: only the short miss cooldown
		if lightOk(a) and not ocOf(a).tether[2] and now() >= S(a.player).g2Ready - 0.1 then
			setSlotReady(a, 2, now() + ClassKit.OcGrapple.MissCooldown2)
		end
	elseif op == "gl_select" then
		why = glSelect(a, payload)
	elseif op == "gl_aim" then
		local gl = a.oc and a.oc.gl
		local dir = vec(payload.dir)
		if gl and gl.held and dir and dir.Magnitude > 0.5 then
			gl.aim = dir.Unit
		end
	elseif op == "gl_throw" then
		why = glThrow(a, payload)
	elseif op == "leap_begin" or op == "leap_go" or op == "leap_crash" or op == "leap_cancel" then
		why = leapOp(a, op, payload)
	else
		why = "unknown"
	end
	if why then
		CC.Refuse(a.player, "cc_oc", payload.n, op .. ":" .. why)
		ctx.fireTo(a.player, "cc_oc", { kind = "refused", op = op, why = why, slot = payload.slot })
	end
end

-- Studio-only development controls (cc_dev; ClassCombat has already checked MoveFoundation.DevAuthorized, which is
-- false outside Studio). Not reachable in a published game.
function O.Dev(p, payload): boolean
	if not STUDIO then
		return false
	end
	local s = S(p)
	if payload.op == "oc_add" then
		if not s.active then
			s.streak = math.min(need(), s.streak + 1)
			publish(p)
			ctx.fireTo(p, "cc_oc", { kind = "streak", n = s.streak, need = need() })
			if s.streak >= need() then
				activate(p)
			end
		end
	elseif payload.op == "oc_full" then
		if not s.active then
			activate(p)
		end
	elseif payload.op == "oc_clear" then
		O.Reset(p, "dev")
		s.g2Ready, s.leapReady = 0, 0
		publish(p)
	elseif payload.op == "oc_dummies" then
		workspace:SetAttribute("OC_StudioDummiesCount", payload.on == true)
	else
		return false
	end
	ctx.log({ kind = "oc_dev", player = p.Name, op = payload.op })
	return true
end

---------------------------------------------------------------------------------------------------------- update
function O.Update(dt: number)
	stepTethers(dt)
	stepGravity(dt)
	stepLeaps()
	stepBodies(dt)
end

function O.Init(cc, c)
	CC, ctx = cc, c
	-- Afterimage copies (OCAfterimage, client-only) keep a Humanoid so their clothing draws, and a Humanoid forces its
	-- torso parts collidable: measured 2026-12-16, a runner got stuck on its own copies. Their parts go in a
	-- collision group that touches nothing. Groups are registered here because only the server can.
	local PS = game:GetService("PhysicsService")
	pcall(function()
		if not PS:IsCollisionGroupRegistered("OC_Afterimage") then
			PS:RegisterCollisionGroup("OC_Afterimage")
		end
		for _, g in PS:GetRegisteredCollisionGroups() do
			PS:CollisionGroupSetCollidable("OC_Afterimage", g.name, false)
		end
	end)
	task.delay(3, function() -- groups registered by later-starting systems
		pcall(function()
			for _, g in PS:GetRegisteredCollisionGroups() do
				PS:CollisionGroupSetCollidable("OC_Afterimage", g.name, false)
			end
		end)
	end)
end

-- Studio-only test API (ClassCombat.Test "OC")
function O.Test(op: string, a1: any, a2: any, a3: any): any
	local function playerOf(name)
		for p in st do
			if p.Name == name then
				return p
			end
		end
		local p = game:GetService("Players"):FindFirstChild(name)
		if p then
			S(p)
		end
		return p
	end
	local function actorOf(name)
		for _, a in CC.Actors do
			if a.name == name then
				return a
			end
		end
		return nil
	end
	if op == "State" then
		local p = playerOf(a1)
		local s = p and st[p]
		local a = p and CC.ByPlayer(p)
		return s and { streak = s.streak, active = s.active, need = need(), g2Ready = s.g2Ready - now(), leapReady = s.leapReady - now(), leap = a and a.oc and a.oc.leap and a.oc.leap.phase, tethers = a and a.oc and { a.oc.tether[1] and a.oc.tether[1].kind or false, a.oc.tether[2] and a.oc.tether[2].kind or false }, scale = a and O.DamageScale(a) }
	elseif op == "Credit" then
		-- simulate one elimination by <a1> of a stub victim. a2: "enemy" (an enemy player), "dummy", "teammate", "self",
		-- "dead_killer" (the killer is flagged dead for the call), { victim = stub } to repeat a victim (duplicate)
		local p = playerOf(a1)
		local src = p and CC.ByPlayer(p)
		if not src then
			return "no_actor"
		end
		local kind = if typeof(a2) == "table" then "repeat" else a2
		local victim
		if kind == "repeat" then
			victim = a2.victim
		elseif kind == "self" then
			return O.OnElim(src, src, "test")
		else
			local m = Instance.new("Model")
			m.Name = "OCStub_" .. tostring(kind)
			if kind == "teammate" then
				m:SetAttribute("CR_Team", CC.Team(src))
			end
			victim = { model = m, name = m.Name, player = if kind == "dummy" then nil else { Name = "StubPlayer" }, alive = false, hp = 0 }
		end
		local wasAlive = src.alive
		if kind == "dead_killer" then
			src.alive = false
		end
		local r = O.OnElim(victim, src, "test")
		src.alive = wasAlive
		return { result = r, victim = victim, streak = S(p).streak, active = S(p).active }
	elseif op == "Add" then
		local p = playerOf(a1)
		for _ = 1, a2 or 1 do
			O.Dev(p, { op = "oc_add" })
		end
		return S(p).streak
	elseif op == "Full" then
		return O.Dev(playerOf(a1), { op = "oc_full" })
	elseif op == "Clear" then
		return O.Dev(playerOf(a1), { op = "oc_clear" })
	elseif op == "ResetAll" then
		O.ResetAll(a1 or "round")
		return true
	elseif op == "Counts" then
		local nb, nt, ns, nth = 0, 0, 0, 0
		for _ in bodies do
			nb += 1
		end
		for _ in thrown do
			nth += 1
		end
		for _, a in CC.Actors do
			if a.oc then
				for _ in a.oc.tether do
					nt += 1
				end
				if a.oc.sus then
					ns += 1
				end
			end
		end
		return { bodies = nb, tethers = nt, suspended = ns, thrown = nth }
	elseif op == "Impact" then
		return O.LastImpact
	elseif op == "Actor" then
		local a = actorOf(a1)
		local oc = a and a.oc
		local b = a and bodies[a]
		return a and { sus = oc and oc.sus and { untilT = oc.sus.untilT - now(), held = oc.sus.held } or false, glImmune = oc and oc.glImmune - now(), tetherImmune = oc and oc.tetherImmune - now(), tetheredBy = oc and oc.tetheredBy and oc.tetheredBy.name, body = b and { v = b.v, flying = b.flying, locked = b.locked } or false, hp = a.hp }
	elseif op == "SelfSuspend" then -- victim-side check on the solo player: suspend the caller as an enemy would
		local a = CC.ByPlayer(playerOf(a1))
		local untilT = now() + (a2 or 1.5)
		a.model:SetAttribute("OC_SuspendUntil", untilT)
		a.model:SetAttribute("OC_HoldPt", a3)
		ctx.fireTo(a.player, "cc_oc", { kind = "suspended", untilT = untilT })
		task.delay(a2 or 1.5, function()
			a.model:SetAttribute("OC_SuspendUntil", nil)
			a.model:SetAttribute("OC_HoldPt", nil)
		end)
		return true
	elseif op == "SelfPull" then -- victim-side check: one cable pull on the caller
		local a = CC.ByPlayer(playerOf(a1))
		CC.OpenLaunch(a, 100, 100, 1)
		ctx.fireTo(a.player, "cc_oc", { kind = "pull", dir = a2, along = a3, lift = ClassKit.OcGrapple.EnemyLift })
		return true
	elseif op == "Damage" then -- a1 victim name, a2 amount, a3 attacker name: through CC.Damage (the one damage path)
		local a = actorOf(a1)
		if not a then
			return "no_actor"
		end
		local before = a.hp
		local applied = CC.Damage(a, a2, a3 and actorOf(a3) or nil, "test")
		return { applied = applied, before = before, after = a.hp, alive = a.alive }
	elseif op == "Launch" then
		local a = actorOf(a1)
		if a then
			O.Launch(a, a2, nil, "test")
		end
		return a ~= nil
	end
	return "unknown"
end

return O
