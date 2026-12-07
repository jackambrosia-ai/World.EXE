--!nonstrict
-- Card faces (Modular Character Foundation v2, owner directive 2026-12-07): catalog rows for facial artwork that is
-- drawn as ONE IMAGE PER CARD AND STATE (see AppearanceSchema.faceCards). DATA ROWS ONLY.
--
-- These four rows describe the reference face of the accepted head, which is used for local technical tests only.
-- That head and its artwork are third-party licensed material (neto model created by @evanciao): NO geometry and NO
-- image of it is in this repository, nothing was uploaded, and the image names below are names of local files that
-- stay on the owner's machine. Rows are marked `localOnly` and `availability = "test"`; they are not production items.
-- Original facial artwork (Session 3) is added as further rows of the same shape, with its own item ids.
--
-- Which image shows for which runtime expression is a PROPOSAL until the owner picks (the reference art has three eye
-- frames and five mouth frames, not a painted set per expression). A state with no image falls back to neutral.
-- An expression is a runtime state (Schema.Expressions), never an owned item.
local rgb = Color3.fromRGB
local REF = "collection.face_ref"
local function row(id, slot, name, art)
	return { id = id, slot = slot, name = name, availability = "test", collection = REF, bench = true, localOnly = true, pieces = {}, art = art,
		colorways = { { id = "painted", name = "PAINTED", primary = rgb(40, 36, 44), accent = rgb(40, 36, 44) } } }
end

return {
	-- eyes: half-lid is the resting look; a blink shows the closed frame and must hide the pupil card (measured: with
	-- the pupil card left on, the pupils sit on top of the closed lid)
	row("eyes.ref_halflid", "eyes", "EYES // REF HALF-LID", { card = "eyes",
		images = { neutral = "eye1", happy = "eye1", shock = "eye0", blink = "eye2" },
		fitImages = { m = { neutral = "eye1_m", happy = "eye1_m", shock = "eye0_m", blink = "eye2_m" } },
		hide = { blink = { "pupils" } } }),
	-- pupils: an independent pick on their own card, behind the eye card
	row("pupils.ref_round", "pupils", "PUPILS // REF ROUND", { card = "pupils", images = { neutral = "pupil0" } }),
	row("brows.ref_flat", "brows", "BROWS // REF FLAT", { card = "brows", images = { neutral = "eyebrows0" }, fitImages = { m = { neutral = "eyebrows0_m" } } }),
	row("mouth.ref_dash", "mouth", "MOUTH // REF DASH", { card = "mouth", images = { neutral = "mouth4", happy = "mouth2", shock = "mouth0" } }),
}
