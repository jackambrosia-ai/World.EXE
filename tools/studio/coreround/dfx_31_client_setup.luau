--!nonstrict
-- Destruction FX v1: paste into the CLIENT datamodel after Play starts. Hides the player list (account name never in
-- captures) and the prototype HUD/dev panel, and drives a scripted capture camera from Workspace.DFX_Shot.
game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
local pg = game.Players.LocalPlayer.PlayerGui
for _, g in pg:GetChildren() do
	if g:IsA("ScreenGui") and g.Name ~= "DFX_Status" then
		g.Enabled = false
	end
end
local cam = workspace.CurrentCamera
local O = workspace.DFX_Bay:GetAttribute("Origin")
_G.DFXCam = CFrame.new(O + Vector3.new(0, 11, 46), O + Vector3.new(0, 5, 0))
game:GetService("RunService"):BindToRenderStep("DFXCam", Enum.RenderPriority.Last.Value, function()
	if _G.DFXCam then
		cam.CameraType = Enum.CameraType.Scriptable
		cam.CFrame = _G.DFXCam
	end
end)
workspace:GetAttributeChangedSignal("DFX_Shot"):Connect(function()
	local s = workspace:GetAttribute("DFX_Shot")
	if typeof(s) == "string" then
		local n = {}
		for i, x in string.split(s, ",") do
			n[i] = tonumber(x)
		end
		_G.DFXCam = CFrame.new(O + Vector3.new(n[1], n[2], n[3]), O + Vector3.new(n[4], n[5], n[6]))
	end
end)
return "client setup ok"
