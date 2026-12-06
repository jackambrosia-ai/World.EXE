--!strict
-- Ceiling VR rig: ONE progress value p (0 parked .. 1 worn) deterministically drives
--   headset position + rotation, both coil shapes (pooled segment parts, re-posed, never re-created),
--   the status LED, the visor glow + light, the workstation "link" screen, and the character pose blend.
-- Use: local rig = VRDeploy.new(lobbyFolder, neto) ; rig:SetProgress(p)
-- The rig geometry is authored in the place (Workspace.Lobby.VR, built by LobbyBuilder "vr"); this module only moves it.
local NetoRig = require(script.Parent:WaitForChild("NetoRig"))

local VRDeploy = {}
VRDeploy.__index = VRDeploy

local COIL_RADIUS, COIL_TURNS, WIRE = 0.11, 14, 0.042

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end
local function seg(p: number, a: number, b: number): number
	return smooth((p - a) / (b - a))
end
VRDeploy.smooth = smooth
VRDeploy.seg = seg

function VRDeploy.new(lobby: Instance, neto)
	local self = setmetatable({}, VRDeploy)
	local vr = lobby:WaitForChild("VR")
	self.headset = vr:WaitForChild("Headset") :: Model
	self.pivot = (self.headset :: Model).PrimaryPart :: BasePart
	self.parked = self.pivot.CFrame
	self.sockets = {self.headset:FindFirstChild("VR_Socket_0", true) :: BasePart, self.headset:FindFirstChild("VR_Socket_2", true) :: BasePart}
	local mount = vr:WaitForChild("Mount")
	self.fairleads = {mount:FindFirstChild("VR_Fairlead_0", true) :: BasePart, mount:FindFirstChild("VR_Fairlead_2", true) :: BasePart}
	self.status = mount:FindFirstChild("VR_Status_LED", true) :: BasePart?
	self.visor = self.headset:FindFirstChild("VR_Visor_Slit", true) :: BasePart?
	-- every headset part that carries the v5e visor-glow material (the large front plate, not just the slit)
	self.glowParts = {}
	for _, d in ipairs(self.headset:GetDescendants()) do
		if d:IsA("BasePart") and (d:GetAttribute("SrcMat") == "VR_Visor_Glow" or d.Name == "VR_Visor_Plate") then
			table.insert(self.glowParts, d)
			d:SetAttribute("OffColor", d.Color); d:SetAttribute("OffMaterial", d.Material.Name)
		end
	end
	self.visorLight = self.visor and self.visor:FindFirstChildOfClass("PointLight")
	-- socket offsets in the headset pivot frame (fixed)
	self.sockOff = {self.parked:ToObjectSpace(self.sockets[1].CFrame), self.parked:ToObjectSpace(self.sockets[2].CFrame)}
	-- pooled coil segments
	self.coils = {}
	for i, name in ipairs({"Coil_0", "Coil_1"}) do
		local f = vr:WaitForChild("Coils"):WaitForChild(name)
		local list = {}
		for _, c in ipairs(f:GetChildren()) do
			if c:IsA("BasePart") then table.insert(list, c) end
		end
		table.sort(list, function(a, b) return (a:GetAttribute("i") :: number) < (b:GetAttribute("i") :: number) end)
		self.coils[i] = list
	end
	self.link = lobby:FindFirstChild("LinkScreen", true) :: BasePart?
	self.neto = neto
	self.p = -1
	return self
end

-- headset pivot CFrame for progress p, given the head CFrame of the pose at p
function VRDeploy:headsetCF(p: number, head: CFrame): CFrame
	local worn = head * NetoRig.HEADSET_ON_HEAD
	local pre = worn + Vector3.new(0, 0.95, 0) + head.LookVector * 0.35 -- hover above / in front of the face, worn orientation
	local unlatch = self.parked + Vector3.new(0, -0.22, 0)
	if p <= 0.12 then
		return self.parked:Lerp(unlatch, seg(p, 0, 0.12))
	elseif p <= 0.78 then
		return unlatch:Lerp(pre, seg(p, 0.12, 0.78))
	end
	return pre:Lerp(worn, seg(p, 0.78, 1))
end

local function placeCoil(list, a: Vector3, b: Vector3)
	local axis = b - a
	local len = axis.Magnitude
	if len < 1e-3 then return end
	local d = axis / len
	local ref = math.abs(d.Y) < 0.95 and Vector3.yAxis or Vector3.xAxis
	local u = d:Cross(ref).Unit
	local v = d:Cross(u)
	local n = #list
	local prev = a
	for i = 1, n do
		local s = i / n
		local ang = s * COIL_TURNS * 2 * math.pi
		-- taper the helix to zero at both ends so the cord meets the fairlead and socket cleanly
		local taper = math.min(1, s * 8, (1 - s) * 8)
		local pnt = a + axis * s + (u * math.cos(ang) + v * math.sin(ang)) * COIL_RADIUS * taper
		local part = list[i]
		local m = (prev + pnt) / 2
		local l = (pnt - prev).Magnitude
		part.Size = Vector3.new(math.max(l, 0.01) + WIRE * 0.6, WIRE, WIRE)
		part.CFrame = CFrame.lookAt(m, pnt) * CFrame.Angles(0, math.rad(90), 0)
		prev = pnt
	end
end
VRDeploy.placeCoil = placeCoil

function VRDeploy:SetProgress(p: number)
	p = math.clamp(p, 0, 1)
	if math.abs(p - self.p) < 1e-4 then return end
	self.p = p
	local poseT = seg(p, 0.35, 0.95)
	local parts = NetoRig.blend(poseT)
	if self.neto and not self.neto.hold then self.neto:Apply(parts) end -- hold = customization view owns the pose
	local hs = self:headsetCF(p, parts.Head)
	self.headset:PivotTo(hs)
	for i = 1, 2 do
		placeCoil(self.coils[i], self.fairleads[i].Position, (hs * self.sockOff[i]).Position)
	end
	local glow = seg(p, 0.86, 1)
	if self.visor then
		self.visor.Color = Color3.fromRGB(10, 40, 46):Lerp(Color3.fromRGB(90, 235, 255), glow)
	end
	-- v5e: the visor light washes the teal plate; Roblox needs the plate itself to glow (softer than the slit)
	for _, g in ipairs(self.glowParts) do
		local plate = g.Name == "VR_Visor_Plate"
		if glow > 0.01 then
			g.Material = Enum.Material.Neon
			g.Color = Color3.fromRGB(18, 60, 70):Lerp(plate and Color3.fromRGB(70, 150, 160) or Color3.fromRGB(190, 245, 255), glow)
		else
			g.Material = Enum.Material[g:GetAttribute("OffMaterial") or "SmoothPlastic"]
			g.Color = g:GetAttribute("OffColor") or g.Color
		end
	end
	if self.visorLight then
		self.visorLight.Enabled = glow > 0.02
		self.visorLight.Brightness = 1.4 * glow
	end
	if self.status then
		self.status.Color = Color3.fromRGB(255, 150, 40):Lerp(Color3.fromRGB(60, 240, 230), seg(p, 0.0, 0.1))
	end
	if self.link then
		local gui = self.link:FindFirstChildOfClass("SurfaceGui")
		if gui then
			gui.Enabled = p > 0.02
			local lbl = gui:FindFirstChild("Label") :: TextLabel?
			if lbl then
				lbl.TextTransparency = 1 - seg(p, 0.02, 0.15)
				lbl.Text = p < 0.86 and ("LINK  " .. string.rep("|", math.floor(p * 14))) or "LINK ESTABLISHED"
			end
		end
	end
	return hs
end

return VRDeploy
