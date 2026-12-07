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
-- Feature ids are Session 3's names (2026-12-06). The two hairstyles and the glasses keep PLACEHOLDER ids until named.
-- An expression is a runtime state (Schema.Expressions), not an item: nothing here is an "expression" pick.
local rgb = Color3.fromRGB
local function way(id, name, primary, extra)
	local w = { id = id, name = name, primary = primary, accent = primary }
	for k, v in pairs(extra or {}) do w[k] = v end
	return w
end
local BENCH = "collection.head_bench"
-- columns = expression states (agreed with Session 3: every eye, brow and mouth style paints all four; blink reuses a column)
local ALL = { neutral = 1, happy = 2, angry = 3, shock = 4 }
local function feature(id, slot, name, art, colorways)
	return { id = id, slot = slot, name = name, availability = "default", collection = BENCH, bench = true, pieces = {}, art = art, colorways = colorways }
end

local rows = {
	-- the head's base face: head mesh plus skin paint (shading, nose, blush). Fitted to one head, so it names its body.
	{ id = "face.base_f", slot = "face", name = "FACE // BASE F", availability = "default", collection = BENCH, bench = true, pieces = {}, bodies = { "fem_medium" },
		mesh = "face.base_f", art = { atlas = "head_bench_f", cols = 1, rows = 1, row = 1, cells = { neutral = 1 } }, colorways = { way("fair", "FAIR", rgb(236, 208, 196)) } },

	-- three interchangeable eye styles on the same head and the same face canvas (names by Session 3)
	feature("eyes.orbit", "eyes", "EYES // ORBIT", { atlas = "face_bench_eyes", row = 1, cells = ALL, tint = true },
		{ way("violet", "VIOLET", rgb(120, 96, 176)), way("ink", "INK", rgb(30, 28, 34)), way("amber", "AMBER", rgb(206, 142, 60)) }),
	feature("eyes.slash", "eyes", "EYES // SLASH", { atlas = "face_bench_eyes", row = 2, cells = ALL, tint = true },
		{ way("magenta", "MAGENTA", rgb(196, 60, 190)), way("ink", "INK", rgb(30, 28, 34)) }),
	-- painted colour variants instead of tinting: each colourway points at its own row of cells (colourways are
	-- PLACEHOLDERS until Session 3 decides tint or painted rows per style)
	feature("eyes.ember", "eyes", "EYES // EMBER", { atlas = "face_bench_eyes", row = 3, cells = ALL },
		{ way("rose", "ROSE", rgb(222, 132, 160), { row = 3 }), way("teal", "TEAL", rgb(70, 150, 150), { row = 4 }) }),

	feature("brows.thin_arch", "brows", "BROWS // THIN ARCH", { atlas = "face_bench_brows", row = 1, cells = ALL, tint = true },
		{ way("ash", "ASH", rgb(206, 196, 200)), way("ink", "INK", rgb(30, 28, 34)), way("rose", "ROSE", rgb(222, 132, 160)) }),
	feature("brows.block", "brows", "BROWS // BLOCK", { atlas = "face_bench_brows", row = 2, cells = ALL, tint = true },
		{ way("ash", "ASH", rgb(206, 196, 200)), way("ink", "INK", rgb(30, 28, 34)) }),
	feature("brows.feather", "brows", "BROWS // FEATHER", { atlas = "face_bench_brows", row = 3, cells = ALL, tint = true },
		{ way("ash", "ASH", rgb(206, 196, 200)), way("ink", "INK", rgb(30, 28, 34)) }),

	feature("mouth.small", "mouth", "MOUTH // SMALL", { atlas = "face_bench_mouth", row = 1, cells = ALL },
		{ way("natural", "NATURAL", rgb(190, 110, 120)) }),
	-- the fang version is its own item id (a different drawing, not a colour)
	feature("mouth.small_fang", "mouth", "MOUTH // SMALL FANG", { atlas = "face_bench_mouth", row = 2, cells = ALL },
		{ way("natural", "NATURAL", rgb(190, 110, 120)) }),
	feature("mouth.wide", "mouth", "MOUTH // WIDE", { atlas = "face_bench_mouth", row = 3, cells = ALL },
		{ way("natural", "NATURAL", rgb(190, 110, 120)) }),

	-- markings: no "none" item, an empty slot means no markings
	feature("markings.tally", "markings", "MARK // TALLY", { atlas = "face_bench_marks", row = 1, cells = { neutral = 1 }, tint = true },
		{ way("lavender", "LAVENDER", rgb(150, 118, 200)), way("ink", "INK", rgb(30, 28, 34)) }),
	feature("markings.x_under", "markings", "MARK // X UNDER", { atlas = "face_bench_marks", row = 2, cells = { neutral = 1 }, tint = true },
		{ way("lavender", "LAVENDER", rgb(150, 118, 200)), way("ink", "INK", rgb(30, 28, 34)), way("magenta", "MAGENTA", rgb(196, 60, 190)) }),
	feature("markings.freckle_px", "markings", "MARK // FRECKLE PX", { atlas = "face_bench_marks", row = 3, cells = { neutral = 1 } },
		{ way("natural", "NATURAL", rgb(190, 140, 120)) }),

	-- two hairstyles and one removable face accessory on the same head. No `fits`: rigid to the head, shared by
	-- every head that keeps the standard cranium and attachment points.
	{ id = "hair.bench_a", slot = "hair", name = "HAIR // BENCH A", availability = "default", collection = BENCH, bench = true, pieces = {}, mesh = "hair.bench_a",
		attach = "HairAttachment", hides = { "hair_top", "hair_back" }, colorways = { way("ash", "ASH", rgb(206, 196, 200)), way("ink", "INK", rgb(30, 28, 34)) } },
	{ id = "hair.bench_b", slot = "hair", name = "HAIR // BENCH B", availability = "default", collection = BENCH, bench = true, pieces = {}, mesh = "hair.bench_b",
		attach = "HairAttachment", hides = { "hair_top", "hair_back" }, colorways = { way("rose", "ROSE", rgb(222, 132, 160)), way("ink", "INK", rgb(30, 28, 34)) } },
	{ id = "face_acc.bench_glasses", slot = "face_acc", name = "GLASSES // BENCH", availability = "default", collection = BENCH, bench = true, pieces = {}, mesh = "face_acc.bench_glasses",
		attach = "FaceFrontAttachment", colorways = { way("ink", "INK", rgb(30, 28, 34)), way("lavender", "LAVENDER", rgb(150, 118, 200)) } },
}

return rows
