--!nonstrict
-- Customization presentation (CLIENT): the SAME lobby display character swivels her chair, stands up and steps onto the
-- open floor; the lobby camera is taken over through LobbyCamera.SetOverride and glides from the marker view to the
-- inspection view. No second character, no ViewportFrame copy of the body.
--   stand = 0 (seated, marker camera) .. 1 (standing, inspection camera); Enter / Exit animate it, ForceExit snaps it
--   drag = turn the character (turntable), wheel / pinch = zoom, focus presets, reset.
-- Framing is solved every frame from the free screen rectangle the UI reports (SetRect): the framed body span is
-- mapped onto that rectangle, so the character stays inside it on every layout and at every zoom.
-- Input connections exist only while the view is open (V.connections counts them for leak checks).
local UIS = game:GetService("UserInputService")
local NetoRig = require(script.Parent.Parent:WaitForChild("NetoRig"))
local LobbyCamera = require(script.Parent.Parent:WaitForChild("LobbyCamera"))

local V = {}
V.__index = V

V.Config = {
	Stand = Vector3.new(8.5, 3.49, -2.6), -- HumanoidRootPart position: open floor between the bed and the desk chair
	FaceYaw = 96, -- degrees: 90 looks down -X (toward the camera side of the room)
	CamDir = Vector3.new(-1, 0, 0.2), -- from the character toward the camera (horizontal)
	WallX = 0.95, -- the room wall behind the camera: hidden locally while the camera stands outside it
	ComfortFov = 64, MaxDist = 24, -- beyond this lens the camera steps back instead of widening further
	-- framed spans (world Y, floor = 0), camera distance and the half width that must stay in view
	Views = {
		FULL = { lo = -0.1, hi = 6.3, dist = 7.0, half = 1.75 },
		UPPER = { lo = 2.85, hi = 6.15, dist = 4.8, half = 1.6 },
		FACE = { lo = 4.3, hi = 6.0, dist = 3.0, half = 0.8 },
		HANDS = { lo = 2.3, hi = 4.5, dist = 4.3, half = 1.7 }, -- "ARMS / WRISTS": forearm pieces + sleeve ends (no hand mesh)
	},
	Margin = 0.06, -- of the free rectangle, kept clear on every side
	MinFov = 18, MaxFov = 104,
	FaceYawLimit = 55, -- the face is flat sprite planes: keep the close-up within +-55 degrees of her front (Session 3)
	UpperZoom = 0.5,
	Smooth = 9, -- 1/s
	StandSeconds = 1.5, SitSeconds = 1.3,
	ChairPivot = Vector3.new(11.865, 0, -2.55), -- the chair column
	ChairTurn = 90, -- degrees the seat swivels so she can step off toward the open floor
	Pose = { -- standing display pose (degrees; same convention as NetoRig.POSES)
		-- Session 3's fit-checked STAND pose (Characters/LobbyCosmetics_v1/PRESENTATION.md): shoulder roll 22 keeps the bell
		-- sleeves > 0.06 studs off the hips; root = floor + 3.49
		Root = { 0, 0, 0 }, Waist = { -2, 0, 0 }, Neck = { 2, 0, 0 },
		LeftHip = { 0, 0, 0 }, LeftKnee = { 0, 0, 0 }, LeftAnkle = { 0, 0, 0 },
		RightHip = { 0, 0, 0 }, RightKnee = { 0, 0, 0 }, RightAnkle = { 0, 0, 0 },
		LeftShoulder = { 6, 0, -22 }, LeftElbow = { 20, 0, 0 }, LeftWrist = { 0, 0, 0 },
		RightShoulder = { 6, 0, 22 }, RightElbow = { 20, 0, 0 }, RightWrist = { 0, 0, 0 },
	},
	Sit = { -- upright in the chair, feet off the desk (transition key)
		Root = { 2, 0, 0 }, Waist = { -4, 0, 0 }, Neck = { 2, 0, 0 },
		LeftHip = { 84, 0, 5 }, LeftKnee = { -84, 0, 0 }, LeftAnkle = { 0, 0, 0 },
		RightHip = { 84, 0, -5 }, RightKnee = { -84, 0, 0 }, RightAnkle = { 0, 0, 0 },
		LeftShoulder = { 14, 0, -18 }, LeftElbow = { 42, 0, 0 }, LeftWrist = { 0, 0, 0 },
		RightShoulder = { 14, 0, 18 }, RightElbow = { 42, 0, 0 }, RightWrist = { 0, 0, 0 },
	},
	Rise = { -- leaving the seat: leaning forward, one foot ahead (transition key)
		Root = { -12, 0, 0 }, Waist = { -8, 0, 0 }, Neck = { 10, 0, 0 },
		LeftHip = { 46, 0, 2 }, LeftKnee = { -52, 0, 0 }, LeftAnkle = { 6, 0, 0 },
		RightHip = { 22, 0, -2 }, RightKnee = { -34, 0, 0 }, RightAnkle = { 10, 0, 0 },
		LeftShoulder = { -8, 0, -20 }, LeftElbow = { 28, 0, 0 }, LeftWrist = { 0, 0, 0 },
		RightShoulder = { 16, 0, 20 }, RightElbow = { 30, 0, 0 }, RightWrist = { 0, 0, 0 },
	},
}
-- transition keys: s (0 seated .. 1 standing), pose, root position, root yaw (degrees)
local function keys()
	local c = V.Config
	local seat = NetoRig.ROOT.Position
	return {
		{ s = 0.00, pose = NetoRig.POSES.IDLE, pos = seat, yaw = 0 },
		{ s = 0.20, pose = c.Sit, pos = seat + Vector3.new(0, 0.04, 0), yaw = 0 },
		{ s = 0.52, pose = c.Sit, pos = seat + Vector3.new(0, 0.04, 0), yaw = c.ChairTurn },
		{ s = 0.76, pose = c.Rise, pos = Vector3.new(10.35, 3.02, -2.57), yaw = c.ChairTurn + 3 },
		{ s = 1.00, pose = c.Pose, pos = c.Stand, yaw = c.FaceYaw },
	}
