--!nonstrict
-- Combat Polish v1: Studio-only scripted demo + measurement helper. Inject as ReplicatedStorage.CP_Demo next to
-- WI_TestHarness (remove both before saving). Client side, Play mode:
--   local P = require(game.ReplicatedStorage.CP_Demo)
--   P.Setup("Light")            class + kit, firing lane, first person, HUD ON, dev panels hidden, PlayerList hidden
--   P.Weapon()                  hip burst, ADS burst, empty the magazine, reload
--   P.Kit()                     the class's specialization and both gadgets, in order
--   P.Feed(gap)                 run the scripted objective feed (MatchProto) with `gap` seconds per beat
--   P.Perf(secs, fn)            frame time / memory / instance counts while fn() runs (representative combat)
-- Scripted input only: this shows order, states and read-outs. It says nothing about feel.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")
local H = require(game.ReplicatedStorage:WaitForChild("WI_TestHarness"))

local P = { H = H }
local plr = Players.LocalPlayer
local LANE = Vector3.new(580, 4.5, 180)
local hidden = false

local function target(name: string?)
	local m = workspace.CoreRoundYard.Dummies:FindFirstChild(name or "CC_Lane25_Medium")
	return m and (m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart)
end
local function aimAt(part: BasePart, up: number?)
	local root = plr.Character.HumanoidRootPart
	local origin = root.Position + Vector3.new(0, 1.5, 0)
	H.T("CC", "Aim", { (part.Position + Vector3.new(0, up or 0, 0)) - origin })
	H.Face((part.Position + Vector3.new(0, up or 0, 0)) - origin)
end
P.AimAt = aimAt
P.Target = target

function P.Setup(class: string, firstPerson: boolean?)
	H.Class(class)
	task.wait(1.2)
	H.Tp(LANE, -Vector3.zAxis)
	if not hidden then
		hidden = true
		local sg = game:GetService("StarterGui")
		pcall(function()
			sg:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
			sg:SetCoreGuiEnabled(Enum.CoreGuiType.Chat, false)
		end)
		RunService:BindToRenderStep("cp_demo_gui", Enum.RenderPriority.Last.Value, function()
			for _, g in plr.PlayerGui:GetChildren() do
				if g:IsA("ScreenGui") and (g.Name == "MoveFoundationDev" or g.Name == "CC_GunLab") and g.Enabled then
					g.Enabled = false
				end
			end
		end)
	end
	if firstPerson ~= false then
		H.T("Camera", true)
	end
	task.wait(0.6)
	local t = target()
	if t then
		aimAt(t)
	end
	return H.T("CC", "Hud", {})
end

function P.Weapon()
	local t = target()
	aimAt(t)
	H.T("CC", "Trigger", { true })
	task.wait(0.7)
	H.T("CC", "Trigger", { false })
	task.wait(0.9)
	H.Ads(true)
	task.wait(0.4)
	aimAt(t, 1.6) -- head height
	H.T("CC", "Trigger", { true })
	task.wait(0.9)
	H.T("CC", "Trigger", { false })
	H.Ads(false)
	task.wait(0.8)
	aimAt(t)
	H.T("CC", "Trigger", { true }) -- to empty: low-ammo cue, dry click, auto reload
	local t0 = os.clock()
	repeat
		task.wait(0.1)
	until (plr:GetAttribute("CC_ReloadUntil") or 0) > workspace:GetServerTimeNow() or os.clock() - t0 > 9
	H.T("CC", "Trigger", { false })
	repeat
		task.wait(0.1)
	until (plr:GetAttribute("CC_ReloadUntil") or 0) <= workspace:GetServerTimeNow() or os.clock() - t0 > 14
	task.wait(0.6)
	return H.T("CC", "Hud", {})
end

