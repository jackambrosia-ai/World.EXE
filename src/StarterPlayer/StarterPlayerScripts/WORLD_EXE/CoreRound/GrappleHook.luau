--!strict
-- GrappleHook (Grappling Hook v2, client visuals): WORLD.EXE's own three-pronged hook head + a "living" rope, drawn on
-- every client for every player (local, never replicated, no assets). Native parts / beams / particles only.
--
--   head    central shaft (rope eye at the back), collar, three arms at 120 degrees around the shaft, each ending in
--           a tip that hooks back inward. `open` (0..1) swings the arms from folded (flight) to splayed (gripping).
--   rope    (owner reference footage 2026-12-02) a thick yellow / black striped rope made of short beam segments: it
--           curls and waves while slack (flight, retraction) and is perfectly straight when taut (attached)
--   sparks  a burst on impact and a light trickle from the anchor while attached
-- Pose: Draw(h, launcher, tipPos, forward, open, slack) - tipPos is the contact / leading point, forward the direction the
-- head points (travel direction in flight; INTO the surface, i.e. -normal, when attached).

local GrappleHook = {}

local SEGMENTS = 8

export type Hook = {
	model: Model,
	shaft: BasePart,
	collar: BasePart,
	arms: { BasePart },
	tips: { BasePart },
	a0: Attachment?,
	points: { Attachment }, -- intermediate rope points + the eye (last)
	beams: { Beam },
	sparks: ParticleEmitter,
	visible: boolean,
	phase: number,
}

local METAL = Color3.fromRGB(105, 112, 126) -- lighter than the first pass (read against dark walls)
local TIP = Color3.fromRGB(205, 215, 225)
local ROPE_A = Color3.fromRGB(245, 200, 40) -- yellow
local ROPE_B = Color3.fromRGB(30, 30, 34) -- black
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
	-- rope: SEGMENTS beams through SEGMENTS - 1 intermediate points + the eye
	local points, beams = {}, {}
	for i = 1, SEGMENTS do
		local a = Instance.new("Attachment")
		a.Name = "MF_RopePt" .. i
		a.Parent = workspace.Terrain
		table.insert(points, a)
		local b = Instance.new("Beam")
		b.Name = "MF_Rope" .. i
		b.Width0, b.Width1 = 0.22, 0.22
		b.FaceCamera = true
		b.LightEmission = 0.15
		b.Segments = 4
		b.Color = ColorSequence.new(if i % 2 == 1 then ROPE_A else ROPE_B)
		b.Transparency = NumberSequence.new(0)
		b.Enabled = false
		b.Parent = m
		table.insert(beams, b)
	end
	for i = 2, SEGMENTS do
		beams[i].Attachment0 = points[i - 1]
		beams[i].Attachment1 = points[i]
	end
	-- sparks (emitted backwards, out of the surface the head points into)
	local holder = Instance.new("Attachment")
	holder.Name = "MF_SparkPt"
	holder.Parent = shaft
	local sp = Instance.new("ParticleEmitter")
	sp.Name = "MF_Sparks"
	sp.Color = ColorSequence.new(Color3.fromRGB(255, 220, 120), Color3.fromRGB(255, 120, 30))
	sp.LightEmission = 1
	sp.LightInfluence = 0
	sp.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.18), NumberSequenceKeypoint.new(1, 0) })
	sp.Lifetime = NumberRange.new(0.25, 0.55)
	sp.Speed = NumberRange.new(8, 18)
	sp.SpreadAngle = Vector2.new(70, 70)
	sp.Acceleration = Vector3.new(0, -70, 0)
	sp.EmissionDirection = Enum.NormalId.Back
	sp.Rate = 0
	sp.Parent = holder
	m.Parent = folder()
	local h: Hook = { model = m, shaft = shaft, collar = collar, arms = arms, tips = tips, a0 = nil, points = points, beams = beams, sparks = sp, visible = true, phase = math.random() * 10 }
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
	h.sparks.Rate = 0
	if not h.visible then
		return
	end
	h.visible = false
	for _, p in h.model:GetChildren() do
		if p:IsA("BasePart") then
			p.Transparency = 1
		end
	end
	for _, b in h.beams do
		b.Enabled = false
	end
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
	for _, b in h.beams do
		b.Enabled = true
	end
end

-- impact feedback: a spark burst at the head
function GrappleHook.Burst(h: Hook)
	h.sparks:Emit(28)
end

-- draw the head: tip point, forward direction, open amount 0 (folded) .. 1 (splayed / gripping); slack 0 (taut) .. 1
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
	-- sparks trickle only while gripping
	h.sparks.Rate = if open > 0.9 then 14 else 0
	-- rope: launcher -> eye, straight when taut, curling / waving when slack
	local eye = shaftC - fwd * 0.55 * S
	if launcher and h.a0 ~= launcher then
		h.a0 = launcher
		h.beams[1].Attachment0 = launcher
		h.beams[1].Attachment1 = h.points[1]
	end
	local from = if launcher then launcher.WorldPosition else eye
	local dir = eye - from
	local len = dir.Magnitude
	local axis = if len > 1e-3 then dir / len else fwd
	local sideUp = if math.abs(axis.Y) > 0.95 then Vector3.xAxis else Vector3.yAxis
	local side = axis:Cross(sideUp).Unit
	local side2 = side:Cross(axis).Unit
	h.phase += 0.016 * 14
	local amp = math.clamp(slack, 0, 1) * math.min(1.6, 0.06 * len + 0.3)
	for i = 1, SEGMENTS do
		local k = i / SEGMENTS
		local p = from + dir * k
		if i < SEGMENTS and amp > 1e-3 then
			local env = math.sin(math.pi * k) -- zero at both ends
			p += (side * math.sin(h.phase + i * 1.3) + side2 * math.cos(h.phase * 0.8 + i * 1.1)) * amp * env
		end
		h.points[i].WorldPosition = if i == SEGMENTS then eye else p
	end
end

function GrappleHook.Destroy(h: Hook)
	h.model:Destroy()
	for _, a in h.points do
		a:Destroy()
	end
end

return GrappleHook
