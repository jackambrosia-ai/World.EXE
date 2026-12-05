--!strict
-- Movement (Core Round Step 1, client): fast baseline run, two-charge Super Dash, momentum carry.
--
-- Controls: one dash input (Q / gamepad B / touch DASH).
--   * Press      -> Dash: 1 charge, DashDistance studs in DashSeconds toward the move input (camera forward if none).
--   * Press again within SuperWindow (0.40 s) of the first press -> Super Dash: the 2nd charge, a SuperSeconds
--     steerable burst at SuperSpeed. Starts at once (during the dash or in its last 0.15 s grace). No timing test:
--     mashing simply works. With no charge left, nothing happens (soft deny tick).
--   * Charges regenerate one after the other (ChargeRegenSeconds each), on the ground or in the air.
-- Momentum: every dash ends at SlipSpeed, easing to RunSpeed over SlipSeconds while you keep moving; speed is
-- kept through jumps (decays slowly in the air); wall-jumps add WallJumpBoost; everything above SoftCap decays.
-- Physics stays on this (owning) client; the SERVER is the judge of charges (CoreMove) and rejects bursts it
-- did not allow (the client then stops the burst at once).
-- Velocity ownership: MoveState "dash" / "super" (WallRun: "wallrun" / "walljump").

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CoreRound = ReplicatedStorage:WaitForChild("WORLD_EXE"):WaitForChild("CoreRound")
local CoreConfig = require(CoreRound:WaitForChild("CoreConfig"))
local CoreGeom = require(CoreRound:WaitForChild("CoreGeom"))
local MoveState = require(script.Parent:WaitForChild("MoveState"))
local MoveEvents = require(script.Parent:WaitForChild("MoveEvents"))
local Fx = require(script.Parent:WaitForChild("Fx"))

local Movement = {}

local player = Players.LocalPlayer
local function tune(k: string): number
	return CoreConfig.Tune("Move", k)
end

-- predicted charges (resynced from the server attributes)
local charges = 2
local regenAt = 0 -- os.clock() when the next charge arrives (0 = full)
local lastOwnPress = -100

-- current burst
type Burst = { kind: string, t0: number, until_: number, dir: Vector3, att: Attachment, lv: LinearVelocity, startPos: Vector3, n: number, speed: number, keep: number }
local burst: Burst? = nil
local firstPressT = -100 -- when the dash that may be extended was pressed
local superUsed = true
local boost = 30
local slipT = -100
local shieldSlow = false
local seq = 0

local send: (op: string, payload: { [string]: any }) -> () = function() end
local stunnedFn: () -> boolean = function()
	return false
end
local teamColor: () -> Color3 = function()
	return CoreConfig.NeutralColor
end
local onDash: (kind: string, dir: Vector3) -> () = function(_kind, _dir) end
-- Movement Foundation v1: the run / sprint / walk / crouch / climb speed comes from the locomotion layer (class profile,
-- acceleration ramp). The Core Round client keeps the default (Move.RunSpeed). Movement stays the ONLY WalkSpeed writer.
local baseFn: () -> number = function()
	return tune("RunSpeed")
end
-- Movement Foundation v1: the second press only becomes a Super Dash when that ability is equipped
local superAllowed: () -> boolean = function()
	return true
end
-- Movement Foundation v1 (owner 2026-12-02): extra FOV degrees from the locomotion layer (speed above the class run)
local fovExtra: () -> number = function()
	return 0
end
function Movement.SetProviders(base: () -> number, super: () -> boolean, fov: (() -> number)?)
	baseFn = base
	superAllowed = super
	if fov then
		fovExtra = fov
	end
end

-- Three-Class Combat Prototype v1 hooks (defaults keep the movement yard unchanged):
--   adsFov: an absolute FOV while aiming down sights (nil = not aiming); Movement stays the only FOV writer
--   burstEnd: told when an EXTERNAL burst (Rampage) ends, with its reason and request number
--   breakable: is this part an intact authored breakable (Rampage drives through it instead of stopping)
local adsFov: () -> number? = function()
	return nil
