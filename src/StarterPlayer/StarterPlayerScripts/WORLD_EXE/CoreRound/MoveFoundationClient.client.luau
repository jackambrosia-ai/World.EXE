--!strict
-- Movement Foundation v1 (client entry). INERT unless CoreConfig.Foundation() (the movement yard sets both
-- Workspace.WORLD_EXE_CoreRound and Workspace.WORLD_EXE_MoveFoundation). The Core Round client stays off there.
--
-- Systems (one owner each):
--   MoveInput   the only input map                     Locomotion  class profile, walk/sprint/crouch, air control,
--   Movement    WalkSpeed writer, Dash / Super Dash                 coyote time, jump buffer, ladders, jump height
--   Slide       slide + Power Slide Jump (Core Round)  WallRun2    wall-run v2 (switchable, Core Round)
--   Vault       vault / mantle                          Grapple     Light-class grapple + cables
--   Aim         camera offset / roll / facing           CameraMode  first / third person
--   Poses       procedural animation (Core Round)       DevPanel    class, switches, readout
-- MoveState decides who owns the character's velocity at any moment (nil = Humanoid running).
-- Studio only: PlayerScripts.MoveFoundationClientTest (BindableFunction) for the scripted tests.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CoreRound = ReplicatedStorage:WaitForChild("WORLD_EXE"):WaitForChild("CoreRound")
local CoreConfig = require(CoreRound:WaitForChild("CoreConfig"))
if not CoreConfig.Foundation() then
	return
end
local CoreNet = require(CoreRound:WaitForChild("CoreNet"))
local MoveKits = require(CoreRound:WaitForChild("MoveKits"))

local here = script.Parent
local Fx = require(here:WaitForChild("Fx"))
local Aim = require(here:WaitForChild("Aim"))
local MoveState = require(here:WaitForChild("MoveState"))
local Movement = require(here:WaitForChild("Movement"))
local Slide = require(here:WaitForChild("Slide"))
local WallRun2 = require(here:WaitForChild("WallRun2"))
local Poses = require(here:WaitForChild("Poses"))
local SpeedFx = require(here:WaitForChild("SpeedFx"))
local Locomotion = require(here:WaitForChild("Locomotion"))
local Vault = require(here:WaitForChild("Vault"))
local Grapple = require(here:WaitForChild("Grapple"))
local CameraMode = require(here:WaitForChild("CameraMode"))
local MoveInput = require(here:WaitForChild("MoveInput"))
local DevPanel = require(here:WaitForChild("DevPanel"))
local FPHand = require(here:WaitForChild("FPHand"))
local CCClient = if CoreConfig.ClassCombat() then require(here:WaitForChild("CCClient")) else nil -- Three-Class Combat v1

local player = Players.LocalPlayer
local Request = CoreNet.Request()
local Event = CoreNet.Event()

local function send(op: string, payload: { [string]: any })
	Request:FireServer(op, payload)
end

local function stunned(): boolean
	local c = player.Character
	return c ~= nil and workspace:GetServerTimeNow() < ((c:GetAttribute("CR_StunUntil") :: number?) or 0)
end

local function teamColor(): Color3
	local team = if player.Team then player.Team.Name else ""
	return (CoreConfig.TeamColors :: any)[team] or CoreConfig.NeutralColor
end

local function reduced(): boolean
	return Fx.Reduced
end

Fx.Start()
Aim.Start({ owner = MoveState.Owner, stunned = stunned })

Movement.Start({
	send = send,
	stunned = stunned,
	teamColor = teamColor,
	onDash = function(kind, dir)
		Poses.Dash(kind, dir)
	end,
})
Movement.SetProviders(Locomotion.BaseSpeed, function()
	return Locomotion.Ability() == "superdash"
end, function()
	-- owner 2026-12-02: speed FOV relative to the class RUN speed (sprint, slide, carried momentum widen the view)
	local over = Movement.HorizontalSpeed() - Locomotion.Prof("Walk")
	return math.clamp(over * CoreConfig.Tune("Found", "SpeedFovPerStud"), 0, CoreConfig.Tune("Found", "SpeedFovMax"))
end)

Slide.Start({
	send = send,
	stunned = stunned,
	setBoost = Movement.SetBoost,
	onStart = function()
		Fx.Sound("slide_start")
	end,
	onEnd = function(_how) end,
	onPowerJump = function(_up, _fwd)
		Poses.PowerJump()
	end,
	teamColor = teamColor,
	runSpeed = Locomotion.RunSpeed,
})
WallRun2.Start({
	ignore = { Fx.Folder() },
	send = send,
	setBoost = Movement.SetBoost,
	onEnd = function(how)
		if how == "jump" then
			Fx.Sound("wall_jump")
			Poses.WallJump()
		end
	end,
})
Poses.Start({
	localSlide = Slide.Active,
	localWall = WallRun2.WallNormal,
	charging = function()
		return false, 0
	end,
	shieldUp = function()
		return false
	end,
	reduced = reduced,
})
Aim.SetExtra({
	slideActive = function()
		return Slide.Active() or Locomotion.Crouching()
	end,
	wallBias = WallRun2.CamBias,
	reduced = reduced,
	wallNormal = WallRun2.WallNormal,
	tiltEnabled = function()
		return true
	end,
})
SpeedFx.Start({
	reduced = reduced,
	burst = function()
		local o = MoveState.Owner()
		return o == "dash" or o == "super" or o == "grapple"
	end,
	teamColor = teamColor,
})

