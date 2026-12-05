--!nonstrict
-- Weapon Integration v1: scripted check harness (client side, Studio Play only). Injected as
-- ReplicatedStorage.WI_TestHarness for a test session and removed before the place is saved; never part of the place.
-- Usage (Studio MCP, Client datamodel):  local H = require(game.ReplicatedStorage.WI_TestHarness)
-- Input is SCRIPTED: results are objective checks, not a statement about how anything feels.
local RS = game:GetService("RunService")
local Http = game:GetService("HttpService")
local plr = game.Players.LocalPlayer
local bf = plr.PlayerScripts:WaitForChild("MoveFoundationClientTest", 15)
local function T(...)
	return bf:Invoke(...)
end
pcall(function()
	game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
end)

local H = { T = T }
-- (modules required from here are separate copies: reach the running first-person view through the CC test hooks)
function H.Set(path: string, value)
	return T("CC", "VMSet", { path, value })
end
function H.Coverage()
	local c = T("CC", "VMCoverage")
	return c and { screen = c.screen, centre = c.centre }
end
function H.Tune(key: string, value)
	return T("CC", "VMSet", { "Tune." .. key, value })
end

local moveDir = nil
RS:BindToRenderStep("WITestMove", Enum.RenderPriority.Input.Value + 5, function()
	local c = plr.Character
	local hum = c and c:FindFirstChildOfClass("Humanoid")
	if moveDir and hum then
		hum:Move(moveDir, false)
	end
end)
function H.Move(dir: Vector3?)
	moveDir = dir
end

-- hide every dev / lab panel so captures show the game view only
function H.Clean(on: boolean)
	for _, g in plr.PlayerGui:GetChildren() do
		if g:IsA("ScreenGui") and (g.Name:find("Dev") or g.Name:find("Lab") or g.Name:find("Panel")) then
			g.Enabled = not on
		end
	end
end

function H.Guis()
	local t = {}
	for _, g in plr.PlayerGui:GetChildren() do
		table.insert(t, g.Name .. (if g:IsA("ScreenGui") and g.Enabled then "+" else "-"))
	end
	return table.concat(t, " ")
end

function H.Class(class: string)
	T("Class", class, "K")
	task.wait(2)
	T("Camera", true)
	task.wait(0.6)
	return plr:GetAttribute("CC_Weapon")
end

-- place the character and aim the camera (server-side teleport is not needed for a local look check)
function H.Look(yawDeg: number, pitchDeg: number)
	T("CC", "Aim", { yawDeg, pitchDeg })
end

function H.Ads(on: boolean)
	T("CC", "Ads", { on })
	task.wait(0.6)
end

function H.State()
	local st = T("CC", "State")
	return st
end

function H.Json(v)
	return Http:JSONEncode(v)
end

