--!nonstrict
-- Card faces "vesper" (Modular Character Foundation v2, 2026-12-07): ORIGINAL facial artwork by Session 3, drawn as one
-- 32 px image per card and state (see AppearanceSchema.faceCards). DATA ROWS ONLY: the image names are file names in
-- Session 3's local source folder (Characters/MCF_v2/face); nothing is uploaded and there are no asset ids yet.
-- The cards sit on the accepted head's card geometry, which is licensed material and stays local.
--
-- Session 3 painted five states: neutral, happy, blink, surprised, angry. The runtime state "shock" shows the
-- "surprised" art. Eyes, pupils, brows and mouth are four independent picks. A masculine variant exists for eyes,
-- pupils and brows (same item id, fitted images). An expression is a runtime state, never an owned item.
local rgb = Color3.fromRGB
local STARTER = "collection.starter"
local STATES = { neutral = "neutral", happy = "happy", angry = "angry", shock = "surprised", blink = "blink" }
local function set(slot, suffix)
	local out = {}
	for state, art in pairs(STATES) do out[state] = slot .. ".vesper" .. suffix .. "__" .. art end
	return out
end
local function row(slot, name)
	return { id = slot .. ".vesper", slot = slot, name = name, availability = "default", collection = STARTER, pieces = {},
		art = { card = slot, images = set(slot, ""), fitImages = { m = set(slot, "_m") } },
		colorways = { { id = "painted", name = "PAINTED", primary = rgb(40, 36, 44), accent = rgb(120, 96, 176) } } }
end

return {
	row("eyes", "EYES // VESPER"),
	row("pupils", "PUPILS // VESPER"),
	row("brows", "BROWS // VESPER"),
	row("mouth", "MOUTH // VESPER"),
}
