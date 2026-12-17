--!nonstrict
-- OCClient (KILLSTREAK & OVERCLOCK v1, client; owner directive 2026-12-16). Input, prediction and presentation for
-- Overclock. The server (CCOverclock) decides the streak, activation, targets, damage, cooldowns and every enemy
-- displacement; this module asks ("cc_oc" requests), applies the forced movement the server commands for the LOCAL
-- character only (through Movement.Impulse / one hold constraint, like cc_knock and CC_HoldLock), and draws.
--   Light   slot 1 = the standard grapple (Q, Grapple.luau; two small hooks: enemy probe + second-anchor pull);
--           slot 2 = the Overclock tether (T / gamepad DPadRight): a surface, or an enemy.
--   Medium  Q in an active Gravity Lock field with a suspended enemy under the crosshair = grab; Q again = throw.
--   Heavy   Q tap = Rampage (unchanged); Q held = Seismic Leap charge, release = leap; Q in the air = crash.
-- Tuning: ClassKit.Overclock / OcGrapple / GravityLock / SeismicLeap. HUD: OverclockHud.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ContextActionService = game:GetService("ContextActionService")

local CoreRound = game:GetService("ReplicatedStorage"):WaitForChild("WORLD_EXE"):WaitForChild("CoreRound")
local CoreConfig = require(CoreRound:WaitForChild("CoreConfig"))
local ClassKit = require(CoreRound:WaitForChild("ClassKit"))
local Grapple = require(script.Parent:WaitForChild("Grapple"))
local GrappleHook = require(script.Parent:WaitForChild("GrappleHook"))
local MoveState = require(script.Parent:WaitForChild("MoveState"))
local Hud = require(script.Parent:WaitForChild("OverclockHud"))

local OC = {}
OC.Hud = Hud
local player = Players.LocalPlayer
local d, Fx, Movement
local seq = 0

local function now(): number
	return workspace:GetServerTimeNow()
end
local function active(): boolean
	return player:GetAttribute("OC_Active") == true
end
local function spec(): string?
	local kit = d and d.kit()
	return kit and kit.spec
end
local function char()
	local c = player.Character
	if not c then
		return nil, nil, nil
	end
	return c, c:FindFirstChildOfClass("Humanoid"), c:FindFirstChild("HumanoidRootPart") :: BasePart?
end
local function send(payload)
	seq += 1
	payload.n = seq
	d.send("cc_oc", payload)
end
local function attrT(inst: Instance?, name: string): number
	local v = inst and inst:GetAttribute(name)
	return if typeof(v) == "number" then v else 0
end
local function jumpGravity(): number
	local tt = math.max(0.2, CoreConfig.Tune("Jump3", "Airtime"))
	return math.min(workspace.Gravity, 8 * CoreConfig.Tune("Jump3", "Height") / (tt * tt))
end

---------------------------------------------------------------------------------------------------------- targets
local function actors(): { Model }
	local list = {}
	for _, p in Players:GetPlayers() do
		if p ~= player and p.Character then
			table.insert(list, p.Character)
		end
	end
	local yard = workspace:FindFirstChild("CoreRoundYard")
	local dum = yard and yard:FindFirstChild("Dummies")
	if dum then
		for _, m in dum:GetChildren() do
			if m:IsA("Model") then
				table.insert(list, m)
			end
		end
	end
	return list
end

-- could this model be an enemy? (the server decides; this only avoids pointless requests)
local function maybeEnemy(m: Model): boolean
	local hp = m:GetAttribute("CC_Hp")
	if typeof(hp) == "number" and hp <= 0 then
		return false
	end
	local mine = if player.Team then player.Team.Name else ""
	local p = Players:GetPlayerFromCharacter(m)
	local theirs = if p then (if p.Team then p.Team.Name else "") else (m:GetAttribute("CR_Team") or "")
	return not (mine ~= "" and mine == theirs)
end

local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Exclude
local function setFilter()
	local list: { Instance } = { Fx.Folder(), GrappleHook.Folder() }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(list, p.Character)
		end
	end
	for _, m in actors() do
		table.insert(list, m)
	end
	rp.FilterDescendantsInstances = list
end

-- the first enemy the hook passes within OcGrapple.HitRadius of on this step (body = a vertical capsule)
local function enemyOnSegment(from: Vector3, dir: Vector3, len: number): (Model?, Vector3?)
	local best, bestT, bestPos = nil, math.huge, nil
	local R = ClassKit.OcGrapple.HitRadius
	for _, m in actors() do
		local root = m:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and maybeEnemy(m) then
			local rel = root.Position - from
			local t = math.clamp(rel:Dot(dir), 0, len)
			local c = from + dir * t
			local body = Vector3.new(root.Position.X, math.clamp(c.Y, root.Position.Y - 2.6, root.Position.Y + 2.4), root.Position.Z)
			if (body - c).Magnitude <= R and t < bestT then
				best, bestT, bestPos = m, t, c
			end
		end
	end
	return best, bestPos