end
V.keys = keys

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

function V.new(lobby: Instance)
	local self = setmetatable({}, V)
	self.lobby = lobby
	self.neto = nil
	self.open = false -- the player wants the view (stand goal = 1)
	self.active = false -- the view owns the pose and the camera (stand > 0)
	self.stand = 0
	self.yaw, self.yawGoal = 0, 0
	self.zoom, self.zoomGoal = 0, 0
	self.focus = "FULL"
	self.hands, self.handsGoal = 0, 0 -- blend toward the arms framing
	self.rect = nil -- free screen rectangle {x0, y0, x1, y1, W, H} in pixels (set by the UI layout)
	self.connections = {}
	self.last = os.clock()
	self.clock = 0
	self.onFocus = nil
	self.onSeated = nil -- called once when she is back in the chair (the caller re-applies the deploy pose)
	self.onSeat = nil -- (seat 0..1) for pose-dependent cosmetic offsets
	self.keyList = keys()
	-- chair parts that swivel (seat, back, arms; the base stays)
	self.chair, self.chairCF = {}, {}
	local env = lobby:FindFirstChild("Env")
	local furn = env and env:FindFirstChild("Furniture")
	if furn then
		for _, p in ipairs(furn:GetChildren()) do
			if p:IsA("BasePart") and (string.find(p.Name, "^Chair_Seat") or string.find(p.Name, "^Chair_Back") or string.find(p.Name, "^Chair_Arm")) then
				table.insert(self.chair, p)
				table.insert(self.chairCF, p.CFrame)
			end
		end
	end
	self.chairYaw = 0
	self.wall = env and env:FindFirstChild("Wall_Left", true)
	self.wallHidden = false
	-- soft key light so the character reads against the dark room (enabled only while active)
	local holder = Instance.new("Part")
	holder.Name = "CustomizeKeyLight"
	holder.Anchored, holder.CanCollide, holder.CanQuery, holder.CanTouch = true, false, false, false
	holder.Transparency = 1
	holder.Size = Vector3.new(0.2, 0.2, 0.2)
	holder.CFrame = CFrame.new(V.Config.Stand + Vector3.new(-4.4, 2.2, 1.8))
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(214, 236, 240)
	light.Brightness = 0
	light.Range = 11
	light.Shadows = false
	light.Enabled = false
	light.Parent = holder
	holder.Parent = lobby
	self.light = light
	return self
