--!nonstrict
-- First-Person Animation Foundation v1: Studio-only inspection helper (inject as ReplicatedStorage.FP_Dbg next to
-- WI_TestHarness, remove both before saving). Client side, Play mode:
--   local D = require(game.ReplicatedStorage.FP_Dbg)
--   D.Setup("Light")                 class + kit, first person, firing lane, HUD hidden
--   D.View(from, at)                 draw the view model for a virtual eye and look at it from outside (nil = off)
--   D.Backdrop(true)                 plain backdrop behind the view model
--   D.Reload(t) / D.Clip(kind, id, t)  freeze the reload clip / an action clip at a time (nil releases)
--   D.Set{ ["Cfg.Clips.x.w.2.p"] = value, ... }   live-edit configuration numbers
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local H = require(game.ReplicatedStorage:WaitForChild("WI_TestHarness"))

local D = { H = H, hideGui = true, backdrop = false }
local plr = Players.LocalPlayer
local bd

function D.Setup(class: string, noTp: boolean?)
	H.Class(class)
	task.wait(1)
	if not noTp then
		H.Tp(Vector3.new(580, 4.5, 180), -Vector3.zAxis)
	end
	if not bd then
		game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.All, false)
		RunService:BindToRenderStep("fp_dbg_gui", Enum.RenderPriority.Last.Value, function()
			for _, g in plr.PlayerGui:GetChildren() do
				if g:IsA("ScreenGui") and g.Enabled == D.hideGui then
					g.Enabled = not D.hideGui
				end
			end
		end)
		bd = Instance.new("Part")
		bd.Anchored, bd.CanCollide, bd.CanQuery = true, false, false
		bd.Size = Vector3.new(14, 10, 0.2)
		bd.Color = Color3.fromRGB(110, 125, 150)
		bd.Material = Enum.Material.SmoothPlastic
		bd.Parent = workspace
		RunService:BindToRenderStep("fp_dbg_bd", Enum.RenderPriority.Camera.Value + 5, function()
			bd.CFrame = if D.backdrop then workspace.CurrentCamera.CFrame * CFrame.new(0, 0, -6) else CFrame.new(0, -500, 0)
		end)
	end
	return H.T("CC", "VMState", {})
end

function D.Backdrop(on: boolean)
	D.backdrop = on
end

function D.View(from: Vector3?, at: Vector3?, up: Vector3?)
	H.Set("DebugEye", if from then CFrame.lookAt(from, at, up or Vector3.yAxis):Inverse() else nil)
end

function D.Set(map)
	for path, value in map do
		H.Set(path, value)
	end
end

function D.Reload(t: number?)
	H.Set("DebugReload", t)
	task.wait(0.35)
end

function D.Clip(kind: string?, id: string?, t: number?)
	H.Set("Anim.Freeze", nil)
	if kind then
		H.T("CC", "Present", { kind, id })
		H.Set("Anim.Freeze", t)
	end
	task.wait(0.35)
end

-- turn the view by yaw / pitch degrees over secs (look sway demo); the first-person camera keeps what it is given
function D.Sweep(yaw: number, pitch: number, secs: number)
	local t0 = os.clock()
	local last = 0
	while true do
		local a = math.clamp((os.clock() - t0) / secs, 0, 1)
		local e = a * a * (3 - 2 * a)
		local cam = workspace.CurrentCamera
		local dy, dp = math.rad(yaw) * (e - last), math.rad(pitch) * (e - last)
		last = e
		cam.CFrame = CFrame.new(cam.CFrame.Position) * CFrame.Angles(0, -dy, 0) * cam.CFrame.Rotation * CFrame.Angles(dp, 0, 0)
		if a >= 1 then
			break
		end
		RunService.RenderStepped:Wait()
	end
end

local T = H.T
-- review sequences (scripted input; each under 25 s). Panels hidden, HUD kept.
function D.Show()
	D.backdrop = false
	pcall(function()
		RunService:UnbindFromRenderStep("fp_dbg_gui")
	end)
	for _, g in plr.PlayerGui:GetChildren() do
		if g:IsA("ScreenGui") then
			g.Enabled = true
		end
	end
	H.Clean(true)
	H.Set("DebugEye", nil)
end

function D.DemoA(reloadSecs: number) -- idle and look, hip fire, ADS, sustained fire, reload
	H.Tp(Vector3.new(580, 4.5, 180), -Vector3.zAxis)
	task.wait(1.2)
	D.Sweep(28, 0, 0.5); D.Sweep(-56, 6, 0.8); D.Sweep(28, -6, 0.5)
	task.wait(0.5)
	T("CC", "Trigger", { true }); task.wait(0.7); T("CC", "Trigger", { false })
	task.wait(0.7)
	T("CC", "Ads", { true }); task.wait(0.9)
	T("CC", "Trigger", { true }); task.wait(1.6); T("CC", "Trigger", { false })
	task.wait(0.6)
	T("CC", "Ads", { false }); task.wait(0.6)
	T("Send", "cc_reload", {})
	task.wait(reloadSecs + 0.7)
	return plr:GetAttribute("CC_Ammo")
end

function D.DemoB() -- walk, sprint, jump and land, slide, slide-jump, crouch
	local dir = Vector3.xAxis
	H.Tp(Vector3.new(-440, 4, 540), dir)
	H.Move(dir); task.wait(1.4)
	T("Sprint", true); task.wait(1.5)
	plr.Character.Humanoid:ChangeState(Enum.HumanoidStateType.Jumping); task.wait(1.4)
	T("Crouch", true); task.wait(0.5)
	T("Jump"); task.wait(0.3)
	T("Crouch", false); task.wait(1.3)
	T("Sprint", false); H.Move(nil); task.wait(0.7)
	T("Crouch", true); task.wait(0.9); T("Crouch", false); task.wait(0.7)
	return true
end

function D.DemoC(class: string) -- ability and gadget transitions
	H.Tp(Vector3.new(580, 4.5, 180), -Vector3.zAxis)
	task.wait(0.8)
	if class == "Light" then
		T("CC", "Gadget", { 1 }); task.wait(1.6)
		T("CC", "Gadget", { 2, 0 }); task.wait(1.5)
		T("GrappleDir", Vector3.new(0, 0.35, -1).Unit); task.wait(1.8)
		T("Release"); task.wait(1.2)
		T("CC", "Gadget", { 2, 1 }); task.wait(1.5)
	elseif class == "Medium" then
		T("CC", "Ability", {}); task.wait(1.6)
		T("CC", "Gadget", { 2 }); task.wait(1.6)
		T("CC", "Gadget", { 1 }); task.wait(2.6)
	else
		T("CC", "Gadget", { 1 }); task.wait(1.5)
		T("CC", "Gadget", { 2 }); task.wait(1.9)
		T("CC", "Ability", {}); task.wait(0.9)
		T("CC", "Ability", {}); task.wait(2.2)
	end
	T("CC", "Trigger", { true }); task.wait(0.5); T("CC", "Trigger", { false }); task.wait(0.6)
	return true
end

function D.State()
	return H.Json(H.T("CC", "VMState", {}))
end

return D
