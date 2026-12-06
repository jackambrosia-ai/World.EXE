--!nonstrict
-- First-person arms preview (CLIENT, TEST FIXTURE). Shows what the first-person rig of draft PR #30 would wear for the
-- current appearance: FirstPersonAdapter.toFirstPerson() -> resolve() -> a static pair of arms in a ViewportFrame.
-- The arms use PR #30's hand dimensions and colour rules (mirrored in FirstPersonAdapter.Mirror) in ONE fixed relaxed
-- pose. This is NOT the real FPRig: no weapon, no animation, no lens. The real rig lives in the combat prototype.
-- Parts are rebuilt only when the mapped ids change.
local Adapter = require(script.Parent:WaitForChild("FirstPersonAdapter"))

local F = {}
F.__index = F

local H = Adapter.Mirror.Hand
local BALL, CYL, BLOCK = Enum.PartType.Ball, Enum.PartType.Cylinder, Enum.PartType.Block

local function seg(a: Vector3, b: Vector3): CFrame
	local dv = b - a
	local m = dv.Magnitude
	if m < 1e-5 then return CFrame.new(a) end
	local x = dv / m
	local up = if math.abs(x.Y) < 0.99 then Vector3.yAxis else Vector3.zAxis
	local z = x:Cross(up).Unit
	return CFrame.fromMatrix((a + b) / 2, x, z:Cross(x), z)
end
local function rot(fingers: Vector3, dorsal: Vector3): CFrame
	local z = -fingers.Unit
	local y = (dorsal - z * dorsal:Dot(z)).Unit
	return CFrame.fromMatrix(Vector3.zero, y:Cross(z), y, z)
end

function F.new(parent: Instance)
	local self = setmetatable({}, F)
	local vp = Instance.new("ViewportFrame")
	vp.Name = "FPArms"
	vp.BackgroundColor3 = Color3.fromRGB(10, 22, 28)
	vp.BackgroundTransparency = 0.2
	vp.BorderSizePixel = 0
	vp.Size = UDim2.fromScale(1, 1)
	vp.Ambient = Color3.fromRGB(150, 160, 165)
	vp.LightColor = Color3.fromRGB(255, 250, 240)
	vp.LightDirection = Vector3.new(-0.4, -1, -0.5)
	local cam = Instance.new("Camera")
	cam.FieldOfView = 40
	cam.CFrame = CFrame.lookAt(Vector3.new(0, 0.1, 0), Vector3.new(0, -0.62, -1.5))
	cam.Parent = vp
	vp.CurrentCamera = cam
	local world = Instance.new("WorldModel")
	world.Parent = vp
	vp.Parent = parent
	self.vp, self.world, self.key, self.count, self.builds = vp, world, nil, 0, 0
	return self
end

