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
-- Ids marked PLACEHOLDER are proposals until Session 3 names the benchmark designs; once used they are never renamed.
local rgb = Color3.fromRGB
local function way(id, name, primary, extra)
	local w = { id = id, name = name, primary = primary, accent = primary }
	for k, v in pairs(extra or {}) do w[k] = v end
	return w
end
local BENCH = "collection.head_bench"
local ALL = { neutral = 1, smile = 2, angry = 3, hurt = 4 }
local function feature(id, slot, name, art, colorways)
	return { id = id, slot = slot, name = name, availability = "default", collection = BENCH, bench = true, pieces = {}, art = art, colorways = colorways }
end

local rows = {
	-- base face paint: skin shading, nose, blush. One cell, no expressions.
	feature("face.bench_base", "face", "FACE // BENCH BASE", { atlas = "face_bench_base", cols = 1, rows = 1, row = 1, cells = { neutral = 1 } },
		{ way("fair", "FAIR", rgb(236, 208, 196)) }),

	-- three interchangeable eye designs on the same head and the same face UV (PLACEHOLDER names)
	feature("eyes.bench_a", "eyes", "EYES // BENCH A", { atlas = "face_bench_eyes", row = 1, cells = { neutral = 1, smile = 2, angry = 3, hurt = 4, blink = 4 }, tint = true },
		{ way("violet", "VIOLET", rgb(120, 96, 176)), way("ink", "INK", rgb(30, 28, 34)), way("amber", "AMBER", rgb(206, 142, 60)) }),
	feature("eyes.bench_b", "eyes", "EYES // BENCH B", { atlas = "face_bench_eyes", row = 2, cells = ALL, tint = true },
		{ way("magenta", "MAGENTA", rgb(196, 60, 190)), way("ink", "INK", rgb(30, 28, 34)) }),
	-- painted colour variants instead of tinting: each colourway points at its own row of cells
	feature("eyes.bench_c", "eyes", "EYES // BENCH C", { atlas = "face_bench_eyes", row = 3, cells = { neutral = 1, smile = 2 } },
		{ way("rose", "ROSE", rgb(222, 132, 160), { row = 3 }), way("teal", "TEAL", rgb(70, 150, 150), { row = 4 }) }),

	feature("brows.bench_soft", "brows", "BROWS // SOFT", { atlas = "face_bench_brows", row = 1, cells = ALL, tint = true },
		{ way("ash", "ASH", rgb(206, 196, 200)), way("ink", "INK", rgb(30, 28, 34)), way("rose", "ROSE", rgb(222, 132, 160)) }),
	feature("brows.bench_sharp", "brows", "BROWS // SHARP", { atlas = "face_bench_brows", row = 2, cells = ALL, tint = true },
		{ way("ash", "ASH", rgb(206, 196, 200)), way("ink", "INK", rgb(30, 28, 34)) }),

	feature("mouth.bench_small", "mouth", "MOUTH // SMALL", { atlas = "face_bench_mouth", row = 1, cells = ALL },
		{ way("natural", "NATURAL", rgb(190, 110, 120)) }),
	feature("mouth.bench_fang", "mouth", "MOUTH // FANG", { atlas = "face_bench_mouth", row = 2, cells = { neutral = 1, smile = 2, angry = 3 } },
		{ way("natural", "NATURAL", rgb(190, 110, 120)), way("dark", "DARK", rgb(60, 40, 60), { row = 3 }) }),

	feature("markings.bench_cheek", "markings", "MARK // CHEEK", { atlas = "face_bench_marks", row = 1, cells = { neutral = 1 }, tint = true },
		{ way("lavender", "LAVENDER", rgb(150, 118, 200)), way("ink", "INK", rgb(30, 28, 34)) }),
	feature("markings.bench_tear", "markings", "MARK // TEAR LINE", { atlas = "face_bench_marks", row = 2, cells = { neutral = 1 }, tint = true },
		{ way("ink", "INK", rgb(30, 28, 34)), way("magenta", "MAGENTA", rgb(196, 60, 190)) }),

	-- two hairstyles and one removable face accessory on the same head. No `fits`: rigid to the head, shared by
	-- every head that keeps the standard cranium and attachment points.
	{ id = "hair.bench_a", slot = "hair", name = "HAIR // BENCH A", availability = "default", collection = BENCH, bench = true, pieces = {}, mesh = "hair.bench_a",
		attach = "HairAttachment", hides = { "hair_top", "hair_back" }, colorways = { way("ash", "ASH", rgb(206, 196, 200)), way("ink", "INK", rgb(30, 28, 34)) } },
	{ id = "hair.bench_b", slot = "hair", name = "HAIR // BENCH B", availability = "default", collection = BENCH, bench = true, pieces = {}, mesh = "hair.bench_b",
		attach = "HairAttachment", hides = { "hair_top", "hair_back" }, colorways = { way("rose", "ROSE", rgb(222, 132, 160)), way("ink", "INK", rgb(30, 28, 34)) } },
	{ id = "face_acc.bench_glasses", slot = "face_acc", name = "GLASSES // BENCH", availability = "default", collection = BENCH, bench = true, pieces = {}, mesh = "face_acc.bench_glasses",
		attach = "FaceFrontAttachment", colorways = { way("ink", "INK", rgb(30, 28, 34)), way("lavender", "LAVENDER", rgb(150, 118, 200)) } },
}

-- resting expression picks: one item per standard expression except "blink" (runtime only)
for _, e in ipairs({ { "neutral", "NEUTRAL" }, { "smile", "SMILE" }, { "angry", "ANGRY" }, { "hurt", "HURT" } }) do
	table.insert(rows, { id = "expr." .. e[1], slot = "expression", name = "EXPRESSION // " .. e[2], availability = "default", collection = BENCH, bench = true,
		pieces = {}, expr = e[1], colorways = {} })
end

return rows