Locomotion.Start({ vault = Vault.Try, slideActive = Slide.Active })
Vault.Start({
	send = send,
	setBoost = Movement.SetBoost,
	rebase = Locomotion.Rebase,
	mantleScale = function()
		return Locomotion.Prof("MantleScale")
	end,
	sprintSpeed = Locomotion.SprintSpeed,
	cancelSlide = function()
		Slide.Cancel("vault")
	end,
	onStart = function(kind: string)
		if kind == "vault" then
			Poses.PowerJump() -- the tuck pose reads as a vault; a dedicated clip is an open item
		end
	end,
})
Grapple.Start({
	send = send,
	ability = Locomotion.Ability,
	stunned = stunned,
	setBoost = Movement.SetBoost,
	setCarry = Movement.SetGrappleCarry,
	rebase = Locomotion.Rebase,
	aimRay = Aim.Ray,
	-- Grapple v2 reference fixes: ledge-grab hand-over to the mantle, first-person throwing hand
	mantle = function(dir: Vector3): boolean
		return Vault.Try("grapple", dir)
	end,
	fpLauncher = FPHand.Launcher,
	onFire = FPHand.Throw,
	setHolding = FPHand.SetHolding,
})
FPHand.Start()
CameraMode.Start(Aim)
if CCClient then
	CCClient.Start({ send = send, aimRay = Aim.Ray, movement = Movement, fx = Fx, toast = function(s) DevPanel.Toast(s) end, firstPerson = CameraMode.FirstPerson })
end
-- v1.3 gunplay lab panel (G): Studio test tool only
local CCGunLab = if CCClient and RunService:IsStudio() then require(here:WaitForChild("CCGunLab")) else nil
if CCGunLab then
	CCGunLab.Start({ cc = CCClient, send = send })
end
-- v2.4: a class / preset change clears any grapple exit carry
player:GetAttributeChangedSignal("MF_Class"):Connect(function()
	Movement.ClearGrappleCarry("class")
end)

local fps = 60
RunService.RenderStepped:Connect(function(dt)
	if dt > 0 then
		fps += (1 / dt - fps) * math.min(1, dt * 4)
	end
end)

local function abilityName(id: string): string
	local it = MoveKits.Items[id]
	return if it then it.name else id
end

local function readout(): string
	local c = player.Character
	local hum = c and c:FindFirstChildOfClass("Humanoid")
	local hrp = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
	local v = if hrp then hrp.AssemblyLinearVelocity else Vector3.zero
	local ab = Locomotion.Ability()
	local ready
	if ab == "grapple" then
		local r = Grapple.ReadyIn()
		ready = if Grapple.Active() then "PULLING" elseif r > 0 then string.format("%.1fs", r) else "ready"
	elseif ab == "superdash" or ab == "dash" then
		local ch = Movement.Charges()
		ready = string.format("%d charges", ch)
	else
		ready = "-"
	end
	local st = MoveState.Owner() or (if hum then hum:GetState().Name else "?")
	return string.format(
		"%s %s  %s  [%s]\nspeed %5.1f  vy %6.1f  cap %4.1f  %s%s\nstate %s   %s   fps %d",
		string.upper(Locomotion.Class()),
		Locomotion.Preset(),
		abilityName(ab),
		ready,
		Vector3.new(v.X, 0, v.Z).Magnitude,
		v.Y,
		if hum then hum.WalkSpeed else 0,
		if Locomotion.Sprinting() then "SPRINT" else "walk",
		if Locomotion.Crouching() then " CROUCH" else "",
		st,
		if CameraMode.FirstPerson() then "1P" else "3P",
		math.floor(fps + 0.5)
	)
end

DevPanel.Start({
	send = send,
	cameraToggle = CameraMode.Toggle,
	firstPerson = CameraMode.FirstPerson,
	readout = readout,
	inputMap = MoveInput.Map,
})

local function useAbility(): string
	local ab = Locomotion.Ability()
	if ab == "grapple" then
		return Grapple.Activate(nil)
	elseif ab == "superdash" or ab == "dash" then
		return Movement.Press()
	elseif CCClient and (ab == "shockwave" or ab == "rampage") then
		return CCClient.Ability()
	end
	Fx.Sound("deny")
	return "none"
end

MoveInput.Start({
	sprint = Locomotion.SetSprint,
	sprintToggle = Locomotion.ToggleSprint,
	crouch = function(down)
		Locomotion.SetCrouch(down)
		Slide.Press(down)
	end,
	crouchToggle = function()
		local r = Slide.Toggle()
		Locomotion.SetCrouch(r ~= "released")
	end,
	ability = function()
		useAbility()
	end,
	gadget = function(slot, down)
		if CCClient and CCClient.Kit() then
			CCClient.Gadget(slot, down ~= false)
			return
		end
		if down == false then
			return
		end
		local pr = MoveKits.Preset(Locomotion.Class(), Locomotion.Preset())
		local id = if pr then pr.gadgets[slot] else "?"
		send("mf_gadget", { slot = slot })
		DevPanel.Toast(string.format("Gadget %d: %s (placeholder)", slot, abilityName(id)))
	end,
	camera = function()
		CameraMode.Toggle()
	end,
	panel = DevPanel.Toggle,
})