function F:Set(fp)
	local key = table.concat({ fp.body, fp.gloves, fp.sleeve, fp.arm }, "|")
	if key == self.key then return false end
	self.key = key
	self.world:ClearAllChildren()
	self.builds += 1
	local st = Adapter.resolve(fp)
	local n = 0
	local function part(shape, size, color, cf, mat)
		local p = Instance.new("Part")
		p.Shape, p.Size, p.Color, p.CFrame = shape, size, color, cf
		p.Material = mat or Enum.Material.SmoothPlastic
		p.Anchored = true
		p.Parent = self.world
		n += 1
		return p
	end
	local function cyl(a, b, d, color, mat) part(CYL, Vector3.new((b - a).Magnitude, d, d), color, seg(a, b), mat) end
	local function ball(p, d, color) part(BALL, Vector3.one * d, color, CFrame.new(p)) end
	local sc = st.scale
	for _, side in ipairs({ 1, -1 }) do -- 1 = right, -1 = left (mirrored in X)
		local wrist = Vector3.new(0.52 * side, -0.5, -1.62)
		local hand = rot(Vector3.new(-0.22 * side, 0.3, -1), Vector3.new(0.25 * side, 1, 0.45)) + wrist
		local function hp(x, y, z) return hand * Vector3.new(x * side * sc, y * sc, z * sc) end
		-- palm, back plate, heel
		part(BLOCK, H.palm * sc, st.glove, hand * CFrame.new(0, 0, -H.palm.Z / 2 * sc))
		part(BLOCK, Vector3.new(H.palm.X * 0.6, 0.02, H.palm.Z * 0.3) * sc, st.accent, hand * CFrame.new(0, (H.palm.Y / 2 + 0.008) * sc, -H.palm.Z * 0.5 * sc))
		ball(hp(0, 0, -0.04), 0.125 * sc, st.glove)
		-- fingers (relaxed curl)
		local flex = { { 16, 26, 14 }, { 20, 30, 16 }, { 24, 32, 18 }, { 28, 34, 18 } }
		for i, f in ipairs(H.fingers) do
			local p, ang = Vector3.new(f.x, 0, f.z), 0
			for j = 1, 3 do
				ang += math.rad(flex[i][j])
				local q = p + Vector3.new(0, -math.sin(ang), -math.cos(ang)) * f.len[j]
				local d = f.d * sc * (1 - 0.06 * (j - 1))
				ball(hp(p.X, p.Y, p.Z), d * 1.04, if j >= 3 then st.tip else st.glove)
				cyl(hp(p.X, p.Y, p.Z), hp(q.X, q.Y, q.Z), d, if j >= 2 then st.tip else st.glove)
				p = q
			end
			ball(hp(p.X, p.Y, p.Z), f.d * sc * 0.86, st.tip)
		end
		-- thumb
		local t = H.thumb
		local p = t.base
		local dirs = { Vector3.new(-0.72, -0.12, -0.68), Vector3.new(-0.5, -0.2, -0.84), Vector3.new(-0.34, -0.26, -0.9) }
		for j = 1, 3 do
			local q = p + dirs[j].Unit * t.len[j]
			local d = t.d * sc * (1 - 0.07 * (j - 1))
			ball(hp(p.X, p.Y, p.Z), d * 1.04, st.glove)
			cyl(hp(p.X, p.Y, p.Z), hp(q.X, q.Y, q.Z), d, st.glove)
			p = q
		end
		ball(hp(p.X, p.Y, p.Z), t.d * sc * 0.84, st.glove)
		-- arm: elbow low and outside, upper arm leaves the frame
		local fore = (Vector3.new(0.42 * side, -0.62, 0.66)).Unit
		local elbow = wrist + fore * (H.forearm * sc)
		local shoulder = elbow + Vector3.new(0.1 * side, -0.35, 0.94).Unit * (H.upper * sc)
		cyl(shoulder, elbow, H.shoulder * sc * st.bulk, st.upper)
		ball(elbow, H.elbow * sc * 1.03 * st.bulk, st.elbow)
		for j = 1, 6 do
			local d = H.elbow + (H.wrist * 1.06 - H.elbow) * (j - 0.5) / 6
			local a, b = elbow:Lerp(wrist, (j - 1) / 6), elbow:Lerp(wrist, j / 6)
			cyl(a, b + (b - a) * 0.2, d * sc, st.fore[j])
		end
		ball(wrist, H.wrist * sc, st.wrist)
		local fu = (wrist - elbow).Unit
		cyl(wrist - fu * 0.16 * sc, wrist - fu * 0.1 * sc, H.wrist * sc * 1.14, st.cuff)
		if st.plate then
			local s = seg(elbow:Lerp(wrist, 0.15), elbow:Lerp(wrist, 0.75))
			part(BLOCK, Vector3.new(H.forearm * sc * 0.5, 0.04, H.elbow * sc * 0.62), st.plate, s * CFrame.new(0, (H.elbow + H.wrist) / 4 * sc * 0.92, 0), st.plateMat or Enum.Material.Metal)
		end
	end
	self.count = n
	return true
end

function F:Destroy()
	self.vp:Destroy()
end

return F
