--!strict
-- Owner-adjustable lobby camera (CLIENT). The view is ALWAYS taken from Workspace.Lobby.LobbyCameraMarker:
--   position + rotation = the marker's CFrame (move / rotate it with the normal Studio tools, no code change)
--   vertical FOV       = the marker's "FieldOfView" attribute (default LobbyConfig.DefaultFOV, about 51.5 = v5e 21 mm)
-- Read every frame, so editing the marker while play-testing updates the view live.
-- Activate() saves the player's camera state; Deactivate() restores it exactly (type, subject, FOV).
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local Config = require(script.Parent:WaitForChild("LobbyConfig"))

local LobbyCamera = {}
local BIND = "WorldExeLobbyCamera"
local active = false
local saved: {any}? = nil
-- optional take-over of the view (customization): fn() -> CFrame, FOV. The single render step below stays the only
-- camera writer, so clearing the override returns to the marker in the same frame.
local override: (() -> (CFrame, number))? = nil

local function marker(): BasePart?
	local lobby = workspace:FindFirstChild("Lobby")
	return lobby and lobby:FindFirstChild("LobbyCameraMarker") :: BasePart?
end
LobbyCamera.marker = marker

function LobbyCamera.fov(): number
	local m = marker()
	local f = m and m:GetAttribute("FieldOfView")
	if typeof(f) == "number" and f >= 10 and f <= 120 then return f end
	return Config.DefaultFOV
end

function LobbyCamera.IsActive(): boolean
	return active
end

function LobbyCamera.Activate()
	if active then return end
	local cam = workspace.CurrentCamera
	saved = {cam.CameraType, cam.CameraSubject, cam.FieldOfView}
	active = true
	cam.CameraType = Enum.CameraType.Scriptable
	-- after the default camera module (Camera priority) so nothing overrides the lobby view
	RunService:BindToRenderStep(BIND, Enum.RenderPriority.Camera.Value + 1, function()
		local m = marker()
		local c = workspace.CurrentCamera
		if m and c then
			c.CameraType = Enum.CameraType.Scriptable
			local cf, fov = m.CFrame, LobbyCamera.fov()
			if override then
				cf, fov = override()
			end
			c.CFrame = cf
			c.FieldOfView = fov
		end
	end)
	local plr = Players.LocalPlayer
	if plr then plr:SetAttribute("LobbyCamera", "lobby") end
end

function LobbyCamera.SetOverride(fn: (() -> (CFrame, number))?)
	override = fn
	local plr = Players.LocalPlayer
	if plr and active then plr:SetAttribute("LobbyCamera", if fn then "customize" else "lobby") end
end

function LobbyCamera.HasOverride(): boolean
	return override ~= nil
end

function LobbyCamera.Deactivate()
	if not active then return end
	active = false
	RunService:UnbindFromRenderStep(BIND)
	local cam = workspace.CurrentCamera
	local plr = Players.LocalPlayer
	local hum = plr and plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
	if saved then
		cam.FieldOfView = saved[3]
		cam.CameraSubject = hum or saved[2]
		-- always the player's normal follow camera: the type saved at start-up can be a transient one (Fixed) set before
		-- the default camera scripts ran (seen in the 2026-12-02 play test)
		cam.CameraType = Enum.CameraType.Custom
	else
		cam.CameraType = Enum.CameraType.Custom
		if hum then cam.CameraSubject = hum end
	end
	if plr then plr:SetAttribute("LobbyCamera", "player") end
end

return LobbyCamera