end

---------------------------------------------------------------------------------------------------------- Light
-- lat[slot]: the server-confirmed tether of the local player ({ kind = "enemy" | "env", target, point })
local lat = {}
local pend1: { n: number }? = nil -- slot 1 enemy latch waiting for the server
local t2 = { state = "idle" } -- slot 2: idle | extending | wait | env | enemy
local hookLine: BasePart? = nil

local function launcher(): Vector3?
	local c, _, root = char()
	local a = c and GrappleHook.Launcher(c)
	return if a then a.WorldPosition else (root and root.Position + Vector3.new(0, 1.2, 0))
end

local function mkLine(): BasePart
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.Neon
	p.Name = "OC_Line"
	p.Parent = Fx.Folder()
	return p
end
local function setLine(p: BasePart, a: Vector3, b: Vector3, thick: number, color: Color3)
	local dv = b - a
	if dv.Magnitude < 0.05 then
		p.Transparency = 1
		return
	end
	p.Transparency = 0.15
	p.Color = color
	p.Size = Vector3.new(thick, thick, dv.Magnitude)
	p.CFrame = CFrame.lookAt(a, b) * CFrame.new(0, 0, -dv.Magnitude / 2)
end

local function end2(why: string, tell: boolean)
	local was = t2.state
	if t2.claimed then
		MoveState.Release("grapple2")
		local _, hum, root = char()
		if root and hum and hum.Health > 0 then
			local v = root.AssemblyLinearVelocity
			Movement.SetGrappleCarry(Vector3.new(v.X, 0, v.Z), 0.6)
		end
		if d.rebase then
			d.rebase()
		end
	end
	t2 = { state = "idle" }
	if hookLine then
		hookLine.Transparency = 1
	end
	if tell and (was == "env" or was == "enemy" or was == "wait") then
		send({ op = "tether_end", slot = 2, why = why })
	elseif tell and was == "extending" then
		send({ op = "tether_miss" })
	end
end

-- slot 1 (Q) and slot 2 (T) presses. true = handled here (the standard grapple code is not called)
function OC.GrapplePress(slot: number): boolean
	if slot == 1 then
		if lat[1] and lat[1].kind == "enemy" then
			send({ op = "tether_end", slot = 1 })
			return true
		end
		return false
	end
	if not active() or spec() ~= "grapple" then
		return false
	end
	if t2.state == "env" or t2.state == "enemy" then
		end2("release", true)
		return true
	elseif t2.state == "extending" or t2.state == "wait" then
		end2("cancel", true)
		return true
	end
	local _, hum, root = char()
	if not hum or not root or hum.Health <= 0 then
		return true
	end
	if d.disrupted() or d.held() or now() < attrT(player, "OC_G2ReadyAt") then
		Fx.Sound("deny")
		return true
	end
	local origin = launcher() or root.Position
	local o, dir = d.aim()
	setFilter()
	local range = CoreConfig.Tune("Grapple", "Range")
	local extra = (o - origin).Magnitude
	local hit = workspace:Raycast(o, dir * (range + extra), rp)
	local target = if hit then hit.Position else o + dir * (range + extra)
	-- an enemy under the crosshair is nearer than the wall behind it: aim the hook at the enemy
	local em, epos = enemyOnSegment(o, dir, (target - o).Magnitude)
	if em and epos then
		target = epos
	end
	local to = target - origin
	t2 = { state = "extending", origin = origin, dir = if to.Magnitude > 0.5 then to.Unit else dir, dist = 0, t0 = os.clock() }
	Fx.Sound("throw", origin, 1.6)
	return true
end