-- frame-time sample over `secs` (Heartbeat: RenderStepped does not fire for scripts run from the Studio assistant)
function H.Frames(secs: number)
	local list = {}
	local c = RS.Heartbeat:Connect(function(dt)
		table.insert(list, dt)
	end)
	task.wait(secs)
	c:Disconnect()
	table.sort(list)
	local sum = 0
	for _, v in list do
		sum += v
	end
	if #list == 0 then
		return { n = 0 }
	end
	return { n = #list, meanMs = sum / #list * 1000, p95Ms = list[math.max(1, math.floor(#list * 0.95))] * 1000, worstMs = list[#list] * 1000, fps = #list / sum }
end

local Stats = game:GetService("Stats")
function H.Mem()
	local t = { mesh = Stats:GetMemoryUsageMbForTag(Enum.DeveloperMemoryTag.GraphicsMeshParts), tex = Stats:GetMemoryUsageMbForTag(Enum.DeveloperMemoryTag.GraphicsTexture), total = Stats:GetTotalMemoryUsageMb() }
	pcall(function()
		t.tris = Stats.SceneTriangleCount
	end)
	pcall(function()
		t.draws = Stats.SceneDrawcallCount
	end)
	return t
end

function H.Kids()
	local t = {}
	for _, c in workspace.CurrentCamera:GetChildren() do
		table.insert(t, c.Name)
	end
	return table.concat(t, ",")
end


function H.Face(dir: Vector3)
	local cam = workspace.CurrentCamera
	for _ = 1, 4 do
		cam.CFrame = CFrame.lookAt(cam.CFrame.Position, cam.CFrame.Position + dir)
		task.wait()
	end
end

function H.Tp(pos: Vector3, dir: Vector3)
	local hrp = plr.Character.HumanoidRootPart
	H.Move(nil)
	T("Sprint", false)
	T("Crouch", false)
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.CFrame = CFrame.lookAt(pos, pos + dir)
	task.wait(0.5)
	hrp.AssemblyLinearVelocity = Vector3.zero
	H.Face(dir)
	task.wait(0.4)
end

local function vm()
	return T("CC", "State").vm
end
local function mv()
	return T("Move3").state
end

-- movement states with the weapon up (scripted input): is the first-person weapon shown and in the expected pose?
function H.VerifyMove(pos: Vector3, dir: Vector3)
	local out = {}
	H.Tp(pos, dir)
	out.stand = { shown = vm().shown, cov = H.Coverage() }
	H.Move(dir)
	task.wait(1)
	out.walk = { shown = vm().shown, speed = mv().speed, sprintPose = vm().sprint }
	T("Sprint", true)
	task.wait(1.3)
	out.sprint = { shown = vm().shown, speed = mv().speed, sprintPose = vm().sprint }
	plr.Character.Humanoid:ChangeState(Enum.HumanoidStateType.Jumping) -- (the MoveFoundation "Jump" hook holds a stale Humanoid after a class change)
	local air, shownAir = 0, true
	local t0 = os.clock()
	while os.clock() - t0 < 1.3 do
		task.wait()
		if mv().airborne then
			air += 1
			shownAir = shownAir and vm().shown
		end
	end
	out.jump = { airFrames = air, shownInAir = shownAir, landed = mv().grounded }
	task.wait(0.4)
	T("Crouch", true)
	task.wait(0.35)
	out.slide = { sliding = mv().sliding, slidePose = vm().slide, shown = vm().shown, speed = mv().speed }
	local sp = mv().speed
	T("Jump")
	task.wait(0.25)
	out.slideJump = { airborne = mv().airborne, speedBefore = sp, speedAir = mv().speed, shown = vm().shown }
	T("Crouch", false)
	task.wait(1)
	T("Sprint", false)
	H.Move(nil)
	task.wait(0.6)
	out["end"] = { shown = vm().shown, sprintPose = vm().sprint, slidePose = vm().slide }
	return out
end

local function dummyHp(name: string)
	local d = workspace.CoreRoundYard.Dummies:FindFirstChild(name)
	return d and d:GetAttribute("CC_Hp"), d
end

-- fire at a lane dummy from 25 studs: server ammo and server damage (CC_Hp is written by the server only)
function H.VerifyFire(dummy: string, secs: number, ads: boolean)
	local hp0, d = dummyHp(dummy)
	local p = d:GetPivot().Position
	H.Tp(Vector3.new(p.X, 4.5, p.Z + 25), Vector3.new(0, 0, -1))
	local cam = workspace.CurrentCamera
	local dir = (p + Vector3.new(0, 1, 0) - cam.CFrame.Position).Unit
	H.Face(dir)
	T("CC", "Aim", { dir })
	T("CC", "Ads", { ads })
	task.wait(0.9)
	local out = { weapon = plr:GetAttribute("CC_Weapon"), ads = ads, sightRest = vm().sight, ammo0 = plr:GetAttribute("CC_Ammo"), hp0 = hp0 }
	local peak = { back = 0, pitch = 0, roll = 0, sightPx = 0 }
	local muzzle
	T("CC", "Trigger", { true })
	local t0 = os.clock()
	while os.clock() - t0 < secs do
		task.wait()
		local v = vm()
		peak.back = math.max(peak.back, math.abs(v.z))
		peak.pitch = math.max(peak.pitch, math.abs(v.p))
		peak.roll = math.max(peak.roll, math.abs(v.r))
		if v.sight then
			peak.sightPx = math.max(peak.sightPx, math.sqrt(v.sight.x ^ 2 + v.sight.y ^ 2))
		end
		muzzle = v.muzzle
	end
	T("CC", "Trigger", { false })
	task.wait(0.6)
	out.peak = peak
	out.muzzleScreen = muzzle
	out.ammo1 = plr:GetAttribute("CC_Ammo")
	out.hp1 = dummyHp(dummy)
	out.shots = out.ammo0 - out.ammo1
	out.damage = out.hp0 - out.hp1
	T("CC", "Ads", { false })
	T("CC", "Aim", {})
	return out
end

-- empty the magazine, then reload: server ammo reaches 0 and returns to full after the weapon"s reload time
function H.VerifyReload(maxSecs: number)
	T("CC", "Aim", { Vector3.new(0, 1, 0) }) -- into the sky
	T("CC", "Trigger", { true })
	local t0 = os.clock()
	while os.clock() - t0 < maxSecs and (plr:GetAttribute("CC_Ammo") or 0) > 0 do
		task.wait(0.05)
	end
	T("CC", "Trigger", { false })
	local out = { emptyAfter = os.clock() - t0, ammoEmpty = plr:GetAttribute("CC_Ammo") }
	task.wait(0.3)
	T("Send", "cc_reload", {})
	local r0 = os.clock()
	local hid, low = false, 0
	while os.clock() - r0 < 6 do
		task.wait(0.05)
		local w = workspace.CurrentCamera:FindFirstChild("FP_Weapon")
		local belt = w and w:FindFirstChild("Belt")
		if belt and belt.LocalTransparencyModifier >= 1 then
			hid = true
		end
		local part = w and (w:FindFirstChild("Mag") or w:FindFirstChild("Box"))
		if part then
			low = math.min(low, w.PrimaryPart.CFrame:PointToObjectSpace(part.Position).Y)
		end
		if (plr:GetAttribute("CC_Ammo") or 0) > 0 then
			break
		end
	end
	out.reloadSecs = os.clock() - r0
	out.ammoAfter = plr:GetAttribute("CC_Ammo")
	out.beltHiddenDuringReload = hid
	out.magLowestY = low
	T("CC", "Aim", {})
	return out
end


-- scripted demonstration for the review recordings (two parts so each call stays short)
function H.DemoFire(reloadSecs: number)
	local _, d = dummyHp("CC_Lane25_Medium")
	local p = d:GetPivot().Position
	H.Tp(Vector3.new(p.X, 4.5, p.Z + 25), Vector3.new(0, 0, -1))
	local cam = workspace.CurrentCamera
	local dir = (p + Vector3.new(0, 1, 0) - cam.CFrame.Position).Unit
	H.Face(dir)
	T("CC", "Aim", { dir })
	task.wait(1)
	T("CC", "Trigger", { true })
	task.wait(0.8)
	T("CC", "Trigger", { false })
	task.wait(0.8)
	T("CC", "Ads", { true })
	task.wait(1)
	T("CC", "Trigger", { true })
	task.wait(1)
	T("CC", "Trigger", { false })
	task.wait(0.7)
	T("CC", "Ads", { false })
	task.wait(0.6)
	T("Send", "cc_reload", {})
	task.wait(reloadSecs + 0.6)
	T("CC", "Aim", {})
	return plr:GetAttribute("CC_Ammo")
end

function H.DemoMove()
	local dir = Vector3.xAxis
	H.Tp(Vector3.new(-440, 4, 540), dir)
	H.Move(dir)
	task.wait(1.2)
	T("Sprint", true)
	task.wait(1.4)
	plr.Character.Humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
	task.wait(1.5)
	T("Crouch", true)
	task.wait(0.45)
	T("Jump")
	task.wait(0.3)
	T("Crouch", false)
	task.wait(1.3)
	T("Sprint", false)
	H.Move(nil)
	task.wait(0.8)
	return true
end

return H