end
local burstEnd: (kind: string, reason: string, n: number) -> () = function(_k, _r, _n) end
local isBreakable: (inst: Instance) -> boolean = function(_i)
	return false
end
function Movement.SetCombatHooks(h: { adsFov: () -> number?, burstEnd: (string, string, number) -> (), breakable: (Instance) -> boolean })
	adsFov = h.adsFov
	burstEnd = h.burstEnd
	isBreakable = h.breakable
end
local EXTERNAL = { rampage = true }

-- diagnostics (test kit / HUD)
Movement.Log = {} :: { { [string]: any } }
local function note(entry: { [string]: any })
	entry.t = os.clock()
	table.insert(Movement.Log, entry)
	if #Movement.Log > 300 then
		table.remove(Movement.Log, 1)
	end
end

local function regen()
	local max = math.floor(tune("Charges"))
	local t = os.clock()
	while charges < max and regenAt > 0 and t >= regenAt do
		charges += 1
		regenAt = if charges < max then regenAt + tune("ChargeRegenSeconds") else 0
	end
end

local function spend()
	local max = math.floor(tune("Charges"))
	if charges >= max then
		regenAt = os.clock() + tune("ChargeRegenSeconds")
	end
	charges -= 1
end

function Movement.Charges(): (number, number)
	regen()
	local max = math.floor(tune("Charges"))
	if charges >= max or regenAt == 0 then
		return charges, 1
	end
	local f = 1 - (regenAt - os.clock()) / tune("ChargeRegenSeconds")
	return charges, math.clamp(f, 0, 1)
end

function Movement.State(): string
	return if burst then burst.kind else (if MoveState.Owner() then MoveState.Owner() :: string else "run")
end

function Movement.HorizontalSpeed(): number
	local c = player.Character
	local hrp = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp then
		return 0
	end
	local v = hrp.AssemblyLinearVelocity
	return Vector3.new(v.X, 0, v.Z).Magnitude
end

function Movement.SetShieldSlow(on: boolean)
	shieldSlow = on
end

local function parts(): (Humanoid?, BasePart?)
	local c = player.Character
	if not c then
		return nil, nil
	end
	return c:FindFirstChildOfClass("Humanoid"), c:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function wantDir(hum: Humanoid): Vector3
	local md = CoreGeom.Flat(hum.MoveDirection)
	if md and hum.MoveDirection.Magnitude > 0.1 then
		return md
	end
	return CoreGeom.Flat(workspace.CurrentCamera.CFrame.LookVector) or Vector3.new(0, 0, -1)
end

-- Step 1E bug fix (dash into obstacles): while a burst drives the root, the Humanoid may not trip. With the old
-- unlimited push a dash into a wall or rail flipped the character into FallingDown and launched it (measured: up to
-- 200 studs/s up, ~50 studs high, tumbling for over a second).
local function setTrip(enabled: boolean)
	local hum = parts()
	if hum then
		hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, enabled)
	end
end

local function endBurst(reason: string, slip: boolean)
	local b = burst
	if not b then
		return
	end
	burst = nil
	setTrip(true)
	local _, hrp = parts()
	b.lv:Destroy()
	b.att:Destroy()
	MoveState.Release(b.kind)
	if EXTERNAL[b.kind] then
		burstEnd(b.kind, reason, b.n)
	end
	if hrp then
		local endPos = hrp.Position
		note({ kind = b.kind .. "_end", reason = reason, dist = (Vector3.new(endPos.X, 0, endPos.Z) - Vector3.new(b.startPos.X, 0, b.startPos.Z)).Magnitude, secs = os.clock() - b.t0 })
		if slip then
			local v = hrp.AssemblyLinearVelocity
			hrp.AssemblyLinearVelocity = Vector3.new(b.dir.X * tune("SlipSpeed"), v.Y, b.dir.Z * tune("SlipSpeed"))
			boost = math.max(boost, tune("SlipSpeed"))
			slipT = os.clock()
		end
	end