local function step2(dt: number)
	local st = t2.state
	if st == "idle" then
		return
	end
	local _, hum, root = char()
	if not hum or not root or hum.Health <= 0 or not active() or spec() ~= "grapple" then
		end2("caster", st ~= "extending")
		return
	end
	local G = ClassKit.OcGrapple
	hookLine = hookLine or mkLine()
	if st == "extending" then
		setFilter()
		local range = CoreConfig.Tune("Grapple", "Range")
		local from = t2.origin + t2.dir * t2.dist
		local newDist = math.min(range, t2.dist + CoreConfig.Tune("Grapple", "ExtendSpeed") * dt)
		local len = newDist - t2.dist + 0.05
		local r = workspace:Raycast(from, t2.dir * len, rp)
		local em = enemyOnSegment(from, t2.dir, if r then (r.Position - from).Magnitude else len)
		if em then
			t2.state, t2.target, t2.t0 = "wait", em, os.clock()
			send({ op = "tether_enemy", slot = 2, target = em })
		elseif r then
			local inst = r.Instance
			if inst:IsA("BasePart") and inst.CanCollide and inst.Anchored and inst:GetAttribute("MF_NoGrapple") ~= true then
				t2.state, t2.point, t2.t0, t2.v, t2.lastLos = "env", r.Position, os.clock(), root.AssemblyLinearVelocity, os.clock()
				send({ op = "tether_env", slot = 2, point = r.Position })
				Fx.Sound("catch", r.Position, 1.5)
			else
				Fx.Sound("deny", r.Position, 0.9)
				end2("surface", true)
			end
		else
			t2.dist = newDist
			if newDist >= range - 1e-3 then
				end2("range", true)
			end
		end
		if t2.state == "extending" then
			setLine(hookLine, launcher() or t2.origin, t2.origin + t2.dir * t2.dist, 0.12, Hud.Color(0.5))
		end
	elseif st == "wait" then
		if os.clock() - t2.t0 > 0.8 then
			end2("no_reply", false)
		end
		hookLine.Transparency = 1
	elseif st == "enemy" then
		hookLine.Transparency = 1 -- the confirmed tether is drawn from the server's event
	elseif st == "env" then
		hookLine.Transparency = 1
		local to = t2.point - root.Position
		local dist = to.Magnitude
		setFilter()
		local block = workspace:Raycast(root.Position, to, rp)
		if not block or (block.Position - t2.point).Magnitude < 2.5 then
			t2.lastLos = os.clock()
		end
		if os.clock() - t2.t0 > G.MaxSeconds2 then
			end2("time", true)
		elseif dist < G.ArriveDistance2 then
			end2("arrive", true)
		elseif os.clock() - t2.lastLos > 0.3 then
			end2("blocked", true)
		elseif Grapple.Active() then
			-- both anchors: the standard grapple owns the velocity; slot 2 adds its pull there (Grapple.Hooks.accel)
			if t2.claimed then
				MoveState.Release("grapple2")
				t2.claimed = false
			end
			t2.v = root.AssemblyLinearVelocity
		else
			local owner = MoveState.Owner()
			if owner == nil or owner == "grapple2" then
				if not t2.claimed then
					MoveState.Claim("grapple2")
					t2.claimed = true
					t2.v = root.AssemblyLinearVelocity
					if hum.FloorMaterial ~= Enum.Material.Air then
						t2.v = Vector3.new(t2.v.X, math.max(t2.v.Y, 16), t2.v.Z)
						hum:ChangeState(Enum.HumanoidStateType.Freefall)
					end
				end
				local actual = root.AssemblyLinearVelocity
				if (actual - t2.v).Magnitude > 30 then
					t2.v = actual -- something stopped the body (a wall): do not push through it
				end
				local v = t2.v + to.Unit * G.PullAccel2 * dt - Vector3.new(0, jumpGravity() * 0.35 * dt, 0)
				if v.Magnitude > G.PullSpeed2 then
					v = v.Unit * G.PullSpeed2
				end
				t2.v = v
				root.AssemblyLinearVelocity = v
			elseif t2.claimed then
				t2.claimed = false -- another movement state took the velocity
			end
		end
	end
end

---------------------------------------------------------------------------------------------------------- Medium
local aimAcc = 0
local function pickSuspended(): Model?
	local G = ClassKit.GravityLock
	local o, dir = d.aim()
	local best, bestA = nil, math.rad(G.SelectAngle)
	local t = now()
	for _, m in actors() do
		local root = m:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and attrT(m, "OC_SuspendUntil") > t and m:GetAttribute("OC_SuspendBy") == player.UserId then
			local rel = root.Position - o
			if rel.Magnitude <= G.SelectRange and rel.Magnitude > 0.5 then
				local a = math.acos(math.clamp(rel.Unit:Dot(dir), -1, 1))
				if a < bestA then
					best, bestA = m, a
				end
			end
		end
	end
	return best
end

---------------------------------------------------------------------------------------------------------- Heavy
local leap = { downT = nil, charging = false, chargeT = 0, core = nil }

local function leapState(): string
	local s = player:GetAttribute("OC_LeapState")
	return if typeof(s) == "string" then s else ""
end