end

function V:SetNeto(neto) self.neto = neto end

local function lerpPose(a, b, t)
	local out = {}
	for k, va in pairs(a) do
		local vb = b[k] or va
		out[k] = { va[1] + (vb[1] - va[1]) * t, va[2] + (vb[2] - va[2]) * t, va[3] + (vb[3] - va[3]) * t }
	end
	return out
end

-- rig frames at stand s (0..1), plus the chair swivel angle
function V:frames(s: number, turn: number, clock: number)
	local ks = self.keyList
	local a, b = ks[1], ks[2]
	for i = 1, #ks - 1 do
		if s >= ks[i].s then a, b = ks[i], ks[i + 1] end
	end
	local u = smooth((s - a.s) / math.max(b.s - a.s, 1e-4))
	local pose = lerpPose(a.pose, b.pose, u)
	local pos = a.pos:Lerp(b.pos, u)
	local yaw = a.yaw + (b.yaw - a.yaw) * u
	local w = smooth((s - 0.85) / 0.15) -- turntable and idle only once she stands
	if w > 0 then
		-- subtle idle: breathing through the waist / shoulders, a slow look
		local br = math.sin(clock * 1.5)
		pose.Waist = { pose.Waist[1] + 0.7 * br * w, pose.Waist[2], pose.Waist[3] }
		pose.Neck = { pose.Neck[1] - 0.5 * math.sin(clock * 1.5 - 0.7) * w, pose.Neck[2] + 1.6 * math.sin(clock * 0.45) * w, pose.Neck[3] }
		pose.LeftShoulder = { pose.LeftShoulder[1] + 0.6 * br * w, pose.LeftShoulder[2], pose.LeftShoulder[3] - 0.5 * br * w }
		pose.RightShoulder = { pose.RightShoulder[1] + 0.6 * br * w, pose.RightShoulder[2], pose.RightShoulder[3] + 0.5 * br * w }
	end
	local root = CFrame.new(pos) * CFrame.Angles(0, math.rad(yaw + turn * w), 0)
	return NetoRig.solve(root, pose), math.min(yaw, V.Config.ChairTurn)
end