end

local function startBurst(kind: string, dir: Vector3, speed: number, seconds: number, n: number)
	local hum, hrp = parts()
	if not hum or not hrp then
		return
	end
	if burst then
		-- a Super Dash replaces the running dash (same heading, no dip)
		local b = burst
		burst = nil
		b.lv:Destroy()
		b.att:Destroy()
		MoveState.Release(b.kind)
	end
	if not MoveState.Claim(kind, true) then
		return
	end
	local att = Instance.new("Attachment")
	att.Name = "CoreDashAttachment"
	att.Parent = hrp
	local lv = Instance.new("LinearVelocity")
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	lv.PrimaryTangentAxis = Vector3.xAxis
	lv.SecondaryTangentAxis = Vector3.zAxis
	-- Step 1E bug fix: a finite push (reaches dash speed in ~0.005 s) instead of math.huge, so a blocked dash cannot
	-- turn an unlimited force into a launch
	lv.MaxForce = hrp.AssemblyMass * 20000
	lv.PlaneVelocity = Vector2.new(dir.X, dir.Z) * speed
	lv.Parent = hrp
	setTrip(false)
	burst = { kind = kind, t0 = os.clock(), until_ = os.clock() + seconds, dir = dir, att = att, lv = lv, startPos = hrp.Position, n = n, speed = speed, keep = 1 }
	note({ kind = kind, n = n, charges = charges, air = hum.FloorMaterial == Enum.Material.Air })
	Fx.Sound(kind)
	onDash(kind, dir) -- Step 1E: the animation controller picks the front / side / back dash clip from dir
end

-- the dash input
function Movement.Press(): string
	local hum, hrp = parts()
	if not hum or not hrp or hum.Health <= 0 then
		return "nochar"
	end
	local t = os.clock()
	if t - lastOwnPress < tune("MinPressGap") then
		return "spam"
	end
	if stunnedFn() then
		Fx.Sound("deny")
		return "stunned"
	end
	regen()
	lastOwnPress = t
	-- Step 1B comparison switches (the server enforces them too)
	if tune("DashEnabled") < 0.5 then
		Fx.Sound("deny")
		return "disabled"
	end
	-- Super Dash: a second press within SuperWindow of the dash press, once per dash
	if tune("SuperEnabled") >= 0.5 and superAllowed() and not superUsed and t - firstPressT <= tune("SuperWindow") and (burst == nil or burst.kind == "dash") then
		if charges < 1 then
			Fx.Sound("deny")
			note({ kind = "deny", why = "no_charge_super" })
			return "no_charge"
		end
		spend()
		superUsed = true
		seq += 1
		local dir = if burst then burst.dir else (CoreGeom.Flat(hrp.AssemblyLinearVelocity) or wantDir(hum))
		send("super", { n = seq })
		startBurst("super", dir, tune("SuperSpeed"), tune("SuperSeconds"), seq)
		return "super"
	end
	if burst and burst.kind == "super" then
		return "busy"
	end
	if charges < 1 then
		Fx.Sound("deny")
		note({ kind = "deny", why = "no_charge" })
		return "no_charge"
	end
	spend()
	firstPressT = t
	superUsed = false
	seq += 1
	send("dash", { n = seq })
	startBurst("dash", wantDir(hum), tune("DashDistance") / tune("DashSeconds"), tune("DashSeconds"), seq)
	return "dash"
end