function P.Kit()
	local class = plr:GetAttribute("MF_Class")
	local t = target()
	aimAt(t)
	if class == "Light" then
		H.T("CC", "Gadget", { 1 }) -- Stun Gun
		task.wait(1.6)
		H.T("CC", "Gadget", { 2, 0.05 }) -- place a charge
		task.wait(1.2)
		H.T("CC", "Gadget", { 2, 0.05 })
		task.wait(1.2)
		H.T("CC", "Gadget", { 2, 0.6 }) -- hold: detonate both
		task.wait(1.6)
		H.T("CC", "Gadget", { 1 }) -- on cooldown: deny cue
		task.wait(0.8)
	elseif class == "Medium" then
		H.T("CC", "Ability", {}) -- Shockwave
		task.wait(1.6)
		H.T("CC", "Gadget", { 2 }) -- Tracking Grenade
		task.wait(2.6)
		H.T("CC", "Gadget", { 1 }) -- Jump Pad
		task.wait(1.6)
		H.T("CC", "Ability", {}) -- on cooldown: deny cue
		task.wait(0.8)
	elseif class == "Heavy" then
		H.T("CC", "Gadget", { 2 }) -- RPG
		task.wait(1.8)
		H.T("CC", "Gadget", { 1 }) -- Mine
		task.wait(1.4)
		H.T("CC", "Ability", {}) -- Rampage charge
		task.wait(0.7)
		H.T("CC", "Ability", {}) -- slam from the charge
		task.wait(2.0)
	end
	return H.T("CC", "Hud", {})
end

function P.Feed(gap: number?)
	local proto = game.ReplicatedStorage:FindFirstChild("CC_MatchProto")
	if not proto then
		return "no feed (Workspace.WORLD_EXE_MatchProto is not true)"
	end
	proto.Dev:FireServer({ op = "run", name = gap or 2.5 })
	return true
end

-- frame time (RenderStepped dt), memory and instance counts while fn runs. Honest only with the Studio window in the
-- foreground; the result says whether it was.
function P.Perf(secs: number, fn: (() -> ())?)
	local dts = {}
	local conn = RunService.RenderStepped:Connect(function(dt)
		table.insert(dts, dt)
	end)
	local unfocus = false
	local fc = game:GetService("UserInputService").WindowFocusReleased:Connect(function()
		unfocus = true
	end)
	local t0 = os.clock()
	if fn then
		task.spawn(fn)
	end
	while os.clock() - t0 < secs do
		task.wait(0.25)
	end
	conn:Disconnect()
	fc:Disconnect()
	table.sort(dts)
	local n = #dts
	local sum = 0
	for _, v in dts do
		sum += v
	end
	local function pct(q: number)
		return n > 0 and dts[math.clamp(math.ceil(n * q), 1, n)] * 1000 or 0
	end
	local function count(root: Instance)
		return #root:GetDescendants()
	end
	local fx = workspace:FindFirstChild("CoreRoundFx")
	local cam = workspace.CurrentCamera
	return {
		frames = n, seconds = secs, fpsMean = if sum > 0 then n / sum else 0,
		msMean = if n > 0 then sum / n * 1000 else 0, msP50 = pct(0.5), msP95 = pct(0.95), msP99 = pct(0.99), msMax = pct(1),
		memTotalMb = Stats:GetTotalMemoryUsageMb(),
		memScriptMb = Stats:GetMemoryUsageMbForTag(Enum.DeveloperMemoryTag.Script),
		memInstancesMb = Stats:GetMemoryUsageMbForTag(Enum.DeveloperMemoryTag.Instances),
		memGuiMb = Stats:GetMemoryUsageMbForTag(Enum.DeveloperMemoryTag.Gui),
		memPhysicsMb = Stats:GetMemoryUsageMbForTag(Enum.DeveloperMemoryTag.PhysicsParts),
		instWorkspace = count(workspace), instFx = fx and count(fx) or 0, instHud = count(plr.PlayerGui:FindFirstChild("CC_Hud") or Instance.new("Folder")),
		instCamera = cam and count(cam) or 0,
		heartbeatMs = Stats.HeartbeatTimeMs, physicsMs = Stats.PhysicsStepTimeMs,
		-- true only means focus was not LOST during the run (the starting focus state cannot be read); also check
		-- fpsMean: a background Studio window throttles to about 15 fps
		windowFocusKept = not unfocus,
	}
end

return P
