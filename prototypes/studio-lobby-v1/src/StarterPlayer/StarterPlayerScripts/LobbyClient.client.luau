--!nonstrict
-- WORLD.EXE Studio Lobby v1 - client entry point (isolated prototype place only).
-- Flow: HOME -> PLAY -> QUEUE (local placeholder) -> simulated match-ready -> MATCH_FOUND -> DEPLOYING (headset, coils,
-- pose) -> fade -> LOADING (placeholder) -> ENDED -> RETURN TO LOBBY (resets everything). No matchmaking, no teleports,
-- no purchases, no data stores. Matchmaking and deployment are separate: anything can call matchReady() later.
-- Test channel: ReplicatedStorage.LobbyEvents.Command (BindableEvent) - see handle() for the command strings.
-- State for tests: LocalPlayer attributes LobbyState, LobbyTab, LobbyDeploy, LobbyCamera, LobbyNetoReady.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")

local Shared = RS:WaitForChild("LobbyShared")
local Config = require(Shared:WaitForChild("LobbyConfig"))
local LobbyCamera = require(Shared:WaitForChild("LobbyCamera"))
local LobbyUI = require(Shared:WaitForChild("LobbyUI"))
local VRDeploy = require(Shared:WaitForChild("VRDeploy"))
local NetoDisplay = require(Shared:WaitForChild("NetoDisplay"))

local plr = Players.LocalPlayer
local lobby = workspace:WaitForChild("Lobby")
local events = RS:WaitForChild("LobbyEvents")

-- the lobby is a menu: no player list / backpack / health / emotes on top of it (chat is off in TextChatService)
for _, t in ipairs({Enum.CoreGuiType.PlayerList, Enum.CoreGuiType.Backpack, Enum.CoreGuiType.Health, Enum.CoreGuiType.EmotesMenu, Enum.CoreGuiType.Chat}) do
	pcall(function() game:GetService("StarterGui"):SetCoreGuiEnabled(t, false) end)
end

local ui = LobbyUI.new(plr:WaitForChild("PlayerGui"))
LobbyCamera.Activate()

local rig = VRDeploy.new(lobby, nil)
local progress = 0
rig:SetProgress(0)

-- Neto display: built on this client (EditableMesh), no upload. Until it is ready the rig runs without a body.
plr:SetAttribute("LobbyNetoReady", false)
task.spawn(function()
	local ok, res = pcall(NetoDisplay.build, lobby)
	if ok then
		rig.neto = res
		rig.p = -1
		rig:SetProgress(progress)
	else
		warn("[Lobby] Neto display could not be built: " .. tostring(res))
		plr:SetAttribute("LobbyNetoError", tostring(res))
	end
	plr:SetAttribute("LobbyNetoReady", ok)
end)
-- start behind black and fade in once the character is built (or after 4 s): the first frames after joining show the
-- room before lighting has resolved (play test 2026-12-02)
task.spawn(function()
	local t0 = os.clock()
	while plr:GetAttribute("LobbyNetoReady") == false and not plr:GetAttribute("LobbyNetoError") and os.clock() - t0 < 4 do task.wait(0.1) end
	task.wait(0.6)
	if (plr:GetAttribute("LobbyState") or "HOME") == "HOME" then ui:Fade(1, 1.2) end
end)

local state = "HOME"
local token = 0 -- bumps on every state change that cancels a running sequence
local function setState(s)
	state = s
	plr:SetAttribute("LobbyState", s)
	ui:SetState(s)
end
setState("HOME")
ui:on("tab", function(name) plr:SetAttribute("LobbyTab", name) end)
plr:SetAttribute("LobbyTab", "HOME")

-- progress animation: one RenderStepped connection only while moving, disconnected afterwards
local animConn
local function animate(from, to, dur, done)
	if animConn then animConn:Disconnect(); animConn = nil end
	local t0 = os.clock()
	animConn = RunService.RenderStepped:Connect(function()
		local a = math.clamp((os.clock() - t0) / dur, 0, 1)
		progress = from + (to - from) * a
		rig:SetProgress(progress)
		plr:SetAttribute("LobbyDeploy", math.floor(progress * 1000 + 0.5) / 1000)
		if a >= 1 then
			animConn:Disconnect(); animConn = nil
			if done then task.spawn(done) end
		end
	end)