-- Three-Class Combat: an EXTERNAL burst (Rampage charge) driven by the same writer as the dash (same obstacle guard,
-- trip guard and MoveState ownership). Steers toward the move input at turnRate; drives through intact authored
-- breakables (the SERVER breaks them); any other wall ends it like a blocked dash. No charge is spent here.
local extTurn = 0
function Movement.ExternalBurst(kind: string, dir: Vector3, speed: number, seconds: number, turnRate: number, n: number): boolean
	local hum, hrp = parts()
	if not hum or not hrp or hum.Health <= 0 or not EXTERNAL[kind] then
		return false
	end
	if burst and not EXTERNAL[burst.kind] then
		endBurst("external", false)
	end
	extTurn = turnRate
	startBurst(kind, dir, speed, seconds, n)
	return burst ~= nil and burst.kind == kind
end

function Movement.EndExternal(kind: string, reason: string)
	if burst and burst.kind == kind then
		endBurst(reason, false)
	end
end

-- the server refused a burst: stop it now and trust the server's charge count
function Movement.OnReject(op: string, why: string?)
	note({ kind = "reject", op = op, why = why })
	if burst and burst.kind == op then
		endBurst("rejected", false)
	end
	local sc = player:GetAttribute("CR_Charges")
	if typeof(sc) == "number" then
		charges = sc
	end
end

-- Step 1B: momentum hand-off from a slide / wall-run exit (speed kept through the air, decays at AirCarryDecay;
-- anything above SoftCap still decays at SoftCapDecay, so chaining cannot accumulate speed without bound)
function Movement.SetBoost(v: number)
	if v == v then
		boost = math.max(boost, math.min(v, CoreConfig.Tune("Slide", "MaxSpeed")))
	end
end

-- Movement Foundation v3: the speed a v3 slide hands back is set EXACTLY (not "at least"): a slide that ended slower
-- than the carried boost must not leave the old boost in place (sprint then recovers through Locomotion's ramp).
-- v3 slide-jump (owner 2026-12-04: "jump during a slide and carry your momentum"): the speed the slide handed over is
-- held for the whole jump (air decay = Slide3.JumpCarryDecay, default 0) and decays on the ground after landing as
-- before. Nothing is added, so chained slide-jumps cannot build speed.
local airHoldAt = -1
function Movement.HoldCarryInAir()
	airHoldAt = os.clock()
end

function Movement.SetCarry(v: number)
	if v == v then
		boost = math.min(math.max(0, v), CoreConfig.Tune("Slide", "MaxSpeed"))
	end
end

-- Grapple v2.4 exit carry (grapple-ONLY): the horizontal release velocity is kept above the shared carry cap
-- (Slide.MaxSpeed) for `seconds`, easing linearly down to that cap, then the normal boost rules take over. It only
-- raises Movement's WalkSpeed target (no extra velocity writer), never above what you released with (<= grapple
-- MaxSpeed), follows your held direction at a limited turn rate, and is cleared by: no input on the ground, reversing,
-- another movement owner (slide / vault / wall-run / dash), stun, respawn, class change. seconds <= 0 = variant A.
local gc = { v = 0, rate = 0, floor = 0, dir = Vector3.zero, t0 = 0 }

function Movement.ClearGrappleCarry(why: string?)
	if gc.v > 0 then
		note({ kind = "grapple_carry_end", why = why or "clear", left = gc.v, secs = os.clock() - gc.t0 })
	end
	gc.v = 0
end

function Movement.SetGrappleCarry(vel: Vector3, seconds: number)
	local h = Vector3.new(vel.X, 0, vel.Z)
	local cap = CoreConfig.Tune("Slide", "MaxSpeed")
	local speed = math.min(h.Magnitude, CoreConfig.Tune("Grapple", "MaxSpeed"))
	Movement.SetBoost(speed) -- the shared path (clamped to the shared cap), as before
	if seconds <= 0 or speed <= cap + 0.5 then
		Movement.ClearGrappleCarry("none")
		return
	end
	gc.v = speed
	gc.floor = cap
	gc.rate = (speed - cap) / seconds
	gc.dir = h.Unit
	gc.t0 = os.clock()
	note({ kind = "grapple_carry", v = speed, secs = seconds })
