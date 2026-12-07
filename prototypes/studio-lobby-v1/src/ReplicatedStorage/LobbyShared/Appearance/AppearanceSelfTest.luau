--!nonstrict
-- Appearance data self-test (pure data, no instances, no UI). Run from the command bar or a test:
--     return require(game.ReplicatedStorage.LobbyShared.Appearance.AppearanceSelfTest)()
-- Returns { passed = n, failed = n, lines = { "PASS name", "FAIL name: why" } }.
-- Part 1 keeps the Lobby Customization v1 rules (unknown ids, invalid colours and incompatible combinations never
-- leave a broken appearance; preview / applied / presets are independent; first-person fallback).
-- Part 2 covers schema version 2 (Modular Character Foundation v1): stable colourway ids, version 1 text upgrade,
-- undershirt and outerwear layers, body selection with fitted variants under one item id, hidden regions, hardened
-- decoding, collections, previews and per-item ownership rules.
local Schema = require(script.Parent:WaitForChild("AppearanceSchema"))
local Catalog = require(script.Parent:WaitForChild("CosmeticCatalog"))
local Session = require(script.Parent:WaitForChild("AppearanceSession"))
local Adapter = require(script.Parent:WaitForChild("FirstPersonAdapter"))
local Collections = require(script.Parent:WaitForChild("CosmeticCollections"))

