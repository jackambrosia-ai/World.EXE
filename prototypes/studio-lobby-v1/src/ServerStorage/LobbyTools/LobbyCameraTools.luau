--!strict
-- Studio-only helpers for the lobby camera marker (Edit mode, command bar). Not used by the game.
--   local T = require(game.ServerStorage.LobbyTools.LobbyCameraTools)
--   T.Preview()        -- put the Studio view exactly where the lobby camera will be (marker CFrame + FieldOfView)
--   T.EndPreview()     -- put the Studio view's FOV back to what it was
--   T.SnapToView()     -- move the marker to the current Studio view (position + rotation; FOV attribute unchanged)
--   T.SnapToView(true) -- same, and also copy the Studio view's FOV into the marker's FieldOfView attribute
--   T.SetFOV(48)       -- change the lobby FOV (vertical degrees)
-- The Studio viewport's aspect ratio may differ from the game window; vertical framing matches, the sides may not.
local ChangeHistoryService = game:GetService("ChangeHistoryService")
local T = {}
local savedFov: number? = nil

local function marker(): BasePart
	local m = workspace:FindFirstChild("Lobby") and workspace.Lobby:FindFirstChild("LobbyCameraMarker")
	assert(m, "Workspace.Lobby.LobbyCameraMarker not found")
	return m :: BasePart
end

function T.Preview()
	local m = marker()
	local cam = workspace.CurrentCamera
	savedFov = savedFov or cam.FieldOfView
	cam.CFrame = m.CFrame
	cam.Focus = m.CFrame * CFrame.new(0, 0, -10)
	local f = m:GetAttribute("FieldOfView")
	cam.FieldOfView = typeof(f) == "number" and f or 51.5
	return "Studio view = lobby camera (FOV " .. cam.FieldOfView .. ")"
end

function T.EndPreview()
	if savedFov then workspace.CurrentCamera.FieldOfView = savedFov; savedFov = nil end
	return "Studio FOV restored"
end

function T.SnapToView(copyFov: boolean?)
	local m = marker()
	local rec = ChangeHistoryService:TryBeginRecording("Snap LobbyCameraMarker to view")
	m.CFrame = workspace.CurrentCamera.CFrame
	if copyFov then m:SetAttribute("FieldOfView", math.floor(workspace.CurrentCamera.FieldOfView * 10 + 0.5) / 10) end
	if rec then ChangeHistoryService:FinishRecording(rec, Enum.FinishRecordingOperation.Commit) end
	return "LobbyCameraMarker moved to the current view"
end

function T.SetFOV(deg: number)
	local m = marker()
	m:SetAttribute("FieldOfView", math.clamp(deg, 10, 120))
	return "FieldOfView = " .. tostring(m:GetAttribute("FieldOfView"))
end

return T
