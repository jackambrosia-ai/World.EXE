--!nonstrict
-- Lobby Character Customization v1: catalogue of bodies, skins and TEMPORARY LOCAL TEST COSMETICS.
-- Every piece here is original placeholder geometry made of native Roblox Parts (blocks, cylinders, balls, wedges):
-- no uploaded mesh, image or animation, nothing derived from the Neto model's geometry, nothing owned, bought or saved.
-- They exist to prove real mixing and matching of independent slots. They are NOT production clothing.
--
-- item = {
--   id = "<slot>.<name>" (stable), slot, name, temp = true,
--   colorways = { { name, primary = Color3, accent = Color3, fp = { ... }? } },
--   pieces = { { attach = R15 part, shape = "Block"|"Ball"|"Cylinder"|"Wedge", size = Vector3, cf = CFrame (in the
--               attach part's frame: +Y up, -Z front, +X the character's right), color = "primary"|"accent"|Color3,
--               material = Enum.Material?, neon = boolean? } },
--   hides = { region ids }?         body regions the item would cover (AppearanceSchema.Regions)
--   conflicts = { item id | "slot:<slotId>" }?   cannot be worn together (checked both ways)
--   bodies = { body ids }?          only for these base bodies (nil = all)
--   fp = { gloves|sleeve|arm = id }?  what the first-person rig shows for it (ids of PR #30 FPAnimConfig.Cosmetics);
--                                     a colourway may carry its own fp table. fpNote = text when it is not shown yet.
-- }
-- Session 3's original pieces (if delivered) are merged from the optional sibling module CosmeticPiecesS3.
local C = {}

local rgb = Color3.fromRGB
-- stable colourway id from its first name ("GRAPHITE" -> "graphite"). The id is frozen from then on: renaming the
-- display name later must not change it (give the colourway an explicit id before renaming).
function C.slug(name: string): string
	return (string.gsub(string.lower(name), "[^%w]+", "_"))
end
local function cf(x, y, z, rx, ry, rz)
	return CFrame.new(x, y, z) * CFrame.Angles(math.rad(rx or 0), math.rad(ry or 0), math.rad(rz or 0))
end
local function P(attach, shape, sx, sy, sz, at, color, extra)
	local p = { attach = attach, shape = shape, size = Vector3.new(sx, sy, sz), cf = at, color = color or "primary" }
	for k, v in pairs(extra or {}) do p[k] = v end
	return p
end
-- the same pieces on both sides: `left` is written for the Left* part, the Right* copy is mirrored in X
local function both(list)
	local out = {}
	for _, p in ipairs(list) do
		table.insert(out, p)
		local q = table.clone(p)
		q.attach = string.gsub(p.attach, "^Left", "Right")
		local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = p.cf:GetComponents()
		q.cf = CFrame.new(-x, y, z, r00, -r01, -r02, -r10, r11, r12, -r20, r21, r22)
		table.insert(out, q)
	end
	return out
end
-- n blocks around a circle in the attach part's XZ plane (a ring / band)
local function ring(attach, n, rx, rz, y, h, t, color, extra)
	local out = {}
	for i = 0, n - 1 do
		local a = i / n * math.pi * 2
		local x, z = math.cos(a) * rx, math.sin(a) * rz
		local nx, nz = math.cos(a + math.pi * 2 / n) * rx, math.sin(a + math.pi * 2 / n) * rz
		local len = math.sqrt((nx - x) ^ 2 + (nz - z) ^ 2) * 1.12
		local yaw = math.atan2(-(math.sin(a) * rx), math.cos(a) * rz) -- tangent heading
		table.insert(out, P(attach, "Block", len, h, t, CFrame.new(x, y, z) * CFrame.Angles(0, -a + math.pi / 2, 0), color, extra))
		local _ = yaw
	end
	return out
end
local function join(...)
	local out = {}
	for _, l in ipairs({ ... }) do
		for _, p in ipairs(l) do table.insert(out, p) end
	end
	return out
end

local NEON = { material = Enum.Material.Neon }
local METAL = { material = Enum.Material.Metal }
local DARK, STEEL = rgb(26, 30, 36), rgb(96, 104, 112)

-------------------------------------------------------------------------------------------------------------- bodies
-- A body = skeleton, proportions and attachment frames. Class (Light / Medium / Heavy) is NOT stored here.
-- fit = which fitted variant of a cosmetic the body wears (AppearanceSchema.variant). presentation and frame are
-- descriptive only. pending = listed in the menu but not selectable until its display mesh exists and is approved.
C.DefaultBody = "neto_ref"
C.Bodies = {
	-- Modular Character Foundation v1 (owner directive 2026-12-06): the two original default characters, Medium frame.
	-- Rows only: display meshes come from Session 3 and need the owner's approval before any upload.
	fem_medium = { id = "fem_medium", name = "FEMININE // MEDIUM", presentation = "feminine", frame = "medium", fit = "f", fpBody = "Medium", pending = true,
		note = "Original WORLD.EXE default character. Local development; display mesh not integrated yet." },
	masc_medium = { id = "masc_medium", name = "MASCULINE // MEDIUM", presentation = "masculine", frame = "medium", fit = "m", fpBody = "Medium", pending = true,
		note = "Original WORLD.EXE default character. Local development; display mesh not integrated yet." },
	neto_ref = {
		id = "neto_ref", name = "REFERENCE // NETO", fit = "neto",
		note = "Credited reference display (Neto model created by @evanciao). Local prototype only. Not a production WORLD.EXE body.",
		rig = "NetoRigData", -- R15 joint layout used for attachment frames
		fpBody = "NetoRef", -- PR #30 FPAnimConfig.Bodies entry with the matching arm proportions
	},
}
C.DefaultSkin = "skin.default"
C.Skins = {
	["skin.default"] = { id = "skin.default", name = "DEFAULT", note = "The reference display's own baked texture." },
}

--------------------------------------------------------------------------------------------------------------- items
local CYAN, AMBER, EMBER, VIOLET = rgb(46, 232, 222), rgb(255, 172, 72), rgb(235, 120, 50), rgb(170, 110, 255)
local function ways(list) -- { {name, primary, accent, fp?} }
	local out = {}
	for _, w in ipairs(list) do table.insert(out, { id = C.slug(w[1]), name = w[1], primary = w[2], accent = w[3], fp = w[4] }) end
	return out
end

local ITEMS = {
	------------------------------------------------------------------------------------------------------ headwear
	{ id = "headwear.halo_uplink", slot = "headwear", name = "HALO // UPLINK", temp = true,
		colorways = ways({ { "CYAN", DARK, CYAN }, { "AMBER", DARK, AMBER }, { "VIOLET", DARK, VIOLET } }),
		pieces = join(ring("Head", 12, 0.56, 0.56, 0.86, 0.05, 0.05, "accent", NEON), {
			P("Head", "Block", 0.06, 0.34, 0.06, cf(0, 0.7, 0.5, -18), "primary", METAL),
			P("Head", "Block", 0.16, 0.08, 0.1, cf(0, 0.55, 0.52), "primary", METAL),
		}) },
	{ id = "headwear.cap_signal", slot = "headwear", name = "CAP // SIGNAL", temp = true, hides = { "hair_top" },
		colorways = ways({ { "NAVY", rgb(30, 44, 66), CYAN }, { "CHARCOAL", rgb(48, 50, 56), AMBER }, { "BONE", rgb(206, 200, 186), rgb(40, 44, 52) } }),
		pieces = {
			P("Head", "Cylinder", 0.34, 1.16, 1.16, cf(0, 0.5, 0.04, 0, 0, 90)),
			P("Head", "Cylinder", 0.12, 1.0, 1.0, cf(0, 0.71, 0.04, 0, 0, 90)),
			P("Head", "Block", 0.8, 0.05, 0.5, cf(0, 0.36, -0.72, -8)),
			P("Head", "Block", 0.3, 0.12, 0.03, cf(0, 0.5, -0.56), "accent", NEON),
		} },
	{ id = "headwear.cans_static", slot = "headwear", name = "CANS // STATIC", temp = true,
		colorways = ways({ { "GRAPHITE", rgb(40, 42, 48), CYAN }, { "EMBER", rgb(52, 40, 36), EMBER } }),
		pieces = join(both({
			P("LeftHead", "Cylinder", 0.14, 0.38, 0.38, cf(-0.58, -0.14, 0.04)),
			P("LeftHead", "Cylinder", 0.03, 0.24, 0.24, cf(-0.66, -0.14, 0.04), "accent", NEON),
			P("LeftHead", "Block", 0.05, 0.66, 0.1, cf(-0.6, 0.32, 0.04, 0, 0, -8)),
		}), { P("Head", "Block", 1.12, 0.06, 0.12, cf(0, 0.66, 0.04)) }) },
	------------------------------------------------------------------------------------------------------ face_acc
	{ id = "face_acc.visor_glassline", slot = "face_acc", name = "VISOR // GLASSLINE", temp = true,
		colorways = ways({ { "CYAN", DARK, CYAN }, { "AMBER", DARK, AMBER } }),
		pieces = join({ P("Head", "Block", 0.76, 0.1, 0.05, cf(0, -0.17, -0.47), "accent", { material = Enum.Material.Neon, transparency = 0.3 }),
			P("Head", "Block", 0.82, 0.035, 0.08, cf(0, -0.1, -0.46), "primary", METAL) }, both({
			P("LeftHead", "Block", 0.035, 0.05, 0.5, cf(-0.41, -0.13, -0.22), "primary", METAL) })) },
	{ id = "face_acc.mask_null", slot = "face_acc", name = "MASK // NULL", temp = true, hides = { "face_lower" },
		colorways = ways({ { "BLACK", rgb(22, 24, 28), CYAN }, { "BONE", rgb(210, 204, 190), EMBER } }),
		pieces = {
			P("Head", "Block", 0.5, 0.22, 0.12, cf(0, -0.44, -0.41)),
			P("Head", "Wedge", 0.5, 0.1, 0.12, cf(0, -0.28, -0.41, 0, 180, 0)),
			P("Head", "Cylinder", 0.04, 0.1, 0.1, cf(-0.16, -0.45, -0.48, 0, 90, 0), "accent", NEON),
			P("Head", "Cylinder", 0.04, 0.1, 0.1, cf(0.16, -0.45, -0.48, 0, 90, 0), "accent", NEON),
		} },
	{ id = "face_acc.shield_full", slot = "face_acc", name = "SHIELD // FULL", temp = true, hides = { "face_upper", "face_lower" },
		conflicts = { "headwear.cap_signal" }, -- the cap's brim sits where the shield is
		colorways = ways({ { "SMOKE", rgb(30, 40, 48), CYAN }, { "AMBER", rgb(60, 44, 24), AMBER } }),
		pieces = {
			P("Head", "Block", 0.78, 0.72, 0.03, cf(0, -0.2, -0.52, 4), "accent", { material = Enum.Material.SmoothPlastic, transparency = 0.72 }),
			P("Head", "Block", 0.84, 0.05, 0.08, cf(0, 0.18, -0.49), "primary", METAL),
			P("Head", "Block", 0.5, 0.025, 0.035, cf(0, 0.18, -0.535), "accent", NEON),
		} },
	--------------------------------------------------------------------------------------------------------- upper
	{ id = "upper.sleeves_flare", slot = "outerwear", name = "SLEEVES // FLARE", temp = true, hides = { "arms_upper", "arms_lower" },
		colorways = ways({ { "SIGNAL", rgb(62, 70, 84), CYAN, { sleeve = "light_std" } }, { "FIELD", rgb(96, 104, 84), AMBER, { sleeve = "medium_std" } },
			{ "EMBER", rgb(104, 86, 70), EMBER, { sleeve = "heavy_std" } } }),
		fp = { sleeve = "light_std" },
		pieces = both({
			P("LeftUpperArm", "Cylinder", 0.74, 0.4, 0.4, cf(0, 0, 0, 0, 0, 90)),
			P("LeftLowerArm", "Cylinder", 0.8, 0.36, 0.36, cf(0, 0.02, 0, 0, 0, 90)),
			P("LeftLowerArm", "Cylinder", 0.07, 0.4, 0.4, cf(0, -0.36, 0, 0, 0, 90), "accent"),
		}) },
	{ id = "upper.sleeves_crop", slot = "outerwear", name = "SLEEVES // CROP", temp = true, hides = { "arms_upper" },
		colorways = ways({ { "SLATE", rgb(70, 74, 82), CYAN }, { "BONE", rgb(200, 196, 184), EMBER } }),
		fp = { sleeve = "short" },
		pieces = both({
			P("LeftUpperArm", "Cylinder", 0.6, 0.42, 0.42, cf(0, 0.07, 0, 0, 0, 90)),
			P("LeftUpperArm", "Cylinder", 0.06, 0.45, 0.45, cf(0, -0.24, 0, 0, 0, 90), "accent"),
		}) },
	{ id = "upper.vest_uplink", slot = "outerwear", name = "VEST // UPLINK", temp = true, hides = { "torso" },
		colorways = ways({ { "NAVY", rgb(28, 40, 58), CYAN }, { "OLIVE", rgb(72, 80, 58), AMBER } }),
		fp = { sleeve = "none" },
		pieces = join({
			P("UpperTorso", "Block", 0.6, 0.4, 0.07, cf(0, -0.12, -0.37)),
			P("UpperTorso", "Block", 0.64, 0.52, 0.07, cf(0, -0.06, 0.36)),
			P("UpperTorso", "Block", 0.22, 0.15, 0.06, cf(-0.15, -0.16, -0.42), DARK),
			P("UpperTorso", "Block", 0.22, 0.15, 0.06, cf(0.15, -0.16, -0.42), DARK),
			P("UpperTorso", "Block", 0.3, 0.03, 0.02, cf(0, 0.02, -0.41), "accent", NEON),
		}, both({
			P("LeftUpperTorso", "Block", 0.1, 0.07, 0.76, cf(-0.24, 0.42, 0)),
			P("LeftUpperTorso", "Block", 0.1, 0.62, 0.05, cf(-0.24, 0.14, -0.36)),
			P("LeftUpperTorso", "Block", 0.06, 0.28, 0.74, cf(-0.4, -0.14, 0), DARK),
		})) },
	--------------------------------------------------------------------------------------------------------- lower
	{ id = "lower.guards_knee", slot = "lower", name = "GUARDS // KNEE", temp = true, hides = { "legs_lower" },
		colorways = ways({ { "GRAPHITE", rgb(44, 48, 54), CYAN }, { "EMBER", rgb(60, 48, 42), EMBER } }),
		pieces = both({
			P("LeftLowerLeg", "Block", 0.34, 0.36, 0.09, cf(0, 0.6, -0.27, -6)),
			P("LeftLowerLeg", "Wedge", 0.34, 0.16, 0.09, cf(0, 0.34, -0.27, 180, 0, 0)),
			P("LeftLowerLeg", "Block", 0.2, 0.03, 0.02, cf(0, 0.68, -0.32, -6), "accent", NEON),
			P("LeftLowerLeg", "Block", 0.46, 0.05, 0.44, cf(0, 0.72, 0), DARK),
		}) },
	{ id = "lower.rig_thigh", slot = "lower", name = "RIG // THIGH", temp = true,
		colorways = ways({ { "BLACK", rgb(28, 30, 34), CYAN }, { "OLIVE", rgb(74, 80, 60), AMBER } }),
		pieces = {
			P("RightUpperLeg", "Block", 0.7, 0.08, 0.72, cf(0, 0.3, 0)),
			P("RightUpperLeg", "Block", 0.7, 0.08, 0.72, cf(0, -0.1, 0)),
			P("RightUpperLeg", "Block", 0.14, 0.52, 0.34, cf(0.38, 0.08, -0.04)),
			P("RightUpperLeg", "Block", 0.04, 0.1, 0.22, cf(0.46, 0.22, -0.04), "accent", NEON),
		} },
	-------------------------------------------------------------------------------------------------------- gloves
	{ id = "gloves.standard", slot = "gloves", name = "GLOVES // STANDARD", temp = true, hides = { "hands" },
		colorways = ways({ { "SIGNAL", rgb(84, 86, 92), rgb(70, 200, 230), { gloves = "light_std" } }, { "FIELD", rgb(86, 86, 80), rgb(235, 190, 60), { gloves = "medium_std" } },
			{ "EMBER", rgb(84, 78, 72), rgb(235, 120, 50), { gloves = "heavy_std" } } }),
		fp = { gloves = "light_std" },
		pieces = both({
			P("LeftHand", "Block", 0.24, 0.4, 0.3, cf(0, -0.02, 0)),
			P("LeftHand", "Block", 0.27, 0.07, 0.33, cf(0, 0.17, 0), "accent"),
			P("LeftHand", "Block", 0.04, 0.16, 0.16, cf(-0.13, -0.04, 0), "accent"),
		}) },
	{ id = "gloves.fingerless", slot = "gloves", name = "GLOVES // FINGERLESS", temp = true,
		colorways = ways({ { "BLACK", rgb(58, 58, 62), rgb(40, 40, 44) } }),
		fp = { gloves = "fingerless" },
		pieces = both({
			P("LeftHand", "Block", 0.24, 0.24, 0.3, cf(0, 0.06, 0)),
			P("LeftHand", "Block", 0.27, 0.06, 0.33, cf(0, 0.17, 0), "accent"),
		}) },
	------------------------------------------------------------------------------------------------------ footwear
	{ id = "footwear.runners_grid", slot = "footwear", name = "RUNNERS // GRID", temp = true, hides = { "feet" },
		colorways = ways({ { "WHITE", rgb(214, 220, 222), CYAN }, { "BLACK", rgb(30, 32, 36), AMBER }, { "VIOLET", rgb(70, 56, 110), rgb(226, 220, 255) } }),
		pieces = both({
			P("LeftFoot", "Block", 0.5, 0.14, 0.98, cf(0, -0.14, -0.04), "accent"),
			P("LeftFoot", "Block", 0.46, 0.26, 0.9, cf(0, 0.05, -0.02)),
			P("LeftFoot", "Wedge", 0.46, 0.2, 0.3, cf(0, 0.02, -0.56, 0, 180, 0)),
			P("LeftFoot", "Block", 0.48, 0.05, 0.3, cf(0, 0.1, -0.1), "accent", NEON),
		}) },
	{ id = "footwear.boots_nightshift", slot = "footwear", name = "BOOTS // NIGHTSHIFT", temp = true, hides = { "feet" },
		colorways = ways({ { "BLACK", rgb(26, 28, 32), STEEL }, { "RUST", rgb(86, 56, 40), rgb(40, 36, 34) } }),
		pieces = both({
			P("LeftFoot", "Block", 0.54, 0.22, 1.02, cf(0, -0.16, -0.04), "accent"),
			P("LeftFoot", "Block", 0.5, 0.34, 0.92, cf(0, 0.1, -0.02)),
			P("LeftFoot", "Block", 0.52, 0.2, 0.3, cf(0, 0.02, -0.4), "accent", METAL),
			P("LeftFoot", "Block", 0.5, 0.3, 0.5, cf(0, 0.36, 0.14)),
		}) },
	---------------------------------------------------------------------------------------------------------- back
	{ id = "back.pack_courier", slot = "back", name = "PACK // COURIER", temp = true,
		colorways = ways({ { "NAVY", rgb(30, 42, 60), CYAN }, { "OLIVE", rgb(74, 82, 60), AMBER }, { "BONE", rgb(204, 198, 184), EMBER } }),
		pieces = {
			P("UpperTorso", "Block", 0.56, 0.68, 0.24, cf(0, -0.16, 0.46)),
			P("UpperTorso", "Block", 0.6, 0.2, 0.27, cf(0, 0.12, 0.46), DARK),
			P("UpperTorso", "Block", 0.34, 0.22, 0.07, cf(0, -0.3, 0.6), DARK),
			P("UpperTorso", "Block", 0.4, 0.03, 0.02, cf(0, -0.02, 0.6), "accent", NEON),
			P("UpperTorso", "Block", 0.07, 0.8, 0.05, cf(-0.22, 0.0, -0.34), DARK),
			P("UpperTorso", "Block", 0.07, 0.8, 0.05, cf(0.22, 0.0, -0.34), DARK),
		} },
	{ id = "back.antenna_relay", slot = "back", name = "ANTENNA // RELAY", temp = true,
		conflicts = { "back.pack_courier" },
		colorways = ways({ { "CYAN", STEEL, CYAN }, { "EMBER", STEEL, EMBER } }),
		pieces = {
			P("UpperTorso", "Block", 0.44, 0.36, 0.16, cf(0, 0.12, 0.42), DARK),
			P("UpperTorso", "Cylinder", 1.3, 0.035, 0.035, cf(-0.14, 0.9, 0.46, 0, 0, 84), "primary", METAL),
			P("UpperTorso", "Cylinder", 0.9, 0.035, 0.035, cf(0.14, 0.7, 0.46, 0, 0, 96), "primary", METAL),
			P("UpperTorso", "Ball", 0.09, 0.09, 0.09, cf(-0.07, 1.55, 0.46), "accent", NEON),
			P("UpperTorso", "Ball", 0.07, 0.07, 0.07, cf(0.09, 1.15, 0.46), "accent", NEON),
			P("UpperTorso", "Block", 0.2, 0.05, 0.03, cf(0, 0.14, 0.51), "accent", NEON),
		} },
	------------------------------------------------------------------------------------------------------- arm_acc
	{ id = "arm_acc.bracer_ember", slot = "arm_acc", name = "BRACER // PLATE", temp = true,
		colorways = ways({ { "EMBER", rgb(235, 120, 50), DARK }, { "STEEL", rgb(150, 158, 166), DARK } }),
		fp = { arm = "heavy_plate" }, fpNote = "First person shows the plate in its PR #30 colour (ember).",
		pieces = both({
			P("LeftLowerArm", "Block", 0.1, 0.44, 0.3, cf(-0.17, 0.02, 0), "primary", METAL),
			P("LeftLowerArm", "Block", 0.36, 0.06, 0.36, cf(0, 0.2, 0), "accent"),
			P("LeftLowerArm", "Block", 0.36, 0.06, 0.36, cf(0, -0.16, 0), "accent"),
		}) },
	{ id = "arm_acc.terminal_wrist", slot = "arm_acc", name = "TERMINAL // WRIST", temp = true,
		colorways = ways({ { "CYAN", rgb(34, 38, 44), CYAN }, { "AMBER", rgb(34, 38, 44), AMBER } }),
		fp = { arm = "none" }, fpNote = "Not shown in first person yet (no matching slot entry in PR #30).",
		pieces = {
			P("LeftLowerArm", "Block", 0.14, 0.4, 0.3, cf(-0.17, -0.12, 0)),
			P("LeftLowerArm", "Block", 0.03, 0.3, 0.22, cf(-0.25, -0.12, 0), "accent", NEON),
			P("LeftLowerArm", "Block", 0.34, 0.06, 0.34, cf(0, 0.05, 0)),
			P("LeftLowerArm", "Block", 0.34, 0.06, 0.34, cf(0, -0.3, 0)),
		} },
	--------------------------------------------------------------------------------------------------------- waist
	{ id = "waist.belt_cargo", slot = "waist", name = "BELT // CARGO", temp = true,
		colorways = ways({ { "BLACK", rgb(30, 32, 36), CYAN }, { "TAN", rgb(150, 124, 90), rgb(40, 40, 44) } }),
		pieces = join(ring("LowerTorso", 10, 0.62, 0.44, 0.12, 0.14, 0.06), {
			P("LowerTorso", "Block", 0.2, 0.18, 0.05, cf(0, 0.12, -0.47), "accent", METAL),
			P("LowerTorso", "Block", 0.2, 0.3, 0.16, cf(-0.5, 0.02, -0.26, 0, 30, 0)),
			P("LowerTorso", "Block", 0.22, 0.34, 0.16, cf(0.54, 0.0, -0.2, 0, -30, 0)),
			P("LowerTorso", "Block", 0.2, 0.04, 0.02, cf(0.54, 0.1, -0.3, 0, -30, 0), "accent", NEON),
		}) },
	{ id = "waist.sling_hip", slot = "waist", name = "SLING // HIP PACK", temp = true,
		colorways = ways({ { "NAVY", rgb(30, 44, 64), CYAN }, { "VIOLET", rgb(70, 56, 110), rgb(226, 220, 255) } }),
		pieces = join(ring("LowerTorso", 10, 0.61, 0.43, 0.05, 0.08, 0.05, DARK), {
			P("LowerTorso", "Block", 0.5, 0.3, 0.22, cf(-0.34, -0.06, -0.48, 0, 20, 8)),
			P("LowerTorso", "Block", 0.3, 0.04, 0.02, cf(-0.34, 0.02, -0.6, 0, 20, 8), "accent", NEON),
		}) },
}

-- "LeftHead" / "LeftUpperTorso" in the tables above are only markers for both(): they resolve to the centre part
local function fix(name)
	if name == "LeftHead" or name == "RightHead" then return "Head" end
	if name == "LeftUpperTorso" or name == "RightUpperTorso" then return "UpperTorso" end
	return name
end

-- sample outfits (built-in, read-only): original temporary combinations that prove mixing across slots
C.Samples = {
	{ name = "SIGNAL RUNNER", text = "v1|neto_ref|skin.default|headwear=headwear.halo_uplink#1;face_acc=face_acc.visor_glassline#1;upper=upper.sleeves_flare#1;gloves=gloves.standard#1;footwear=footwear.runners_grid#1;back=back.antenna_relay#1;arm_acc=arm_acc.terminal_wrist#1;waist=waist.sling_hip#1" },
	{ name = "NIGHT COURIER", text = "v1|neto_ref|skin.default|headwear=headwear.cap_signal#2;face_acc=face_acc.mask_null#1;upper=upper.sleeves_crop#1;lower=lower.rig_thigh#1;gloves=gloves.fingerless#1;footwear=footwear.boots_nightshift#1;back=back.pack_courier#2;waist=waist.belt_utility#1" },
	{ name = "EMBER TECH", text = "v1|neto_ref|skin.default|headwear=headwear.cans_static#2;face_acc=face_acc.shield_full#2;upper=upper.vest_uplink#2;lower=lower.guards_knee#2;gloves=gloves.standard#3;footwear=footwear.runners_grid#2;arm_acc=arm_acc.bracer_ember#1;waist=waist.belt_utility#2" },
}

C.Items, C.BySlot = {}, {}
local function add(item, source)
	if C.Items[item.id] then return end
	for _, p in ipairs(item.pieces or {}) do p.attach = fix(p.attach) end
	item.source = source
	C.Items[item.id] = item
	C.BySlot[item.slot] = C.BySlot[item.slot] or {}
	table.insert(C.BySlot[item.slot], item)
end
for _, it in ipairs(ITEMS) do add(it, "S1") end

-- Fit corrections from the mesh fit check (CosmeticFitCheck, 2026-12-06), kept as data so the item tables stay readable.
-- back: rear pieces moved off the hair. seated: offset (attach-part frame) blended in by the seat weight, so a pouch
-- slides clear of the forearm / thigh in the chair instead of being hidden.
local BACK = { ["back.pack_courier"] = 0.07, ["back.antenna_relay"] = 0.10 }
for id, dz in pairs(BACK) do
	for _, p in ipairs(C.Items[id].pieces) do
		if p.cf.Position.Z > 0.2 then p.cf = CFrame.new(0, 0, dz) * p.cf end
	end
end
local SEATED = {
	["waist.belt_cargo"] = { [13] = Vector3.new(0, -0.10, 0), [14] = Vector3.new(0, -0.10, 0) },
	["waist.sling_hip"] = { [11] = Vector3.new(-0.30, -0.30, -0.20), [12] = Vector3.new(-0.30, -0.30, -0.20) },
	["lower.rig_thigh"] = { [3] = Vector3.new(0.10, -0.20, 0.10), [4] = Vector3.new(0.10, -0.20, 0.10) },
}
for id, set in pairs(SEATED) do
	for index, d in pairs(set) do
		local p = C.Items[id].pieces[index]
		p.seated = CFrame.new(d) * p.cf
	end
end

-- optional: Session 3's original pieces in plain-data form (numbers / strings only) are converted and merged here
local extra = script.Parent:FindFirstChild("CosmeticPiecesS3")
if extra then
	local ok, list = pcall(require, extra)
	if ok and type(list) == "table" then
		local function v3(t) return Vector3.new(t[1], t[2], t[3]) end
		local function c3(t) return if type(t) == "table" then rgb(t[1], t[2], t[3]) else t end
		for _, src in ipairs(list) do
			local item = { id = src.id, slot = if src.slot == "upper" then "outerwear" else src.slot, name = src.name, temp = true, hides = src.hides, conflicts = src.conflicts, fp = src.fp, fpNote = src.fpNote, colorways = {}, pieces = {} }
			for _, w in ipairs(src.colorways or {}) do
				table.insert(item.colorways, { id = w.id or C.slug(w.name), name = w.name, primary = c3(w.primary), accent = c3(w.accent), fp = w.fp })
			end
			for _, p in ipairs(src.pieces or {}) do
				local r = p.rot or { 0, 0, 0 }
				table.insert(item.pieces, { attach = p.attach, shape = p.shape, size = v3(p.size), cf = cf(p.pos[1], p.pos[2], p.pos[3], r[1], r[2], r[3]), color = c3(p.color),
					material = if p.neon then Enum.Material.Neon elseif p.material then Enum.Material[p.material] else nil, transparency = p.transparency,
					-- optional pose-dependent attachment: the offset used in the seated lobby pose (same frame as pos / rot)
					-- seated.size = size used while seated (a strap shortened where the thigh comes up); seated.hide = documented
					-- visibility exception for a single piece that cannot be seated on the prototype rig
					seated = if p.seated and p.seated.pos then cf(p.seated.pos[1], p.seated.pos[2], p.seated.pos[3], (p.seated.rot or r)[1], (p.seated.rot or r)[2], (p.seated.rot or r)[3]) else nil,
					seatedSize = if p.seated and p.seated.size then v3(p.seated.size) else nil,
					seatedHide = if p.seated and p.seated.hide then true else nil })
			end
			if item.id and item.slot and #item.pieces > 0 and #item.colorways > 0 then add(item, "S3") end
		end
	else
		warn("[Catalog] CosmeticPiecesS3 could not be read: " .. tostring(list))
	end
end
-- Modular Character Foundation v1: default outfit items (data rows; fitted geometry arrives from Session 3)
local mcf = script.Parent:FindFirstChild("CosmeticDefaultsMCF")
if mcf then
	local ok, list = pcall(require, mcf)
	if ok and type(list) == "table" then
		for _, it in ipairs(list) do add(it, "MCF") end
	else
		warn("[Catalog] CosmeticDefaultsMCF could not be read: " .. tostring(list))
	end
end
-- Standardized head benchmark: independent facial-feature rows (data only)
local bench = script.Parent:FindFirstChild("CosmeticFaceBench")
if bench then
	local ok, list = pcall(require, bench)
	if ok and type(list) == "table" then
		for _, it in ipairs(list) do add(it, "FACE_BENCH") end
	else
		warn("[Catalog] CosmeticFaceBench could not be read: " .. tostring(list))
	end
end
-- Card faces (Modular Character Foundation v2): one image per card and state (data only)
local cards = script.Parent:FindFirstChild("CosmeticFaceCards")
if cards then
	local ok, list = pcall(require, cards)
	if ok and type(list) == "table" then
		for _, it in ipairs(list) do add(it, "FACE_CARDS") end
	else
		warn("[Catalog] CosmeticFaceCards could not be read: " .. tostring(list))
	end
end
-- Original card faces by Session 3 ("vesper"): one image per card and state (data only)
local vesper = script.Parent:FindFirstChild("CosmeticFaceVesper")
if vesper then
	local ok, list = pcall(require, vesper)
	if ok and type(list) == "table" then
		for _, it in ipairs(list) do add(it, "FACE_VESPER") end
	else
		warn("[Catalog] CosmeticFaceVesper could not be read: " .. tostring(list))
	end
end
for _, list in pairs(C.BySlot) do
	table.sort(list, function(a, b) return a.name < b.name end)
end
-- every colourway has a stable id that is unique inside its item
for id, item in pairs(C.Items) do
	local seen = {}
	for _, w in ipairs(item.colorways or {}) do
		w.id = w.id or C.slug(w.name or "default")
		if seen[w.id] then warn("[Catalog] " .. id .. ": colourway id " .. w.id .. " is used twice") end
		seen[w.id] = true
	end
	item.availability = item.availability or (if item.temp then "test" else "default")
end

return C
