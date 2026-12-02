--!strict
-- CameraMode (Movement Foundation v1, client): first-person / third-person dev toggle (V / D-pad up).
-- Only the view changes: the same Movement, Locomotion, Slide, WallRun2, Vault and Grapple code runs in both, the
-- character faces the camera yaw in both (Aim lock) and the crosshair ray is the screen centre in both.
--   third person: Roblox Classic camera, zoom FCam.ThirdPersonZoom, Aim's eased shoulder offset
--   first person: Roblox LockFirstPerson (the engine hides the local body), no shoulder / wall push offset
-- Camera writers: Roblox's camera module (position), Aim (Humanoid.CameraOffset + wall-run roll after the camera
-- update) and Movement (FieldOfView). This module only switches modes; it never writes the camera CFrame.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CoreRound = ReplicatedStorage:WaitForChild("WORLD_EXE"):WaitForChild("CoreRound")
local CoreConfig = require(CoreRound:WaitForChild("CoreConfig"))

local CameraMode = {}

local player = Players.LocalPlayer
local fp = false
local aim: any = nil

function CameraMode.FirstPerson(): boolean
	return fp
end

function CameraMode.Set(on: boolean)
	fp = on
	if aim then
		aim.FirstPerson = on
	end
	if on then
		player.CameraMode = Enum.CameraMode.LockFirstPerson
		player.CameraMinZoomDistance = 0.5
		player.CameraMaxZoomDistance = 0.5
	else
		player.CameraMode = Enum.CameraMode.Classic
		local z = CoreConfig.Tune("FCam", "ThirdPersonZoom")
		-- set the zoom by clamping min = max = target for a moment (measured: clamping only the minimum left the default
		-- 12.5 zoom in place), then let the player zoom again
		player.CameraMaxZoomDistance = z
		player.CameraMinZoomDistance = z
		task.delay(0.15, function()
			if not fp then
				player.CameraMinZoomDistance = 4
				player.CameraMaxZoomDistance = 30
			end
		end)
	end
end

function CameraMode.Toggle(): boolean
	CameraMode.Set(not fp)
	return fp
end

function CameraMode.Start(aimModule: any)
	aim = aimModule
	CameraMode.Set(CoreConfig.Tune("FCam", "FirstPerson") >= 0.5)
	player.CharacterAdded:Connect(function()
		task.defer(CameraMode.Set, fp)
	end)
end

return CameraMode
