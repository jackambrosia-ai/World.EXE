--!nonstrict
-- Appearance data self-test (pure data, no instances, no UI). Run from the command bar or a test:
--     return require(game.ReplicatedStorage.LobbyShared.Appearance.AppearanceSelfTest)()
-- Returns { passed = n, failed = n, lines = { "PASS name", "FAIL name: why" } }.
-- It checks the rules the owner's completion directive asks for: unknown ids, invalid colours and incompatible
-- combinations never leave a broken appearance; preview / applied / presets are independent values; a new body
-- variant needs catalog rows only; a cosmetic without a first-person form falls back to a documented default.
local Schema = require(script.Parent:WaitForChild("AppearanceSchema"))
local Catalog = require(script.Parent:WaitForChild("CosmeticCatalog"))
local Session = require(script.Parent:WaitForChild("AppearanceSession"))
local Adapter = require(script.Parent:WaitForChild("FirstPersonAdapter"))

return function()
	local out = { passed = 0, failed = 0, lines = {} }
	local function check(name: string, ok: boolean, why: string?)
		if ok then out.passed += 1 else out.failed += 1 end
		table.insert(out.lines, (if ok then "PASS " else "FAIL ") .. name .. (if ok or not why then "" else ": " .. why))
	end
	local function valid(a)
		local clean, issues = Schema.validate(a, Catalog)
		return Schema.equal(clean, a) and #issues == 0
	end

	-- 1 unknown item id in a serialized outfit is dropped, the rest survives
	local a = Schema.decode("v1|neto_ref|skin.default|headwear=headwear.does_not_exist#1;back=back.spine_data#2")
	local clean, issues = Schema.validate(a, Catalog)
	check("unknown item id dropped", clean.slots.headwear == nil and clean.slots.back == "back.spine_data" and #issues == 1)
	-- 2 item stored under the wrong slot is dropped
	a = Schema.decode("v1|neto_ref|skin.default|waist=back.spine_data#1")
	clean, issues = Schema.validate(a, Catalog)
	check("item in the wrong slot dropped", clean.slots.waist == nil and #issues == 1)
	-- 3 invalid colour index is clamped into the item's range
	a = Schema.decode("v1|neto_ref|skin.default|back=back.spine_data#99")
	clean = Schema.validate(a, Catalog)
	check("colour index clamped", clean.colors.back == #Catalog.Items["back.spine_data"].colorways)
	a = Schema.decode("v1|neto_ref|skin.default|back=back.spine_data#0")
	clean = Schema.validate(a, Catalog)
	check("colour index 0 clamped to 1", clean.colors.back == 1)
	-- 4 unknown body / skin fall back to the defaults
	a = Schema.decode("v1|body_from_the_future|skin.x|back=back.spine_data#1")
	clean, issues = Schema.validate(a, Catalog)
	check("unknown body and skin fall back", clean.body == Catalog.DefaultBody and clean.skin == Catalog.DefaultSkin and #issues == 2)
	-- 5 incompatible combination inside a stored outfit is resolved in menu order
	a = Schema.decode("v1|neto_ref|skin.default|headwear=headwear.cap_signal#1;face_acc=face_acc.shield_full#1")
	clean, issues = Schema.validate(a, Catalog)
	check("stored conflict resolved", clean.slots.headwear == "headwear.cap_signal" and clean.slots.face_acc == nil and #issues == 1)
	-- 6 newer schema version is refused, garbage is refused
	check("newer schema refused", Schema.decode("v9|neto_ref|skin.default|") == nil)
	check("garbage refused", Schema.decode("hello") == nil)
	-- 7 encode / decode round trip
	local s = Session.new(Catalog)
	s:select("headwear.clip_relay", 2); s:select("waist.belt_utility", 2); s:select("gloves.fingerless")
	local text = Schema.encode(s.draft)
	check("round trip", Schema.encode(Schema.decode(text)) == text and valid(s.draft))
	-- 8 preview, applied and presets are independent values
	check("draft does not touch applied", next(s.applied.slots) == nil)
	s:apply()
	s:savePreset(1)
	s:select("headwear.cap_signal")
	check("applied is a copy", s.applied.slots.headwear == "headwear.clip_relay" and s.draft.slots.headwear == "headwear.cap_signal")
	s:loadPreset(1)
	s:select("back.pack_sling")
	local again = Session.new(Catalog); again.presets[1] = s.presets[1]; again:loadPreset(1)
	check("preset stored by value", again.draft.slots.back == nil and again.draft.slots.headwear == "headwear.clip_relay")
	check("preset load does not apply", s.applied.slots.back == nil)
	s:cancel(true)
	check("cancel restores applied", Schema.equal(s.draft, s.applied))
	-- 9 equip refuses an unknown id and leaves the draft untouched
	local before = Schema.encode(s.draft)
	local ok = s:select("nope.nothing")
	check("unknown id refused by equip", ok == false and Schema.encode(s.draft) == before)
	-- 10 live conflict: equipping removes the clashing item, never keeps both
	s:select("headwear.cap_signal"); s:select("face_acc.shield_full")
	check("live conflict removes the other item", s.draft.slots.headwear == nil and s.draft.slots.face_acc == "face_acc.shield_full" and valid(s.draft))
	-- 11 first person: mapping, colourway mapping, documented fallback
	local fp = Adapter.toFirstPerson(Schema.decode("v1|neto_ref|skin.default|gloves=gloves.fingerless#1;arm_acc=arm_acc.plate_guard#1"), Catalog)
	check("fp mapping", fp.body == "NetoRef" and fp.gloves == "fingerless" and fp.arm == "heavy_plate" and fp.sleeve == "none")
	local fp2, notes = Adapter.toFirstPerson(Schema.decode("v1|neto_ref|skin.default|arm_acc=arm_acc.band_pulse#1;headwear=headwear.clip_relay#1"), Catalog)
	check("fp fallback is none for pieces without a first-person form", fp2.arm == "none" and fp2.gloves == "none" and fp2.sleeve == "none")
	local fp3 = Adapter.toFirstPerson(Schema.decode("v1|neto_ref|skin.default|gloves=gloves.standard#3"), Catalog)
	check("fp follows the colourway", fp3.gloves == "heavy_std")
	-- 12 a future body variant = catalog rows only (test rows, removed again): menu data, validation and the adapter accept it
	Catalog.Bodies.test_light = { id = "test_light", name = "TEST // LIGHT", rig = "NetoRigData", fpBody = "Light", sockets = { Head = CFrame.new(0, 0.1, 0) } }
	Catalog.Items["headwear.test_only_light"] = { id = "headwear.test_only_light", slot = "headwear", name = "T", bodies = { "test_light" }, colorways = { { name = "A" } }, pieces = {} }
	local b = Schema.decode("v1|test_light|skin.default|headwear=headwear.test_only_light#1;back=back.spine_data#1")
	local cb, ib = Schema.validate(b, Catalog)
	check("new body accepted", cb.body == "test_light" and cb.slots.headwear ~= nil and #ib == 0)
	check("new body maps to its first-person body", Adapter.toFirstPerson(cb, Catalog).body == "Light")
	local wrong = Schema.decode("v1|neto_ref|skin.default|headwear=headwear.test_only_light#1")
	local cw, iw = Schema.validate(wrong, Catalog)
	check("body-restricted item dropped on another body", cw.slots.headwear == nil and #iw == 1)
	Catalog.Bodies.test_light = nil
	Catalog.Items["headwear.test_only_light"] = nil
	-- 13 no gameplay field can be reached from an appearance
	local keys = {}
	for k in pairs(Schema.new()) do table.insert(keys, k) end
	table.sort(keys)
	check("appearance holds look only", table.concat(keys, ",") == "body,colors,schema,skin,slots")
	return out
end