---------------------------------------------------------------------------------------------------------- Q routing
-- Q down. core = the unchanged ability (Shockwave / Rampage). nil = not handled here: run the unchanged ability.
function OC.AbilityDown(kit, core): string?
	if not active() then
		return nil
	end
	local t = now()
	if kit.spec == "shockwave" then
		local _, dir = d.aim()
		if t < attrT(player, "OC_GLHoldUntil") then
			send({ op = "gl_throw", dir = dir })
			return "gl_throw"
		end
		if t < attrT(player, "OC_GLFieldUntil") then
			local m = pickSuspended()
			if m then
				send({ op = "gl_select", target = m, dir = dir })
				return "gl_select"
			end
		end
		return nil
	elseif kit.spec == "rampage" then
		local st = leapState()
		if st == "air" then
			local h = d.groundHeight()
			if h and h >= ClassKit.SeismicLeap.CrashMinHeight then
				send({ op = "leap_crash" })
			else
				Fx.Sound("deny")
			end
			return "leap_crash"
		elseif st ~= "" then
			return "leap_busy"
		end
		local _, hum = char()
		if Movement.State() == "rampage" or t < attrT(player, "OC_LeapReadyAt") or not hum or hum.FloorMaterial == Enum.Material.Air then
			return nil -- Rampage / slam exactly as without Overclock
		end
		leap.downT, leap.charging, leap.core = os.clock(), false, core
		return "leap_wait"
	end
	return nil
end

-- Q up. true = handled here
function OC.AbilityUp(): boolean
	if not leap.downT then
		return false
	end
	leap.downT = nil
	if leap.charging then
		leap.charging = false
		local _, dir = d.aim()
		send({ op = "leap_go", dir = Vector3.new(dir.X, 0, dir.Z) })
	elseif leap.core then
		leap.core() -- a tap: Rampage
	end
	return true
end

local function stepLeap()
	if leap.downT and not leap.charging and os.clock() - leap.downT >= ClassKit.SeismicLeap.HoldToCharge then
		if active() and spec() == "rampage" then
			leap.charging, leap.chargeT = true, os.clock()
			send({ op = "leap_begin" })
		else
			leap.downT = nil
		end
	end
end

-- The leap's flight (local character). The SERVER sized the launch; here the body follows that arc exactly: the
-- horizontal speed is kept (the Humanoid would otherwise brake it to a stop in the air), steering is limited to
-- SeismicLeap.AirControl, and the fall uses the ordinary jump gravity (owner rule: base gravity after every ability).
-- One velocity owner ("leap", MoveState) while it lasts; it ends on the landing, on death, or when another state takes over.
local flight: { h: Vector3, t0: number, cap: number, crash: boolean, wrote: Vector3, comp: Vector3 }? = nil
local function endFlight()
	if flight then
		flight = nil
		MoveState.Release("leap")
		if d.rebase then
			d.rebase()
		end
	end
end
local function startFlight(v: Vector3)
	local h = Vector3.new(v.X, 0, v.Z)
	flight = { h = h, t0 = os.clock(), cap = h.Magnitude, crash = false, wrote = h, comp = Vector3.zero }
end
local function stepFlight(dt: number)
	local f = flight
	if not f then
		return
	end
	local _, hum, root = char()
	if not hum or not root or hum.Health <= 0 or MoveState.Owner() ~= "leap" then
		endFlight()
		return
	end
	if os.clock() - f.t0 > 0.2 and hum.FloorMaterial ~= Enum.Material.Air then
		endFlight()
		return
	end
	-- vertical: left to physics (Locomotion keeps the jump gravity on for the "leap" owner). Horizontal: held at the
	-- launch value; what the Humanoid's air braking took off in the last step is added back, so the body really travels
	-- at the launch speed and the leap covers its tuned distance.
	local actual = root.AssemblyLinearVelocity
	local ah = Vector3.new(actual.X, 0, actual.Z)
	local h = f.h
	if os.clock() - f.t0 > 0.1 then
		if (h - ah).Magnitude > 10 then
			h = ah -- a wall stopped the body: do not push through it
			f.comp = Vector3.zero
		else
			local loss = f.wrote - ah
			f.comp = if loss.Magnitude > 6 then loss.Unit * 6 else loss
		end
	end
	if not f.crash then
		local md = hum.MoveDirection
		if md.Magnitude > 0.1 then
			h += Vector3.new(md.X, 0, md.Z).Unit * ClassKit.SeismicLeap.AirControl * dt
			if h.Magnitude > f.cap then
				h = h.Unit * f.cap
			end
		end
	end
	f.h = h
	local w = h + f.comp
	f.wrote = w
	root.AssemblyLinearVelocity = Vector3.new(w.X, actual.Y, w.Z)
end

function OC.Crashing(): boolean
	return leapState() == "crash"
end

