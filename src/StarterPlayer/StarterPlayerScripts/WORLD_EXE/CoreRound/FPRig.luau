--!nonstrict
-- FPRig (First-Person Animation Foundation v1, client, FIRST PERSON ONLY, presentation only): the local arms and
-- hands. Original rig built from native Parts (cylinders, balls, blocks): NO uploaded mesh, image or animation asset.
--   per hand: palm, back plate, heel, four fingers and a thumb of three bones each (ball joints + cylinders)
--   per arm:  upper arm, elbow, six tapered forearm sections, wrist, cuff (+ an optional forearm accessory)
-- APPEARANCE is a body plus three independent cosmetic slots (gloves, sleeve, arm accessory; FPAnimConfig.Bodies /
-- Cosmetics). The skeleton, sockets and poses are the same for every combination.
-- Every part is created ONCE per (body, cosmetics, lens) and then only moved (one BulkMoveTo per frame). Parts do not
-- collide, are not queried, cast no shadow and exist only on this client under the camera.
-- The hand is solved in the WEAPON FRAME at true scale and then passed through the same lens as the weapon (width
-- and height times L about the grip), bone by bone, so fingers stay on the widened weapon exactly.
local Cfg = require(script.Parent:WaitForChild("FPAnimConfig"))

local Rig = {}
local H = Cfg.Hand

local folder: Folder? = nil
local parts, cfs = {}, {}
local n = 0
local builtStyle, builtLens = nil, 0
local style = nil -- resolved appearance (see resolve)
local thick = 1 -- thickness factor (style scale x lens average)
local hands = {} -- "R" / "L" -> part indices
local props = {} -- id -> { model, shown }
local shown = false

local function newPart(shape, size: Vector3, color: Color3, mat: Enum.Material?): number
	local p = Instance.new("Part")
	p.Shape = shape
	p.Size = size
	p.Color = color
	p.Material = mat or Enum.Material.SmoothPlastic
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
	p.CastShadow = false
	p.Massless = true
	p.Parent = folder
	n += 1
	parts[n] = p
	cfs[n] = CFrame.identity
	return n
end
local BALL, CYL, BLOCK = Enum.PartType.Ball, Enum.PartType.Cylinder, Enum.PartType.Block
local function ball(d: number, color: Color3, mat: Enum.Material?): number
	return newPart(BALL, Vector3.one * d, color, mat)
end
local function cyl(len: number, d: number, color: Color3, mat: Enum.Material?): number
	return newPart(CYL, Vector3.new(len, d, d), color, mat)
end

-- a cylinder (axis X) from a to b
local function seg(a: Vector3, b: Vector3): CFrame
	local dv = b - a
	local m = dv.Magnitude
	if m < 1e-5 then
		return CFrame.new(a)
	end
	local x = dv / m
	local up = if math.abs(x.Y) < 0.99 then Vector3.yAxis else Vector3.zAxis
	local z = x:Cross(up).Unit
	return CFrame.fromMatrix((a + b) / 2, x, z:Cross(x), z)
end

-- body + slots -> the colours each rig part gets. Unknown ids fall back to the class default, then to nothing.
local function resolve(bodyName: string, loadout)
	local body = Cfg.Bodies[bodyName] or Cfg.Bodies.Medium
	local def = Cfg.DefaultLoadout[bodyName] or Cfg.DefaultLoadout.Medium
	local Cs = Cfg.Cosmetics
	local g = Cs.gloves[loadout and loadout.gloves or def.gloves] or Cs.gloves[def.gloves]
	local s = Cs.sleeve[loadout and loadout.sleeve or def.sleeve] or Cs.sleeve[def.sleeve]
	local a = Cs.arm[loadout and loadout.arm or def.arm] or Cs.arm.none
	local skin = body.skin
	local bare = g.fingers == "none"
	local hand = if bare then skin else g.color
	local cover = s.cover or 0
	local st = {
		scale = body.scale,
		glove = hand, -- palm, heel, knuckles
		tip = if g.fingers == "half" then skin else hand, -- the last two bones of each finger
		accent = (not bare and g.back) or hand,
		cuff = (not bare and g.cuff) or (if cover >= 1 then s.color else skin),
		wrist = hand,
		upper = if cover > 0 then s.color else skin,
		elbow = if cover >= 0.5 then s.color else skin,
		fore = {},
		bulk = s.bulk or 1,
		plate = a.plate,
		plateMat = a.material,
	}
	for j = 1, 6 do -- forearm sections from the elbow (1) to the wrist (6): covered while the sleeve reaches them
		st.fore[j] = if cover >= 0.5 + 0.5 * (j - 0.5) / 6 then s.color else skin
	end
	return st