end

function Movement.GrappleCarry(): number
	return gc.v
end

-- Three-Class Combat: a one-off velocity change commanded by the server (knockback, jump pad launch, slam drive).
-- Written once (like the dash slip); horizontal speed above the run speed is then carried by the same eased carry as
-- the grapple exit (cleared by input reversal, landing without input, another owner, stun or respawn).
function Movement.Impulse(vel: Vector3, carrySeconds: number, why: string)
	local hum, hrp = parts()
	if not hum or not hrp or hum.Health <= 0 then
		return
	end
	if burst and not EXTERNAL[burst.kind] then
		endBurst("impulse", false)
	end
	if vel.Y > 1 then
		hum:ChangeState(Enum.HumanoidStateType.Freefall) -- leave the ground state so the lift is not cancelled
	end
	hrp.AssemblyLinearVelocity = vel
	local h = Vector3.new(vel.X, 0, vel.Z)
	local base = baseFn()
	if h.Magnitude > base + 0.5 and carrySeconds > 0 then
		gc.v = h.Magnitude
		gc.floor = base
		gc.rate = (gc.v - base) / carrySeconds
		gc.dir = h.Unit
		gc.t0 = os.clock()
	end
	note({ kind = "impulse", why = why, h = h.Magnitude, up = vel.Y })
	-- v3: an external launch is not an ordinary jump (Locomotion keeps full gravity until the next landing)
	MoveEvents.Fire("impulse", { why = why, h = h.Magnitude, up = vel.Y })
end

-- wall-run hand-off (WallRun deps)
function Movement.OnWallRunEnd(how: string)
	local s = Movement.HorizontalSpeed()
	if how == "jump" then
		boost = math.min(tune("SoftCap") + tune("WallJumpBoost"), math.max(boost, s) + tune("WallJumpBoost"))
	else
		boost = math.max(boost, math.min(s, tune("SoftCap")))
	end
end

