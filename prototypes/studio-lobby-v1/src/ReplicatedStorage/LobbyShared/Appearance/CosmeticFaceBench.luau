--!nonstrict
-- Standardized head and facial customization benchmark (owner directive 2026-12-06): catalog rows for independent
-- facial-feature picks. DATA ROWS ONLY. Session 3 paints the artwork locally; nothing is drawn by the lobby renderer
-- yet, nothing was uploaded, and the `atlas` values are local source names, not asset ids.
--
-- A facial feature is an ordinary cosmetic item in its own slot (eyes, brows, mouth, markings, face), so it has a
-- stable item id, stable colourway ids, per-item ownership and can sit in collections and bundles like any piece.
-- None of these rows has `fits`: face artwork is drawn in the standard face cell and is shared by every head that
-- follows the standard face UV (see AppearanceSchema.FaceCell), so it needs no fitted variant per body.
--
--   art = {
--     atlas = <local source name of the image>,
--     cols, rows = cells across and down in that image (default: Schema.FaceCell),
--     row   = the row this item's cells are in (a colourway may override it with its own `row`),
--     cells = { [expressionId] = column },   -- "neutral" is required; a missing expression falls back to it
--     tint  = true when the artwork is painted in neutral values and coloured from the colourway's primary colour,
--   }
-- Feature and colourway ids are Session 3's (HeadBenchmark_F_v1, 2026-12-06). The benchmark's hairstyles, clip and mask
-- are the starter collection rows in CosmeticDefaultsMCF. Atlas names here are layout names, not files or asset ids.
-- An expression is a runtime state (Schema.Expressions), not an item: nothing here is an "expression" pick.
local rgb = Color3.fromRGB
local function way(id, name, primary, extra)
	local w = { id = id, name = name, primary = primary, accent = primary }
	for k, v in pairs(extra or {}) do w[k] = v end
	return w
end
local BENCH = "collection.head_bench"
-- columns = expression states (agreed with Session 3: every eye, brow and mouth style paints all four; blink reuses a column)
-- brows, mouths and markings are painted in their final colours: one colourway each for now
local function PAINTED(c) return { way("painted", "PAINTED", c) } end
local ALL = { neutral = 1, happy = 2, angry = 3, shock = 4 }
local function feature(id, slot, name, art, colorways)
	return { id = id, slot = slot, name = name, availability = "default", collection = BENCH, bench = true, pieces = {}, art = art, colorways = colorways }
end

local rows = {
	-- the head's base face: head mesh plus skin paint. Fitted to one head, so it names its body.
	{ id = "face.base_f", slot = "face", name = "FACE // BASE F", availability = "default", collection = BENCH, bench = true, pieces = {}, bodies = { "fem_medium" },
		mesh = "face.base_f", art = { atlas = "face_skin", cols = 1, rows = 1, row = 1, cells = { neutral = 1 } }, colorways = { way("light", "LIGHT", rgb(236, 208, 196)) } },

	-- three interchangeable eye styles on the same head and the same face canvas. Iris colour is painted (one row of
	-- cells per colourway, no grey tint layer), so each colourway names its row.
	feature("eyes.orbit", "eyes", "EYES // ORBIT", { atlas = "face_eyes", row = 1, cells = ALL }, { way("violet", "VIOLET", rgb(120, 96, 176), { row = 1 }) }),
	feature("eyes.slash", "eyes", "EYES // SLASH", { atlas = "face_eyes", row = 2, cells = ALL }, { way("magenta", "MAGENTA", rgb(196, 60, 190), { row = 2 }) }),
	feature("eyes.ember", "eyes", "EYES // EMBER", { atlas = "face_eyes", row = 3, cells = ALL }, { way("amber", "AMBER", rgb(206, 142, 60), { row = 3 }) }),

	feature("brows.thin_arch", "brows", "BROWS // THIN ARCH", { atlas = "face_brows", row = 1, cells = ALL }, PAINTED(rgb(60, 52, 64))),
	feature("brows.block", "brows", "BROWS // BLOCK", { atlas = "face_brows", row = 2, cells = ALL }, PAINTED(rgb(60, 52, 64))),
	feature("brows.feather", "brows", "BROWS // FEATHER", { atlas = "face_brows", row = 3, cells = ALL }, PAINTED(rgb(60, 52, 64))),

	feature("mouth.small", "mouth", "MOUTH // SMALL", { atlas = "face_mouth", row = 1, cells = ALL }, PAINTED(rgb(190, 110, 120))),
	-- the fang version is its own item id (a different drawing, not a colour)
	feature("mouth.small_fang", "mouth", "MOUTH // SMALL FANG", { atlas = "face_mouth", row = 2, cells = ALL }, PAINTED(rgb(190, 110, 120))),
	feature("mouth.wide", "mouth", "MOUTH // WIDE", { atlas = "face_mouth", row = 3, cells = ALL }, PAINTED(rgb(190, 110, 120))),

	-- markings: no "none" item, an empty slot means no markings
	feature("markings.tally", "markings", "MARK // TALLY", { atlas = "face_marks", row = 1, cells = { neutral = 1 } }, PAINTED(rgb(60, 52, 64))),
	feature("markings.x_under", "markings", "MARK // X UNDER", { atlas = "face_marks", row = 2, cells = { neutral = 1 } }, PAINTED(rgb(150, 118, 200))),
	feature("markings.freckle_px", "markings", "MARK // FRECKLE PX", { atlas = "face_marks", row = 3, cells = { neutral = 1 } }, PAINTED(rgb(190, 140, 120))),
}

return rows
