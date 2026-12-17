--!strict
-- Grapple (Grappling Hook v2, client): the Light-class grapple, rebuilt per the owner's v2 directive + input correction.
--
-- States (explicit):  idle -> extending -> attached -> retracting -> idle
--   tap Q (idle / retracting, ready)  FIRE: a visible three-pronged hook (GrappleHook) launches from the right hand
--                                     toward the crosshair target at ExtendSpeed, the cable trailing behind it. Every
--                                     frame the travelled segment is collision-checked (no instant hitscan teleport).
--   tap Q while extending             CANCEL: the hook retracts, no pull, only MissCooldown
--   hook meets a valid surface        ATTACH: the head stops at the impact point, turns into the surface, splays its
--                                     three claws, the cable goes taut, and the reel-in starts
--   hook meets an invalid surface /   MISS: the hook retracts; only MissCooldown (no full cooldown)
--   reaches Range
--   attached (no button held)         PULL + SWING: a cable-tension model, not a drive to a coordinate:
--                                       * reel-in: speed ALONG the cable ramps to PullSpeed at PullAccel
--                                       * partial gravity (GravityScale) while hanging on the cable
--                                       * WASD + camera steer ACROSS the cable (SteerAccel): swing, approach angle,
--                                         height of the release; speed across the cable is damped (SwingDamp)
--                                       * near the anchor the reel-in eases to zero at HoldDistance (no slamming, no
--                                         auto-detach); you can steer, mantle onto the ledge or detach
--   tap Q while attached              DETACH: force stops at once; the velocity is KEPT (only capped), then normal
--                                     air control; a small landing assist only right at a top surface / ledge lip
--   jump while attached               DETACH with a small deliberate hop (JumpOffUp)
--   automatic detach                  MaxSeconds, cable cut by geometry, blocked (not moving), anchor gone, stun,
--                                     death, respawn, unequip, server rejection, hand-over to a vault / mantle
--   retracting                        visual only: the head folds and returns to the hand; the player moves freely
-- Server (MoveFoundation): fire is validated (eligible, ready, origin near the server's root) and recorded; the attach
-- is validated against the RECORDED fire origin + direction (range, line, travel time, the server's own ray, surface).
-- The full cooldown starts on a successful attach. Other clients draw the hook from the server's attributes.
-- Velocity ownership: MoveState "grapple" while attached (Humanoid in the Physics state, kept upright).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local CoreRound = ReplicatedStorage:WaitForChild("WORLD_EXE"):WaitForChild("CoreRound")
local CoreConfig = require(CoreRound:WaitForChild("CoreConfig"))
local CoreGeom = require(CoreRound:WaitForChild("CoreGeom"))
local MoveState = require(script.Parent:WaitForChild("MoveState"))
local Fx = require(script.Parent:WaitForChild("Fx"))
local GrappleHook = require(script.Parent:WaitForChild("GrappleHook"))

local Grapple = {}

local player = Players.LocalPlayer

local function tune(k: string): number
	return CoreConfig.Tune("Grapple", k)
end

type Shot = { n: number, origin: Vector3, dir: Vector3, dist: number, t0: number }
type Att = {
	n: number,
	point: Vector3,
	normal: Vector3,
	part: BasePart,
	t0: number,
	startPos: Vector3,
	peak: number,
	lastLos: number,
	stuckPos: Vector3,
	stuckT: number,
	hangT: number?, -- 2026-12-12 when the body first arrived at a plain anchor (HangSeconds)
	goal: Vector3?, -- arrival goal above a top surface / ledge lip (the reel pulls you onto it, not into the anchor)
	rootH: number,
	loose: boolean, -- an unanchored prop: the anchor follows the part
	localPt: Vector3,
	localN: Vector3,
	under: boolean, -- an underside (ceiling / overhang soffit) anchor
	lastMantle: number,
	-- underside two-stage arrival: first swing OUT past the rim (below the overhang), then up and back over it
	waypoint: Vector3?,
	dirU: Vector3?,
	edgeAlong: number,
	srvSeen: boolean, -- v2.2: the server has confirmed this attachment (MF_HookState "attached")
	ground: boolean, -- v2.3: a floor anchor at / below your feet: pulled THROUGH it (speed kept), not onto it
	popped: boolean?, -- 2026-12-12 ground pull: the attach pop has been applied
	skim: boolean?, -- 2026-12-12 ground pull that started on the floor
}
type Ret = { pos: Vector3, t0: number, fwd: Vector3 }

local state = "idle"
local shot: Shot? = nil
local att: Att? = nil
local ret: Ret? = nil
local seq = 0
local missUntil = 0
local predictedReady = 0 -- server time
local jumpQueued = false
local myHook: GrappleHook.Hook? = nil

local deps = {
	send = function(_op: string, _p: { [string]: any }) end,
	ability = function(): string
		return "none"
	end,
	stunned = function(): boolean
		return false
	end,
	setBoost = function(_v: number) end,
	-- v2.4: release momentum hand-off (Movement.SetGrappleCarry); default = the shared boost path only (variant A)
	setCarry = function(_v: Vector3, _secs: number) end,
	rebase = function() end,
	aimRay = function(): Ray
		local cam = workspace.CurrentCamera
		return Ray.new(cam.CFrame.Position, cam.CFrame.LookVector)
	end,
	-- reference footage: arriving at a ledge ends in a ledge grab -> hand over to the mantle (Vault) with this direction
	mantle = function(_dir: Vector3): boolean
		return false
	end,
	-- first person: where the rope starts (the visible throwing hand) + throw / hold presentation
	fpLauncher = function(): Attachment?
		return nil
	end,
	onFire = function() end,
	setHolding = function(_on: boolean) end,
}

Grapple.Log = {} :: { { [string]: any } }
-- Killstreak & Overclock v1 (OCClient, Light Dual Grapple). Both are nil / return nil without Overclock, so the
-- standard grapple is unchanged:
--   probe(from, dir, len, n) -> Vector3?   the hook reached an ENEMY on this step (the tether is then the server's)
--   accel(pos) -> Vector3?                 extra acceleration while attached (the second anchor's pull)
Grapple.Hooks = { probe = nil, accel = nil } :: { probe: ((Vector3, Vector3, number, number) -> Vector3?)?, accel: ((Vector3) -> Vector3?)? }
local function note(e: { [string]: any })
	e.t = os.clock()
	table.insert(Grapple.Log, e)
	if #Grapple.Log > 300 then
		table.remove(Grapple.Log, 1)
	end
end

local function parts(): (Humanoid?, BasePart?)
	local c = player.Character
	if not c then
		return nil, nil
	end
	return c:FindFirstChildOfClass("Humanoid"), c:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
local function setFilter()
	local list: { Instance } = { Fx.Folder(), GrappleHook.Folder() }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(list, p.Character)
		end
	end
	params.FilterDescendantsInstances = list
end

local function grappleable(r: RaycastResult): boolean
	local inst = r.Instance
	if not inst:IsA("BasePart") or not inst.CanCollide or inst:GetAttribute("MF_NoGrapple") == true then
		return false
	end
	local m = inst:FindFirstAncestorOfClass("Model")
	if m and m:FindFirstChildOfClass("Humanoid") then
		return false -- never a character
	end
	if not inst.Anchored and tune("AllowLooseParts") < 0.5 then
		return false
	end
	if r.Normal.Y < tune("UndersideNormalY") and tune("AllowUndersides") < 0.5 then
		return false
	end
	return true
end

local function launcherAtt(): Attachment?
	local fp = deps.fpLauncher()
	if fp then
		return fp
	end
	local c = player.Character
	return c and GrappleHook.Launcher(c)
end

local function launcherPos(): Vector3?
	local a = launcherAtt()
	return a and a.WorldPosition
end

-- Studio test hook: the current attachment record (read-only use)
function Grapple.Debug(): any
	return att
end

function Grapple.State(): string
	return state
end

function Grapple.Active(): boolean
	return state == "attached"
end

-- seconds until a new shot is allowed (full cooldown after an attach, MissCooldown after a miss / cancel)
function Grapple.ReadyIn(): number
	local srv = player:GetAttribute("MF_GrappleReadyAt")
	local at = math.max(if typeof(srv) == "number" then srv else 0, predictedReady)
	return math.max(0, at - workspace:GetServerTimeNow(), missUntil - os.clock())
end

---------------------------------------------------------------------------------------------------- transitions
local function toRetract(from: Vector3, fwd: Vector3)
	state = "retracting"
	ret = { pos = from, t0 = os.clock(), fwd = fwd }
end

local function miss(why: string, at: Vector3)
	local s = shot
	shot = nil
	missUntil = os.clock() + tune("MissCooldown")
	toRetract(at, if s then s.dir else Vector3.zAxis)
	Fx.Sound("deny", at, 0.9)
	deps.send("mf_grapple_end", { n = if s then s.n else 0, why = why })
	note({ kind = "grapple_miss", why = why, dist = if s then s.dist else 0 })
end

-- end of the attached phase. carry = keep the velocity (capped); false = leave it exactly as it is
local function detach(why: string, carry: boolean)
	local a = att
	if not a then
		return
	end
	att = nil
	deps.setHolding(false)
	-- real-match cooldown (4 s .. 7.5 s by attached time, from detach); the server publishes the authoritative value
	local k = math.clamp((os.clock() - a.t0) / math.max(0.1, tune("MaxSeconds")), 0, 1)
	predictedReady = workspace:GetServerTimeNow() + tune("CooldownMin") + (tune("CooldownMax") - tune("CooldownMin")) * k
	local hum, hrp = parts()
	MoveState.Release("grapple")
	if hum and hum.Health > 0 then
		hum:ChangeState(Enum.HumanoidStateType.Freefall)
	end
	local relSpeed = 0
	if hrp and carry then
		local v = hrp.AssemblyLinearVelocity
		local orig = v
		local keep = tune("ReleaseKeep") >= 0.5 -- owner 2026-12-12: the pull's velocity is carried intact
		if not keep and v.Magnitude > tune("MaxSpeed") then
			v = v.Unit * tune("MaxSpeed")
		end
		local up = if keep then v.Y else math.min(v.Y, tune("ReleaseUpCap"))
		if why == "arrive" then
			-- measured: the steep last stretch up a face left vy 30 (16 studs over the roof, 53 studs past the edge); keep the
			-- forward speed, cap the upward part to a modest hop over the lip
			up = math.min(up, tune("ArriveUpCap"))
		elseif why == "jump" then
			up = math.max(up, tune("JumpOffUp"))
		elseif why ~= "rejected" and why ~= "ceiling" and why ~= "landed" and why ~= "through" and not a.ground then
			-- small landing assist: only right at a top surface or a ledge lip, never a launch
			local dist = (a.point - hrp.Position).Magnitude
			if dist <= tune("AssistDistance") and up < tune("AssistUp") then
				local onTop = a.normal.Y > 0.6
				local lip = false
				if not onTop then
					setFilter()
					local q = a.point - Vector3.new(a.normal.X, 0, a.normal.Z) * 1.0 + Vector3.new(0, 4.0, 0)
					local r = workspace:Raycast(q, Vector3.new(0, -4.5, 0), params)
					lip = r ~= nil and r.Normal.Y > 0.7
				end
				if onTop or lip then
					up = tune("AssistUp")
				end
			end
		end
		v = Vector3.new(v.X, up, v.Z)
		if (v - orig).Magnitude > 1e-3 then
			hrp.AssemblyLinearVelocity = v
		end
		relSpeed = v.Magnitude
		-- v2.4 exit carry (A/B/C comparison, CoreTune_Grapple_ExitCarry 0/1/2): seeded from the ACTUAL horizontal release
		-- velocity (already capped at MaxSpeed above); not for a stun or unequip release
		local variant = math.floor(tune("ExitCarry") + 0.5)
		local secs = if variant == 1 then tune("ExitCarryB") elseif variant == 2 then tune("ExitCarryC") else 0
		if why == "stunned" or why == "unequip" then
			secs = 0
		end
		deps.setCarry(Vector3.new(v.X, 0, v.Z), secs)
	end
	deps.rebase()
	toRetract(a.point, -a.normal)
	Fx.Sound("catch", nil, 1.3)
	local dist = if hrp then (hrp.Position - a.startPos).Magnitude else 0
	note({ kind = "grapple_end", why = why, secs = os.clock() - a.t0, dist = dist, peak = a.peak, endSpeed = relSpeed, endVy = if hrp then hrp.AssemblyLinearVelocity.Y else 0 })
	deps.send("mf_grapple_end", { n = a.n, why = why })
end

local function attach(s: Shot, r: RaycastResult)
	local hum, hrp = parts()
	if not hum or not hrp or hum.Health <= 0 then
		return miss("dead", r.Position)
	end
	if not MoveState.Claim("grapple", true) then
		return miss("busy", r.Position)
	end
	shot = nil
	state = "attached"
	att = {
		n = s.n,
		point = r.Position,
		normal = r.Normal,
		part = r.Instance :: BasePart,
		t0 = os.clock(),
		startPos = hrp.Position,
		peak = 0,
		lastLos = os.clock(),
		stuckPos = hrp.Position,
		stuckT = os.clock(),
		goal = nil,
		rootH = hum.HipHeight + hrp.Size.Y / 2,
		loose = not (r.Instance :: BasePart).Anchored,
		localPt = (r.Instance :: BasePart).CFrame:PointToObjectSpace(r.Position),
		localN = (r.Instance :: BasePart).CFrame:VectorToObjectSpace(r.Normal),
		under = r.Normal.Y < -0.5,
		lastMantle = 0,
		waypoint = nil,
		dirU = nil,
		edgeAlong = 0,
		srvSeen = false,
		-- v2.3 (owner footage 33-36 s: fired at the street below / ahead, dived and skimmed along it at speed): a top
		-- surface that is not above your feet is a GROUND anchor - no arrival goal, no braking, pulled through it
		ground = r.Normal.Y > 0.6 and (r.Instance :: BasePart).Anchored
			and r.Position.Y <= hrp.Position.Y - (hum.HipHeight + hrp.Size.Y / 2) + tune("GroundAnchorRise"),
	}
	-- arrival goal (owner test 2026-12-02: a wall anchor just under a roof lip parked the player below the edge):
	-- a top-surface anchor -> stand on it; a wall anchor with a ledge lip within 5 studs above -> just over the lip
	local a0 = att :: Att
	setFilter()
	if a0.loose or a0.ground then
		-- a moving prop: no arrival goal (hang / swing below it); a ground anchor: pulled through (no goal)
		a0.goal = nil
	elseif r.Normal.Y > 0.6 then
		a0.goal = r.Position + Vector3.new(0, a0.rootH + 0.6, 0)
	elseif a0.under then
		-- underside (reference footage: pulled up, swung along under the overhang and up over its rim): find the rim in
		-- the direction you are travelling; if the overhang has a reachable top there, that becomes the arrival goal,
		-- otherwise you hang / swing below it
		local dir = CoreGeom.Flat(r.Position - hrp.Position) or CoreGeom.Flat(workspace.CurrentCamera.CFrame.LookVector)
		if dir then
			local edgeD: number? = nil
			for d = 1, math.floor(tune("RimSearch")) do
				local q = r.Position + dir * d - Vector3.new(0, 0.5, 0)
				if not workspace:Raycast(q, Vector3.new(0, 3, 0), params) then
					edgeD = d
					break
				end
			end
			if edgeD then
				-- v2.2 (measured: an anchor within ~1.6 studs of the rim probed OUTSIDE the slab -> no goal, hung until
				-- timeout): the probe may step back toward the player, so it always lands on the slab inside the rim
				local q2 = r.Position + dir * math.max(-1.5, (edgeD :: number) - 1.6)
				local top = workspace:Raycast(Vector3.new(q2.X, r.Position.Y + 40, q2.Z), Vector3.new(0, -41, 0), params)
				if top and top.Normal.Y > 0.7 and top.Position.Y > r.Position.Y and top.Position.Y - r.Position.Y < 12 then
					a0.goal = top.Position + Vector3.new(0, a0.rootH + 0.8, 0)
					-- measured: aiming straight at the goal pinned the player under the ceiling short of the edge
					a0.dirU = dir
					a0.edgeAlong = edgeD :: number
					a0.waypoint = r.Position + dir * ((edgeD :: number) + 2.0) - Vector3.new(0, 3.2, 0)
				end
			end
		end
	elseif math.abs(r.Normal.Y) < 0.5 then
		local nflat = CoreGeom.Flat(r.Normal)
		if nflat then
			-- Combat Dev bug fix (2026-12-11, measured: an anchor 6.6 studs under a roof lip got no goal, hit the wall, bounced
			-- and hung until the 4 s time-out): the lip is searched up to LipSearch above the anchor (was a fixed 5.5)
			local q = r.Position - nflat * 1.2 + Vector3.new(0, tune("LipSearch"), 0)
			local top = workspace:Raycast(q, Vector3.new(0, -(tune("LipSearch") + 1), 0), params)
			if top and top.Normal.Y > 0.7 and top.Position.Y > r.Position.Y - 0.5 then
				a0.goal = top.Position - nflat * 1.0 + Vector3.new(0, a0.rootH + 0.8, 0)
			end
		end
	end
	jumpQueued = false
	predictedReady = 0 -- blocked while attached by the state itself; the cooldown is set at detach
	deps.setHolding(true)
	if myHook then
		GrappleHook.Burst(myHook)
	end
	hum:ChangeState(Enum.HumanoidStateType.Physics)
	Fx.Sound("block", r.Position, 1.6)
	deps.send("mf_grapple", { n = s.n, point = r.Position, normal = r.Normal, part = r.Instance, localPt = a0.localPt, localN = a0.localN })
	note({ kind = "grapple_attach", n = s.n, dist = s.dist, secs = os.clock() - s.t0, normalY = r.Normal.Y, part = r.Instance.Name, loose = a0.loose, under = a0.under, goal = a0.goal ~= nil, ground = a0.ground })
end

-- the ability input (tap): fire / cancel / detach. dir = optional aim direction (tests)
function Grapple.Activate(dir: Vector3?): string
	if state == "extending" then
		local s = shot
		miss("cancel", if s then s.origin + s.dir * s.dist else Vector3.zero)
		return "cancel"
	end
	if state == "attached" then
		detach("release", true)
		return "release"
	end
	if deps.ability() ~= "grapple" then
		return "not_equipped"
	end
	local hum, hrp = parts()
	if not hum or not hrp or hum.Health <= 0 then
		return "nochar"
	end
	if deps.stunned() then
		Fx.Sound("deny")
		return "stunned"
	end
	if Grapple.ReadyIn() > 0 then
		Fx.Sound("deny")
		return "cooldown"
	end
	local origin = launcherPos() or (hrp.Position + Vector3.new(0, 1.2, 0))
	local d: Vector3
	if dir then
		d = dir.Unit
	else
		-- converge on what the crosshair is on (camera ray), fired from the hand
		setFilter()
		local ray = deps.aimRay()
		local camExtra = (ray.Origin - origin).Magnitude
		local hit = workspace:Raycast(ray.Origin, ray.Direction.Unit * (tune("Range") + camExtra), params)
		local target = if hit then hit.Position else ray.Origin + ray.Direction.Unit * (tune("Range") + camExtra)
		local to = target - origin
		d = if to.Magnitude > 0.5 then to.Unit else ray.Direction.Unit
	end
	seq += 1
	shot = { n = seq, origin = origin, dir = d, dist = 0, t0 = os.clock() }
	state = "extending"
	ret = nil
	Fx.Sound("throw", origin, 1.35)
	deps.onFire()
	deps.send("mf_grapple_fire", { n = seq, origin = origin, dir = d })
	note({ kind = "grapple_fire", n = seq })
	return "fire"
end

-- the server refused the fire or the attach: retract / detach without changing the velocity, trust its cooldown
-- v2.2: only a refusal for the CURRENT shot / attachment (matching n) acts; a late refusal for an earlier one is ignored
function Grapple.OnReject(op: string, why: string?, n: any)
	local cur = if att then (att :: Att).n elseif shot then (shot :: Shot).n else nil
	if cur == nil or n ~= cur then
		note({ kind = "grapple_reject_ignored", op = op, why = why, n = n, cur = cur })
		return
	end
	note({ kind = "grapple_reject", op = op, why = why, n = n })
	if op == "mf_grapple" then
		predictedReady = 0
	end
	if state == "extending" then
		local s = shot
		shot = nil
		toRetract(if s then s.origin + s.dir * s.dist else Vector3.zero, if s then s.dir else Vector3.zAxis)
	elseif state == "attached" then
		detach("rejected", false)
	end
end

local function hardReset()
	-- death / respawn: no velocity changes, no messages beyond the end notice
	if state == "attached" then
		MoveState.Release("grapple")
	end
	local n = if att then (att :: Att).n elseif shot then (shot :: Shot).n else 0
	if state == "extending" or state == "attached" then
		deps.send("mf_grapple_end", { n = n, why = "respawn" })
	end
	state, shot, att, ret = "idle", nil, nil, nil
	deps.setHolding(false)
	if myHook then
		GrappleHook.Hide(myHook)
	end
end

---------------------------------------------------------------------------------------------------- simulation
local function stepExtend(dt: number)
	local s = shot
	if not s then
		state = "idle"
		return
	end
	setFilter()
	local step = tune("ExtendSpeed") * dt
	local from = s.origin + s.dir * s.dist
	local newDist = math.min(tune("Range"), s.dist + step)
	local r = workspace:Raycast(from, s.dir * (newDist - s.dist + 0.05), params)
	if Grapple.Hooks.probe then
		local epos = Grapple.Hooks.probe(from, s.dir, if r then (r.Position - from).Magnitude else newDist - s.dist + 0.05, s.n)
		if epos then
			-- Overclock: latched an enemy. No surface attach; the hook comes back and the server owns the tether + cooldown
			shot = nil
			toRetract(epos, s.dir)
			note({ kind = "grapple_enemy", n = s.n })
			return
		end
	end
	if r then
		s.dist = (r.Position - s.origin).Magnitude
		if grappleable(r) then
			attach(s, r)
		else
			miss(if r.Normal.Y < tune("UndersideNormalY") and tune("AllowUndersides") < 0.5 then "underside" else "surface", r.Position)
		end
		return
	end
	s.dist = newDist
	if s.dist >= tune("Range") - 1e-3 then
		miss("range", s.origin + s.dir * s.dist)
	end
end

local function stepAttached(dt: number)
	local a = att :: Att
	local hum, hrp = parts()
	if not hum or not hrp or hum.Health <= 0 then
		return hardReset()
	end
	if MoveState.Owner() ~= "grapple" then
		-- a vault / mantle (or another forced owner) took over: stop our forces, keep its velocity
		att = nil
		deps.setHolding(false)
		toRetract(a.point, -a.normal)
		deps.send("mf_grapple_end", { n = a.n, why = "handover" })
		note({ kind = "grapple_end", why = "handover", secs = os.clock() - a.t0 })
		return
	end
	if deps.stunned() then
		return detach("stunned", true)
	end
	if jumpQueued then
		jumpQueued = false
		return detach("jump", true)
	end
	local t = os.clock()
	if t - a.t0 > tune("MaxSeconds") then
		return detach("time", true)
	end
	if not a.part.Parent then
		return detach("anchor_gone", true)
	end
	-- v2.2: the server can end the attachment by itself (timeout, anchor gone, stun, leash ...): once it has confirmed
	-- this attachment, a later non-"attached" hook state means it is over - follow it (no velocity change beyond detach)
	local hs = (player.Character :: Model):GetAttribute("MF_HookState")
	if hs == "attached" then
		a.srvSeen = true
	elseif a.srvSeen then
		return detach("server_end", true)
	end
	if a.loose then
		-- the anchor rides on the moving part
		a.point = a.part.CFrame:PointToWorldSpace(a.localPt)
		a.normal = a.part.CFrame:VectorToWorldSpace(a.localN)
	end
	setFilter()
	local pos = hrp.Position
	local goal = a.goal or a.point
	if a.waypoint and a.dirU then
		-- stage 1 until the body is past the rim, then stage 2 (the goal on top)
		if (pos - a.point):Dot(a.dirU) >= a.edgeAlong + 1.2 then
			a.waypoint = nil
		else
			goal = a.waypoint
		end
	end
	-- owner 2026-12-12: feet to the anchor, and S trades forward for upward (raises the aim point); plain anchors only
	local liftBack = 0
	if a.skim and goal == a.point then
		-- owner 2026-12-12: a ground pull carries you slightly up and over the point (feet to the anchor, not the waist)
		goal += Vector3.new(0, a.rootH + tune("GroundLift"), 0)
	end
	if goal == a.point and not a.goal and not a.ground and not a.loose and not a.under then
		goal += Vector3.new(0, a.rootH * math.clamp(tune("FeetToAnchor"), 0, 1), 0)
		local fd = CoreGeom.Flat(a.point - pos)
		if fd then
			liftBack = math.clamp(-hum.MoveDirection:Dot(fd), 0, 1)
			goal += Vector3.new(0, tune("BackLift") * liftBack, 0)
		end
	end
	local r = goal - pos
	local dist = r.Magnitude
	-- cable cut: geometry between the chest and the anchor (no cable wrapping)
	if t - a.lastLos >= tune("LosEvery") then
		a.lastLos = t
		local chest = pos + Vector3.new(0, 1.2, 0)
		local tc = a.point - chest
		local hit = workspace:Raycast(chest, tc.Unit * math.max(0, tc.Magnitude - 1.0), params)
		if hit and hit.Instance ~= a.part then
			return detach("cut", true)
		end
	end
	-- blocked: not moving while still far from the anchor
	if (pos - a.stuckPos).Magnitude > 0.8 then
		a.stuckPos, a.stuckT = pos, t
	elseif t - a.stuckT > tune("StuckSeconds") and dist > tune("NearDistance") then
		return detach("blocked", true)
	end
	-- v2.3 ground anchor: pulled THROUGH it - at (or once moving past) the anchor the cable lets go and the speed is kept
	-- (owner footage: the pull becomes ground speed; it never stops on the anchor)
	if a.ground then
		local toA = Vector3.new(a.point.X - pos.X, 0, a.point.Z - pos.Z)
		local vel = hrp.AssemblyLinearVelocity
		local vh = Vector3.new(vel.X, 0, vel.Z)
		if toA.Magnitude < tune("GroundThroughDistance") or (toA.Magnitude < 12 and toA:Dot(vh) < 0) then
			return detach("through", true)
		end
	end
	-- 2026-12-12 ArriveCarry at a ledge / roof edge (owner clip 4.7 s: you fly over the railing and carry well onto the roof;
	-- before, the reel braked onto the standing spot and handed over to a slow mantle): once the feet clear the lip, let go
	-- with the speed kept
	local goalCarry = a.goal ~= nil and goal == a.goal and tune("ArriveCarry") >= 0.5
	if goalCarry and dist < tune("NearDistance") + 4 and pos.Y > (a.goal :: Vector3).Y - 0.5 then
		return detach("arrive", true)
	end
	-- landed on the surface the grapple brought you to: detach automatically
	if not a.ground and dist < tune("NearDistance") and hrp.AssemblyLinearVelocity.Y <= 2 then
		local floor = workspace:Raycast(pos, Vector3.new(0, -(a.rootH + 0.6), 0), params)
		if floor and floor.Normal.Y > 0.7 then
			return detach("landed", true)
		end
	end
	-- ledge grab: near an arrival goal, hand over to the mantle (reference: hands catch the ledge); if no mantle is
	-- possible from here the reel carries on and "landed" ends it
	if a.goal and dist < tune("NearDistance") + 4 and t - a.lastMantle > 0.1 and (not goalCarry or hrp.AssemblyLinearVelocity.Magnitude < 20) then
		a.lastMantle = t
		local md = CoreGeom.Flat(goal - pos)
		if md and deps.mantle(md) then
			return -- the vault / mantle now owns the velocity; the hand-over branch above cleans up next step
		end
	end
	if dist < 1e-3 then
		return
	end
	local u = r / dist
	local v = hrp.AssemblyLinearVelocity
	if a.ground and not a.popped then
		a.popped = true
		local fl = workspace:Raycast(pos, Vector3.new(0, -(a.rootH + 1.0), 0), params)
		-- only a ground point level with the floor you stand on (a street below a roof is a dive, not a skim)
		if fl and fl.Normal.Y > 0.7 and math.abs(a.point.Y - fl.Position.Y) < 2 and tune("GroundPop") > 0 then
			v = Vector3.new(v.X, math.max(v.Y, tune("GroundPop")), v.Z)
			a.skim = true -- started on the floor: ride just above it (a dive from a roof keeps its normal fall)
		end
	end
	-- 1. partial gravity while on the cable (the engine applies full gravity; give part of it back) - except with a ceiling
	-- right overhead (measured: the lift pressed the head into an overhang and friction pinned the player under it):
	-- then no lift and a slight downward bias so the body slides along / out from under the ceiling
	local overhead = workspace:Raycast(pos, Vector3.new(0, a.rootH * 0 + 2.9, 0), params)
	if overhead and overhead.Normal.Y < -0.5 then
		v = Vector3.new(v.X, math.min(v.Y, -3), v.Z)
	else
		-- v2.3: the reduced gravity only holds you up while the cable pulls UP; pulling down / out over a drop (owner
		-- footage: the dive to the street) you fall with full gravity, blended by the cable's downward slope
		local down = math.clamp(-u.Y / math.max(0.05, tune("DownPullSlope")), 0, 1)
		local gs = tune("GravityScale") + (1 - tune("GravityScale")) * down
		if a.skim then
			gs = 0 -- 2026-12-12 ground pull: ride the line just above the floor (no sag back onto it)
		end
		v += Vector3.new(0, workspace.Gravity * (1 - gs) * dt, 0)
	end
	-- 2. reel-in along the cable, easing to zero near the anchor
	local target = tune("PullSpeed")
	-- an arrival goal IS the standing spot: reel right onto it (measured: holding 2.8 short of a ledge goal left the body
	-- hovering outside the face with the feet just under the edge)
	-- a loose prop (reference: swing BELOW a hanging cube): stop the reel 6 studs short so you hang and swing under it
	local near, hold = tune("NearDistance") + (if a.loose then 4 else 0), if a.goal then 0.5 elseif a.loose then 6 else tune("HoldDistance")
	-- 2026-12-12 ArriveCarry: a plain anchor keeps the full reel speed right up to HoldDistance, then the cable goes slack
	-- (no braking), so you hit the wall / carry on at speed and a release near the point keeps it
	local plain = not a.goal and not a.loose and not a.under and not a.ground
	-- only on the way in: once you have arrived (hangT) the normal gentle hold returns (measured: a slack cable at the
	-- wall re-pulled at full speed and bounced you up and down)
	local carryOn = plain and tune("ArriveCarry") >= 0.5
	local carry = carryOn and a.hangT == nil
	if dist < near and not a.ground and not carry and not goalCarry then
		target *= math.clamp((dist - hold) / math.max(0.1, near - hold), 0, 1)
	end
	if plain and tune("HangSeconds") > 0 then
		if dist < hold + 0.5 then
			a.hangT = a.hangT or t
			if t - (a.hangT :: number) > tune("HangSeconds") then
				return detach("hang", true)
			end
		end
	end
	-- v2.2 (measured: ~9 studs past an over-the-rim goal): in the final goal stage the reel speed follows a braking
	-- profile, so the body can actually stop at the goal (v^2 = 2 a d) instead of easing only inside NearDistance
	local stage2 = a.goal ~= nil and goal == a.goal
	if stage2 and not goalCarry then
		target = math.min(target, math.sqrt(2 * tune("GoalBrake") * math.max(0, dist - hold)))
	end
	local radial = v:Dot(u)
	local accel = tune("PullAccel") * dt
	if carry and dist <= hold then
		-- slack cable: no reel force either way (momentum carries; the wall stops you). Until you arrive the reel never brakes
		-- you, so a release on the way in keeps the full speed
	elseif radial < target then
		v += u * math.min(target - radial, accel)
	elseif radial > target and not carry then
		v -= u * math.min(radial - target, accel)
	end
	-- 3. steering across the cable: camera-relative movement keys (forward follows the camera pitch)
	local md = hum.MoveDirection
	if liftBack > 0 then
		-- the back part of the input is the lift above (raised aim point), not a steering push
		local fd = CoreGeom.Flat(a.point - pos) :: Vector3
		md -= fd * md:Dot(fd)
	end
	if md.Magnitude > 0.1 then
		local cam = workspace.CurrentCamera.CFrame
		local flatLook = CoreGeom.Flat(cam.LookVector) or Vector3.new(0, 0, -1)
		local flatRight = CoreGeom.Flat(cam.RightVector) or Vector3.xAxis
		local wish = cam.LookVector * md:Dot(flatLook) + cam.RightVector * md:Dot(flatRight)
		local across = wish - u * wish:Dot(u)
		if across.Magnitude > 0.05 then
			-- v2.3: along the ground (no swing to build) steering is the control - stronger, so you can carve a curve
			v += across.Unit * (if a.ground then tune("GroundSteerAccel") else tune("SteerAccel")) * dt * math.min(1, md.Magnitude)
		end
	end
	-- 4. damp the speed across the cable (smooth swings, no violent oscillation)
	-- v2.2: with no steering input close to the goal, the sideways carry (from the rim waypoint) settles quickly instead of
	-- flying past the goal; steering keeps the normal light damping (momentum and swings stay player-controlled)
	local damp = tune("SwingDamp")
	if a.skim then
		damp = math.max(damp, tune("GoalSettleDamp")) -- 2026-12-12: the pop settles onto the line instead of floating off
	end
	if stage2 and md.Magnitude <= 0.1 and dist < tune("GoalSettleDistance") then
		damp = tune("GoalSettleDamp")
	end
	local vr = u * v:Dot(u)
	local vt = (v - vr) * math.max(0, 1 - damp * dt)
	v = vr + vt
	-- 5. never push into walls / ceilings ahead (except the anchor's own surface near the end)
	-- (whole body: feet to head). Edge lift (owner test 2026-12-02: a roof-to-roof pull sagging ~2 studs caught the
	-- feet on the next roof's edge and stopped dead): a wall-like obstacle whose top is at most EdgeLift above the feet
	-- is cleared by lifting over it - forward speed kept - instead of stopping against it.
	if v.Magnitude > 1 then
		local h = a.rootH + 2.4
		local centre = pos + Vector3.new(0, (2.4 - a.rootH) / 2, 0)
		local res = workspace:Blockcast(CFrame.lookAt(centre, centre + v.Unit), Vector3.new(1.8, h, 1.0), v.Unit * (v.Magnitude * dt * 1.5 + 0.4), params)
		-- measured: with the head just touching a ceiling the cast starts overlapping it and reports a zero-distance hit whose
		-- normal points back along the motion, which cancelled ALL movement (pinned under an overhang) - ignore those
		if res and res.Distance > 0.05 then
			local n = res.Normal
			local lifted = false
			local nflat = CoreGeom.Flat(n)
			if math.abs(n.Y) < 0.7 and nflat then
				local feetY = pos.Y - a.rootH
				local q = res.Position - nflat * 0.8 + Vector3.new(0, 5, 0)
				local top = workspace:Raycast(Vector3.new(q.X, feetY + 5, q.Z), Vector3.new(0, -5.2, 0), params)
				if top and top.Normal.Y > 0.7 and top.Position.Y - feetY <= 4.5 then
					v = Vector3.new(v.X, math.max(v.Y, 28), v.Z)
					lifted = true
				end
			end
			if not lifted then
				local into = v:Dot(n)
				if into < 0 then
					v -= n * into
				end
			end
		end
	end
	if Grapple.Hooks.accel then
		local extra = Grapple.Hooks.accel(hrp.Position)
		if extra then
			v += extra * dt -- Overclock slot 2 anchor (bounded with everything else below)
		end
	end
	-- 6. bounded
	if v.Magnitude > tune("MaxSpeed") then
		v = v.Unit * tune("MaxSpeed")
	end
	hrp.AssemblyLinearVelocity = v
	-- upright, facing the camera yaw (the Physics state does not keep the body upright)
	local look = CoreGeom.Flat(workspace.CurrentCamera.CFrame.LookVector)
	if look then
		hrp.CFrame = CFrame.lookAt(pos, pos + look)
	end
	hrp.AssemblyAngularVelocity = Vector3.zero
	a.peak = math.max(a.peak, v.Magnitude)
end

---------------------------------------------------------------------------------------------------- drawing
type Remote = { hook: GrappleHook.Hook, st: string, pos: Vector3, fwd: Vector3, retT: number, retFrom: Vector3 }
local remotes: { [Model]: Remote } = {}

local function drawLocal(dt: number)
	local c = player.Character
	if not c then
		return
	end
	if not myHook or not myHook.model.Parent then
		myHook = GrappleHook.New("local")
	end
	local h = myHook :: GrappleHook.Hook
	local launcher = launcherAtt()
	if state == "extending" and shot then
		local s = shot :: Shot
		GrappleHook.Draw(h, launcher, s.origin + s.dir * s.dist, s.dir, 0, 0.35)
	elseif state == "attached" and att then
		local a = att :: Att
		GrappleHook.Draw(h, launcher, a.point, -a.normal, 1, 0)
	elseif state == "retracting" and ret then
		local rt = ret :: Ret
		local target = if launcher then launcher.WorldPosition else rt.pos
		local to = target - rt.pos
		local step = tune("RetractSpeed") * dt
		if to.Magnitude <= step + 0.5 then
			ret = nil
			state = "idle"
			GrappleHook.Hide(h)
			note({ kind = "retract_done", secs = os.clock() - rt.t0 })
			return
		end
		rt.pos += to.Unit * step
		GrappleHook.Draw(h, launcher, rt.pos, -to.Unit, 0.15, 0.6)
	else
		GrappleHook.Hide(h)
	end
end

local function drawRemotes(dt: number)
	local now = workspace:GetServerTimeNow()
	for _, p in Players:GetPlayers() do
		local c = p.Character
		if p ~= player and c then
			local st = c:GetAttribute("MF_HookState")
			local rm = remotes[c]
			if (st == "extending" or st == "attached" or st == "retracting") and not rm then
				rm = { hook = GrappleHook.New(p.Name), st = "idle", pos = Vector3.zero, fwd = Vector3.zAxis, retT = 0, retFrom = Vector3.zero }
				remotes[c] = rm
			end
			if rm then
				local r = rm :: Remote
				local launcher = GrappleHook.Launcher(c)
				if st == "extending" then
					local o, d, t0 = c:GetAttribute("MF_HookOrigin"), c:GetAttribute("MF_HookDir"), c:GetAttribute("MF_HookT0")
					if typeof(o) == "Vector3" and typeof(d) == "Vector3" and typeof(t0) == "number" then
						local dist = math.clamp((now - t0) * tune("ExtendSpeed"), 0, tune("Range"))
						r.pos, r.fwd = o + d * dist, d
						GrappleHook.Draw(r.hook, launcher, r.pos, r.fwd, 0, 0.35)
					end
				elseif st == "attached" then
					local pt, nrm = c:GetAttribute("MF_GrapplePt"), c:GetAttribute("MF_HookNormal")
					-- v2.2 moving anchors: follow the server-confirmed part (ObjectValue) with the part-local point /
					-- normal; the world-space attributes are the fallback (part not replicated / streamed in yet)
					local ov = c:FindFirstChild("MF_HookPart")
					local lp, ln = c:GetAttribute("MF_HookLocalPt"), c:GetAttribute("MF_HookLocalN")
					if ov and ov:IsA("ObjectValue") and typeof(lp) == "Vector3" and typeof(ln) == "Vector3" then
						local part = ov.Value
						if part and part:IsA("BasePart") and part:IsDescendantOf(workspace) then
							pt = part.CFrame:PointToWorldSpace(lp)
							nrm = part.CFrame:VectorToWorldSpace(ln)
						end
					end
					if typeof(pt) == "Vector3" then
						if r.st ~= "attached" then
							GrappleHook.Burst(r.hook)
						end
						r.pos = pt
						r.fwd = if typeof(nrm) == "Vector3" then -nrm else r.fwd
						GrappleHook.Draw(r.hook, launcher, r.pos, r.fwd, 1, 0)
					elseif r.st == "extending" then
						-- late / out-of-order replication: the state arrived before the point - hold the head where the
						-- extension had it (no flicker, no jump to the origin)
						GrappleHook.Draw(r.hook, launcher, r.pos, r.fwd, 1, 0)
					end
				elseif st == "retracting" then
					if r.st ~= "retracting" then
						r.retFrom = r.pos
					end
					local target = if launcher then launcher.WorldPosition else r.pos
					local to = target - r.pos
					local step = tune("RetractSpeed") * dt
					if to.Magnitude <= step + 0.5 then
						GrappleHook.Hide(r.hook)
					else
						r.pos += to.Unit * step
						GrappleHook.Draw(r.hook, launcher, r.pos, -to.Unit, 0.15, 0.6)
					end
				else
					GrappleHook.Hide(r.hook)
				end
				-- (an attached frame without a point yet keeps "extending" so the burst / hold logic runs once it arrives)
				if not (st == "attached" and r.st == "extending" and typeof(c:GetAttribute("MF_GrapplePt")) ~= "Vector3") then
					r.st = if typeof(st) == "string" then st else "idle"
				end
			end
		end
	end
	for c, rm in remotes do
		if not c.Parent then
			GrappleHook.Destroy(rm.hook)
			remotes[c] = nil
		end
	end
end

---------------------------------------------------------------------------------------------------- start
function Grapple.Start(d: any)
	for k, v in d do
		(deps :: any)[k] = v
	end
	local lastJumpReq = 0
	UserInputService.JumpRequest:Connect(function()
		local t = os.clock()
		local fresh = t - lastJumpReq > 0.1
		lastJumpReq = t
		if state == "attached" and fresh then
			jumpQueued = true
		end
	end)
	player.CharacterAdded:Connect(function()
		hardReset()
	end)
	-- unequip (class / preset change): cancel or detach at once
	player:GetAttributeChangedSignal("MF_Ability"):Connect(function()
		if deps.ability() ~= "grapple" then
			if state == "extending" then
				local s = shot
				miss("unequip", if s then s.origin + s.dir * s.dist else Vector3.zero)
			elseif state == "attached" then
				detach("unequip", true)
			end
		end
	end)
	RunService.PreSimulation:Connect(function(dt)
		if state == "extending" then
			stepExtend(dt)
		elseif state == "attached" and att then
			stepAttached(dt)
		end
	end)
	RunService.RenderStepped:Connect(function(dt)
		drawLocal(dt)
		drawRemotes(dt)
	end)
end

return Grapple
