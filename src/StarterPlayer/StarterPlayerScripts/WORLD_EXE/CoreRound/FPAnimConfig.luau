--!nonstrict
-- FPAnimConfig (First-Person Animation Foundation v1, client, DATA ONLY): every number the first-person presentation
-- uses. No logic, no instances. Three kinds of data:
--   Hand / Hands     hand skeleton (studs, project scale 3.49 studs / m) and named finger poses
--   Weapons[id]      one table per weapon: composition, handling, hand anchors, sockets, clip names
--   Clips[name]      keyframe clips (weapon offset, hand sockets, moving weapon parts, props, sounds)
--   Presets          view-model composition presets for owner comparison (lens + hip offsets)
-- Adding a weapon = one Weapons entry (+ a reload clip). Adding an ability / gadget = one Clips entry + one line in
-- Present. No per-weapon script exists anywhere.
-- SPACES: "w" = weapon frame (+X right, +Y up, -Z muzzle, origin GripR, TRUE scale; the lens is applied later),
--         "c" = camera frame (+X right, +Y up, -Z forward).
-- HAND FRAME: origin wrist, fingers along -Z, back of the hand +Y, thumb at -X (right hand) / +X (left hand).
local C = {}

---------------------------------------------------------------------------------------------------------------- hand skeleton
C.Hand = {
	palm = Vector3.new(0.30, 0.105, 0.37), -- width, thickness, length
	-- fingers index .. pinky: base x (right hand; mirrored for the left), base z, segment lengths, diameter
	fingers = {
		{ x = -0.108, z = -0.36, len = { 0.155, 0.09, 0.075 }, d = 0.078 },
		{ x = -0.036, z = -0.37, len = { 0.17, 0.105, 0.08 }, d = 0.08 },
		{ x = 0.036, z = -0.355, len = { 0.155, 0.095, 0.078 }, d = 0.075 },
		{ x = 0.105, z = -0.325, len = { 0.12, 0.07, 0.065 }, d = 0.066 },
	},
	thumb = { base = Vector3.new(-0.115, -0.025, -0.06), len = { 0.15, 0.115, 0.095 }, d = 0.088 },
	forearm = 0.92, upper = 1.05, -- bone lengths
	wrist = 0.215, elbow = 0.31, shoulder = 0.36, -- diameters
}

-- finger pose: f = index..pinky { knuckle, middle joint, end joint } flexion in degrees; t = thumb { out, down, c1, c2 };
-- sp = spread between neighbouring fingers (degrees)
local function P(i, m, r, p, t, sp)
	return { f = { i, m, r, p }, t = t, sp = sp or 3 }
end
C.Hands = {
	relaxed = P({ 18, 28, 14 }, { 22, 32, 16 }, { 26, 34, 18 }, { 30, 36, 18 }, { 40, 18, 8, 12 }),
	grip = P({ 80, 88, 40 }, { 84, 90, 40 }, { 86, 92, 42 }, { 88, 94, 44 }, { 30, 40, 10, 24 }, 1),
	trigger = P({ 35, 60, 25 }, { 84, 90, 40 }, { 86, 92, 42 }, { 88, 94, 44 }, { 30, 40, 10, 24 }, 1),
	gripSafe = P({ 8, 10, 6 }, { 84, 90, 40 }, { 86, 92, 42 }, { 88, 94, 44 }, { 30, 40, 10, 24 }, 1),
	support = P({ 38, 62, 32 }, { 42, 66, 34 }, { 44, 68, 36 }, { 46, 70, 38 }, { 58, 8, 6, 10 }, 2),
	mag = P({ 30, 52, 26 }, { 34, 56, 28 }, { 36, 58, 30 }, { 38, 60, 32 }, { 42, 34, 10, 16 }, 2),
	hook = P({ 62, 72, 30 }, { 64, 74, 32 }, { 64, 74, 32 }, { 62, 72, 30 }, { 36, 30, 10, 14 }, 1),
	flat = P({ 0, 4, 4 }, { 0, 4, 4 }, { 0, 4, 4 }, { 0, 4, 4 }, { 62, 0, 0, 0 }, 9),
	fist = P({ 82, 96, 60 }, { 84, 98, 62 }, { 84, 98, 62 }, { 82, 96, 60 }, { 22, 58, 28, 40 }, 0),
	hold = P({ 44, 60, 30 }, { 46, 62, 32 }, { 48, 64, 34 }, { 50, 66, 34 }, { 30, 48, 14, 24 }, 2),
	press = P({ 60, 80, 40 }, { 62, 82, 42 }, { 64, 84, 44 }, { 64, 84, 44 }, { 8, 36, 44, 56 }, 1),
	open = P({ 8, 14, 8 }, { 8, 14, 8 }, { 10, 16, 8 }, { 12, 18, 10 }, { 55, 6, 4, 6 }, 7),
}

---------------------------------------------------------------------------------------------------------------- anchors
-- hand frame from the direction of the fingers and the direction the back of the hand faces
local function rot(fingers: Vector3, dorsal: Vector3): CFrame
	local z = -fingers.Unit
	local y = (dorsal - z * dorsal:Dot(z)).Unit
	return CFrame.fromMatrix(Vector3.zero, y:Cross(z), y, z)
end
-- anchor by wrist position
local function A(wrist: Vector3, fingers: Vector3, dorsal: Vector3): CFrame
	return rot(fingers, dorsal) + wrist
end
-- anchor by the point the centre of the palm touches
local function AP(palmPoint: Vector3, fingers: Vector3, dorsal: Vector3): CFrame
	local r = rot(fingers, dorsal)
	return r + (palmPoint - r * Vector3.new(0, -C.Hand.palm.Y / 2, -C.Hand.palm.Z / 2))