function Movement.Start(deps: { send: (string, { [string]: any }) -> (), stunned: () -> boolean, teamColor: () -> Color3, onDash: (string, Vector3) -> () })
	send = deps.send
	stunnedFn = deps.stunned
	teamColor = deps.teamColor
	onDash = deps.onDash
	charges = math.floor(tune("Charges"))
	boost = baseFn()

	-- resync predicted charges from the server's (authoritative) attributes when we have not pressed recently
	local function sync()
		if os.clock() - lastOwnPress < 0.4 then
			return
		end
		local sc, sr = player:GetAttribute("CR_Charges"), player:GetAttribute("CR_RegenAt")
		if typeof(sc) == "number" then
			charges = sc
		end
		if typeof(sr) == "number" then
			regenAt = if sr <= 0 then 0 else os.clock() + (sr - workspace:GetServerTimeNow())
		end
	end
	player:GetAttributeChangedSignal("CR_Charges"):Connect(sync)
	player:GetAttributeChangedSignal("CR_RegenAt"):Connect(sync)

	local trail: Trail? = nil
	local lastImage = 0
	local fov = tune("FovBase")

	player.CharacterAdded:Connect(function()
		if burst then
			burst = nil
		end
		MoveState.Release("dash")
		MoveState.Release("super")
		trail = nil
		boost = baseFn()
		Movement.ClearGrappleCarry("respawn")
	end)

	-- Step 1E bug fix: obstacle guard, run BEFORE physics each frame while a burst drives the root. A box the width of
	-- the root and from 0.7 above the feet to the top of the root is cast ahead along the burst. On a wall-like hit
	-- (|normal.Y| < 0.7) the burst keeps only its speed ALONG the surface (it slides along walls); if under 40 % of
	-- it would remain (head-on) the burst ends without slip and the speed into the surface is removed. Steps under
	-- 0.7 studs stay to the Humanoid. Open-ground distance and speed are unchanged.
	local castParams = RaycastParams.new()
	castParams.FilterType = Enum.RaycastFilterType.Exclude
	local lastDt = 1 / 60
	RunService.PreSimulation:Connect(function(dt)
		lastDt = dt
		local b = burst
		local hum, hrp = parts()
		if not b or not hum or not hrp or not player.Character then
			return
		end
		castParams.FilterDescendantsInstances = { player.Character, Fx.Folder() }
		local h = hrp.Size.Y + hum.HipHeight - 0.7
		local centre = Vector3.new(hrp.Position.X, hrp.Position.Y + hrp.Size.Y / 2 - h / 2, hrp.Position.Z)
		local cur = b.lv.PlaneVelocity.Magnitude
		local reach = cur * math.max(lastDt, 1 / 60) * 1.5 + 0.35
		local res = workspace:Blockcast(CFrame.lookAt(centre, centre + b.dir), Vector3.new(hrp.Size.X * 0.9, h, 0.6), b.dir * reach, castParams)
		if not res or math.abs(res.Normal.Y) >= 0.7 then
			return
		end
		local n = CoreGeom.Flat(res.Normal)
		if not n then
			return
		end
		local along = b.dir - n * b.dir:Dot(n)
		local keep = along.Magnitude
		note({ kind = b.kind .. "_obstacle", keep = keep, hit = res.Instance.Name })
		if EXTERNAL[b.kind] and isBreakable(res.Instance) then
			-- Rampage into an intact authored breakable: keep heading and speed; only this step's speed into the face is
			-- removed (no launch). The server breaks it (CCKit rampageStep) and its collision turns off.
			local v = hrp.AssemblyLinearVelocity
			local into = Vector3.new(v.X, 0, v.Z):Dot(n)
			if into < 0 then
				hrp.AssemblyLinearVelocity = v - n * into * 0.5
			end
		elseif b.kind == "super" and tune("SuperKeepOnObstacle") >= 0.5 then
			-- Movement test (owner 2026-11-24): a Super Dash is not cancelled by an obstacle. For THIS physics step only
			-- the speed into the surface is removed (still no push into the wall, so no launch); the burst, its timer
			-- and its speed stay, so you slide along the face or steer / reverse away and carry on at full speed.
			if keep >= 0.4 then
				b.dir = along.Unit
			end
			b.lv.PlaneVelocity = Vector2.new(along.X, along.Z) * tune("SuperSpeed")
			local v = hrp.AssemblyLinearVelocity
			local into = Vector3.new(v.X, 0, v.Z):Dot(n)
			if into < 0 then
				hrp.AssemblyLinearVelocity = v - n * into
			end
		elseif keep < 0.4 then
			endBurst("blocked", false)
			local v = hrp.AssemblyLinearVelocity
			local into = Vector3.new(v.X, 0, v.Z):Dot(n)
			if into < 0 then
				hrp.AssemblyLinearVelocity = v - n * into
			end
			boost = baseFn()
		else
			b.dir = along.Unit
			b.keep = math.min(b.keep, keep)
			local spd = if b.kind == "super" then tune("SuperSpeed") else b.speed
			b.lv.PlaneVelocity = Vector2.new(b.dir.X, b.dir.Z) * spd * b.keep
		end
	end)

	RunService.Heartbeat:Connect(function(dt)
		local hum, hrp = parts()
		if not hum or not hrp then
			return
		end
		local t = os.clock()
		regen()
		local base = baseFn()
		local stunned = stunnedFn()

		-- burst control
		local b = burst
		if b then
			if MoveState.Owner() ~= b.kind then
				-- another state (wall-run) took the velocity: hand over without slip
				burst = nil
				b.lv:Destroy()
				b.att:Destroy()
				setTrip(true)
				note({ kind = b.kind .. "_end", reason = "handover", secs = t - b.t0 })
				if EXTERNAL[b.kind] then
					burstEnd(b.kind, "handover", b.n)
				end
			elseif stunned or hum.Health <= 0 then
				endBurst("stunned", false)
			elseif t >= b.until_ then
				endBurst("time", true)
			elseif EXTERNAL[b.kind] then
				-- Rampage steering: toward the move input at a limited turn rate (no instant reversal)
				local want = wantDir(hum)
				local ang = math.acos(math.clamp(b.dir:Dot(want), -1, 1))
				if ang > 1e-3 and hum.MoveDirection.Magnitude > 0.1 then
					local k = math.min(1, extTurn * dt / ang)
					b.dir = CoreGeom.Flat(b.dir:Lerp(want, k)) or b.dir
				end
				b.lv.PlaneVelocity = Vector2.new(b.dir.X, b.dir.Z) * b.speed * b.keep
			elseif b.kind == "super" then
				local want = wantDir(hum)
				local cur = b.dir
				local ang = math.acos(math.clamp(cur:Dot(want), -1, 1))
				local maxTurn = tune("SuperTurnRate") * dt
				-- Movement test (owner 2026-11-24): holding a movement key more than SuperReverseDegrees away from the
				-- burst heading reverses it at once (before, a turn of ~180 degrees did nothing: the blend passes
				-- through zero, and at SuperTurnRate a reversal would use over half the burst). 0 = off.
				local revDeg = tune("SuperReverseDegrees")
				if revDeg > 0 and hum.MoveDirection.Magnitude > 0.1 and ang > math.rad(revDeg) then
					b.dir = want
					onDash("super", want)
					note({ kind = "super_reverse", deg = math.deg(ang) })
				elseif ang > 1e-3 then
					local k = math.min(1, maxTurn / ang)
					local nd = CoreGeom.Flat(cur:Lerp(want, k)) or cur
					b.dir = nd
				end
				b.lv.PlaneVelocity = Vector2.new(b.dir.X, b.dir.Z) * tune("SuperSpeed") * b.keep
				if not Fx.Reduced and t - lastImage > 0.08 and player.Character then
					lastImage = t
					Fx.Afterimage(player.Character, teamColor())
				end
			end
		end

		-- speed: momentum carry, soft cap, shield slow, stun
		local grounded = hum.FloorMaterial ~= Enum.Material.Air
		local moving = hum.MoveDirection.Magnitude > 0.1
		if airHoldAt >= 0 and grounded and os.clock() - airHoldAt > 0.25 then
			airHoldAt = -1
		end
		if boost > base then
			if airHoldAt >= 0 then
				boost -= CoreConfig.Tune("Slide3", "JumpCarryDecay") * dt -- slide-jump: held from take-off to landing
			elseif grounded then
				if not moving then
					boost = base
				else
					-- Step 1D: a fixed ground decay (was (SlipSpeed - RunSpeed) / SlipSeconds = 8 at run 30; with a faster
					-- provisional run that formula would almost stop the decay and leave carried speed lingering)
					boost -= tune("GroundCarryDecay") * dt
				end
			else
				boost -= tune("AirCarryDecay") * dt
			end
			if boost > tune("SoftCap") then
				boost -= tune("SoftCapDecay") * dt
			end
		end
		boost = math.max(boost, base)
		local walk = boost
		-- Grapple v2.4 exit carry (see SetGrappleCarry): frame-rate independent linear ease from the release speed down to
		-- the shared cap; scaled by how well the held direction matches the carry direction (no free reversal)
		if gc.v > 0 then
			local owner = MoveState.Owner()
			local md = Vector3.new(hum.MoveDirection.X, 0, hum.MoveDirection.Z)
			if stunned or hum.Health <= 0 then
				Movement.ClearGrappleCarry("stunned")
			elseif owner ~= nil then
				Movement.ClearGrappleCarry("owner_" .. owner) -- slide / vault / wall-run / dash take over with their own rules
			elseif md.Magnitude < 0.1 and grounded then
				Movement.ClearGrappleCarry("no_input") -- natural braking (the boost rule above does the same)
			else
				if md.Magnitude >= 0.1 then
					local want = md.Unit
					local ang = math.acos(math.clamp(gc.dir:Dot(want), -1, 1))
					if ang > math.rad(CoreConfig.Tune("Grapple", "ExitCarryCancelDeg")) then
						Movement.ClearGrappleCarry("reverse")
					elseif ang > 1e-3 then
						-- the carry turns toward the held direction at a limited rate (gradual steering)
						local k = math.min(1, CoreConfig.Tune("Grapple", "ExitCarryTurnRate") * dt / ang)
						gc.dir = (CoreGeom.Flat(gc.dir:Lerp(want, k)) or want)
					end
				end
				if gc.v > 0 then
					gc.v -= gc.rate * dt
					if gc.v <= gc.floor then
						boost = math.max(boost, gc.floor)
						Movement.ClearGrappleCarry("done")
					else
						-- the shared boost waits at the cap while the carry runs (no drop at the hand-off)
						boost = math.max(boost, gc.floor)
						local align = if md.Magnitude >= 0.1 then math.max(0, gc.dir:Dot(md.Unit)) else 1
						walk = math.max(walk, boost + (gc.v - boost) * align)
					end
				end
			end
		end
		if shieldSlow then
			walk = base * CoreConfig.Tune("Shield", "SpeedScale")
			boost = base
		end
		if stunned then
			walk = 0
		end
		if hum.WalkSpeed ~= walk then
			hum.WalkSpeed = walk
		end

		-- trail while bursting / slipping
		if not trail or not trail.Parent then
			local a0 = Instance.new("Attachment")
			a0.Name = "CoreTrailA"
			a0.Position = Vector3.new(0, 0.9, 0)
			a0.Parent = hrp
			local a1 = Instance.new("Attachment")
			a1.Name = "CoreTrailB"
			a1.Position = Vector3.new(0, -1.6, 0)
			a1.Parent = hrp
			local tr = Instance.new("Trail")
			tr.Attachment0 = a0
			tr.Attachment1 = a1
			tr.Lifetime = 0.25
			tr.LightEmission = 0.6
			tr.Transparency = NumberSequence.new(0.6, 1)
			tr.FaceCamera = true
			tr.Enabled = false
			tr.Parent = hrp
			trail = tr
		end
		local tr = trail :: Trail
		local col = teamColor()
		tr.Color = ColorSequence.new(col)
		tr.Enabled = burst ~= nil or (t - slipT < 0.4)

		-- FOV (eased, no shake)
		local cam = workspace.CurrentCamera
		local k = if Fx.Reduced then 0.5 else 1
		-- Step 1B: a gentle speed-based FOV (slides, wall-runs, carried momentum) on top of the burst kick; eased, no shake
		local hsNow = Vector3.new(hrp.AssemblyLinearVelocity.X, 0, hrp.AssemblyLinearVelocity.Z).Magnitude
		local speedFov = math.clamp((hsNow - base) * tune("SpeedFovPerStud"), 0, tune("SpeedFovMax"))
		local target = tune("FovBase") + ((if burst and burst.kind == "super" then tune("FovSuper") elseif burst then tune("FovDash") else 0) + speedFov + fovExtra()) * k
		local ads = adsFov()
		if ads then
			target = ads -- Three-Class Combat: aiming down sights sets the view (eased faster)
			fov += (target - fov) * math.min(1, dt * 18)
		end
		fov += (target - fov) * math.min(1, dt * 10)
		cam.FieldOfView = fov
	end)
end

function Movement.Reset()
	if burst then
		endBurst("reset", false)
	end
	charges = math.floor(tune("Charges"))
	regenAt = 0
	boost = baseFn()
end

return Movement
