--!nonstrict
-- Modular Character Foundation v1 (owner directive 2026-12-06): the STARTER collection as catalog rows.
-- These are DATA ROWS ONLY. The fitted geometry is being modelled by Session 3 from the two owner-approved concept
-- sheets and is not integrated: every fitted variant below has `pending = true` and an empty piece list, so the rows
-- can be validated, serialised and grouped into collections, but nothing is drawn and nothing was uploaded.
--
-- One logical item id per cosmetic. `fits` holds the fitted variant per body fit ("f" = feminine Medium, "m" =
-- masculine Medium). A player who has the item has it for every body it fits.
--   variant = { mesh = <source object name in the Blender file>, pieces = {}, hides = { regions }?, pending = true }
-- Item and colourway ids are proposals until Session 3 confirms the piece list; once used they are never renamed.
local rgb = Color3.fromRGB
local CHARCOAL, LAVENDER, WHITE = rgb(48, 44, 56), rgb(150, 118, 200), rgb(232, 228, 236)
local BONE, OLIVE, BLACK = rgb(214, 204, 196), rgb(104, 118, 84), rgb(30, 28, 34)

--
-- MCF v2 (2026-12-07): Session 3 delivered the geometry (local Blender sources, nothing uploaded). Each variant now
-- also names its source object(s) in the body file (`objects`), and `hides` follows Session 3's garment manifest
-- (MCF_v2_garment_manifest.json r1). The rows stay `pending`: there are no asset ids, so the game cannot draw them
-- yet. A local zero-upload test renderer reads `objects` and `hides` from these rows.
local function fits(id, hidesF, hidesM, objF, objM)
	return {
		f = { mesh = id .. "__f", objects = objF, pieces = {}, hides = hidesF, pending = true },
		m = { mesh = id .. "__m", objects = objM, pieces = {}, hides = hidesM or hidesF, pending = true },
	}
end
local function way(id, name, primary, accent, trim, extra)
	local w = { id = id, name = name, primary = primary, accent = accent, trim = trim }
	for k, v in pairs(extra or {}) do w[k] = v end
	return w
end
local STARTER = "collection.starter"

