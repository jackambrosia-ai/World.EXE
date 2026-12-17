--!strict
-- Locomotion (Movement Foundation v1, client): the general traversal layer every class has.
--   * class profile from the SERVER's attributes (Player MF_Class / MF_Preset; never chosen locally)
--   * walk / sprint (hold Left Shift, gamepad L3 toggles, or Found.AutoSprint) / crouch-walk (hold C below slide speed),
--     with a tunable acceleration ramp (class Accel) and deceleration (Found.Decel)
--   * air control: horizontal acceleration in the air is limited to the class AirAccel (momentum is kept through jumps)
--   * coyote time and jump buffering
--   * ladders (TrussPart, the Humanoid's own climbing) at the class Climb speed
--   * jump height per class (Humanoid.JumpHeight)
-- Single writers: the walk-speed cap goes through Movement (BaseSpeed() is its provider, Movement writes WalkSpeed);
-- this module only writes velocity in two explicit places: the air-control limiter (no MoveState owner, airborne)
-- and the coyote jump (one launch). Everything is dt-based (frame-rate independent).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local CoreRound = ReplicatedStorage:WaitForChild("WORLD_EXE"):WaitForChild("CoreRound")
local CoreConfig = require(CoreRound:WaitForChild("CoreConfig"))
local CoreGeom = require(CoreRound:WaitForChild("CoreGeom"))
local MoveKits = require(CoreRound:WaitForChild("MoveKits"))
local MoveState = require(script.Parent:WaitForChild("MoveState"))
local MoveEvents = require(script.Parent:WaitForChild("MoveEvents"))
local Low = require(script.Parent:WaitForChild("Low"))

local Locomotion = {}

local player = Players.LocalPlayer

-- Movement Foundation v3 (2026-12-04): 3 = revised jump + slide; 1 = previous behaviour (Studio comparison only)
function Locomotion.V3(): boolean
	return CoreConfig.Tune("Found", "MoveModel") >= 2
end

-- Killstreak & Overclock v1 (2026-12-16): while the server has Overclock on for this player (Player.OC_Active), the
-- ground speed target is x Overclock.SpeedMult and the ordinary jump apex is x Overclock.JumpApexMult. Only the speed
-- TARGET and the jump LAUNCH are scaled: the jump gravity, slides, carries, grapples and impulses are not.
local OcKit = require(CoreRound:WaitForChild("ClassKit")).Overclock
local function ocOn(): boolean
	return player:GetAttribute("OC_Active") == true
end
function Locomotion.OcSpeedMult(): number
	return if ocOn() then OcKit.SpeedMult else 1
end

-- v3 ordinary jump: apex height per class and the effective gravity that gives Jump3.Airtime on level ground
function Locomotion.JumpApex(): number
	return Locomotion.JumpApexBase() * (if ocOn() then OcKit.JumpApexMult else 1)
end
function Locomotion.JumpApexBase(): number
	local c = player:GetAttribute("MF_Class")
	if CoreConfig.Tune("Found", "EqualSpeed") < 0.5 then
		if c == "Light" then
			return CoreConfig.Tune("Jump3", "HeightLight")
		elseif c == "Heavy" then
			return CoreConfig.Tune("Jump3", "HeightHeavy")
		end
	end
	return CoreConfig.Tune("Jump3", "Height")
end

function Locomotion.JumpGravity(): number
	local t = math.max(0.2, CoreConfig.Tune("Jump3", "Airtime"))
	return math.min(workspace.Gravity, 8 * Locomotion.JumpApexBase() / (t * t)) -- base apex: Overclock does not change gravity
end

function Locomotion.JumpLaunch(): number
	return math.sqrt(2 * Locomotion.JumpGravity() * Locomotion.JumpApex())
end

local sprintHeld = false
local sprintToggled = false
local crouchHeld = false
local cur = 0 -- current walk-speed cap (ramped)
local lastT = os.clock()
local lastGroundT = -10
local jumpedSinceGround = false
local bufferUntil = 0
local lastJumpReq = 0
local prevH: Vector3? = nil
local lastOwner: string? = nil
local relKeep = false -- grapple release momentum (owner 2026-12-12): set at release, cleared on landing / new owner
-- 2026-12-12 (owner clip 05-28-16: momentum carried to the ground and on into a sprint / slide): the speed the grapple
-- carry falls to. 1 = the class sprint speed (Light 23); 0 = the old Move.RunSpeed 36 (measured: any landing under 36
-- studs/s was treated as "already at run speed" and stopped dead)
local function relFloor(): number
	if CoreConfig.Tune("Grapple", "ReleaseFloorClass") >= 0.5 then
		return Locomotion.SprintSpeed()
	end
	return CoreConfig.Tune("Move", "RunSpeed")
end
-- the landing carry holds its speed with a LinearVelocity (like the slide): writing the velocity each step lost to the
-- Humanoid ground controller (measured: 30 written -> 17 after every step, then a stop)
local relLV: LinearVelocity? = nil
local function relLVSet(hrp: BasePart, nh: Vector3)
	if not relLV or relLV.Parent ~= hrp then
		if relLV then
			(relLV.Attachment0 :: Attachment):Destroy()
			relLV:Destroy()
		end
		local att = Instance.new("Attachment")
		att.Name = "CoreRelCarryAttachment"
		att.Parent = hrp
		local lv = Instance.new("LinearVelocity")
		lv.Name = "CoreRelCarry"
		lv.Attachment0 = att
		lv.RelativeTo = Enum.ActuatorRelativeTo.World
		lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
		lv.PrimaryTangentAxis = Vector3.xAxis
		lv.SecondaryTangentAxis = Vector3.zAxis
		lv.MaxForce = hrp.AssemblyMass * 6000
		lv.Parent = hrp
		relLV = lv
	end
	(relLV :: LinearVelocity).PlaneVelocity = Vector2.new(nh.X, nh.Z)
end
local function relLVDrop()
	if relLV then
		local a = relLV.Attachment0
		relLV:Destroy()
		if a then
			a:Destroy()
		end
		relLV = nil
	end
end
local relGround = false -- owner 2026-12-12: after a grapple release, a keyless landing keeps the speed (slides down)
local sprinting = false
local tryVault: (source: string) -> boolean = function(_s)
	return false
end
local slideActive: () -> boolean = function()
	return false
end

Locomotion.Stats = { coyote = 0, buffered = 0, airLimited = 0 }
Locomotion.Log = {} :: { { [string]: any } }
local function note(e: { [string]: any })
	e.t = os.clock()
	table.insert(Locomotion.Log, e)
	if #Locomotion.Log > 200 then
		table.remove(Locomotion.Log, 1)
	end
end

local function parts(): (Humanoid?, BasePart?)
	local c = player.Character
	if not c then
		return nil, nil
	end
	return c:FindFirstChildOfClass("Humanoid"), c:FindFirstChild("HumanoidRootPart") :: BasePart?
end

function Locomotion.Class(): string
	local c = player:GetAttribute("MF_Class")
	return if MoveKits.IsClass(c) then c :: string else MoveKits.DefaultClass
end

function Locomotion.Preset(): string
	local p = player:GetAttribute("MF_Preset")
	return if typeof(p) == "string" then p else MoveKits.DefaultPreset
end

-- the equipped ability as the server published it ("grapple" / "superdash" / "dash" / "none")
function Locomotion.Ability(): string
	local a = player:GetAttribute("MF_Ability")
	return if typeof(a) == "string" then a else "none"
end

function Locomotion.Group(): string
	return MoveKits.ProfileGroup(Locomotion.Class(), CoreConfig.Tune("Found", "EqualSpeed") >= 0.5)
end

function Locomotion.Prof(k: string): number
	return CoreConfig.Tune(Locomotion.Group(), k)
end

function Locomotion.SprintSpeed(): number
	return Locomotion.Prof(if CoreConfig.Tune("Found", "FastSprint") >= 0.5 then "SprintFast" else "Sprint")
end

-- the run speed a slide starts from (Slide dep)
function Locomotion.RunSpeed(): number
	return Locomotion.SprintSpeed()
end

function Locomotion.Sprinting(): boolean
	return sprinting
end

function Locomotion.Crouching(): boolean
	-- v3: also while held low because there is no room to stand (Low.Forced)
	return (crouchHeld or (Locomotion.V3() and Low.Forced())) and not slideActive()
end

-- v3: a slide ended. Below sprint speed the sprint comes back over a short ramp (no instant snap to full speed).
local recoverUntil = 0
function Locomotion.OnSlideEnd(how: string, speed: number)
	if not Locomotion.V3() or how == "jump" or how == "air" or how == "handover" then
		return
	end
	if speed < cur then
		cur = math.max(0, speed)
		recoverUntil = os.clock() + CoreConfig.Tune("Jump3", "RecoverSeconds")
	end
end

-- v3 jump gravity (see Start). OWNER RULE 2026-12-11: base-movement gravity applies at ALL times; no ability leaves the
-- character on full Workspace gravity. An ability that owns the velocity keeps its own physics while it owns it; the
-- moment it lets go, the fall uses the jump gravity again. "tainted" (an external launch since the last landing) now only
-- stops the ordinary-jump launch speed from being written over an ability's own launch.
local lastCrouchWant = false
local tainted = false
local taintT = -10
function Locomotion.External()
	tainted = true
	taintT = os.clock()
end
Locomotion.GravityAssist = function(): boolean
	return false
end
-- Jump pad flight gravity (owner 2026-12-12, "Yes, match airtime": the ONE agreed exception to the base-gravity rule).
-- From the pad launch until the next landing, or until an ability takes the velocity, the fall uses this gravity
-- (studs/s^2, never more than Workspace gravity) instead of the jump gravity; after that everything is back on the
-- jump gravity. nil = no pad flight.
local flightG: number? = nil
local flightT = -10
function Locomotion.FlightGravity(g: number?)
	flightG = if g and g > 0 then g else nil
	flightT = os.clock()
end
function Locomotion.InPadFlight(): boolean
	return flightG ~= nil
end

function Locomotion.SetSprint(down: boolean)
	sprintHeld = down
end

function Locomotion.ToggleSprint()
	sprintToggled = not sprintToggled
end

function Locomotion.SetCrouch(down: boolean)
	crouchHeld = down
end

-- a module that has just written the velocity (grapple release, vault exit) re-bases the air-control limiter
function Locomotion.Rebase()
	prevH = nil
end

local function targetSpeed(hum: Humanoid): number
	local st = hum:GetState()
	if st == Enum.HumanoidStateType.Climbing then
		-- the Humanoid climbs at ~0.7 x WalkSpeed (measured in the movement yard; see the report)
		return Locomotion.Prof("Climb") / 0.7
	end
	local walk = Locomotion.Prof("Walk")
	-- v3: holding slide in the air does not slow you (it is the landing-slide buffer); crouch speed applies on the ground
	local crouchNow = Locomotion.Crouching() and not (Locomotion.V3() and hum.FloorMaterial == Enum.Material.Air)
	if crouchNow then
		sprinting = false
		return walk * CoreConfig.Tune("Found", "CrouchScale")
	end
	local md = hum.MoveDirection
	local want = sprintHeld or sprintToggled or CoreConfig.Tune("Found", "AutoSprint") >= 0.5
	local fwd = CoreGeom.Flat(workspace.CurrentCamera.CFrame.LookVector)
	local mdf = CoreGeom.Flat(md)
	local okAngle = false
	if fwd and mdf and md.Magnitude > 0.1 then
		okAngle = fwd:Dot(mdf) >= math.cos(math.rad(CoreConfig.Tune("Found", "SprintMaxAngle")))
	end
	sprinting = want and okAngle
	if md.Magnitude <= 0.1 then
		sprintToggled = false -- the gamepad toggle ends when you stop
	end
	return if sprinting then Locomotion.SprintSpeed() else walk
end

-- Movement's base-speed provider (called once per Heartbeat by Movement, the only WalkSpeed writer)
function Locomotion.BaseSpeed(): number
	local hum = parts()
	local t = os.clock()
	local dt = math.clamp(t - lastT, 0, 0.1)
	lastT = t
	if not hum then
		return cur
	end
	local target = targetSpeed(hum)
	if hum:GetState() ~= Enum.HumanoidStateType.Climbing then
		target *= Locomotion.OcSpeedMult()
	end
	local moving = hum.MoveDirection.Magnitude > 0.1
	if not moving then
		cur = 0 -- standing: the next start accelerates from rest
	elseif cur < target then
		local accel = if t < recoverUntil then CoreConfig.Tune("Jump3", "RecoverAccel") else Locomotion.Prof("Accel")
		cur = math.min(target, cur + accel * dt)
	else
		cur = math.max(target, cur - CoreConfig.Tune("Found", "Decel") * dt)
	end
	return cur
end

local function grounded(hum: Humanoid): boolean
	if hum.FloorMaterial == Enum.Material.Air then
		return false
	end
	local st = hum:GetState()
	return st ~= Enum.HumanoidStateType.Jumping and st ~= Enum.HumanoidStateType.Freefall
end

local function jumpVelocity(hum: Humanoid): number
	return math.sqrt(2 * workspace.Gravity * math.max(0.5, hum.JumpHeight))
end

function Locomotion.Start(deps: { vault: (string) -> boolean, slideActive: () -> boolean })
	tryVault = deps.vault
	slideActive = deps.slideActive

	-- ---------- v3 ordinary jump: launch speed + per-character jump gravity ----------
	-- Workspace.Gravity stays as it is. While the character is in an ORDINARY jump or fall (no movement state owns the
	-- velocity and nothing external launched it since the last landing) an upward force cancels the part of gravity
	-- above Locomotion.JumpGravity(). The Humanoid's own jump is kept (JumpHeight is written so that its launch speed
	-- equals JumpLaunch()); the launch speed is also written once when the Jumping state begins, so the take-off does not
	-- depend on the frame rate or on which frame the force switches on.
	local gForce: VectorForce? = nil
	local gAtt: Attachment? = nil
	local airT0 = 0
	local wasAir = false
	local lastVy = 0
	-- Overclock jump (measured 2026-12-16): above ~20.3 studs/s of launch the Humanoid's first Jumping step loses no
	-- gravity (ordinary jump 19.3: first step 18.5; x1.15 apex 20.7: first step 20.75), which made the apex +24 % instead
	-- of +15 %. The first step after an Overclocked launch is therefore put back on the ordinary curve.
	local ocLaunch: { up: number, t: number }? = nil
	local jumpKind: string? = nil -- set by the coyote / buffer / slide paths just before the state change
	local function setGravityAssist(hrp: BasePart, on: boolean)
		if on then
			if not gForce or gForce.Parent ~= hrp then
				local a = Instance.new("Attachment")
				a.Name = "MFJumpGravityAttachment"
				a.Parent = hrp
				local f = Instance.new("VectorForce")
				f.Name = "MFJumpGravity"
				f.Attachment0 = a
				f.ApplyAtCenterOfMass = true
				f.RelativeTo = Enum.ActuatorRelativeTo.World
				f.Parent = hrp
				gAtt, gForce = a, f
			end
			local f = gForce :: VectorForce
			f.Force = Vector3.new(0, hrp.AssemblyMass * (workspace.Gravity - math.min(workspace.Gravity, flightG or Locomotion.JumpGravity())), 0)
			f.Enabled = true
		elseif gForce then
			gForce.Enabled = false
		end
	end
	Locomotion.GravityAssist = function(): boolean
		return gForce ~= nil and gForce.Enabled
	end
	local function ordinary(owner: string?): boolean
		-- owner rule 2026-12-11: not gated by an external launch any more. "leap" (Overclock Seismic Leap flight, OCClient)
		-- flies on the same jump gravity
		return Locomotion.V3() and (owner == nil or owner == "leap")
	end
	local function hookCharacter(c: Model)
		local hum = c:WaitForChild("Humanoid", 5) :: Humanoid?
		if not hum then
			return
		end
		hum.StateChanged:Connect(function(_old, new)
			if new ~= Enum.HumanoidStateType.Jumping or not Locomotion.V3() then
				return
			end
			local hrp = c:FindFirstChild("HumanoidRootPart") :: BasePart?
			local owner = MoveState.Owner()
			if not hrp or tainted or (owner ~= nil and owner ~= "slide") then
				return
			end
			local v = hrp.AssemblyLinearVelocity
			local up = Locomotion.JumpLaunch()
			hrp.AssemblyLinearVelocity = Vector3.new(v.X, up, v.Z)
			setGravityAssist(hrp, true)
			ocLaunch = if ocOn() then { up = up, t = os.clock() } else nil
			MoveEvents.Fire("jump", { kind = jumpKind or (if owner == "slide" or slideActive() then "slide" else "ground"), speed = Vector3.new(v.X, 0, v.Z).Magnitude, up = up })
			jumpKind = nil
		end)
	end
	if player.Character then
		task.spawn(hookCharacter, player.Character)
	end
	player.CharacterAdded:Connect(hookCharacter)
	MoveEvents.Connect(function(name, d)
		if name == "slide_end" and d.how == "jump" then
			jumpKind = "slide"
		elseif name == "impulse" then
			Locomotion.External()
		end
	end)

	player.CharacterAdded:Connect(function()
		cur, prevH, bufferUntil, sprintToggled, crouchHeld = 0, nil, 0, false, false
		jumpedSinceGround = false
		tainted, wasAir, gForce, gAtt = false, false, nil, nil
		flightG = nil
		relKeep, relGround = false, false
		relLVDrop()
		Low.Want("crouch", false)
	end)

	UserInputService.JumpRequest:Connect(function()
		-- Nullifier hold (owner 2026-12-12): no jump / vault / wall-jump while CC_HeldUntil (server time) is ahead
		local ch = player.Character
		local hu = ch and ch:GetAttribute("CC_HeldUntil")
		if typeof(hu) == "number" and workspace:GetServerTimeNow() < hu then
			return
		end
		local t = os.clock()
		local fresh = t - lastJumpReq > 0.1 -- JumpRequest repeats every frame while jump is held
		lastJumpReq = t
		if not fresh then
			return
		end
		local hum, hrp = parts()
		if not hum or not hrp or hum.Health <= 0 then
			return
		end
		local owner = MoveState.Owner()
		if owner ~= nil and owner ~= "dash" and owner ~= "super" then
			return -- slide (ends into the ordinary jump), wall-run, grapple and vault handle their own jump
		end
		-- vault / mantle has priority over a plain jump when a ledge is in front
		if tryVault("jump") then
			return
		end
		if not grounded(hum) then
			if t - lastGroundT <= CoreConfig.Tune("Found", "CoyoteSeconds") and not jumpedSinceGround and owner == nil then
				-- coyote jump: walked off a ledge a moment ago
				local v = hrp.AssemblyLinearVelocity
				hrp.AssemblyLinearVelocity = Vector3.new(v.X, jumpVelocity(hum), v.Z)
				jumpKind = "coyote"
				hum:ChangeState(Enum.HumanoidStateType.Jumping)
				jumpedSinceGround = true
				Locomotion.Stats.coyote += 1
				note({ kind = "coyote", late = t - lastGroundT })
			else
				bufferUntil = t + CoreConfig.Tune("Found", "JumpBufferSeconds")
			end
		end
	end)

	-- air control limiter (before physics): the change of horizontal velocity over the last step, when nothing else
	-- owned the velocity in either frame and the character was airborne, is limited to AirAccel * dt
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	RunService.PreSimulation:Connect(function(dt)
		local hum, hrp = parts()
		local owner = MoveState.Owner()
		local wasOwner = lastOwner
		lastOwner = owner
		if not hum or not hrp then
			prevH = nil
			return
		end
		local v = hrp.AssemblyLinearVelocity
		if ocLaunch and os.clock() - ocLaunch.t > 0.008 then
			local want = ocLaunch.up - Locomotion.JumpGravity() * math.clamp(dt, 0.004, 0.034)
			if os.clock() - ocLaunch.t < 0.06 and owner == nil and v.Y > want + 0.05 then
				v = Vector3.new(v.X, want, v.Z)
				hrp.AssemblyLinearVelocity = v
			end
			ocLaunch = nil
		end
		local h = Vector3.new(v.X, 0, v.Z)
		local st = hum:GetState()
		local air = hum.FloorMaterial == Enum.Material.Air and (st == Enum.HumanoidStateType.Freefall or st == Enum.HumanoidStateType.Jumping)
		-- v3: anything but the slide owning the velocity marks this airtime as "external" until the next landing (used only
		-- by the jump-launch rule above; the jump gravity itself applies whenever no ability owns the velocity)
		local inAir = st == Enum.HumanoidStateType.Freefall or st == Enum.HumanoidStateType.Jumping
		if owner ~= nil and owner ~= "slide" then
			tainted = true
			taintT = os.clock()
		elseif wasOwner == "grapple" and owner == nil then
			relKeep = CoreConfig.Tune("Grapple", "ReleaseKeep") >= 0.5
			-- grapple fix (owner bug report 2026-12-11, "gravity hits harder after using a grapple"): once the cable
			-- lets go, the fall is an ordinary one, with the same jump gravity as before the grapple (the cable's own
			-- partial gravity only applies while attached). Before this the exit fell at full Workspace gravity
			-- (measured ~199 vs 45.4 studs/s^2) until the next landing.
			tainted = false
		elseif not inAir and owner == nil and os.clock() - taintT > 0.15 then
			tainted = false
		end
		-- pad flight ends on the landing (0.2 s grace: the launch frame can still read as grounded) or when an ability
		-- takes the velocity (grapple, dash, ...): from then on the jump gravity applies again
		if flightG and ((owner ~= nil and owner ~= "slide") or (not inAir and os.clock() - flightT > 0.2) or hum.Health <= 0) then
			flightG = nil
		end
		setGravityAssist(hrp, inAir and hum.Health > 0 and ordinary(owner))
		-- take-off / landing events + the shared state snapshot
		local S = MoveEvents.State
		if inAir and not wasAir then
			airT0 = os.clock()
		elseif wasAir and not inAir then
			MoveEvents.Fire("land", { fallSpeed = math.max(0, -lastVy), airTime = os.clock() - airT0 })
		end
		wasAir = inAir
		lastVy = v.Y
		S.grounded, S.airborne = not inAir, inAir
		S.sliding, S.crouching, S.sprinting = slideActive(), Locomotion.Crouching(), sprinting
		S.speed, S.vy = h.Magnitude, v.Y
		S.airTime = if inAir then os.clock() - airT0 else 0
		S.model = if Locomotion.V3() then 3 else 1
		local lowWant = if Low.Active() or (not Locomotion.V3() and (slideActive() or crouchHeld)) then 1 else 0
		S.low += (lowWant - S.low) * math.min(1, dt * 12)
		-- (the release frame itself can still be in the cable's Physics state; near a surface FloorMaterial can read solid
		-- while still falling, so the carried momentum is only dropped on a real landing / another owner / death)
		if relKeep and (owner ~= nil or hum.Health <= 0 or (not inAir and st ~= Enum.HumanoidStateType.Physics)) then
			relGround = owner == nil and hum.Health > 0 and not inAir and CoreConfig.Tune("Grapple", "ReleaseGroundDecay") > 0
			relKeep = false
		end
		if relGround then
			-- keyless landing after a grapple: hold the landing speed and let it fall to the run speed at
			-- ReleaseGroundDecay; forward / sideways keys steer it (speed kept, ground Accel turn rate); the back key, a new
			-- jump / fall, another ability, death or a wall ahead hands back to normal movement
			local md = hum.MoveDirection
			local run = relFloor()
			local p = prevH
			local back = p ~= nil and md.Magnitude >= 0.1 and p.Magnitude > 1e-3 and Vector3.new(md.X, 0, md.Z).Unit:Dot(p.Unit) < -0.3 -- clearly backward (pure sideways is a steer)
			if owner ~= nil or hum.Health <= 0 or inAir or back or p == nil or p.Magnitude <= run then
				relGround = false
			else
				local ns = math.max(run, p.Magnitude - CoreConfig.Tune("Grapple", "ReleaseGroundDecay") * dt)
				local dir = p.Unit
				local fl = Vector3.new(md.X, 0, md.Z)
				if fl.Magnitude >= 0.1 then
					local u = fl.Unit
					local ang = math.acos(math.clamp(dir:Dot(u), -1, 1))
					if ang > 1e-4 then
						local turn = math.min(ang, Locomotion.Prof("Accel") * dt / p.Magnitude)
						local side = (u - dir * dir:Dot(u)).Unit
						dir = dir * math.cos(turn) + side * math.sin(turn)
					end
				end
				local nh = dir * ns
				params.FilterDescendantsInstances = { player.Character :: Instance }
				local hit = workspace:Raycast(hrp.Position, nh.Unit * (1.6 + ns * dt), params)
				if hit and math.abs(hit.Normal.Y) < 0.7 then
					relGround = false
				else
					hrp.AssemblyLinearVelocity = Vector3.new(nh.X, v.Y, nh.Z)
					relLVSet(hrp, nh)
					prevH = nh
					return
				end
			end
		end
		if not relGround then
			relLVDrop()
		end
		local airK = air or (relKeep and inAir)
		if CoreConfig.Tune("Found", "AirControl") < 0.5 or owner ~= nil or wasOwner ~= nil or not airK or prevH == nil then
			prevH = h
			return
		end
		local p = prevH :: Vector3
		local dv = h - p
		local maxDv = Locomotion.Prof("AirAccel") * dt
		local keepNh: Vector3? = nil
		if relKeep then
			-- grapple release momentum: from last step's velocity, no input keeps it (no braking); input steers toward the
			-- held direction at AirAccel without lowering the speed below the carried one; air drag above the run speed
			local sp = p.Magnitude
			local md = Vector3.new(hum.MoveDirection.X, 0, hum.MoveDirection.Z)
			local nh = p
			if md.Magnitude >= 0.1 then
				local u = md.Unit
				if sp > 1 and u:Dot(p / sp) >= -0.3 then -- pure sideways is a turn, not a brake
					-- forward / sideways input TURNS the carried velocity toward the held direction (same sideways
					-- acceleration as AirAccel, speed kept); a carried speed below the walk speed still accelerates
					local cur = p / sp
					local ang = math.acos(math.clamp(cur:Dot(u), -1, 1))
					local turn = math.min(ang, maxDv / sp)
					local dir = cur
					if ang > 1e-4 then
						local side = (u - cur * cur:Dot(u)).Unit
						dir = cur * math.cos(turn) + side * math.sin(turn)
					end
					nh = dir * math.max(sp, math.min(hum.WalkSpeed, sp + maxDv))
				else
					-- backward input (or starting from rest): ordinary air control toward the held direction (brakes)
					local want = u * math.max(sp, hum.WalkSpeed)
					local d = want - p
					nh = if d.Magnitude > maxDv then p + d.Unit * maxDv else want
				end
			end
			local run = relFloor()
			local ns = nh.Magnitude
			if ns > run then
				ns = math.max(run, ns - CoreConfig.Tune("Move", "AirCarryDecay") * dt)
				nh = nh.Unit * ns
			end
			keepNh = nh
		end
		if keepNh or dv.Magnitude > maxDv + 1e-3 then
			local nh = keepNh or (p + dv.Unit * maxDv)
			-- never push back into a wall the step just ran into
			if nh.Magnitude > 0.5 then
				params.FilterDescendantsInstances = { player.Character :: Instance }
				local hit = workspace:Raycast(hrp.Position, nh.Unit * (1.6 + nh.Magnitude * dt), params)
				if hit and math.abs(hit.Normal.Y) < 0.7 then
					local n = Vector3.new(hit.Normal.X, 0, hit.Normal.Z).Unit
					local into = nh:Dot(n)
					if into < 0 then
						nh -= n * into
					end
				end
			end
			hrp.AssemblyLinearVelocity = Vector3.new(nh.X, v.Y, nh.Z)
			Locomotion.Stats.airLimited += 1
			h = nh
		end
		prevH = h
	end)

	RunService.Heartbeat:Connect(function()
		local hum, hrp = parts()
		if not hum or not hrp then
			return
		end
		local t = os.clock()
		-- jump height per class (only written when it changes). v3: the launch speed of the Humanoid, sqrt(2 x Workspace
		-- gravity x JumpHeight), must equal JumpLaunch(), so JumpHeight = apex x (jump gravity / Workspace gravity)
		local jh = if Locomotion.V3() then Locomotion.JumpApex() * Locomotion.JumpGravity() / workspace.Gravity else Locomotion.Prof("Jump")
		-- v3: crouch lowers the collider too (and is held while there is no room to stand)
		local wantCrouch = Locomotion.V3() and crouchHeld and not slideActive()
		if wantCrouch ~= lastCrouchWant then
			lastCrouchWant = wantCrouch
			Low.Want("crouch", wantCrouch)
			MoveEvents.Fire("crouch", { on = wantCrouch })
		end
		if hum.UseJumpPower then
			hum.UseJumpPower = false
		end
		if math.abs(hum.JumpHeight - jh) > 1e-3 then
			hum.JumpHeight = jh
		end
		if grounded(hum) then
			lastGroundT = t
			jumpedSinceGround = false
			if bufferUntil > t and MoveState.Owner() == nil and hum.Health > 0 then
				bufferUntil = 0
				jumpKind = "buffer"
				hum:ChangeState(Enum.HumanoidStateType.Jumping)
				jumpedSinceGround = true
				Locomotion.Stats.buffered += 1
				note({ kind = "buffered_jump" })
			end
		else
			local st = hum:GetState()
			if st == Enum.HumanoidStateType.Jumping then
				jumpedSinceGround = true
			end
		end
	end)
end

return Locomotion