end
C.A, C.AP = A, AP

-- camera-space sockets shared by every weapon (left hand unless noted)
-- elbow directions (camera space)
C.PoleR, C.PoleL = Vector3.new(1, -0.75, 0.45), Vector3.new(-1, -0.5, 0.3)

C.CamSockets = {
	low = A(Vector3.new(-0.6, -1.25, -0.5), Vector3.new(0.2, 0.3, -1), Vector3.new(-0.3, 1, 0)),
	pouch = A(Vector3.new(-0.5, -1.2, -0.25), Vector3.new(0.3, -0.2, -1), Vector3.new(-1, 0.3, 0)),
	chest = A(Vector3.new(-0.38, -0.6, -0.6), Vector3.new(0.1, 1, -0.3), Vector3.new(0, 0.3, 1)),
	push = A(Vector3.new(-0.2, -0.42, -1.3), Vector3.new(0.08, 1, -0.3), Vector3.new(0, 0.3, 1)),
	throwBack = A(Vector3.new(-1.0, -0.3, -1.0), Vector3.new(-0.2, 0.9, 0.3), Vector3.new(-1, 0, 0.2)),
	throwFwd = A(Vector3.new(-0.3, -0.25, -1.45), Vector3.new(0.15, -0.3, -1), Vector3.new(-0.2, 1, -0.3)),
	place = A(Vector3.new(-0.3, -0.72, -1.2), Vector3.new(0.1, -0.5, -1), Vector3.new(0, 1, -0.5)),
	aimL = A(Vector3.new(-0.26, -0.4, -0.95), Vector3.new(0.08, 0.05, -1), Vector3.new(-1, 0.15, 0)),
	det = A(Vector3.new(-0.3, -0.48, -0.85), Vector3.new(0.2, 0.55, -1), Vector3.new(-1, 0.2, 0)),
	rope = A(Vector3.new(-0.42, -0.45, -1.05), Vector3.new(0.1, 0.25, -1), Vector3.new(-1, 0.3, 0)),
	tube = A(Vector3.new(0.45, -0.83, -1.8), -- Stage C: under the real RPG-7 tube seated on the right shoulder (FPRig RPG_SHOULDER)
		Vector3.new(1, 0.35, -0.2), Vector3.new(0.2, -1, 0)),
	tubeLow = A(Vector3.new(0.1, -1.4, -0.6), Vector3.new(1, 0.35, -0.2), Vector3.new(0.2, -1, 0)),
}

---------------------------------------------------------------------------------------------------------------- weapons
-- hip: grip offset from the ADS position (camera space). sprint / slide / crouch: additive pose at full weight.
-- handling: bob (studs), lag (look-sway strength), turn (degrees of roll per unit lag), equip (seconds), settle (spring
-- rate of the landing / slide springs: lower = heavier). adsEye: eye distance behind AimSight (nil = handoff value).
-- gripR / supportL: hand anchors in the weapon frame; offsets are relative to the handoff attachment named in `at`.
C.Weapons = {
	smg = {
		hip = Vector3.new(0.36, -0.04, -0.2), hipYaw = 3, hipRoll = -4,
		sprint = { pos = Vector3.new(-0.16, -0.16, 0.12), pitch = -14, yaw = 34, roll = 12 },
		slide = { pos = Vector3.new(-0.05, 0.03, 0.04), pitch = 2, yaw = 4, roll = -14 },
		crouch = { pos = Vector3.new(-0.03, 0.015, 0.02), pitch = 0, yaw = 0, roll = -5 },
		bob = 0.014, lag = 0.9, turn = 26, weight = 1.0, equip = 0.34, settle = 16,
		shoulderR = Vector3.new(0.75, -0.55, 0.6), shoulderL = Vector3.new(-0.2, -0.8, 0.45),
		gripR = AP(Vector3.new(0.07, -0.03, 0.1), Vector3.new(-0.05, -0.16, -1), Vector3.new(1, 0.02, -0.05)),
		supportL = { at = "GripL", cf = AP(Vector3.new(-0.02, -0.01, 0.02), Vector3.new(1, 0.32, -0.38), Vector3.new(0.3, -1, 0)) },
		magL = { at = "MagGrip", cf = AP(Vector3.new(-0.04, 0.02, 0.0), Vector3.new(0.2, 0.25, -1), Vector3.new(-1, 0, -0.2)), follow = "Mag" },
		chargeL = { at = "ChargingHandle", cf = AP(Vector3.new(-0.11, -0.13, 0.03), Vector3.new(0.5, 0.85, -0.1), Vector3.new(-0.85, 0.5, 0.1)), follow = "ChargingHandle" },
		reload = "reload_smg", equipClip = "equip", chargeTravel = 0.09,
	},
	ar = {
		hip = Vector3.new(0.38, -0.14, -0.1), hipYaw = 3, hipRoll = -4,
		sprint = { pos = Vector3.new(-0.2, -0.2, 0.18), pitch = -16, yaw = 36, roll = 12 },
		slide = { pos = Vector3.new(-0.05, 0.03, 0.05), pitch = 2, yaw = 4, roll = -13 },
		crouch = { pos = Vector3.new(-0.03, 0.015, 0.02), pitch = 0, yaw = 0, roll = -4 },
		bob = 0.012, lag = 1.1, turn = 22, weight = 1.25, equip = 0.44, settle = 14,
		shoulderR = Vector3.new(0.75, -0.55, 0.6), shoulderL = Vector3.new(-0.2, -0.8, 0.45),
		gripR = AP(Vector3.new(0.072, -0.03, 0.1), Vector3.new(-0.05, -0.16, -1), Vector3.new(1, 0.02, -0.05)),
		supportL = { at = "GripL", cf = AP(Vector3.new(-0.02, -0.01, 0.02), Vector3.new(1, 0.32, -0.38), Vector3.new(0.3, -1, 0)) },
		magL = { at = "MagGrip", cf = AP(Vector3.new(-0.055, 0.02, 0.0), Vector3.new(0.2, 0.25, -1), Vector3.new(-1, 0, -0.2)), follow = "Mag" },
		chargeL = { at = "ChargingHandle", cf = AP(Vector3.new(-0.12, -0.13, 0.05), Vector3.new(0.5, 0.85, -0.1), Vector3.new(-0.85, 0.5, 0.1)), follow = "ChargingHandle" },
		reload = "reload_ar", equipClip = "equip", chargeTravel = 0.11,
	},
	lmg = {
		hip = Vector3.new(0.42, -0.1, -0.05), hipYaw = 3, hipRoll = -4,
		sprint = { pos = Vector3.new(-0.18, -0.26, 0.2), pitch = -18, yaw = 30, roll = 8 },
		slide = { pos = Vector3.new(-0.04, 0.02, 0.06), pitch = 1, yaw = 3, roll = -10 },
		crouch = { pos = Vector3.new(-0.02, 0.01, 0.02), pitch = 0, yaw = 0, roll = -3 },
		bob = 0.018, lag = 1.6, turn = 16, weight = 1.9, equip = 0.62, settle = 10,
		shoulderR = Vector3.new(0.8, -0.55, 0.6), shoulderL = Vector3.new(-0.22, -0.8, 0.45),
		gripR = AP(Vector3.new(0.082, -0.03, 0.1), Vector3.new(-0.05, -0.16, -1), Vector3.new(1, 0.02, -0.05)),
		supportL = { at = "GripL", cf = AP(Vector3.new(-0.06, -0.03, 0.02), Vector3.new(1, 0.32, -0.38), Vector3.new(0.3, -1, 0)) },
		magL = { at = "MagGrip", cf = AP(Vector3.new(-0.3, 0.1, 0.0), Vector3.new(0.2, 0.25, -1), Vector3.new(-1, 0, -0.2)), follow = "Box" },
		chargeL = { at = "FeedTop", cf = AP(Vector3.new(0, 0.02, 0), Vector3.new(1, -0.15, -0.1), Vector3.new(0.1, 1, 0)) },
		reload = "reload_lmg", equipClip = "equip", chargeTravel = 0,
		adsEye = 1.0, -- handoff value 0.8: the rear sight block filled the centre; 1.0 keeps the sight picture and opens the view
		extra = { FeedTop = Vector3.new(-0.02, 0.44, -0.62) }, -- top of the feed cover (from the FeedTray bounds)
	},
}