---------------------------------------------------------------------------------------------------------- forced movement (local character)
local susLV: LinearVelocity? = nil
local function suspendStep()
	local c, hum, root = char()
	local untilT = attrT(c, "OC_SuspendUntil")
	local on = root ~= nil and hum ~= nil and hum.Health > 0 and now() < untilT
	if on then
		if not (susLV and susLV.Parent == root) then
			if susLV then
				susLV:Destroy()
			end
			local att = root:FindFirstChild("OC_SuspendAttachment") or Instance.new("Attachment")
			att.Name = "OC_SuspendAttachment"
			att.Parent = root
			local lv = Instance.new("LinearVelocity")
			lv.Name = "OC_SuspendLock"
			lv.Attachment0 = att
			lv.RelativeTo = Enum.ActuatorRelativeTo.World
			lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
			lv.ForceLimitsEnabled = true
			lv.MaxForce = 1e6
			lv.Parent = root
			susLV = lv
		end
		local pt = c:GetAttribute("OC_HoldPt")
		local v = Vector3.zero
		if typeof(pt) == "Vector3" then
			-- held: follow the point the server publishes, never faster than GravityLock.HoldSpeed
			local to = pt - root.Position
			v = to * 8
			local cap = ClassKit.GravityLock.HoldSpeed
			if v.Magnitude > cap then
				v = v.Unit * cap
			end
		end
		(susLV :: LinearVelocity).VectorVelocity = v
	elseif susLV then
		susLV:Destroy()
		susLV = nil
		if d.rebase then
			d.rebase()
		end
	end
end

function OC.OnEvent(e)
	local k = e.kind
	if k == "pull" then
		-- cable tension from an enemy Light: at least <along> toward them, on top of what the body already has
		local _, hum, root = char()
		if root and hum and hum.Health > 0 and typeof(e.dir) == "Vector3" then
			local v = root.AssemblyLinearVelocity
			local cur = v:Dot(e.dir)
			if cur < e.along then
				v += e.dir * (e.along - cur)
			end
			if hum.FloorMaterial ~= Enum.Material.Air then
				v += Vector3.new(0, e.lift or 0, 0)
			end
			Movement.Impulse(v, 0.4, "oc_pull")
		end
	elseif k == "leap" then
		if typeof(e.v) == "Vector3" then
			Movement.Impulse(e.v, 0, "seismic_leap")
			MoveState.Claim("leap", true)
			startFlight(e.v)
		end
	elseif k == "crash" then
		local _, _, root = char()
		if root then
			local v = root.AssemblyLinearVelocity
			local keep = e.keep or 0.3
			local dive = Vector3.new(v.X * keep, -(e.speed or 120), v.Z * keep)
			if flight and MoveState.Owner() == "leap" then
				local hh = flight.h * keep
				flight.h, flight.cap, flight.crash, flight.wrote, flight.comp = hh, hh.Magnitude, true, hh, Vector3.zero
				root.AssemblyLinearVelocity = Vector3.new(hh.X, dive.Y, hh.Z)
			else
				Movement.Impulse(dive, 0, "seismic_crash")
			end
		end
	elseif k == "leap_end" then
		leap.downT, leap.charging = nil, false
		endFlight()
	elseif k == "refused" then
		if e.op == "tether_enemy" and e.slot == 1 and pend1 then
			d.send("mf_grapple_end", { n = pend1.n, why = "enemy_refused" })
			pend1 = nil
		elseif (e.op == "tether_enemy" or e.op == "tether_env") and e.slot == 2 then
			end2("refused", false)
		elseif e.op == "leap_begin" or e.op == "leap_go" then
			leap.downT, leap.charging = nil, false
		end
		Fx.Sound("deny")
	end
end

---------------------------------------------------------------------------------------------------------- presentation
local tethers = {} -- [model][slot] = { part, target, point, t0 }
local fields = {} -- gravity field shells
local marks = {} -- [model] = Highlight (suspended)
local auras = {} -- [model] = Highlight (Overclocked)

local function dropTether(m, slot)
	local row = tethers[m]
	local tw = row and row[slot]
	if tw then
		tw.part:Destroy()
		row[slot] = nil
		if next(row) == nil then
			tethers[m] = nil
		end
	end
end

local function rootPos(m: Model?): Vector3?
	local r = m and m:FindFirstChild("HumanoidRootPart")
	return r and (r :: BasePart).Position
end