end

local function buildHand(side: string)
	local sc = style.scale
	local long = sc * (1 + builtLens) / 2
	local h = { fingers = {}, sizes = {} }
	local fab = Enum.Material.SmoothPlastic -- gloves (Fabric reads as black noise at this size); sleeves stay Fabric
	h.palm = newPart(BLOCK, H.palm * sc, style.glove, fab)
	h.plate = newPart(BLOCK, Vector3.new(H.palm.X * 0.6, 0.02, H.palm.Z * 0.3) * sc, style.accent, Enum.Material.SmoothPlastic)
	h.edge = { cyl(H.palm.Z * long, H.palm.Y * thick, style.glove, fab), cyl(H.palm.Z * long, H.palm.Y * thick, style.glove, fab) }
	h.heel = ball(0.125 * thick, style.glove, fab)
	for i, f in H.fingers do
		local rec = { b = {}, c = {} }
		for j = 1, 3 do
			local d = f.d * thick * (1 - 0.06 * (j - 1))
			local col = if j >= 2 then style.tip else style.glove
			rec.b[j] = ball(d * 1.04, if j >= 3 then style.tip else style.glove, fab)
			rec.c[j] = cyl(f.len[j] * long, d, col, fab)
		end
		rec.b[4] = ball(f.d * thick * 0.86, style.tip, fab)
		h.fingers[i] = rec
	end
	local t = { b = {}, c = {} }
	for j = 1, 3 do
		local d = H.thumb.d * thick * (1 - 0.07 * (j - 1))
		t.b[j] = ball(d * 1.04, style.glove, fab)
		t.c[j] = cyl(H.thumb.len[j] * long, d, style.glove, fab)
	end
	t.b[4] = ball(H.thumb.d * thick * 0.84, style.glove, fab)
	h.thumb = t
	-- arm
	local a = {}
	local cloth = Enum.Material.SmoothPlastic
	a.upper = cyl(H.upper * long, H.shoulder * thick * style.bulk, style.upper, cloth)
	a.elbow = ball(H.elbow * thick * 1.03 * style.bulk, style.elbow, cloth)
	a.fore = {}
	for j = 1, 6 do
		local d = H.elbow + (H.wrist * 1.06 - H.elbow) * (j - 0.5) / 6
		a.fore[j] = cyl(H.forearm * long / 6 * 1.2, d * thick, style.fore[j], cloth)
	end
	a.wrist = ball(H.wrist * thick, style.wrist, fab)
	a.cuff = cyl(0.06 * long, H.wrist * thick * 1.14, style.cuff, Enum.Material.SmoothPlastic)
	if style.plate then
		a.plate = newPart(BLOCK, Vector3.new(H.forearm * long * 0.5, 0.04, H.elbow * thick * 0.62), style.plate, style.plateMat or Enum.Material.Metal)
	end
	h.arm = a
	hands[side] = h
end

function Rig.Destroy()
	if folder then
		folder:Destroy()
	end
	folder = nil
	table.clear(parts)
	table.clear(cfs)
	table.clear(hands)
	for _, p in props do
		p.model:Destroy()
	end
	table.clear(props)
	n = 0
	builtStyle = nil
	shown = false
end