return {
	-- facial appearance: one per character; the face is complete under the mask
	{ id = "face.starter_f", slot = "face", name = "FACE // STARTER F", availability = "default", collection = STARTER, bodies = { "fem_medium" },
		colorways = { way("violet", "VIOLET EYES", rgb(236, 208, 196), rgb(120, 96, 176)) }, fits = { f = { mesh = "face.starter_f__f", pieces = {}, pending = true } } },
	{ id = "face.starter_m", slot = "face", name = "FACE // STARTER M", availability = "default", collection = STARTER, bodies = { "masc_medium" },
		colorways = { way("violet", "VIOLET EYES", rgb(236, 208, 196), rgb(120, 96, 176)) }, fits = { m = { mesh = "face.starter_m__m", pieces = {}, pending = true } } },
	-- hair: replaceable without replacing the head. Rigid on HairAttachment and shared by every head that keeps the
	-- standard cranium (head conventions v1, 2026-12-06), so these rows have no fitted variants.
	{ id = "hair.starter_spike_tail", slot = "hair", name = "HAIR // SPIKE TAIL", availability = "default", collection = STARTER,
		colorways = { way("ash", "ASH", rgb(206, 196, 200), rgb(120, 96, 176)), way("ink", "INK", BLACK, LAVENDER) },
		mesh = "hair.starter_spike_tail", objects = { "Hair_vesper_F" }, attach = "HairAttachment", pieces = {}, hides = { "hair_top", "hair_back" } },
	{ id = "hair.starter_spike_crop", slot = "hair", name = "HAIR // SPIKE CROP", availability = "default", collection = STARTER,
		colorways = { way("ash", "ASH", rgb(206, 196, 200), rgb(120, 96, 176)), way("ink", "INK", BLACK, LAVENDER) },
		mesh = "hair.starter_spike_crop", objects = { "Hair_vesper_M" }, attach = "HairAttachment", pieces = {}, hides = { "hair_top", "hair_back" } },
	{ id = "hair_acc.x_clip", slot = "hair_acc", name = "CLIP // X", availability = "default", collection = STARTER,
		colorways = { way("lavender", "LAVENDER", LAVENDER, LAVENDER), way("white", "WHITE", WHITE, WHITE) }, fits = fits("hair_acc.x_clip", nil, nil, { "HairClip_vesper_F" }, { "HairClip_vesper_M" }) },
	{ id = "ear_acc.starter_stud", slot = "ear_acc", name = "STUD // STARTER", availability = "default", collection = STARTER,
		colorways = { way("lavender", "LAVENDER", LAVENDER, LAVENDER), way("white", "WHITE", WHITE, WHITE) }, fits = fits("ear_acc.starter_stud") },
	-- mask: independently removable
	{ id = "face_acc.starter_mask", slot = "face_acc", name = "MASK // STARTER", availability = "default", collection = STARTER,
		colorways = { way("charcoal", "CHARCOAL", CHARCOAL, CHARCOAL), way("white", "WHITE", WHITE, WHITE) }, fits = fits("face_acc.starter_mask", { "face_lower" }, nil, { "Mask_vesper_F" }, { "Mask_vesper_M" }) },
	-- undershirt and outerwear are two independent layers
	{ id = "undershirt.starter_crop", slot = "undershirt", name = "TOP // CROP", availability = "default", collection = STARTER,
		colorways = { way("white", "WHITE", WHITE, LAVENDER), way("charcoal", "CHARCOAL", CHARCOAL, LAVENDER) },
		fp = { sleeve = "none" }, fits = { f = { mesh = "undershirt.starter_crop__f", objects = { "Top_crop_F" }, pieces = {}, hides = {}, pending = true } } },
	{ id = "undershirt.starter_tee", slot = "undershirt", name = "TEE // BLOCK", availability = "default", collection = STARTER,
		colorways = { way("white", "WHITE", WHITE, LAVENDER), way("charcoal", "CHARCOAL", CHARCOAL, LAVENDER) },
		fp = { sleeve = "short" }, fits = { m = { mesh = "undershirt.starter_tee__m", objects = { "Top_tee_M" }, pieces = {}, hides = { "midriff" }, pending = true } } },
	{ id = "outerwear.starter_jacket", slot = "outerwear", name = "JACKET // STARTER", availability = "default", collection = STARTER,
		colorways = { way("charcoal_lavender", "CHARCOAL / LAVENDER", CHARCOAL, LAVENDER, WHITE), way("olive", "OLIVE", OLIVE, BLACK, WHITE) },
		fp = { sleeve = "medium_std" }, fpNote = "First person uses the nearest existing sleeve until the fitted first-person sleeve is integrated.",
		fits = fits("outerwear.starter_jacket", { "arms_upper", "arms_lower" }, nil, { "Jacket_vesper_F" }, { "Jacket_vesper_M" }) },
	{ id = "gloves.starter_fingerless", slot = "gloves", name = "GLOVES // FINGERLESS", availability = "default", collection = STARTER,
		colorways = { way("charcoal", "CHARCOAL", CHARCOAL, LAVENDER), way("white", "WHITE", WHITE, LAVENDER) },
		fp = { gloves = "fingerless" }, fits = fits("gloves.starter_fingerless", nil, nil, { "Gloves_fingerless_F" }, { "Gloves_fingerless_M" }) },
	{ id = "lower.starter_cargo", slot = "lower", name = "CARGO // STARTER", availability = "default", collection = STARTER,
		colorways = { way("charcoal", "CHARCOAL", CHARCOAL, LAVENDER, WHITE), way("bone", "BONE", BONE, CHARCOAL, WHITE) },
		fits = fits("lower.starter_cargo", { "torso_lower", "legs_upper", "legs_lower" }, nil, { "Trousers_cargo_F" }, { "Trousers_cargo_M" }) },
	{ id = "footwear.starter_chunk", slot = "footwear", name = "TRAINERS // CHUNK", availability = "default", collection = STARTER,
		colorways = { way("white_lavender", "WHITE / LAVENDER", WHITE, LAVENDER, CHARCOAL), way("charcoal", "CHARCOAL", CHARCOAL, LAVENDER, WHITE) },
		fits = fits("footwear.starter_chunk", { "feet" }, nil, { "Shoes_chunky_F" }, { "Shoes_chunky_M" }) },
	{ id = "waist.starter_belt", slot = "waist", name = "BELT // STRAP", availability = "default", collection = STARTER,
		colorways = { way("lavender", "LAVENDER", CHARCOAL, LAVENDER), way("white", "WHITE", CHARCOAL, WHITE) }, fits = fits("waist.starter_belt", nil, nil, { "Belt_vesper_F" }, { "Belt_vesper_M" }) },
	{ id = "arm_acc.starter_cuff", slot = "arm_acc", name = "CUFF // STARTER", availability = "default", collection = STARTER,
		colorways = { way("lavender", "LAVENDER", CHARCOAL, LAVENDER) }, fits = fits("arm_acc.starter_cuff") },
}