---------------------------------------------------------------------------------------------------------------- clips
-- A clip: dur (seconds) or dur = "reload" (time runs 0..1 with the server's reload progress).
--   w     weapon offset keys { t, p = Vector3, r = Vector3(pitch, yaw, roll) degrees }  (added to the base pose)
--   L / R hand keys { t, s = socket name, pose = Hands name }   sockets: Weapons[id] names (supportL, magL, chargeL,
--         gripR) or CamSockets names
--   j     moving weapon parts: [joint name] = keys { t, p = Vector3, r = Vector3, hide = boolean }
--   prop  { id, from, to }: a local proxy shown in the left hand between two times
--   hold  { at = t, while = name }: time stops at `at` while the named condition is true (Conditions in FPAnimator)
--   ev    { t, sound name }
--   stow  true: the weapon is not ready while this plays (ADS pose and trigger pose are released)
local Z = Vector3.zero
local V = Vector3.new
C.Clips = {
	equip = {
		dur = 1, scale = "equip", -- duration = Weapons[id].equip
		w = {
			{ t = 0, p = V(0.12, -0.75, 0.2), r = V(-42, 22, 26) },
			{ t = 0.72, p = V(0, 0.016, 0), r = V(3, -1, -2), e = "out" },
			{ t = 1, p = Z, r = Z },
		},
		ev = { { t = 0.5, s = "equip" } },
	},
	unequip = {
		dur = 0.28,
		w = { { t = 0, p = Z, r = Z }, { t = 1, p = V(0.12, -0.75, 0.2), r = V(-42, 22, 26), e = "in" } },
	},
	-- LIGHT: quick roll-out swap, thumb racks the top handle
	reload_smg = {
		dur = "reload", stow = true,
		w = {
			{ t = 0, p = Z, r = Z },
			{ t = 0.1, p = V(-0.12, 0.14, 0.0), r = V(16, 12, -36) },
			{ t = 0.3, p = V(-0.12, 0.11, 0.0), r = V(18, 13, -40) },
			{ t = 0.52, p = V(-0.12, 0.14, 0.0), r = V(17, 12, -36) },
			{ t = 0.62, p = V(-0.12, 0.17, 0.0), r = V(19, 12, -33), e = "out" },
			{ t = 0.74, p = V(-0.08, 0.06, 0.02), r = V(6, 8, 16) },
			{ t = 0.86, p = V(-0.08, 0.05, 0.04), r = V(4, 7, 18) },
			{ t = 1, p = Z, r = Z },
		},
		L = {
			{ t = 0, s = "supportL", pose = "support" },
			{ t = 0.12, s = "magL", pose = "mag" },
			{ t = 0.34, s = "pouch", pose = "mag" },
			{ t = 0.46, s = "pouch", pose = "mag" },
			{ t = 0.6, s = "magL", pose = "mag" },
			{ t = 0.66, s = "magL", pose = "mag" },
			{ t = 0.78, s = "chargeL", pose = "hook" },
			{ t = 0.88, s = "chargeL", pose = "hook" },
			{ t = 1, s = "supportL", pose = "support" },
		},
		j = {
			Mag = {
				{ t = 0.12, p = Z },
				{ t = 0.24, p = V(0, -0.5, 0.03), r = V(-8, 0, 0), e = "in" },
				{ t = 0.34, p = V(-0.2, -1.1, 0.1), hide = true },
				{ t = 0.46, p = V(-0.2, -1.1, 0.1), hide = true },
				{ t = 0.5, p = V(-0.05, -0.75, 0.05) },
				{ t = 0.6, p = V(0, -0.2, 0), r = V(-4, 0, 0) },
				{ t = 0.64, p = Z, e = "in" },
			},
			ChargingHandle = { { t = 0.79, p = Z }, { t = 0.86, p = V(0, 0, 1), e = "out" }, { t = 0.9, p = Z, e = "in" } }, -- x chargeTravel
		},
		ev = { { t = 0.2, s = "mag_out" }, { t = 0.64, s = "mag_in" }, { t = 0.86, s = "charge" } },
	},
	-- MEDIUM: deliberate. Muzzle up, magazine drops free, fresh one seated with a push, charging handle pulled.
	reload_ar = {
		dur = "reload", stow = true,
		w = {
			{ t = 0, p = Z, r = Z },
			{ t = 0.12, p = V(-0.10, 0.14, 0.06), r = V(15, 6, -16) },
			{ t = 0.5, p = V(-0.10, 0.13, 0.06), r = V(16, 7, -18) },
			{ t = 0.6, p = V(-0.10, 0.16, 0.06), r = V(18, 6, -15), e = "out" },
			{ t = 0.7, p = V(-0.08, 0.13, 0.05), r = V(6, 3, 8) },
			{ t = 0.84, p = V(-0.08, 0.12, 0.07), r = V(3, 3, 10) },
			{ t = 1, p = Z, r = Z },
		},
		L = {
			{ t = 0, s = "supportL", pose = "support" },
			{ t = 0.1, s = "supportL", pose = "support" },
			{ t = 0.3, s = "pouch", pose = "mag" },
			{ t = 0.4, s = "pouch", pose = "mag" },
			{ t = 0.56, s = "magL", pose = "mag" },
			{ t = 0.63, s = "magL", pose = "mag" },
			{ t = 0.75, s = "chargeL", pose = "hook" },
			{ t = 0.86, s = "chargeL", pose = "hook" },
			{ t = 1, s = "supportL", pose = "support" },
		},
		j = {
			Mag = {
				{ t = 0.1, p = Z },
				{ t = 0.26, p = V(0, -1.3, 0.1), r = V(-20, 0, 6), e = "in" }, -- drops free
				{ t = 0.28, p = V(-0.2, -1.2, 0.1), hide = true },
				{ t = 0.4, p = V(-0.2, -1.2, 0.1), hide = true },
				{ t = 0.44, p = V(-0.05, -0.8, 0.05) },
				{ t = 0.56, p = V(0, -0.22, 0), r = V(-4, 0, 0) },
				{ t = 0.61, p = Z, e = "in" },
			},
			ChargingHandle = { { t = 0.76, p = Z }, { t = 0.84, p = V(0, 0, 1), e = "out" }, { t = 0.88, p = Z, e = "in" } },
		},
		ev = { { t = 0.11, s = "mag_out" }, { t = 0.61, s = "mag_in" }, { t = 0.84, s = "charge" } },
	},
	-- HEAVY: weapon dropped onto the forearm and rolled, box swapped, belt laid in, cover slapped shut.
	reload_lmg = {
		dur = "reload", stow = true,
		w = {
			{ t = 0, p = Z, r = Z },
			{ t = 0.08, p = V(-0.1, 0.06, 0.06), r = V(10, 10, -28) },
			{ t = 0.3, p = V(-0.1, 0.03, 0.06), r = V(11, 11, -31) },
			{ t = 0.34, p = V(-0.1, 0.08, 0.06), r = V(12, 10, -27) },
			{ t = 0.58, p = V(-0.1, 0.06, 0.06), r = V(10, 10, -28) },
			{ t = 0.64, p = V(-0.1, 0.1, 0.06), r = V(12, 10, -25), e = "out" },
			{ t = 0.7, p = V(-0.06, 0.0, 0.07), r = V(-2, 8, 10) },
			{ t = 0.8, p = V(-0.06, 0.0, 0.07), r = V(-1, 8, 8) },
			{ t = 0.84, p = V(-0.06, -0.05, 0.07), r = V(-6, 8, 9), e = "in" },
			{ t = 1, p = Z, r = Z },
		},
		L = {
			{ t = 0, s = "supportL", pose = "support" },
			{ t = 0.06, s = "supportL", pose = "support" },
			{ t = 0.16, s = "magL", pose = "hold" },
			{ t = 0.36, s = "pouch", pose = "hold" },
			{ t = 0.46, s = "pouch", pose = "hold" },
			{ t = 0.6, s = "magL", pose = "hold" },
			{ t = 0.66, s = "magL", pose = "hold" },
			{ t = 0.74, s = "chargeL", pose = "open", lift = 0.22 },
			{ t = 0.8, s = "chargeL", pose = "open", lift = 0.22 },
			{ t = 0.84, s = "chargeL", pose = "flat", e = "in" },
			{ t = 0.89, s = "chargeL", pose = "flat" },
			{ t = 1, s = "supportL", pose = "support" },
		},
		j = {
			Box = {
				{ t = 0.16, p = Z },
				{ t = 0.28, p = V(-0.08, -0.6, 0.04), r = V(0, 0, 10), e = "in" },
				{ t = 0.36, p = V(-0.5, -1.3, 0.1), hide = true },
				{ t = 0.46, p = V(-0.5, -1.3, 0.1), hide = true },
				{ t = 0.5, p = V(-0.2, -0.9, 0.05) },
				{ t = 0.6, p = V(-0.03, -0.25, 0), r = V(0, 0, 5) },
				{ t = 0.645, p = Z, e = "in" },
			},
			Belt = { { t = 0.1, p = Z }, { t = 0.12, p = Z, hide = true }, { t = 0.72, p = Z, hide = true }, { t = 0.74, p = V(0, 0.02, 0) }, { t = 0.84, p = Z } },
		},
		follow = { BoxLid = "Box" },
		ev = { { t = 0.14, s = "mag_out" }, { t = 0.645, s = "mag_in" }, { t = 0.845, s = "charge" } },
	},

	-- gadgets (left hand; the weapon drops to a low ready and comes back)
	g_throw = { -- Tracking Grenade
		dur = 0.8, stow = true,
		w = { { t = 0, p = Z, r = Z }, { t = 0.15, p = V(0.08, -0.2, 0.1), r = V(-13, 9, 13) }, { t = 0.55, p = V(0.08, -0.2, 0.1), r = V(-13, 9, 13) }, { t = 1, p = Z, r = Z } },
		L = {
			{ t = 0, s = "supportL", pose = "support" },
			{ t = 0.14, s = "low", pose = "hold" },
			{ t = 0.34, s = "throwBack", pose = "hold" },
			{ t = 0.5, s = "throwFwd", pose = "open", e = "in" },
			{ t = 0.66, s = "throwFwd", pose = "relaxed" },
			{ t = 1, s = "supportL", pose = "support" },
		},
		prop = { id = "tracking_grenade", from = 0.12, to = 0.46 },
		ev = { { t = 0.44, s = "throw" } },
	},
	g_toss = { -- Jump Pad, Remote Detonator charge
		dur = 0.7, stow = true,
		w = { { t = 0, p = Z, r = Z }, { t = 0.16, p = V(0.08, -0.16, 0.08), r = V(-10, 8, 11) }, { t = 0.55, p = V(0.08, -0.16, 0.08), r = V(-10, 8, 11) }, { t = 1, p = Z, r = Z } },
		L = {
			{ t = 0, s = "supportL", pose = "support" },
			{ t = 0.16, s = "low", pose = "hold" },
			{ t = 0.36, s = "chest", pose = "hold" },
			{ t = 0.52, s = "place", pose = "open", e = "in" },
			{ t = 0.68, s = "place", pose = "relaxed" },
			{ t = 1, s = "supportL", pose = "support" },
		},
		prop = { id = "$gadget", from = 0.14, to = 0.48 },
		ev = { { t = 0.46, s = "throw" } },
	},
	g_place = { -- Explosive Mine
		dur = 0.75, stow = true,
		w = { { t = 0, p = Z, r = Z }, { t = 0.16, p = V(0.08, -0.2, 0.1), r = V(-14, 8, 12) }, { t = 0.6, p = V(0.08, -0.2, 0.1), r = V(-14, 8, 12) }, { t = 1, p = Z, r = Z } },
		L = {
			{ t = 0, s = "supportL", pose = "support" },
			{ t = 0.16, s = "low", pose = "hold" },
			{ t = 0.4, s = "place", pose = "hold" },
			{ t = 0.56, s = "place", pose = "flat", lift = -0.12 },
			{ t = 0.7, s = "place", pose = "relaxed" },
			{ t = 1, s = "supportL", pose = "support" },
		},
		prop = { id = "explosive_mine", from = 0.14, to = 0.54 },
		ev = { { t = 0.54, s = "place" } },
	},
	g_detonate = { -- Remote Detonator (hold): thumb press
		dur = 0.7, stow = true,
		w = { { t = 0, p = Z, r = Z }, { t = 0.18, p = V(0.06, -0.1, 0.06), r = V(-6, 6, 8) }, { t = 0.6, p = V(0.06, -0.1, 0.06), r = V(-6, 6, 8) }, { t = 1, p = Z, r = Z } },
		L = {
			{ t = 0, s = "supportL", pose = "support" },
			{ t = 0.2, s = "det", pose = "fist" },
			{ t = 0.34, s = "det", pose = "fist" },
			{ t = 0.42, s = "det", pose = "press", e = "in" },
			{ t = 0.62, s = "det", pose = "fist" },
			{ t = 1, s = "supportL", pose = "support" },
		},
		prop = { id = "detonator", from = 0.12, to = 0.72 },
		ev = { { t = 0.42, s = "beep" } },
	},
	g_stun = { -- Stun Gun: off-hand snap shot
		dur = 0.7, stow = true,
		w = { { t = 0, p = Z, r = Z }, { t = 0.1, p = V(0.1, -0.12, 0.08), r = V(-8, 10, 10), e = "out" }, { t = 0.6, p = V(0.1, -0.12, 0.08), r = V(-8, 10, 10) }, { t = 1, p = Z, r = Z } },
		L = {
			{ t = 0, s = "supportL", pose = "support" },
			{ t = 0.1, s = "aimL", pose = "trigger", e = "out" },
			{ t = 0.16, s = "aimL", pose = "grip", lift = 0.05 },
			{ t = 0.3, s = "aimL", pose = "trigger" },
			{ t = 0.6, s = "aimL", pose = "trigger" },
			{ t = 1, s = "supportL", pose = "support" },
		},
		prop = { id = "stun_gun", from = 0.03, to = 0.72 },
	},
	g_rpg = { -- RPG: weapon fully away, tube up, fire, tube down
		dur = 1.1, stow = true,
		w = { { t = 0, p = Z, r = Z }, { t = 0.12, p = V(0.3, -0.95, 0.3), r = V(-50, 20, 30), e = "out" }, { t = 0.72, p = V(0.3, -0.95, 0.3), r = V(-50, 20, 30) }, { t = 1, p = Z, r = Z } },
		L = {
			{ t = 0, s = "supportL", pose = "support" },
			{ t = 0.05, s = "tubeLow", pose = "support" },
			{ t = 0.16, s = "tube", pose = "support", e = "out" },
			{ t = 0.2, s = "tube", pose = "support", lift = 0.06 },
			{ t = 0.3, s = "tube", pose = "support" },
			{ t = 0.56, s = "tube", pose = "support" },
			{ t = 0.72, s = "tubeLow", pose = "support", e = "in" },
			{ t = 1, s = "supportL", pose = "support" },
		},
		prop = { id = "rpg", from = 0.05, to = 0.72, fire = 0.05 }, -- fire: warhead hidden from here (visual only). 2026-12-11: the
		-- server launches on the key press (rocket on screen ~0.03 s later), so the tube shows empty from its first frame
	},

	-- Combat Dev (owner 2026-12-11, "like in THE FINALS"): EQUIPPED gadgets. The gun goes fully away and the gadget is
	-- held until it is used (CCClient spends the clip: it plays out from the hold) or put away (the condition ends).
	-- kind "held". Gun-away offset as the RPG clip.
	e_stun = { -- Stun Gun held: aimed one-handed, fires from the hold (lift = recoil), then back to the gun
		dur = 0.7, stow = true, holds = { { at = 0.14, cond = "equipped", forever = true } },
		w = { { t = 0, p = Z, r = Z }, { t = 0.12, p = V(0.3, -0.95, 0.3), r = V(-50, 20, 30), e = "out" }, { t = 0.6, p = V(0.3, -0.95, 0.3), r = V(-50, 20, 30) }, { t = 1, p = Z, r = Z } },
		L = {
			{ t = 0, s = "supportL", pose = "support" },
			{ t = 0.12, s = "aimL", pose = "trigger", e = "out" },
			{ t = 0.14, s = "aimL", pose = "trigger" },
			{ t = 0.2, s = "aimL", pose = "grip", lift = 0.05 },
			{ t = 0.34, s = "aimL", pose = "trigger" },
			{ t = 0.6, s = "aimL", pose = "trigger" },
			{ t = 1, s = "supportL", pose = "support" },
		},
		prop = { id = "stun_gun", from = 0.03, to = 0.72 },
	},
	e_rpg = { -- RPG held on the shoulder (aims with ADS), fires from the hold, then back to the gun
		dur = 1.1, stow = true, holds = { { at = 0.17, cond = "equipped", forever = true } },
		w = { { t = 0, p = Z, r = Z }, { t = 0.12, p = V(0.3, -0.95, 0.3), r = V(-50, 20, 30), e = "out" }, { t = 0.72, p = V(0.3, -0.95, 0.3), r = V(-50, 20, 30) }, { t = 1, p = Z, r = Z } },
		L = {
			{ t = 0, s = "supportL", pose = "support" },
			{ t = 0.05, s = "tubeLow", pose = "support" },
			{ t = 0.16, s = "tube", pose = "support", e = "out" },
			{ t = 0.17, s = "tube", pose = "support" },
			{ t = 0.21, s = "tube", pose = "support", lift = 0.06 },
			{ t = 0.3, s = "tube", pose = "support" },
			{ t = 0.56, s = "tube", pose = "support" },
			{ t = 0.72, s = "tubeLow", pose = "support", e = "in" },
			{ t = 1, s = "supportL", pose = "support" },
		},
		prop = { id = "rpg", from = 0.05, to = 0.72, fire = "spent" }, -- warhead shown until the clip is spent (fired)
	},
	e_det = { -- Remote charge held at the chest: hold A (ready, charge in hand) -> throw -> hold B (empty hand, can
		-- detonate) -> CCClient seeks back to A when another charge is in stock
		dur = 0.8, stow = true,
		holds = { { at = 0.3, cond = "det_ready", forever = true }, { at = 0.6, cond = "equipped", forever = true } },
		w = { { t = 0, p = Z, r = Z }, { t = 0.14, p = V(0.3, -0.95, 0.3), r = V(-50, 20, 30), e = "out" }, { t = 0.75, p = V(0.3, -0.95, 0.3), r = V(-50, 20, 30) }, { t = 1, p = Z, r = Z } },
		L = {
			{ t = 0, s = "supportL", pose = "support" },
			{ t = 0.14, s = "low", pose = "hold" },
			{ t = 0.3, s = "chest", pose = "hold" },
			{ t = 0.38, s = "place", pose = "open", e = "in" },
			{ t = 0.48, s = "place", pose = "relaxed" },
			{ t = 0.6, s = "chest", pose = "hold" },
			{ t = 0.75, s = "chest", pose = "hold" },
			{ t = 1, s = "supportL", pose = "support" },
		},
		prop = { id = "remote_det", from = 0.05, to = 0.37 },
		ev = { { t = 0.36, s = "throw" } },
	},

	e_pad = { -- Jump Pad held at the chest (owner 2026-12-12: equippable): left click throws it down, then back to the gun
		dur = 0.7, stow = true,
		holds = { { at = 0.3, cond = "equipped", forever = true } },
		w = { { t = 0, p = Z, r = Z }, { t = 0.14, p = V(0.3, -0.95, 0.3), r = V(-50, 20, 30), e = "out" }, { t = 0.7, p = V(0.3, -0.95, 0.3), r = V(-50, 20, 30) }, { t = 1, p = Z, r = Z } },
		L = {
			{ t = 0, s = "supportL", pose = "support" },
			{ t = 0.14, s = "low", pose = "hold" },
			{ t = 0.3, s = "chest", pose = "hold" },
			{ t = 0.42, s = "place", pose = "open", e = "in" },
			{ t = 0.55, s = "place", pose = "relaxed" },
			{ t = 1, s = "supportL", pose = "support" },
		},
		prop = { id = "jump_pad", from = 0.05, to = 0.41 },
	},
	e_track = { -- Tracking Grenade held (owner 2026-12-12: equippable): left click throws it, then back to the gun
		dur = 0.7, stow = true,
		holds = { { at = 0.3, cond = "equipped", forever = true } },
		w = { { t = 0, p = Z, r = Z }, { t = 0.14, p = V(0.3, -0.95, 0.3), r = V(-50, 20, 30), e = "out" }, { t = 0.7, p = V(0.3, -0.95, 0.3), r = V(-50, 20, 30) }, { t = 1, p = Z, r = Z } },
		L = {
			{ t = 0, s = "supportL", pose = "support" },
			{ t = 0.14, s = "low", pose = "hold" },
			{ t = 0.3, s = "chest", pose = "hold" },
			{ t = 0.42, s = "place", pose = "open", e = "in" },
			{ t = 0.55, s = "place", pose = "relaxed" },
			{ t = 1, s = "supportL", pose = "support" },
		},
		prop = { id = "tracking_grenade", from = 0.05, to = 0.41 },
	},

	-- abilities
	a_push = { -- Shockwave: palm strike timed to the 0.25 s wind-up
		dur = 0.8, stow = true,
		w = { { t = 0, p = Z, r = Z }, { t = 0.15, p = V(0.08, -0.14, 0.12), r = V(-8, 12, 10) }, { t = 0.34, p = V(0.1, -0.16, 0.2), r = V(-10, 14, 12), e = "out" }, { t = 0.6, p = V(0.08, -0.14, 0.12), r = V(-8, 12, 10) }, { t = 1, p = Z, r = Z } },
		L = {
			{ t = 0, s = "supportL", pose = "support" },
			{ t = 0.2, s = "chest", pose = "open" },
			{ t = 0.31, s = "chest", pose = "open" },
			{ t = 0.38, s = "push", pose = "flat", e = "out" },
			{ t = 0.6, s = "push", pose = "flat" },
			{ t = 1, s = "supportL", pose = "support" },
		},
	},
	a_charge = { -- Rampage charge: weapon pulled in across the chest, held while the charge runs
		dur = 0.5, stow = true, hold = { at = 0.45, cond = "rampage" },
		w = { { t = 0, p = Z, r = Z }, { t = 0.4, p = V(-0.16, -0.1, 0.26), r = V(6, 24, 22), e = "out" }, { t = 0.5, p = V(-0.16, -0.1, 0.26), r = V(6, 24, 22) }, { t = 1, p = Z, r = Z } },
		shake = 0.012,
	},
	a_slam = { -- Rampage slam: weapon up, then driven down
		dur = 0.9, stow = true,
		w = { { t = 0, p = Z, r = Z }, { t = 0.22, p = V(-0.04, 0.14, 0.12), r = V(26, 6, 8), e = "out" }, { t = 0.42, p = V(0, -0.3, 0.02), r = V(-32, 4, -4), e = "in" }, { t = 0.62, p = V(0, -0.2, 0.02), r = V(-20, 4, -2) }, { t = 1, p = Z, r = Z } },
	},
	a_grapple = { -- Grappling Hook: left hand throws, then holds the line while attached
		dur = 0.75, hold = { at = 0.55, cond = "grapple" },
		w = { { t = 0, p = Z, r = Z }, { t = 0.2, p = V(0.06, -0.1, 0.08), r = V(-6, 8, 8) }, { t = 0.55, p = V(0.06, -0.1, 0.08), r = V(-6, 8, 8) }, { t = 1, p = Z, r = Z } },
		L = {
			{ t = 0, s = "supportL", pose = "support" },
			{ t = 0.14, s = "throwBack", pose = "hold" },
			{ t = 0.3, s = "throwFwd", pose = "open", e = "in" },
			{ t = 0.55, s = "rope", pose = "fist" },
			{ t = 0.75, s = "rope", pose = "fist" },
			{ t = 1, s = "supportL", pose = "support" },
		},
	},
}

-- which clip presents which gadget / ability result (CCClient reports these ids)
C.Present = {
	gadget = {
		stun_gun = "g_stun", remote_det = "g_toss", remote_det_hold = "g_detonate", jump_pad = "g_toss",
		tracking_grenade = "g_throw", explosive_mine = "g_place", rpg = "g_rpg",
	},
	ability = { shockwave = "a_push", charge = "a_charge", slam = "a_slam", grapple = "a_grapple" },
	held = { stun_gun = "e_stun", rpg = "e_rpg", remote_det = "e_det", jump_pad = "e_pad", tracking_grenade = "e_track" }, -- Combat Dev: equipped gadgets
}

---------------------------------------------------------------------------------------------------------------- interruption
-- Priority of an action; a new action replaces the current one when Rules allows it. Every change is a cross-fade
-- (FadeIn / FadeOut seconds), so no rule can produce a snap. "reload" is not an action: it is driven by the server's
-- reload progress and is muted while an action plays.
C.FadeIn, C.FadeOut, C.FadeFire = 0.09, 0.12, 0.06
C.Rules = {
	-- current = { new = true (replace) | false (ignore) }
	none = { equip = true, gadget = true, ability = true, unequip = true, held = true },
	equip = { equip = true, gadget = true, ability = true, unequip = true, held = true },
	gadget = { equip = true, gadget = true, ability = true, unequip = true, held = true },
	ability = { equip = true, gadget = false, ability = true, unequip = true, held = true }, -- a running ability is not cut by a gadget
	unequip = { equip = true, gadget = false, ability = false, unequip = false, held = true },
	held = { equip = true, gadget = true, ability = true, unequip = true, held = true }, -- Combat Dev: an equipped gadget
}
-- firing or aiming always wins over these (the weapon returns to ready in FadeFire); held abilities keep playing
C.FireCancels = { equip = true, gadget = true, ability = false, unequip = false, held = false }

---------------------------------------------------------------------------------------------------------------- composition presets
-- Lens: width / height factor of the first-person copy (1 = true size, no distortion). hip: per-weapon offset added
-- to Weapons[id].hip. 1.35 was the Weapon Integration v1 value (never approved). Owner comparison: F6 cycles.
C.Presets = {
	A = { label = "A  true size (lens 1.00)", lens = 1.0, hip = { smg = V(-0.05, -0.04, 0.06), ar = V(-0.06, -0.06, 0.08), lmg = V(-0.07, -0.06, 0.08) } },
	B = { label = "B  mild lens (1.15)", lens = 1.15, hip = { smg = V(-0.02, -0.05, 0.0), ar = V(-0.02, -0.07, 0.0), lmg = V(-0.03, -0.07, 0.0) } },
	C = { label = "C  Integration v1 (lens 1.35)", lens = 1.35, hip = { smg = Z, ar = Z, lmg = Z } },
}
C.PresetOrder = { "A", "B", "C" }
C.DefaultPreset = "B"

-- class look of the sleeves / gloves (native materials, no assets)
-- FIRST-PERSON APPEARANCE (owner addendum 2026-12-05: the hands and arms are never tied to one outfit).
-- The rig is a BODY (skeleton, proportions, skin) plus three independent cosmetic SLOTS. Any glove works with any
-- sleeve and any arm accessory on any body; poses, grips, sockets and clips never read these tables, so a cosmetic can
-- never change finger articulation, wrist alignment, reloads or ability clips. Nothing here is authoritative: hit
-- volumes, movement and combat never see it. The entries below are TEMPORARY LOCAL LOOKS made of native parts (the
-- three class defaults plus bare / short / fingerless examples that prove mixing); they are not production cosmetics.
--   Bodies[class]        scale (class silhouette), skin colour. Future body variants (masculine / feminine, other
--                        base characters) are more entries here with the same bone names and the same Hand layout.
--   Cosmetics.gloves     colour / material; fingers = "full" | "half" (fingerless: last two finger bones show skin) |
--                        "none" (bare hand); back = knuckle plate colour; cuff = wrist band colour
--   Cosmetics.sleeve     colour; cover = how much of the arm it covers from the shoulder: 1 = to the wrist,
--                        0.5 = to the elbow (forearm shows skin), 0 = none; bulk = thickness factor over the arm
--   Cosmetics.arm        forearm accessory: plate colour / material (nil = nothing)
C.Bodies = {
	Light = { scale = 0.96, skin = Color3.fromRGB(214, 170, 140) },
	Medium = { scale = 1.0, skin = Color3.fromRGB(214, 170, 140) },
	Heavy = { scale = 1.1, skin = Color3.fromRGB(214, 170, 140) },
	-- TEST BODY, not a character: arms and hands at the Neto reference's proportions (forearm 0.21 m against this
	-- rig's 0.26 m; she has no hand mesh, so the hand is scaled with the arm). Proves that a smaller body variant runs
	-- the same grips, reloads and clips with no animation change. Select with cosmetics { body = "NetoRef" }.
	NetoRef = { scale = 0.8, skin = Color3.fromRGB(226, 190, 170) },
}
C.Cosmetics = {
	gloves = {
		none = { fingers = "none" },
		light_std = { color = Color3.fromRGB(84, 86, 92), fingers = "full", back = Color3.fromRGB(70, 200, 230), cuff = Color3.fromRGB(70, 200, 230) },
		medium_std = { color = Color3.fromRGB(86, 86, 80), fingers = "full", back = Color3.fromRGB(235, 190, 60), cuff = Color3.fromRGB(235, 190, 60) },
		heavy_std = { color = Color3.fromRGB(84, 78, 72), fingers = "full", back = Color3.fromRGB(235, 120, 50), cuff = Color3.fromRGB(235, 120, 50) },
		fingerless = { color = Color3.fromRGB(58, 58, 62), fingers = "half", cuff = Color3.fromRGB(40, 40, 44) },
	},
	sleeve = {
		none = { cover = 0 },
		light_std = { color = Color3.fromRGB(62, 70, 84), cover = 1, bulk = 1 },
		medium_std = { color = Color3.fromRGB(96, 104, 84), cover = 1, bulk = 1 },
		heavy_std = { color = Color3.fromRGB(104, 86, 70), cover = 1, bulk = 1 },
		short = { color = Color3.fromRGB(70, 74, 82), cover = 0.5, bulk = 1.04 },
	},
	arm = {
		none = {},
		heavy_plate = { plate = Color3.fromRGB(235, 120, 50), material = Enum.Material.Metal },
	},
}
C.DefaultLoadout = {
	NetoRef = { gloves = "none", sleeve = "short", arm = "none" },
	Light = { gloves = "light_std", sleeve = "light_std", arm = "none" },
	Medium = { gloves = "medium_std", sleeve = "medium_std", arm = "none" },
	Heavy = { gloves = "heavy_std", sleeve = "heavy_std", arm = "heavy_plate" },
}

return C