-- (re)build when the body, a cosmetic slot or the lens changed, or the folder was lost with a replaced camera.
-- loadout: { gloves = id?, sleeve = id?, arm = id? } (nil or missing slots use the body's default look)
function Rig.Build(bodyName: string, lens: number, loadout)
	if folder and folder.Parent == nil and shown then
		Rig.Destroy() -- the camera it lived under was destroyed
	end
	local key = bodyName .. "|" .. tostring(loadout and loadout.gloves) .. "|" .. tostring(loadout and loadout.sleeve) .. "|" .. tostring(loadout and loadout.arm)
	if builtStyle == key and builtLens == lens and folder then
		return
	end
	Rig.Destroy()
	style = resolve(bodyName, loadout)
	builtStyle, builtLens = key, lens
	thick = style.scale * (1 + lens) / 2
	folder = Instance.new("Folder")
	folder.Name = "FP_Rig"
	buildHand("R")
	buildHand("L")
end

function Rig.SetShown(on: boolean)
	if not folder then
		return
	end
	local want = if on then workspace.CurrentCamera else nil
	if folder.Parent ~= want then
		folder.Parent = want
	end
	shown = on
	if not on then
		for _, p in props do
			if p.shown then
				p.model.Parent = nil
				p.shown = false
			end
		end
	end
end

local function setSize(i: number, size: Vector3)
	local p = parts[i]
	if (p.Size - size).Magnitude > 0.003 then
		p.Size = size
	end
end

-- Pose one hand. anchor: hand frame in the weapon frame (true scale). pose: numeric finger pose. grip: the weapon's
-- world grip frame. L: lens. Returns the wrist (world) and the hand's world frame.
function Rig.Hand(side: string, anchor: CFrame, pose, grip: CFrame, L: number): (Vector3, CFrame)
	local h = hands[side]
	local s = if side == "R" then 1 else -1
	local sc = style.scale
	local function M(p: Vector3): Vector3
		local q = anchor * (p * sc)
		return grip * Vector3.new(q.X * L, q.Y * L, q.Z)
	end
	-- palm
	local c0 = Vector3.new(0, 0, -H.palm.Z / 2)
	local c = M(c0)
	local vx, vy, vz = M(c0 + Vector3.xAxis * 0.1) - c, M(c0 + Vector3.yAxis * 0.1) - c, M(c0 + Vector3.zAxis * 0.1) - c
	local rx = vx.Unit
	local rz = (vz - rx * vz:Dot(rx)).Unit
	local ry = rz:Cross(rx)
	local kx, ky, kz = vx.Magnitude * 10, vy.Magnitude * 10, vz.Magnitude * 10
	local palmCF = CFrame.fromMatrix(c, rx, ry, rz)
	cfs[h.palm] = palmCF
	setSize(h.palm, Vector3.new(H.palm.X * kx * 0.86, H.palm.Y * ky * 0.96, H.palm.Z * kz))
	cfs[h.plate] = palmCF * CFrame.new(0, H.palm.Y * ky / 2 + 0.004, -H.palm.Z * kz * 0.22)
	setSize(h.plate, Vector3.new(H.palm.X * kx * 0.6, 0.02, H.palm.Z * kz * 0.3))
	-- rounded palm edges (index side and little-finger side)
	for k = 1, 2 do
		local ex = (if k == 1 then -1 else 1) * H.palm.X * 0.43
		cfs[h.edge[k]] = seg(M(Vector3.new(ex, 0, -0.01)), M(Vector3.new(ex, 0, -H.palm.Z + 0.01)))
	end
	-- fingers
	local sp = math.rad(pose.sp)
	for i, f in H.fingers do
		local rec = h.fingers[i]
		local a = pose.f[i]
		local ang = sp * (i - 2.5) * s
		local sx, cx = math.sin(ang), math.cos(ang)
		local p = Vector3.new(f.x * s, 0, f.z)
		local w = M(p)
		local acc = 0
		for j = 1, 3 do
			acc += math.rad(a[j])
			local ca = math.cos(acc)
			local q = p + Vector3.new(sx * ca, -math.sin(acc), -cx * ca) * f.len[j]
			local wq = M(q)
			cfs[rec.b[j]] = CFrame.new(w)
			cfs[rec.c[j]] = seg(w, wq)
			p, w = q, wq
		end
		cfs[rec.b[4]] = CFrame.new(w)
	end
	-- thumb
	do
		local t = pose.t
		local out, down = math.rad(t[1]), math.rad(t[2])
		local d0 = Vector3.new(-s * math.sin(out) * math.cos(down), -math.sin(down), -math.cos(out) * math.cos(down))
		local e = Vector3.new(s, -0.6, 0)
		local u = (e - d0 * e:Dot(d0)).Unit
		local p = Vector3.new(H.thumb.base.X * s, H.thumb.base.Y, H.thumb.base.Z)
		local w = M(p)
		cfs[h.heel] = CFrame.new(M(p + Vector3.new(s * 0.03, -0.015, -0.03)))
		local acc = 0
		for j = 1, 3 do
			if j > 1 then
				acc += math.rad(t[j + 1])
			end
			local q = p + (d0 * math.cos(acc) + u * math.sin(acc)) * H.thumb.len[j]
			local wq = M(q)
			cfs[h.thumb.b[j]] = CFrame.new(w)
			cfs[h.thumb.c[j]] = seg(w, wq)
			p, w = q, wq
		end
		cfs[h.thumb.b[4]] = CFrame.new(w)
	end
	local wrist = M(Vector3.zero)
	return wrist, CFrame.fromMatrix(wrist, rx, ry, rz)
end

-- two-bone arm from a shoulder to the wrist; `pole` is the direction the elbow points
function Rig.Arm(side: string, shoulder: Vector3, wrist: Vector3, pole: Vector3)
	local a = hands[side].arm
	local long = style.scale * (1 + builtLens) / 2
	local la, lb = H.upper * long, H.forearm * long
	local reach = (la + lb) * 0.985
	local to = wrist - shoulder
	if to.Magnitude > reach then
		shoulder = wrist - to.Unit * reach -- camera-space cheat: the shoulder follows a far hand
		to = wrist - shoulder
	end
	local dist = math.max(to.Magnitude, 0.05)
	local dir = to / dist
	local x = (la * la - lb * lb + dist * dist) / (2 * dist)
	local hgt = math.sqrt(math.max(la * la - x * x, 0))
	local sd = pole - dir * pole:Dot(dir)
	if sd.Magnitude < 1e-3 then
		sd = Vector3.yAxis:Cross(dir)
	end
	local elbow = shoulder + dir * x + sd.Unit * hgt
	cfs[a.upper] = seg(shoulder, elbow)
	cfs[a.elbow] = CFrame.new(elbow)
	local f = wrist - elbow
	for j = 1, 6 do
		cfs[a.fore[j]] = seg(elbow + f * ((j - 1) / 6), elbow + f * (j / 6))
	end
	cfs[a.wrist] = CFrame.new(wrist)
	local fu = f.Unit
	cfs[a.cuff] = seg(wrist - fu * 0.16 * long, wrist - fu * 0.1 * long)
	if a.plate then
		local sgm = seg(elbow + f * 0.15, elbow + f * 0.75)
		cfs[a.plate] = sgm * CFrame.new(0, (H.elbow + H.wrist) / 4 * thick * 0.92, 0)
	end
end

function Rig.Flush()
	if folder and shown then
		workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

---------------------------------------------------------------------------------------------------------------- props
-- temporary local proxies for gadgets (native parts, built once on first use, then only shown / hidden / moved).
-- Each: parts = { shape, size, offset, color, material }, mount = prop frame in the hand frame (left hand).
local dark, steel = Color3.fromRGB(34, 36, 40), Color3.fromRGB(90, 94, 100)
local NEON = Enum.Material.Neon
local PROP = {
	stun_gun = {
		mount = CFrame.fromMatrix(Vector3.new(0.1, -0.1, -0.2), Vector3.new(0, -1, 0), Vector3.new(1, 0, 0), Vector3.new(0, 0, 1)),
		tip = Vector3.new(0, 0, -0.22),
		{ BLOCK, Vector3.new(0.08, 0.11, 0.36), CFrame.new(0, 0, 0), dark },
		{ BLOCK, Vector3.new(0.07, 0.2, 0.09), CFrame.new(0, -0.14, 0.11) * CFrame.Angles(math.rad(12), 0, 0), dark },
		{ BLOCK, Vector3.new(0.085, 0.03, 0.2), CFrame.new(0, 0.06, -0.04), Color3.fromRGB(190, 120, 255), NEON },
		{ BALL, Vector3.one * 0.06, CFrame.new(0, 0, -0.19), Color3.fromRGB(190, 120, 255), NEON },
	},
	tracking_grenade = {
		mount = CFrame.new(0, -0.15, -0.24),
		{ BALL, Vector3.one * 0.2, CFrame.new(), dark },
		{ CYL, Vector3.new(0.05, 0.215, 0.215), CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(80, 220, 160), NEON },
		{ CYL, Vector3.new(0.06, 0.07, 0.07), CFrame.new(0, 0.12, 0) * CFrame.Angles(0, 0, math.rad(90)), steel },
	},
	jump_pad = {
		mount = CFrame.new(0, -0.1, -0.26) * CFrame.Angles(0, 0, math.rad(90)),
		{ CYL, Vector3.new(0.06, 0.5, 0.5), CFrame.new(), dark },
		{ CYL, Vector3.new(0.065, 0.36, 0.36), CFrame.new(), Color3.fromRGB(120, 255, 160), NEON },
		{ CYL, Vector3.new(0.07, 0.26, 0.26), CFrame.new(), dark },
	},
	explosive_mine = {
		mount = CFrame.new(0, -0.11, -0.26) * CFrame.Angles(0, 0, math.rad(90)),
		{ CYL, Vector3.new(0.09, 0.42, 0.42), CFrame.new(), Color3.fromRGB(70, 74, 62) },
		{ CYL, Vector3.new(0.1, 0.1, 0.1), CFrame.new(), Color3.fromRGB(255, 60, 50), NEON },
	},
	remote_det = {
		mount = CFrame.new(0, -0.12, -0.24),
		{ BLOCK, Vector3.new(0.2, 0.09, 0.28), CFrame.new(), Color3.fromRGB(70, 74, 62) },
		{ BLOCK, Vector3.new(0.05, 0.1, 0.05), CFrame.new(0.05, 0, -0.08), Color3.fromRGB(255, 60, 50), NEON },
	},
	detonator = {
		mount = CFrame.fromMatrix(Vector3.new(0.02, -0.1, -0.2), Vector3.new(0, -1, 0), Vector3.new(1, 0, 0), Vector3.new(0, 0, 1)),
		{ BLOCK, Vector3.new(0.075, 0.26, 0.09), CFrame.new(0, 0, 0), dark },
		{ CYL, Vector3.new(0.02, 0.05, 0.05), CFrame.new(0, 0.14, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(255, 60, 50), NEON },
		{ CYL, Vector3.new(0.22, 0.012, 0.012), CFrame.new(0.02, 0.24, 0.03) * CFrame.Angles(0, 0, math.rad(90)), steel },
	},
	rpg = {
		mount = CFrame.new(-0.55, -0.19, -0.2),
		tip = Vector3.new(1.4, 0, 0),
		{ CYL, Vector3.new(2.7, 0.24, 0.24), CFrame.new(), Color3.fromRGB(62, 70, 56) },
		{ CYL, Vector3.new(0.16, 0.31, 0.31), CFrame.new(1.3, 0, 0), dark },
		{ CYL, Vector3.new(0.3, 0.33, 0.33), CFrame.new(-1.25, 0, 0), dark },
		{ BLOCK, Vector3.new(0.3, 0.12, 0.06), CFrame.new(0.5, 0.16, 0), dark },
		{ BLOCK, Vector3.new(0.12, 0.22, 0.08), CFrame.new(0.1, -0.2, 0), dark },
	},
}
Rig.PropDefs = PROP

-- Weapon Stage C: real-model props. A prop id listed here uses ReplicatedStorage.WeaponModels[<name>] when that model
-- exists (weapon frame: -Z muzzle), turned so the muzzle runs along the primitive prop's +X and centred on the same
-- mount. The launch tip is unchanged, so nothing about the launch moves.
-- Parts with the Ammo attribute (the RPG warhead) are hidden while the prop is unloaded.
local REAL_PROP = { rpg = "RPG7", stun_gun = "StunGun" }
-- hand-held real props (owner 2026-12-12: the Sketchfab taser is the Stun Gun): the model pivot (body centre, -Z muzzle)
-- sits at this offset from the primitive prop frame, so the grip lands in the same hand pose.
local REAL_HAND = { stun_gun = CFrame.new(0, 0.03, -0.05) }
local RPG_SHOULDER = Vector3.new(0.5, -0.42, -1.5) -- camera space (studs): right, down, ahead
-- aimed (ADS held during the RPG clip, 2026-12-11 sight reviews): the sight comes up to the eye, RPG_EYE ahead, parallel
-- to the camera ray. RPG_SIGHT = the view point relative to the AimSight attachment (model frame, measured from the mesh):
-- the RPG7's sights sit 0.0625 left of the tube line (AimSight is on the tube line), and its rear leaf is a solid plate
-- whose top (+0.115) is above the front post (about +0.045), so the post cannot be seen past it. The view line therefore
-- runs over the centre of the leaf's top edge: the leaf top marks the aim point, which is where the server sends the
-- rocket (it aims the launch at what the camera centre ray hits). Rig.RpgAimShift = where the tube hand moves.
local RPG_EYE, RPG_SIGHT = 0.9, Vector3.new(-0.0625, 0.118, 0)
Rig.RpgAimShift = Vector3.new(0, 0, -RPG_EYE) - RPG_SIGHT - RPG_SHOULDER

local function buildRealProp(id: string, def)
	local wm = game:GetService("ReplicatedStorage"):FindFirstChild("WeaponModels")
	local src = REAL_PROP[id] and wm and wm:FindFirstChild(REAL_PROP[id])
	if not (src and src.PrimaryPart) then
		return nil
	end
	local m = src:Clone()
	m.Name = "FP_Prop_" .. id
	if REAL_HAND[id] then
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") then
				d.CanCollide, d.CanQuery, d.CanTouch, d.CastShadow, d.Massless, d.Anchored = false, false, false, false, true, true
			end
		end
		local rec = { model = m, shown = false, def = def, hand = REAL_HAND[id] }
		props[id] = rec
		return rec
	end
	local pv = m:GetPivot()
	local bb = m:GetBoundingBox()
	local c = pv:PointToObjectSpace(bb.Position)
	local muzzle = m.PrimaryPart:FindFirstChild("Muzzle")
	local axisY = if muzzle then pv:PointToObjectSpace(muzzle.WorldPosition).Y else c.Y
	local ammo = {}
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide, d.CanQuery, d.CanTouch, d.CastShadow, d.Massless = false, false, false, false, true
			if d:GetAttribute("Ammo") then
				table.insert(ammo, d)
			end
		end
	end
	-- Stage C fix: the TastyTony tube (4.66 studs) is seated on the right shoulder in CAMERA space, not in the left
	-- hand: muzzle along the view, the ladder sight line parallel to the camera ray, low and to the right so the tube
	-- stays out of the centre. RPG_SHOULDER = where the rear ladder sight (AimSight) sits in camera space.
	local aim = m.PrimaryPart:FindFirstChild("AimSight")
	local aimW = if aim then pv:PointToObjectSpace(aim.WorldPosition) else Vector3.new(0, axisY, 0)
	local cameraMount = CFrame.new(RPG_SHOULDER - aimW)
	local cameraAim = CFrame.new(Vector3.new(0, 0, -RPG_EYE) - (aimW + RPG_SIGHT))
	-- def keeps the primitive's mount (fallback); effects start at the real Muzzle (Rig.Prop)
	local rec = { model = m, shown = false, def = def, cameraMount = cameraMount, ammo = ammo, loaded = true, cameraAim = cameraAim }
	props[id] = rec
	return rec
end

local function buildProp(id: string)
	local def = PROP[id]
	if not def then
		return nil
	end
	local real = buildRealProp(id, def)
	if real then
		return real
	end
	local m = Instance.new("Model")
	m.Name = "FP_Prop_" .. id
	local root
	for i, s in ipairs(def) do
		local p = Instance.new("Part")
		p.Shape, p.Size, p.Color, p.Material = s[1], s[2], s[4], s[5] or Enum.Material.SmoothPlastic
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow, p.Massless = false, false, false, false, true
		p.CFrame = s[3]
		p.Anchored = i == 1
		p.Parent = m
		if i == 1 then
			root = p
		else
			local w = Instance.new("WeldConstraint")
			w.Part0, w.Part1 = root, p
			w.Parent = p
		end
	end
	m.PrimaryPart = root
	local rec = { model = m, shown = false, def = def }
	props[id] = rec
	return rec
end

-- show prop `id` in the hand whose world frame is handCF (nil id hides all). Returns the prop's tip (world) if any.
function Rig.Prop(id: string?, handCF: CFrame?, loaded: boolean?, camCF: CFrame?, aimW: number?): Vector3?
	local tip = nil
	for pid, p in props do
		if pid ~= id and p.shown then
			p.model.Parent = nil
			p.shown = false
		end
	end
	if id and handCF and folder and shown then
		local p = props[id] or buildProp(id)
		if p then
			local cf = handCF * p.def.mount
			local mount = p.cameraMount
			if mount and p.cameraAim and aimW and aimW > 0 then
				mount = mount:Lerp(p.cameraAim, aimW)
			end
			p.model:PivotTo(if mount and camCF then camCF * mount elseif p.hand then cf * p.hand else cf)
			if not p.shown then
				p.model.Parent = folder
				p.shown = true
			end
			local mz = ((p.cameraMount and camCF) or p.hand) and p.model.PrimaryPart:FindFirstChild("Muzzle")
			if mz then
				tip = mz.WorldPosition -- real prop: effects start at its own muzzle (visual only; the server launch is unchanged)
			elseif p.def.tip then
				tip = cf * p.def.tip
			end
			local want = loaded ~= false
			if p.ammo and p.loaded ~= want then
				p.loaded = want
				for _, a in p.ammo do
					a.LocalTransparencyModifier = if want then 0 else 1
				end
			end
		end
	end
	return tip
end

function Rig.Boxes(list)
	if folder and shown then
		for i = 1, n do
			local p = parts[i]
			table.insert(list, { inv = cfs[i]:Inverse(), half = p.Size / 2 })
		end
	end
end

function Rig.Count(): number
	return n
end

return Rig