return function()
	Schema.use(Catalog)
	local out = { passed = 0, failed = 0, lines = {} }
	local function check(name: string, ok: boolean, why: string?)
		if ok then out.passed += 1 else out.failed += 1 end
		table.insert(out.lines, (if ok then "PASS " else "FAIL ") .. name .. (if ok or not why then "" else ": " .. why))
	end
	local function valid(a)
		local clean, issues = Schema.validate(a, Catalog)
		return Schema.equal(clean, a) and #issues == 0
	end
	local function run(name, fn)
		local ok, err = pcall(fn)
		if not ok then check(name .. " (error)", false, tostring(err)) end
	end

	---------------------------------------------------------------------------------------------- part 1: v1 rules
	run("part 1", function()
		-- unknown item id in a serialized outfit is dropped, the rest survives
		local a = Schema.decode("v1|neto_ref|skin.default|headwear=headwear.does_not_exist#1;back=back.spine_data#2")
		local clean, issues = Schema.validate(a, Catalog)
		check("unknown item id dropped", clean.slots.headwear == nil and clean.slots.back == "back.spine_data" and #issues == 1)
		a = Schema.decode("v1|neto_ref|skin.default|waist=back.spine_data#1")
		clean, issues = Schema.validate(a, Catalog)
		check("item in the wrong slot dropped", clean.slots.waist == nil and #issues == 1)
		a = Schema.decode("v1|neto_ref|skin.default|back=back.spine_data#99")
		clean = Schema.validate(a, Catalog)
		check("colour position clamped", Schema.colorOf(clean, "back") == #Catalog.Items["back.spine_data"].colorways)
		a = Schema.decode("v1|neto_ref|skin.default|back=back.spine_data#0")
		clean = Schema.validate(a, Catalog)
		check("colour position 0 clamped to 1", Schema.colorOf(clean, "back") == 1)
		a = Schema.decode("v1|body_from_the_future|skin.x|back=back.spine_data#1")
		clean, issues = Schema.validate(a, Catalog)
		check("unknown body and skin fall back", clean.body == Catalog.DefaultBody and clean.skin == Catalog.DefaultSkin and #issues == 2)
		a = Schema.decode("v1|neto_ref|skin.default|headwear=headwear.cap_signal#1;face_acc=face_acc.shield_full#1")
		clean, issues = Schema.validate(a, Catalog)
		check("stored conflict resolved", clean.slots.headwear == "headwear.cap_signal" and clean.slots.face_acc == nil and #issues == 1)
		check("newer schema refused", Schema.decode("v9|neto_ref|skin.default|") == nil)
		check("garbage refused", Schema.decode("hello") == nil)
		local s = Session.new(Catalog)
		s:select("headwear.clip_relay", 2); s:select("waist.belt_utility", 2); s:select("gloves.fingerless")
		local text = Schema.encode(s.draft)
		check("round trip", Schema.encode((Schema.validate(Schema.decode(text), Catalog))) == text and valid(s.draft), text)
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
		local before = Schema.encode(s.draft)
		local ok = s:select("nope.nothing")
		check("unknown id refused by equip", ok == false and Schema.encode(s.draft) == before)
		s:select("headwear.cap_signal"); s:select("face_acc.shield_full")
		check("live conflict removes the other item", s.draft.slots.headwear == nil and s.draft.slots.face_acc == "face_acc.shield_full" and valid(s.draft))
		local fp = Adapter.toFirstPerson(Schema.validate(Schema.decode("v1|neto_ref|skin.default|gloves=gloves.fingerless#1;arm_acc=arm_acc.plate_guard#1"), Catalog), Catalog)
		check("fp mapping", fp.body == "NetoRef" and fp.gloves == "fingerless" and fp.arm == "heavy_plate" and fp.sleeve == "none")
		local fp2 = Adapter.toFirstPerson(Schema.validate(Schema.decode("v1|neto_ref|skin.default|arm_acc=arm_acc.band_pulse#1;headwear=headwear.clip_relay#1"), Catalog), Catalog)
		check("fp fallback is none for pieces without a first-person form", fp2.arm == "none" and fp2.gloves == "none" and fp2.sleeve == "none")
		local fp3 = Adapter.toFirstPerson(Schema.validate(Schema.decode("v1|neto_ref|skin.default|gloves=gloves.standard#3"), Catalog), Catalog)
		check("fp follows the colourway", fp3.gloves == "heavy_std")
		local keys = {}
		for k in pairs(Schema.new()) do table.insert(keys, k) end
		table.sort(keys)
		check("appearance holds look only", table.concat(keys, ",") == "body,colors,schema,skin,slots")
	end)

	---------------------------------------------------------------------------------------------- part 2: schema 2
	run("stable colourway ids", function()
		-- every colourway of every item has an id, unique in its item
		local bad = {}
		for id, item in pairs(Catalog.Items) do
			local seen = {}
			for _, w in ipairs(item.colorways or {}) do
				if type(w.id) ~= "string" or w.id == "" or seen[w.id] then table.insert(bad, id) end
				seen[w.id or ""] = true
			end
		end
		check("every colourway has a unique stable id", #bad == 0, table.concat(bad, ","))
		-- text stores the id, not the position
		local a = Schema.new("neto_ref")
		Schema.equip(a, "back.spine_data", Catalog, 2)
		local wayId = Catalog.Items["back.spine_data"].colorways[2].id
		local text = Schema.encode(a)
		check("text carries the colourway id", string.find(text, "back=back.spine_data@" .. wayId, 1, true) ~= nil, text)
		-- reordering the list does not change what a stored outfit means
		local ways = Catalog.Items["back.spine_data"].colorways
		ways[1], ways[2] = ways[2], ways[1]
		local b = Schema.validate(Schema.decode(text), Catalog)
		local same = Schema.colorId(b, "back") == wayId
		ways[1], ways[2] = ways[2], ways[1]
		check("stored colour survives a reordered list", same)
		-- unknown colourway id falls back to the first colourway and is reported
		local c, issues = Schema.validate(Schema.decode("v2|neto_ref|skin.default|back=back.spine_data@no_such_colour"), Catalog)
		check("unknown colourway falls back", c.slots.back == "back.spine_data" and Schema.colorOf(c, "back") == 1 and #issues == 1)
		-- version 1 text: positions become ids
		local v1 = Schema.validate(Schema.decode("v1|neto_ref|skin.default|back=back.spine_data#2"), Catalog)
		check("version 1 position upgraded to the id", v1.schema == 2 and v1.colors.back == wayId)
	end)

	run("layers", function()
		-- version 1 "upper" loads as outerwear, with its colour
		local a, issues = Schema.validate(Schema.decode("v1|neto_ref|skin.default|upper=upper.sleeves_flare#2"), Catalog)
		check("version 1 upper becomes outerwear", a.slots.outerwear == "upper.sleeves_flare" and a.slots.upper == nil and Schema.colorOf(a, "outerwear") == 2 and #issues == 0)
		-- the three built-in sample outfits (version 1 text) still load without loss
		local lost = 0
		for _, sample in ipairs(Catalog.Samples) do
			local _, si = Schema.validate(Schema.decode(sample.text), Catalog)
			lost += #si
		end
		check("version 1 sample outfits load without loss", lost == 0)
		-- undershirt and outerwear are independent slots
		Catalog.Items["undershirt.t_long"] = { id = "undershirt.t_long", slot = "undershirt", name = "T", colorways = { { id = "a", name = "A" } }, pieces = {}, fp = { sleeve = "short" } }
		local b = Schema.new("neto_ref")
		Schema.equip(b, "undershirt.t_long", Catalog)
		Schema.equip(b, "upper.sleeves_flare", Catalog)
		check("undershirt and outerwear worn together", b.slots.undershirt == "undershirt.t_long" and b.slots.outerwear == "upper.sleeves_flare")
		check("first person shows the outer sleeve", Adapter.toFirstPerson(b, Catalog).sleeve == "light_std")
		Schema.unequip(b, "outerwear")
		check("removing the jacket keeps the undershirt", b.slots.undershirt == "undershirt.t_long" and Adapter.toFirstPerson(b, Catalog).sleeve == "short")
		Schema.equip(b, "upper.vest_uplink", Catalog) -- an outer layer with no sleeve
		check("sleeveless outer layer lets the undershirt sleeve show", Adapter.toFirstPerson(b, Catalog).sleeve == "short")
		Catalog.Items["undershirt.t_long"] = nil
	end)

	run("bodies and fitted variants", function()
		local F, M = Catalog.Bodies.fem_medium, Catalog.Bodies.masc_medium
		check("both default bodies are catalog rows", F ~= nil and M ~= nil and F.fit == "f" and M.fit == "m")
		-- a body that is still in development cannot be selected or stored
		local s = Session.new(Catalog)
		check("pending body refused", F.pending == true and s:setBody("fem_medium") == false and s.draft.body == Catalog.DefaultBody)
		local a, issues = Schema.validate(Schema.decode("v2|fem_medium|skin.default|"), Catalog)
		check("pending body falls back when stored", a.body == Catalog.DefaultBody and #issues == 1)
		-- from here the two rows are treated as available (restored at the end)
		local pf, pm = F.pending, M.pending
		F.pending, M.pending = nil, nil
		local jacket = Catalog.Items["outerwear.starter_jacket"]
		check("one logical id, two fitted variants", jacket ~= nil and Schema.variant(jacket, "fem_medium", Catalog).mesh == "outerwear.starter_jacket__f"
			and Schema.variant(jacket, "masc_medium", Catalog).mesh == "outerwear.starter_jacket__m")
		check("no fitted variant for the reference body", Schema.variant(jacket, "neto_ref", Catalog) == nil)
		local okN, whyN = Schema.equip(Schema.new("neto_ref"), "outerwear.starter_jacket", Catalog)
		check("item without a fitted variant refused", okN == false, tostring(whyN))
		-- default outfits
		local of, fi = Collections.outfitAppearance("outfit.starter_f", Catalog)
		local om, mi = Collections.outfitAppearance("outfit.starter_m", Catalog)
		check("starter outfit F is valid", of ~= nil and #fi == 0 and of.body == "fem_medium" and of.slots.outerwear == "outerwear.starter_jacket", table.concat(fi or {}, "; "))
		check("starter outfit M is valid", om ~= nil and #mi == 0 and om.body == "masc_medium" and om.slots.undershirt == "undershirt.starter_tee", table.concat(mi or {}, "; "))
		-- text round trip of a full default outfit
		local text = Schema.encode(of)
		check("starter outfit round trip", Schema.encode((Schema.validate(Schema.decode(text), Catalog))) == text, text)
		-- switching body keeps every piece that has a fitted version for the new body, with its colour
		Schema.equip(of, "lower.starter_cargo", Catalog, "bone")
		local sw, swi = Schema.withBody(of, "masc_medium", Catalog)
		check("body switch keeps shared pieces and colours", sw.body == "masc_medium" and sw.slots.outerwear == "outerwear.starter_jacket" and sw.slots.lower == "lower.starter_cargo"
			and Schema.colorId(sw, "lower") == "bone" and sw.slots.gloves == "gloves.starter_fingerless")
		check("body switch drops pieces fitted to the other body only", sw.slots.undershirt == nil and sw.slots.face == nil and sw.slots.hair == "hair.starter_spike_tail" and #swi == 2, table.concat(swi, "; "))
		-- the session does the same through setBody, draft only
		local s2 = Session.new(Catalog)
		s2:load(Schema.encode(om)); s2:apply()
		s2:setBody("fem_medium")
		check("session body change is a preview", s2.draft.body == "fem_medium" and s2.applied.body == "masc_medium" and s2.draft.slots.outerwear == "outerwear.starter_jacket")
		s2:cancel(true)
		check("cancel restores the body", s2.draft.body == "masc_medium" and s2.draft.slots.undershirt == "undershirt.starter_tee")
		-- removable mask and jacket leave the rest alone
		local u = Schema.clone(of)
		Schema.unequip(u, "face_acc"); Schema.unequip(u, "outerwear")
		check("mask and jacket removable on their own", valid(u) and u.slots.face == "face.starter_f" and u.slots.undershirt == "undershirt.starter_crop")
		-- hidden regions: union, aliases expanded, restored when a piece is removed
		local h = Schema.hidden(of, Catalog)
		check("hidden regions follow the outfit", h.legs_upper and h.feet and h.arms_lower and h.face_lower and h.torso_upper and not h.hands and not h.midriff)
		local h2 = Schema.hidden(u, Catalog)
		check("removing pieces shows the regions again", not h2.face_lower and not h2.arms_lower and h2.legs_upper == true)
		local hv = Schema.hidden(Schema.validate(Schema.decode("v1|neto_ref|skin.default|upper=upper.vest_uplink#1"), Catalog), Catalog)
		check("version 1 torso region expands", hv.torso_upper == true and hv.torso_lower == true and hv.torso == nil)
		-- first person: same colourway record as third person
		local fp = Adapter.toFirstPerson(of, Catalog)
		local way = Schema.way(of, "outerwear", Catalog)
		check("first person carries the third-person colourway", fp.tint.sleeve ~= nil and fp.tint.sleeve.colourway == "charcoal_lavender" and fp.tint.sleeve.primary == way.primary
			and fp.tint.gloves ~= nil and fp.tint.gloves.item == "gloves.starter_fingerless" and fp.gloves == "fingerless")
		F.pending, M.pending = pf, pm
	end)

	run("hardened decoding", function()
		check("non-string refused", Schema.decode(42) == nil and Schema.decode(nil) == nil and Schema.decode({}) == nil)
		check("over-long text refused", Schema.decode("v2|neto_ref|skin.default|" .. string.rep("a", 2000)) == nil)
		check("illegal characters refused", Schema.decode("v2|neto_ref|skin.default|back=back.spine_data@a b") == nil and Schema.decode("v2|neto<ref>|skin.default|") == nil)
		check("duplicate slot refused", Schema.decode("v2|neto_ref|skin.default|back=back.spine_data@a;back=back.pack_sling@a") == nil)
		local many = {}
		for i = 1, 40 do table.insert(many, "s" .. i .. "=x.y") end
		check("too many entries refused", Schema.decode("v2|neto_ref|skin.default|" .. table.concat(many, ";")) == nil)
		local a, issues = Schema.validate({ schema = 2, body = 7, skin = {}, slots = { back = 12, nonsense = "x", waist = "waist.belt_utility" }, colors = { waist = true } }, Catalog)
		check("wrong field types never break validation", a.body == Catalog.DefaultBody and a.skin == Catalog.DefaultSkin and a.slots.back == nil and a.slots.waist == "waist.belt_utility"
			and Schema.colorOf(a, "waist") == 1 and #issues == 4, tostring(#issues))
		local d = Schema.validate("not a table", Catalog)
		check("non-table appearance gives the default", d.body == Catalog.DefaultBody and next(d.slots) == nil)
	end)

	run("facial features", function()
		local F, M = Catalog.Bodies.fem_medium, Catalog.Bodies.masc_medium
		local pf, pm = F.pending, M.pending
		F.pending, M.pending = nil, nil
		local a = Schema.new("fem_medium")
		for _, id in ipairs({ "face.base_f", "eyes.orbit", "brows.thin_arch", "mouth.small", "markings.tally" }) do Schema.equip(a, id, Catalog) end
		check("facial features equip independently", valid(a) and a.slots.eyes == "eyes.orbit" and a.slots.brows == "brows.thin_arch" and a.slots.mouth == "mouth.small")
		local okE = Schema.equip(a, "eyes.slash", Catalog, "magenta")
		check("changing the eyes leaves brows, mouth and markings alone", okE and a.slots.eyes == "eyes.slash" and Schema.colorId(a, "eyes") == "magenta"
			and a.slots.brows == "brows.thin_arch" and a.slots.mouth == "mouth.small" and a.slots.markings == "markings.tally")
		local text = Schema.encode(a, Catalog)
		local back = Schema.validate(Schema.decode(text), Catalog)
		check("facial features survive the text form", Schema.equal(back, a) and string.find(text, "eyes=eyes.slash@magenta;brows=brows.thin_arch@painted;", 1, true) ~= nil, text)
		local L = Schema.faceLayers(a, Catalog)
		local order = {}
		for _, l in ipairs(L) do table.insert(order, l.slot) end
		check("face layers are stacked in the standard order", table.concat(order, ",") == "face,markings,mouth,eyes,brows", table.concat(order, ","))
		local eyes = L[4]
		check("a layer names its atlas cell", eyes.atlas == "face_eyes" and eyes.col == 1 and eyes.row == 2 and eyes.uvScale == Vector2.new(0.25, 0.25) and eyes.uvOffset == Vector2.new(0, 0.25))
		local marks = Catalog.Items["markings.tally"]
		local marksWays = marks.colorways
		marks.art.tint, marks.colorways = true, { { id = "t_ink", name = "T", primary = Color3.new(0, 0, 0) } }
		Schema.equip(a, "markings.tally", Catalog, "t_ink")
		check("a tinted layer takes its colour from the colourway; painted layers carry none", Schema.faceLayers(a, Catalog)[2].tint == Color3.new(0, 0, 0) and eyes.tint == nil and L[3].tint == nil)
		marks.art.tint, marks.colorways = nil, marksWays
		Schema.equip(a, "markings.tally", Catalog)
		local angry = Schema.faceLayers(a, Catalog, "angry")
		check("an expression moves every feature to its column", angry[4].col == 3 and angry[5].col == 3 and angry[3].col == 3 and angry[1].col == 1)
		local ember = Catalog.Items["eyes.ember"]
		table.insert(ember.colorways, { id = "t_teal", name = "T", primary = Color3.new(0, 1, 1), row = 4 }) -- a second painted iris colour
		Schema.equip(a, "eyes.ember", Catalog, "t_teal")
		local emberArt = Catalog.Items["eyes.ember"].art
		local emberCells = emberArt.cells
		emberArt.cells = { neutral = 1, happy = 2 } -- a style that has not painted every state yet
		local hurt = Schema.faceLayers(a, Catalog, "shock")
		check("a missing expression falls back to neutral", hurt[4].item == "eyes.ember" and hurt[4].col == 1 and hurt[4].expression == "neutral" and hurt[5].col == 4)
		emberArt.cells = emberCells
		check("a painted colour variant selects its own row", hurt[4].row == 4 and hurt[4].tint == nil and hurt[4].colourway == "t_teal" and Schema.FaceCell.px == 256)
		check("an unknown runtime expression shows neutral", Schema.faceLayers(a, Catalog, "nonsense")[5].col == 1 and Schema.SlotById.expression == nil)
		Schema.unequip(a, "markings")
		check("markings are optional", #Schema.faceLayers(a, Catalog) == 4 and valid(a))
		Schema.equip(a, "hair.starter_spike_tail", Catalog); Schema.equip(a, "face_acc.starter_mask", Catalog)
		local m, issues = Schema.withBody(a, "masc_medium", Catalog)
		check("face artwork, rigid hair and the mask (one id, fitted per head) carry over to another body; the base face does not", #issues == 1 and m.slots.face == nil and m.body == "masc_medium" and m.slots.eyes == "eyes.ember"
			and Schema.colorId(m, "eyes") == "t_teal" and m.slots.brows == "brows.thin_arch" and m.slots.hair == "hair.starter_spike_tail" and m.slots.face_acc == "face_acc.starter_mask"
			and Schema.variant(Catalog.Items["face_acc.starter_mask"], "masc_medium", Catalog).mesh == "face_acc.starter_mask__m", table.concat(issues, "; "))
		Schema.equip(a, "hair.starter_spike_crop", Catalog)
		check("hairstyles swap on the same head", a.slots.hair == "hair.starter_spike_crop" and a.slots.eyes == "eyes.ember" and valid(a))
		table.remove(ember.colorways)
		local seen, clash = {}, false
		for _, e in ipairs(Schema.HeadAttach) do if seen[e] then clash = true end seen[e] = true end
		check("head attachment names are unique", not clash and seen.HairAttachment and seen.FaceFrontAttachment)
		check("a facial feature is owned per piece", Collections.owns("eyes.orbit", Catalog, nil, nil)
			and table.concat(Collections.collectionsOf("eyes.slash"), ",") == "collection.head_bench")
		local eyeItem = Catalog.Items["eyes.slash"]
		local keep = eyeItem.availability
		eyeItem.availability = "shop"
		local mine = Schema.new("fem_medium"); Schema.equip(mine, "eyes.slash", Catalog); Schema.equip(mine, "brows.block", Catalog)
		local c1 = Schema.validate(mine, Catalog, Collections.entitlement(Catalog, {}, nil))
		local c2 = Schema.validate(mine, Catalog, Collections.entitlement(Catalog, { ["eyes.slash"] = true }, nil))
		check("an unowned eye design is dropped, the owned one stays", c1.slots.eyes == nil and c1.slots.brows == "brows.block" and c2.slots.eyes == "eyes.slash")
		local pv = Collections.previewPiece(mine, "eyes.orbit", Catalog, "violet")
		check("one facial feature previews over the current face", pv.slots.eyes == "eyes.orbit" and Schema.colorId(pv, "eyes") == "violet" and pv.slots.brows == "brows.block" and mine.slots.eyes == "eyes.slash")
		eyeItem.availability = keep
		F.pending, M.pending = pf, pm
	end)

	run("collections and ownership", function()
		local problems = Collections.check(Catalog)
		check("collection tables are consistent", #problems == 0, table.concat(problems, "; "))
		local F, M = Catalog.Bodies.fem_medium, Catalog.Bodies.masc_medium
		local pf, pm = F.pending, M.pending
		F.pending, M.pending = nil, nil
		check("item knows its collection", table.concat(Collections.collectionsOf("outerwear.starter_jacket"), ",") == "collection.starter")
		local forF, forM = Collections.itemsOf("collection.starter", Catalog, "fem_medium"), Collections.itemsOf("collection.starter", Catalog, "masc_medium")
		check("collection lists the pieces a body can wear", #forF == 13 and #forM == 13 and #Collections.itemsOf("collection.starter", Catalog) == 15, #forF .. "/" .. #forM)
		-- preview the whole collection on the player's own character, without touching what they wear
		local mine = Schema.new("masc_medium")
		Schema.equip(mine, "headwear.cap_signal", Catalog)
		local before = Schema.encode(mine)
		local pv, pi = Collections.previewCollection(mine, "collection.starter", Catalog)
		check("collection preview fits the player's body", pv.body == "masc_medium" and pv.slots.undershirt == "undershirt.starter_tee" and pv.slots.hair == "hair.starter_spike_crop"
			and pv.slots.outerwear == "outerwear.starter_jacket" and Schema.colorId(pv, "outerwear") == "charcoal_lavender" and pv.slots.face == "face.starter_m" and #pi == 0, table.concat(pi, "; "))
		check("collection preview keeps other pieces", pv.slots.headwear == "headwear.cap_signal")
		check("preview leaves the player's appearance alone", Schema.encode(mine) == before)
		-- one piece alongside existing cosmetics, across collections
		local pp = Collections.previewPiece(mine, "lower.starter_cargo", Catalog, "bone")
		check("single piece preview mixes with other pieces", pp.slots.lower == "lower.starter_cargo" and pp.slots.headwear == "headwear.cap_signal" and Schema.colorId(pp, "lower") == "bone" and valid(pp))
		-- ownership is per item; developer-exclusive needs a server grant
		Catalog.Items["back.t_shop"] = { id = "back.t_shop", slot = "back", name = "T", availability = "shop", colorways = { { id = "a", name = "A" } }, pieces = {} }
		Catalog.Items["back.t_dev"] = { id = "back.t_dev", slot = "back", name = "T", availability = "developer", colorways = { { id = "a", name = "A" } }, pieces = {} }
		Collections.Bundles["bundle.t"] = { id = "bundle.t", name = "T", items = { "back.t_shop", "waist.starter_belt", "back.t_dev" } }
		check("default pieces are owned by everyone", Collections.owns("waist.starter_belt", Catalog, nil, nil))
		check("shop piece needs ownership", not Collections.owns("back.t_shop", Catalog, {}, nil) and Collections.owns("back.t_shop", Catalog, { ["back.t_shop"] = true }, nil))
		check("developer piece ignores client-side ownership", not Collections.owns("back.t_dev", Catalog, { ["back.t_dev"] = true }, nil) and Collections.owns("back.t_dev", Catalog, nil, { developer = true }))
		check("bundle reports only the missing pieces", table.concat(Collections.missing("bundle.t", Catalog, {}, nil), ",") == "back.t_shop,back.t_dev"
			and table.concat(Collections.missing("bundle.t", Catalog, { ["back.t_shop"] = true }, nil), ",") == "back.t_dev")
		-- server-side validation drops what the player does not own
		local worn = Schema.new("neto_ref")
		worn.slots.back, worn.colors.back = "back.t_shop", "a"
		local c1, i1 = Schema.validate(worn, Catalog, Collections.entitlement(Catalog, {}, nil))
		local c2 = Schema.validate(worn, Catalog, Collections.entitlement(Catalog, { ["back.t_shop"] = true }, nil))
		check("unowned piece dropped by the entitlement check", c1.slots.back == nil and #i1 == 1 and c2.slots.back == "back.t_shop")
		worn.slots.back = "back.t_dev"
		local c3 = Schema.validate(worn, Catalog, Collections.entitlement(Catalog, { ["back.t_dev"] = true }, nil))
		check("developer piece dropped without a server grant", c3.slots.back == nil)
		Catalog.Items["back.t_shop"], Catalog.Items["back.t_dev"], Collections.Bundles["bundle.t"] = nil, nil, nil
		local noPrice = true
		for _, b in pairs(Collections.Bundles) do if b.price ~= nil or b.robux ~= nil then noPrice = false end end
		check("no price data exists", noPrice)
		F.pending, M.pending = pf, pm
	end)

	return out
end