Event.OnClientEvent:Connect(function(kind: string, d: { [string]: any })
	if kind == "ping" then
		send("pong", { s = d.s })
		return
	end
	if CCClient and CCClient.OnEvent(kind, d) then
		return
	end
	if kind == "reject" then
		if d.op == "dash" or d.op == "super" then
			Movement.OnReject(d.op, d.why)
		elseif d.op == "move" then
			Slide.OnReject()
		elseif d.op == "mf_grapple" or d.op == "mf_grapple_fire" then
			Grapple.OnReject(d.op, d.why, d.n)
		end
		DevPanel.Toast(string.format("server refused %s: %s", tostring(d.op), tostring(d.why)))
	end
end)

-- ---------- Studio-only client test hooks ----------
if RunService:IsStudio() then
	local bf = Instance.new("BindableFunction")
	bf.Name = "MoveFoundationClientTest"
	bf.OnInvoke = function(op: string, a: any, b: any)
		local c = player.Character
		local hum = c and c:FindFirstChildOfClass("Humanoid")
		local hrp = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
		if op == "State" then
			local v = if hrp then hrp.AssemblyLinearVelocity else Vector3.zero
			return {
				pos = if hrp then hrp.Position else nil,
				vel = v,
				hs = Vector3.new(v.X, 0, v.Z).Magnitude,
				owner = MoveState.Owner(),
				humState = if hum then hum:GetState().Name else nil,
				walkSpeed = if hum then hum.WalkSpeed else nil,
				jumpHeight = if hum then hum.JumpHeight else nil,
				hipHeight = if hum then hum.HipHeight else nil,
				floor = if hum then hum.FloorMaterial.Name else nil,
				class = Locomotion.Class(),
				preset = Locomotion.Preset(),
				ability = Locomotion.Ability(),
				sprint = Locomotion.Sprinting(),
				crouch = Locomotion.Crouching(),
				fp = CameraMode.FirstPerson(),
				grapple = Grapple.Active(),
				grappleState = Grapple.State(),
				grappleReadyIn = Grapple.ReadyIn(),
				vault = Vault.Active(),
				fps = fps,
				camera = workspace.CurrentCamera.CFrame,
				fov = workspace.CurrentCamera.FieldOfView,
			}
		elseif op == "Logs" then
			return { loco = Locomotion.Log, vault = Vault.Log, grapple = Grapple.Log, move = Movement.Log, slide = Slide.Log, wall = WallRun2.Log, stats = Locomotion.Stats }
		elseif op == "Ability" then
			return useAbility()
		elseif op == "GrappleDir" then -- aim direction (Vector3) from the chest
			return Grapple.Activate(a)
		elseif op == "GrappleDebug" then
			local d = Grapple.Debug()
			if not d then
				return nil
			end
			return { n = d.n, point = d.point, goal = d.goal, waypoint = d.waypoint, dirU = d.dirU, edgeAlong = d.edgeAlong, under = d.under, srvSeen = d.srvSeen }
		elseif op == "Release" then
			-- v2.2 (test hook fix): v2 has no Release(); a tap while attached / extending detaches / cancels
			if Grapple.State() == "attached" or Grapple.State() == "extending" then
				return Grapple.Activate()
			end
			return "idle"
		elseif op == "Vault" then
			return Vault.Try("jump")
		elseif op == "Sprint" then
			Locomotion.SetSprint(a == true)
			return true
		elseif op == "Crouch" then
			Locomotion.SetCrouch(a == true)
			return Slide.Press(a == true)
		elseif op == "Camera" then
			CameraMode.Set(a == true)
			return CameraMode.FirstPerson()
		elseif op == "Class" then
			send("mf_class", { class = a, preset = b or "A" })
			return true
		elseif op == "Dev" then
			send("mf_dev", { key = a, value = b })
			return true
		elseif op == "Send" then -- raw request (forged-request tests)
			send(a, b)
			return true
		elseif op == "Readout" then
			return readout()
		elseif op == "Reduced" then
			Fx.Reduced = a == true
			return Fx.Reduced
		elseif op == "CC" then -- Three-Class Combat client hooks: CC <op> <a> (b packed in a table)
			return if CCClient then CCClient.Test(a, b and b[1], b and b[2]) else "off"
		elseif op == "Lab" then -- v1.3 gunplay lab hooks: Lab <op> {a, b}
			return if CCGunLab then CCGunLab.Test(a, b and b[1], b and b[2]) else "off"
		elseif op == "AimLock" then
			Aim.LockEnabled = a == true
			return Aim.LockEnabled
		end
		return "unknown"
	end
	bf.Parent = player:WaitForChild("PlayerScripts")
end

print("[MoveFoundation] v1 client running")
