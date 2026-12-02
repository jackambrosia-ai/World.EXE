--!strict
-- GrappleHook (Grappling Hook v2, client visuals): WORLD.EXE's own three-pronged hook head + cable, drawn on every
-- client for every player (local, never replicated, no assets). Native parts only, PSX-friendly low-poly.
--
--   head    central shaft (cable eye at the back), collar, three arms at 120 degrees around the shaft, each ending in
--           a tip that hooks back inward. `open` (0..1) swings the arms from folded (flight) to splayed (gripping).
--   cable   a Beam from the launcher (right hand) to the cable eye; slight slack while extending / retracting,
--           taut while attached.
-- Pose: Draw(h, tipPos, forward, open) - tipPos is the contact / leading point, forward the direction the head points
-- (travel direction in flight; INTO the surface, i.e. -normal, when attached).

local GrappleHook = {}

export type Hook = {
	model: Model,
	shaft: BasePart,
	collar: BasePart,
	arms: { BasePart },
	tips: { BasePart },
	a0: Attachment?,
	a1: Attachment,
	beam: Beam,
	visible: boolean,
}

local METAL = Color3.fromRGB(105, 112, 126) -- lighter than the first pass (read against dark walls)
local TIP = Color3.fromRGB(205, 215, 225)
local CABLE = Color3.fromRGB(150, 230, 255)
-- head scale (measured: at 1.0 the ~1.3-stud head read as a small dark mark in third person; 1.7 -> ~2.2 studs)
local S = 1.7

local function folder(): Folder
	local f = workspace:FindFirstChild("MF_Hooks")
	if f and f:IsA("Folder") then
		return f
	end
	local nf = Instance.new("Folder")
	nf.Name = "MF_Hooks"
	nf.Parent = workspace
	return nf
end

function GrappleHook.Folder(): Folder
	return folder()
end

local function piece(m: Model, name: string, size: Vector3, color: Color3): BasePart
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.Metal
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = m
	return p
end

function GrappleHook.New(ownerName: string): Hook
	local m = Instance.new("Model")
	m.Name = "MF_Hook_" .. ownerName
	local shaft = piece(m, "Shaft", Vector3.new(0.22, 0.22, 1.1) * S, METAL)
	local collar = piece(m, "Collar", Vector3.new(0.42, 0.42, 0.22) * S, METAL)
	local arms, tips = {}, {}
	for k = 1, 3 do
		table.insert(arms, piece(m, "Arm" .. k, Vector3.new(0.13, 0.13, 0.72) * S, METAL))
		table.insert(tips, piece(m, "Tip" .. k, Vector3.new(0.11, 0.11, 0.38) * S, TIP))
	end
	local a1 = Instance.new("Attachment")
	a1.Name = "MF_HookEye"
	a1.Parent = workspace.Terrain
	local beam = Instance.new("Beam")
	beam.Name = "MF_HookCable"
	beam.Width0, beam.Width1 = 0.16, 0.12
	beam.FaceCamera = true
	beam.LightEmission = 0.4
	beam.Segments = 8
	beam.Color = ColorSequence.new(CABLE)
	beam.Transparency = NumberSequence.new(0.05)
	beam.Attachment1 = a1
	beam.Enabled = false
	beam.Parent = m
	m.Parent = folder()
	local h: Hook = { model = m, shaft = shaft, collar = collar, arms = arms, tips = tips, a0 = nil, a1 = a1, beam = beam, visible = true }
	GrappleHook.Hide(h)
	return h
end

-- launcher: an attachment on the right hand (or the root)
function GrappleHook.Launcher(c: Model): Attachment?
	local hand = c:FindFirstChild("RightHand") or c:FindFirstChild("Right Arm") or c:FindFirstChild("HumanoidRootPart")
	if not hand or not hand:IsA("BasePart") then
		return nil
	end
	local a = hand:FindFirstChild("MF_Launcher") :: Attachment?
	if not a then
		local na = Instance.new("Attachment")
		na.Name = "MF_Launcher"
		na.Position = if hand.Name == "HumanoidRootPart" then Vector3.new(0.9, 0.4, -0.6) else Vector3.new(0, -0.5, 0)
		na.Parent = hand
		a = na
	end
	return a
end

function GrappleHook.Hide(h: Hook)
	if not h.visible then
		return
	end
	h.visible = false
	for _, p in h.model:GetChildren() do
		if p:IsA("BasePart") then
			p.Transparency = 1
		end
	end
	h.beam.Enabled = false
end

local function show(h: Hook)
	if h.visible then
		return
	end
	h.visible = true
	for _, p in h.model:GetChildren() do
		if p:IsA("BasePart") then
			p.Transparency = 0
		end
	end
	h.beam.Enabled = true
end

-- draw the head: tip point, forward direction, open amount 0 (folded) .. 1 (splayed / gripping); slack 0..1 for the cable
function GrappleHook.Draw(h: Hook, launcher: Attachment?, tipPos: Vector3, forward: Vector3, open: number, slack: number)
	show(h)
	local fwd = if forward.Magnitude > 1e-3 then forward.Unit else Vector3.new(0, 0, -1)
	local up = if math.abs(fwd.Y) > 0.95 then Vector3.xAxis else Vector3.yAxis
	local base = CFrame.lookAt(tipPos, tipPos + fwd, up)
	local right, upv = base.RightVector, base.UpVector
	-- shaft behind the claw root
	local root = tipPos - fwd * 0.35 * S
	h.collar.CFrame = CFrame.lookAt(root, root + fwd, up)
	local shaftC = root - fwd * 0.55 * S
	h.shaft.CFrame = CFrame.lookAt(shaftC, shaftC + fwd, up)
	local spread = math.rad(18 + 52 * math.clamp(open, 0, 1)) -- arm angle off the shaft axis
	local curl = math.rad(55 + 25 * math.clamp(open, 0, 1)) -- tips hook back inward
	for k = 1, 3 do
		local a = math.rad((k - 1) * 120)
		local e = right * math.cos(a) + upv * math.sin(a)
		local d = (fwd * math.cos(spread) + e * math.sin(spread)).Unit
		local armC = root + d * 0.36 * S
		h.arms[k].CFrame = CFrame.lookAt(armC, armC + d, up)
		local tipRoot = root + d * 0.72 * S
		local t = (fwd * math.cos(curl) - e * math.sin(curl)).Unit
		local tipC = tipRoot + t * 0.17 * S
		h.tips[k].CFrame = CFrame.lookAt(tipC, tipC + t, up)
	end
	-- cable: from the launcher to the eye at the back of the shaft
	h.a1.WorldPosition = shaftC - fwd * 0.55 * S
	if launcher and h.a0 ~= launcher then
		h.a0 = launcher
		h.beam.Attachment0 = launcher
	end
	local c = math.clamp(slack, 0, 1) * 1.6
	h.beam.CurveSize0 = c
	h.beam.CurveSize1 = -c
end

function GrappleHook.Destroy(h: Hook)
	h.model:Destroy()
	h.a1:Destroy()
end

return GrappleHook