function V:setChair(deg: number)
	if math.abs(deg - self.chairYaw) < 0.01 or #self.chair == 0 then return end
	self.chairYaw = deg
	local p = V.Config.ChairPivot
	local rot = CFrame.new(p) * CFrame.Angles(0, math.rad(deg), 0) * CFrame.new(-p)
	local cfs = table.create(#self.chair)
	for i, cf in ipairs(self.chairCF) do cfs[i] = rot * cf end
	workspace:BulkMoveTo(self.chair, cfs, Enum.BulkMoveMode.FireCFrameChanged)
end

local function mix(a, b, t) return a + (b - a) * t end

-- inspection camera for the current zoom / focus, framed into the free rectangle
function V:inspect(): (CFrame, number)
	local c = V.Config
	local vw = c.Views
	local z, h = self.zoom, self.hands
	local A, B, t = vw.FULL, vw.UPPER, z / c.UpperZoom
	if z > c.UpperZoom then A, B, t = vw.UPPER, vw.FACE, (z - c.UpperZoom) / (1 - c.UpperZoom) end
	local lo, hi = mix(mix(A.lo, B.lo, t), vw.HANDS.lo, h), mix(mix(A.hi, B.hi, t), vw.HANDS.hi, h)
	local dist, half = mix(mix(A.dist, B.dist, t), vw.HANDS.dist, h), mix(mix(A.half, B.half, t), vw.HANDS.half, h)
	local axis = Vector3.new(c.Stand.X, (lo + hi) / 2, c.Stand.Z)
	-- free rectangle in normalised device coordinates (+1 top / right)
	local cam = workspace.CurrentCamera
	local vs = cam and cam.ViewportSize or Vector2.new(16, 9)
	local r = self.rect
	local W, H = vs.X, math.max(vs.Y, 1)
	local x0, y0, x1, y1 = 0, 0, W, H
	if r and r[5] > 1 and r[6] > 1 then x0, y0, x1, y1 = r[1] / r[5] * W, r[2] / r[6] * H, r[3] / r[5] * W, r[4] / r[6] * H end
	local mx, my = (x1 - x0) * c.Margin, (y1 - y0) * c.Margin
	local nTop, nBot = 1 - 2 * (y0 + my) / H, 1 - 2 * (y1 - my) / H
	local nCx = ((x0 + x1) / 2) / W * 2 - 1
	local aspect = W / H
	local wfrac = math.max((x1 - x0 - 2 * mx) / W, 0.05)
	local minT, maxT = math.tan(math.rad(c.MinFov / 2)), math.tan(math.rad(c.MaxFov / 2))
	-- camera pitch th and half-FOV tangent T at distance d with  tan(aT - th) = nTop * T  and  tan(aB - th) = nBot * T
	local function solve(d: number)
		local aT, aB = math.atan2(hi - axis.Y, d), math.atan2(lo - axis.Y, d)
		local function g(th) return math.tan(aT - th) * nBot - math.tan(aB - th) * nTop end
		local from, to = aT - math.rad(85), aB + math.rad(85)
		local th, prev, gp = nil, from, g(from)
		for i = 1, 48 do
			local x = from + (to - from) * i / 48
			local gx = g(x)
			if (gp < 0) ~= (gx < 0) then
				local a, b, ga = prev, x, gp
				for _ = 1, 20 do
					local m = (a + b) / 2
					local gm = g(m)
					if (gm < 0) == (ga < 0) then a, ga = m, gm else b = m end
				end
				th = (a + b) / 2
				break
			end
			prev, gp = x, gx
		end
		local T = if th then (math.tan(aT - th) - math.tan(aB - th)) / math.max(nTop - nBot, 0.05) else maxT * 2
		local Th = half / (d * aspect * wfrac) -- wide enough for the sleeves / shoulders as well
		if not th or Th > T or T < minT or T > maxT then
			T = math.clamp(math.max(T, Th), minT, maxT)
			th = (aT + aB) / 2 - math.atan((nTop + nBot) / 2 * T) -- centre of the span on the centre of the rectangle
		end
		return th, T
	end
	-- a small free rectangle (phone portrait) would need an extreme lens from inside the room: step the camera back
	-- instead (through the wall behind it, which camera() hides locally while the camera is outside)
	local comfort = math.tan(math.rad(c.ComfortFov / 2))
	local th, T = solve(dist)
	local tries = 0
	while T > comfort and dist < c.MaxDist and tries < 24 do
		dist *= 1.08
		tries += 1
		th, T = solve(dist)
	end
	local pos = axis + c.CamDir.Unit * dist
	local yawOff = math.atan(nCx * T * aspect)
	local cf = CFrame.lookAt(pos, Vector3.new(axis.X, pos.Y, axis.Z)) * CFrame.Angles(0, yawOff, 0) * CFrame.Angles(th, 0, 0)
	return cf, math.deg(2 * math.atan(T))
end

-- per frame (called by LobbyCamera inside its single render step): advances the transition, poses the character,
-- returns the camera
function V:camera()
	local c = V.Config
	local now = os.clock()
	local dt = math.min(now - self.last, 0.1)
	self.last = now
	self.clock += dt
	local k = 1 - math.exp(-c.Smooth * dt)
	if self.open then
		self.stand = math.min(1, self.stand + dt / c.StandSeconds)
	else
		self.stand = math.max(0, self.stand - dt / c.SitSeconds)
	end
	if self.zoomGoal > 0.85 and self.handsGoal == 0 then
		local turns = math.floor((self.yawGoal + 180) / 360)
		self.yawGoal = turns * 360 + math.clamp(self.yawGoal - turns * 360, -c.FaceYawLimit, c.FaceYawLimit)
	end
	self.yaw += (self.yawGoal - self.yaw) * k
	self.zoom += (self.zoomGoal - self.zoom) * k
	self.hands += (self.handsGoal - self.hands) * k
	if self.testStand then self.stand = self.testStand end -- test hook: hold the transition at a fixed point
	local s = self.stand
	local m = LobbyCamera.marker()
	if s <= 0 and not self.open then
		self:finish()
		return (m and m.CFrame or CFrame.identity), LobbyCamera.fov()
	end
	local frames, chair = self:frames(s, self.yaw, self.clock)
	self:setChair(chair)
	if self.onSeat then self.onSeat(1 - smooth((s - 0.52) / 0.4)) end
	if self.neto then self.neto:Apply(frames) end
	self.light.Brightness = 0.5 * smooth((s - 0.4) / 0.6)
	local cf, fov = self:inspect()
	if m and s < 1 then
		local e = smooth((s - 0.08) / 0.84)
		cf = m.CFrame:Lerp(cf, e)
		fov = mix(LobbyCamera.fov(), fov, e)
	end
	self:hideWall(cf.Position.X < c.WallX)
	return cf, fov
end

function V:hideWall(on: boolean)
	if on == self.wallHidden then return end
	self.wallHidden = on
	if self.wall and self.wall:IsA("BasePart") then self.wall.LocalTransparencyModifier = if on then 1 else 0 end
end

function V:SetRect(x0: number, y0: number, x1: number, y1: number, W: number, H: number)
	self.rect = { x0, y0, x1, y1, W, H }
end

function V:Rotate(deg: number) if self.open then self.yawGoal += deg end end
function V:Zoom(delta: number)
	if not self.open then return end
	self.zoomGoal = math.clamp(self.zoomGoal + delta, 0, 1)
	self.handsGoal = 0
	self:setFocusName(if self.zoomGoal < 0.3 then "FULL" elseif self.zoomGoal < 0.85 then "UPPER" else "FACE")
end
function V:setFocusName(name: string)
	if self.focus ~= name then
		self.focus = name
		if self.onFocus then self.onFocus(name) end
	end
end
function V:SetFocus(name: string)
	if name == "HANDS" then
		self.handsGoal = 1
	else
		self.handsGoal = 0
		self.zoomGoal = if name == "FACE" then 1 elseif name == "UPPER" then V.Config.UpperZoom else 0
	end
	self:setFocusName(name)
end
function V:Reset()
	-- shortest way back to the front
	self.yaw = (self.yaw + 180) % 360 - 180
	self.yawGoal = 0
	self:SetFocus("FULL")
end

-- start standing up (or turn back toward standing if she was on her way to the chair)
function V:Enter()
	if self.open or not self.neto then return false end
	self.open = true
	if not self.active then
		self.active = true
		self.stand = 0
		self.yaw, self.yawGoal, self.zoom, self.zoomGoal, self.hands, self.handsGoal = 0, 0, 0, 0, 0, 0
		self.last = os.clock()
		self.neto.hold = true -- VRDeploy leaves the pose alone while the view owns it
		self.light.Enabled = true
		LobbyCamera.SetOverride(function() return self:camera() end)
	end
	self.focus = "FULL"
	-- pinch zoom (touch); the drag / wheel come from the stage button in the UI
	table.insert(self.connections, UIS.TouchPinch:Connect(function(_, scale, _, state, processed)
		if state == Enum.UserInputState.Change then
			self:Zoom((scale - (self.pinch or 1)) * 0.9)
		end
		self.pinch = if state == Enum.UserInputState.End then nil else scale
	end))
	if self.onFocus then self.onFocus(self.focus) end
	return true
end

local function release(self)
	for _, c in ipairs(self.connections) do c:Disconnect() end
	table.clear(self.connections)
	self.pinch = nil
end

-- everything back to the lobby state: marker camera, chair, light, pose ownership (the caller re-applies the pose)
function V:finish()
	if not self.active then return end
	self.active = false
	self.stand = 0
	LobbyCamera.SetOverride(nil)
	self.light.Enabled = false
	self:setChair(0)
	self:hideWall(false)
	if self.onSeat then self.onSeat(1) end
	if self.neto then self.neto.hold = false end
	if self.onSeated then self.onSeated() end
end

-- start sitting down: inputs are released now, the camera and the pose return over SitSeconds
function V:Exit()
	if not self.open then return false end
	self.open = false
	release(self)
	-- unwind the turntable the short way and return to the full view while she walks back
	self.yaw = (self.yaw + 180) % 360 - 180
	self.yawGoal, self.zoomGoal, self.handsGoal = 0, 0, 0
	return true
end

-- same frame (match entry, tests): seated pose, marker camera, nothing left running
function V:ForceExit()
	local was = self.open or self.active
	self.open = false
	release(self)
	self:finish()
	return was
end

return V