function OC.Fx(e): boolean
	local k = e.kind
	local own = e.model ~= nil and e.model == player.Character
	if k == "oc_on" then
		if e.player == player then
			Hud.Activate()
			Fx.Sound("charge_max", nil, 0.8)
			Fx.Sound("super", nil, 1.3)
		else
			local p = rootPos(e.model)
			if p then
				Fx.Burst(p, Hud.Color(0), 7)
				Fx.Sound("charge_max", p, 0.8)
			end
		end
	elseif k == "oc_off" then
		if e.player == player then
			end2("off", false)
			leap.downT, leap.charging = nil, false
		end
	elseif k == "oc_tether" then
		if e.on then
			dropTether(e.model, e.slot)
			tethers[e.model] = tethers[e.model] or {}
			tethers[e.model][e.slot] = { part = mkLine(), target = e.target, point = e.point, t0 = os.clock() }
			if own then
				lat[e.slot] = { kind = if e.target then "enemy" else "env", target = e.target, point = e.point }
				if e.slot == 1 then
					pend1 = nil
				elseif e.target and t2.state == "wait" then
					t2.state = "enemy"
				end
			end
			local p = e.point or rootPos(e.target)
			if p then
				Fx.Burst(p, Hud.Color(0.3), 3)
				Fx.Sound("catch", p, 1.7)
			end
		else
			dropTether(e.model, e.slot)
			if own then
				lat[e.slot] = nil
				if e.slot == 2 and t2.state ~= "idle" and t2.state ~= "extending" then
					end2("server", false)
				end
			end
		end
	elseif k == "gl_field" then
		local p = Instance.new("Part")
		p.Shape = Enum.PartType.Ball
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material = Enum.Material.ForceField
		p.Size = Vector3.one * e.radius * 2
		p.CFrame = CFrame.new(e.pos)
		p.Name = "OC_Field"
		p.Parent = Fx.Folder()
		table.insert(fields, { part = p, t0 = os.clock(), secs = e.seconds or 1.5 })
		Fx.Ring(e.pos, Vector3.yAxis, Hud.Color(0.1), e.radius * 2, 0.5)
		Fx.Sound("shield_up", e.pos, 0.7)
	elseif k == "gl_suspend" or k == "gl_hold" then
		local p = rootPos(e.model)
		if p then
			Fx.Ring(p - Vector3.new(0, 2.6, 0), Vector3.yAxis, Hud.Color(0.6), if k == "gl_hold" then 9 else 6, 0.35)
			Fx.Sound(if k == "gl_hold" then "catch" else "charge_tick", p, 1.4)
		end
	elseif k == "gl_throw" then
		local p = rootPos(e.model)
		if p then
			Fx.Burst(p, Hud.Color(0.8), 6)
			Fx.Sound("throw_max", p, 0.8)
		end
	elseif k == "gl_impact" then
		local p = rootPos(e.model)
		if p then
			Fx.Burst(p, Color3.fromRGB(255, 235, 200), 5)
			Fx.Sound("land_hard", p, 1.2)
		end
	elseif k == "gl_release" then
		-- the highlight goes when the attribute clears (poll below)
	elseif k == "leap_charge" then
		local p = rootPos(e.model)
		if p then
			Fx.Ring(p - Vector3.new(0, 2.8, 0), Vector3.yAxis, Hud.Color(0.4), 10, ClassKit.SeismicLeap.ChargeSeconds)
			Fx.Sound("charge_tick", p, 0.7)
		end
	elseif k == "leap_launch" then
		local p = rootPos(e.model)
		if p then
			Fx.Ring(p - Vector3.new(0, 2.8, 0), Vector3.yAxis, Color3.fromRGB(255, 225, 170), 8 + 10 * (e.charge or 0), 0.4)
			Fx.Sound("super", p, 0.7)
		end
		if own then
			d.shake(0.25 + 0.3 * (e.charge or 0))
		end
	elseif k == "leap_crash_start" then
		local p = rootPos(e.model)
		if p then
			Fx.Burst(p, Hud.Color(0.9), 5)
			Fx.Sound("dash", p, 0.6)
		end
	elseif k == "leap_impact" then
		Fx.Ring(e.pos + Vector3.new(0, 0.2, 0), Vector3.yAxis, Color3.fromRGB(255, 210, 150), e.radius * 2, 0.55)
		Fx.Ring(e.pos + Vector3.new(0, 0.3, 0), Vector3.yAxis, Hud.Color(0.2), e.radius * 1.2, 0.4)
		Fx.Burst(e.pos + Vector3.new(0, 1.5, 0), Color3.fromRGB(255, 225, 190), 10)
		Fx.Sound("stun", e.pos, 0.55)
		Fx.Sound("land_hard", e.pos, 0.6)
		local mine = rootPos(player.Character)
		if mine and (mine - e.pos).Magnitude < e.radius * 2.5 then
			d.shake(if own then 0.9 else 0.6)
		end
	elseif k == "leap_land" then
		Fx.Ring(e.pos + Vector3.new(0, 0.2, 0), Vector3.yAxis, Color3.fromRGB(200, 200, 200), 7, 0.3)
		Fx.Sound("land_hard", e.pos, 0.8)
	else
		return false
	end
	return true
end

local function highlight(m: Model, name: string): Highlight
	local h = Instance.new("Highlight")
	h.Name = name
	h.Adornee = m
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Parent = Fx.Folder()
	return h
end

