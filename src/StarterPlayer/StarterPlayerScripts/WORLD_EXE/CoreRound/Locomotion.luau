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

local Locomotion = {}

local player = Players.LocalPlayer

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
	return crouchHeld and not slideActive()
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
	if crouchHeld and not slideActive() then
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
	local moving = hum.MoveDirection.Magnitude > 0.1
	if not moving then
		cur = 0 -- standing: the next start accelerates from rest
	elseif cur < target then
		cur = math.min(target, cur + Locomotion.Prof("Accel") * dt)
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

	player.CharacterAdded:Connect(function()
		cur, prevH, bufferUntil, sprintToggled, crouchHeld = 0, nil, 0, false, false
		jumpedSinceGround = false
	end)

	UserInputService.JumpRequest:Connect(function()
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
			return -- slide (Power Slide Jump), wall-run, grapple and vault handle their own jump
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
		local h = Vector3.new(v.X, 0, v.Z)
		local st = hum:GetState()
		local air = hum.FloorMaterial == Enum.Material.Air and (st == Enum.HumanoidStateType.Freefall or st == Enum.HumanoidStateType.Jumping)
		if CoreConfig.Tune("Found", "AirControl") < 0.5 or owner ~= nil or wasOwner ~= nil or not air or prevH == nil then
			prevH = h
			return
		end
		local p = prevH :: Vector3
		local dv = h - p
		local maxDv = Locomotion.Prof("AirAccel") * dt
		if dv.Magnitude > maxDv + 1e-3 then
			local nh = p + dv.Unit * maxDv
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
		-- jump height per class (only written when it changes)
		local jh = Locomotion.Prof("Jump")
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