end

local matchReady
local function play()
	if state ~= "HOME" then return end
	token += 1
	local my = token
	setState("QUEUE")
	local t0 = os.clock()
	task.spawn(function()
		while state == "QUEUE" and token == my do
			local e = os.clock() - t0
			ui:SetQueueTime(math.floor(e))
			if e >= Config.SimulatedQueueSeconds then
				matchReady() -- local simulated match-ready event
				break
			end
			task.wait(0.1)
		end
	end)
end

local function cancel()
	if state ~= "QUEUE" then return end
	token += 1
	setState("HOME")
end

matchReady = function()
	if state ~= "QUEUE" and state ~= "HOME" then return end
	token += 1
	local my = token
	setState("MATCH_FOUND")
	task.delay(Config.MatchFoundHold, function()
		if token ~= my then return end
		setState("DEPLOYING")
		animate(progress, 1, Config.DeploySeconds * (1 - progress), function()
			if token ~= my then return end
			task.wait(Config.WornHold)
			if token ~= my then return end
			ui:Fade(0, 0.7).Completed:Wait()
			if token ~= my then return end
			setState("LOADING")
			local t0 = os.clock()
			while os.clock() - t0 < Config.LoadingSeconds and token == my do
				ui:SetLoading((os.clock() - t0) / Config.LoadingSeconds)
				task.wait(0.05)
			end
			if token ~= my then return end
			ui:SetLoading(1)
			setState("ENDED")
		end)
	end)
end

local function reset()
	token += 1
	local my = token
	setState("HOME")
	ui:Fade(1, 0.6)
	if progress > 0 then
		animate(progress, 0, Config.RetractSeconds * progress, function()
			if token == my then plr:SetAttribute("LobbyDeploy", 0) end
		end)
	end
end

ui:on("play", play)
ui:on("cancel", cancel)
ui:on("match_ready", matchReady)
ui:on("reset", reset)

-- camera switch for tests (lobby view <-> player's own character camera)
local hold = lobby:FindFirstChild("PlayerHold")
local walk = lobby:FindFirstChild("WalkSpawn", true)
local function cameraPlayer()
	LobbyCamera.Deactivate()
	ui.gui.Enabled = false
	local hrp = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
	if hrp and walk then hrp.CFrame = walk.CFrame + Vector3.new(0, 3, 0) end
end
local function cameraLobby()
	LobbyCamera.Activate()
	ui.gui.Enabled = true
	local hrp = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
	local sp = hold and hold:FindFirstChild("HoldSpawn")
	if hrp and sp then hrp.CFrame = sp.CFrame + Vector3.new(0, 3, 0) end
end
UIS.InputBegan:Connect(function(input, gp)
	if gp then return end
	if input.KeyCode == Enum.KeyCode.F8 and RunService:IsStudio() then
		if LobbyCamera.IsActive() then cameraPlayer() else cameraLobby() end
	end
end)

-- test channel
local function handle(cmd: string)
	local name, arg = string.match(cmd, "^([%w_]+):?(.*)$")
	if name == "tab" then ui:SetTab(arg)
	elseif name == "play" then play()
	elseif name == "cancel" then cancel()
	elseif name == "match_ready" then matchReady()
	elseif name == "reset" then reset()
	elseif name == "camera_player" then cameraPlayer()
	elseif name == "camera_lobby" then cameraLobby()
	elseif name == "progress" and state == "HOME" then -- scrub the rig for stills (HOME only)
		progress = tonumber(arg) or 0; rig:SetProgress(progress); plr:SetAttribute("LobbyDeploy", progress)
	elseif name == "viewport" then -- "844x390" simulates a phone layout, "off" restores
		if arg == "off" then ui.gui:SetAttribute("ForceViewport", nil) else
			local w, h = string.match(arg, "(%d+)x(%d+)")
			ui.gui:SetAttribute("ForceViewport", Vector2.new(tonumber(w), tonumber(h)))
		end
		plr:SetAttribute("LobbyUICompact", ui.gui:GetAttribute("Compact"))
	elseif name == "ui" then ui.gui.Enabled = (arg ~= "off")
	end
end
events:WaitForChild("Command").Event:Connect(handle)
plr:SetAttribute("LobbyClientReady", true)