local pollAcc = 0
local function drawStep(dt: number)
	local t = os.clock()
	-- tether cables (every client: the cable is how opponents read it)
	for m, row in tethers do
		for slot, tw in row do
			local from: Vector3? = nil
			if m.Parent then
				local a = GrappleHook.Launcher(m)
				from = if a then a.WorldPosition else rootPos(m)
			end
			local to = tw.point or rootPos(tw.target)
			if not from or not to or t - tw.t0 > 8 then
				dropTether(m, slot)
			else
				setLine(tw.part, from, to, if tw.target then 0.22 else 0.14, Hud.Color(slot * 0.31))
			end
		end
	end
	-- gravity field shells: fade over the suspension
	for i = #fields, 1, -1 do
		local f = fields[i]
		local k = (t - f.t0) / f.secs
		if k >= 1 then
			f.part:Destroy()
			table.remove(fields, i)
		else
			f.part.Transparency = 0.35 + 0.65 * k
			f.part.Color = Hud.Color(0.15)
		end
	end
	for m, h in marks do
		h.OutlineColor = Hud.Color(0.6)
		h.FillColor = Hud.Color(0.6)
	end
	for m, h in auras do
		h.OutlineColor = Hud.Color(0)
	end
	pollAcc += dt
	if pollAcc < 0.12 then
		return
	end
	pollAcc = 0
	local st = now()
	local list = actors()
	if player.Character then
		table.insert(list, player.Character)
	end
	local seen = {}
	for _, m in list do
		seen[m] = true
		local sus = attrT(m, "OC_SuspendUntil") > st
		if sus and not marks[m] then
			local h = highlight(m, "OC_Suspended")
			h.FillTransparency = 0.72
			h.OutlineTransparency = 0
			marks[m] = h
		elseif not sus and marks[m] then
			marks[m]:Destroy()
			marks[m] = nil
		end
		if marks[m] then
			marks[m].FillTransparency = if typeof(m:GetAttribute("OC_HoldPt")) == "Vector3" then 0.5 else 0.72
		end
		-- Overclocked characters: a thin slowly shifting outline, nothing through walls, no fill
		local p = Players:GetPlayerFromCharacter(m)
		local oc = p ~= nil and p:GetAttribute("OC_Active") == true
		if oc and not auras[m] then
			local h = highlight(m, "OC_Aura")
			h.FillTransparency = 1
			h.OutlineTransparency = 0.3
			auras[m] = h
		elseif not oc and auras[m] then
			auras[m]:Destroy()
			auras[m] = nil
		end
	end
	for m, h in marks do
		if not seen[m] or not m.Parent then
			h:Destroy()
			marks[m] = nil
		end
	end
	for m, h in auras do
		if not seen[m] or not m.Parent then
			h:Destroy()
			auras[m] = nil
		end
	end
end

---------------------------------------------------------------------------------------------------------- HUD
local NAMES = { grapple = "DUAL GRAPPLE", shockwave = "GRAVITY LOCK", rampage = "RAMPAGE + LEAP" }

-- the specialization tile while Overclocked (CCClient.updateHud calls this after its own values)
function OC.Tile(slot, kit)
	if not active() then
		return
	end
	slot.name = NAMES[kit.spec] or slot.name
	if kit.spec == "grapple" then
		local t = now()
		local r1 = attrT(player, "MF_GrappleReadyAt") - t
		local r2 = attrT(player, "OC_G2ReadyAt") - t
		slot.maxStock = 2
		slot.stock = (if r1 <= 0 then 1 else 0) + (if r2 <= 0 then 1 else 0)
	end
end

local function fmt(left: number): string
	return string.format("%.1fs", math.max(0, left))
end

local function stateLine(): string
	local c = player.Character
	local t = now()
	if attrT(c, "OC_SuspendUntil") > t then
		return if typeof(c:GetAttribute("OC_HoldPt")) == "Vector3" then "HELD BY GRAVITY LOCK" else "SUSPENDED " .. fmt(attrT(c, "OC_SuspendUntil") - t)
	end
	if attrT(c, "OC_TetheredUntil") > t then
		return "TETHERED"
	end
	if not active() then
		return ""
	end
	local s = spec()
	if s == "grapple" then
		local function one(slot: number, ready: number, busyLocal: boolean): string
			local l = lat[slot]
			if l then
				return if l.kind == "enemy" then "ENEMY" else "ATTACHED"
			elseif busyLocal then
				return "ATTACHED"
			elseif ready - t > 0 and ready - t < 100 then
				return fmt(ready - t)
			end
			return "READY"
		end
		return string.format("Q  %s    ·    T  %s", one(1, attrT(player, "MF_GrappleReadyAt"), Grapple.Active()), one(2, attrT(player, "OC_G2ReadyAt"), t2.state == "env" or t2.state == "enemy"))
	elseif s == "shockwave" then
		local hold = attrT(player, "OC_GLHoldUntil") - t
		local field = attrT(player, "OC_GLFieldUntil") - t
		if hold > 0 then
			return "HOLDING " .. fmt(hold) .. "  ·  Q: THROW"
		elseif field > 0 then
			return "GRAVITY LOCK " .. fmt(field) .. (if pickSuspended() then "  ·  Q: GRAB" else "  ·  AIM AT A TARGET")
		end
		return "SHOCKWAVE SUSPENDS ENEMIES"
	elseif s == "rampage" then
		local st = leapState()
		if st == "charge" then
			local k = math.clamp((os.clock() - leap.chargeT) / math.max(0.05, ClassKit.SeismicLeap.ChargeSeconds), 0, 1)
			return string.format("LEAP CHARGE %d%%  ·  RELEASE", math.floor(k * 100 + 0.5))
		elseif st == "air" then
			return "AIRBORNE  ·  Q: CRASH"
		elseif st == "crash" then
			return "CRASH"
		end
		local left = attrT(player, "OC_LeapReadyAt") - t
		return if left > 0 then "SEISMIC LEAP " .. fmt(left) else "HOLD Q: SEISMIC LEAP"
	end
	return ""
end
OC.StateLine = stateLine

local hudS = { on = false, streak = 0, need = 6, active = false, line = "" }
local function hudStep()
	local c, hum = char()
	local s = hudS
	s.on = c ~= nil and hum ~= nil and hum.Health > 0 and d.kit() ~= nil
	s.streak = player:GetAttribute("OC_Streak") or 0
	s.need = player:GetAttribute("OC_Need") or ClassKit.Overclock.Kills
	s.active = active()
	s.line = stateLine()
	Hud.Update(s)
end

---------------------------------------------------------------------------------------------------------- start
function OC.Start(deps)
	d = deps
	Fx = deps.fx
	Movement = deps.movement
	Hud.Start()

	-- the two hooks in the standard grapple (both inert without Overclock)
	Grapple.Hooks.probe = function(from: Vector3, dir: Vector3, len: number, n: number): Vector3?
		if not active() or spec() ~= "grapple" or lat[1] then
			return nil
		end
		local m, pos = enemyOnSegment(from, dir, len)
		if not m then
			return nil
		end
		pend1 = { n = n }
		send({ op = "tether_enemy", slot = 1, target = m })
		return pos
	end
	Grapple.Hooks.accel = function(pos: Vector3): Vector3?
		if t2.state == "env" and active() then
			local to = t2.point - pos
			if to.Magnitude > 1 then
				return to.Unit * ClassKit.OcGrapple.AssistAccel2
			end
		end
		return nil
	end

	ContextActionService:BindActionAtPriority("OC_Grapple2", function(_, state)
		if state ~= Enum.UserInputState.Begin then
			return Enum.ContextActionResult.Pass
		end
		return if OC.GrapplePress(2) then Enum.ContextActionResult.Sink else Enum.ContextActionResult.Pass
	end, false, 2000, Enum.KeyCode.T, Enum.KeyCode.DPadRight)

	RunService.PreSimulation:Connect(function(dt)
		step2(dt)
		suspendStep()
		stepLeap()
		stepFlight(dt)
		-- the held enemy follows the aim: stream the aim direction while holding (10 Hz)
		if active() and now() < attrT(player, "OC_GLHoldUntil") then
			aimAcc += dt
			if aimAcc >= 0.1 then
				aimAcc = 0
				local _, dir = d.aim()
				send({ op = "gl_aim", dir = dir })
			end
		end
	end)
	RunService.RenderStepped:Connect(function(dt)
		drawStep(dt)
		hudStep()
	end)
	player.CharacterAdded:Connect(function()
		end2("respawn", false)
		lat = {}
		pend1 = nil
		leap.downT, leap.charging = nil, false
		flight = nil
		MoveState.Release("leap")
		if susLV then
			susLV:Destroy()
			susLV = nil
		end
	end)
end

-- Studio test hooks (CCClient.Test "OC")
function OC.Test(op: string, a)
	if op == "Press2" then
		return OC.GrapplePress(2)
	elseif op == "State" then
		local n = 0
		for _, row in tethers do
			for _ in row do
				n += 1
			end
		end
		local nm, na = 0, 0
		for _ in marks do
			nm += 1
		end
		for _ in auras do
			na += 1
		end
		return { t2 = t2.state, lat1 = lat[1] and lat[1].kind, lat2 = lat[2] and lat[2].kind, leap = leapState(), charging = leap.charging, line = stateLine(), cables = n, fields = #fields, marks = nm, auras = na, susLock = susLV ~= nil, owner = MoveState.Owner(), hud = Hud.State() }
	elseif op == "Pick" then
		local m = pickSuspended()
		return m and m.Name
	elseif op == "Dev" then -- a = { op = "oc_add" | "oc_full" | "oc_clear" | "oc_dummies", on = boolean? }
		d.send("cc_dev", a)
		return true
	end
	return "unknown"
end

return OC
