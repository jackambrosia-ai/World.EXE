--!nonstrict
-- Future shop collection architecture (Modular Character Foundation v1, owner directive 2026-12-06, section 16).
-- DATA AND PURE FUNCTIONS ONLY. No purchases, no Robux prices, no persistence, no inventory, no shop UI.
--
-- Owner's rule: a skin is a coordinated COLLECTION of independently equippable cosmetic items, not one inseparable
-- character model. So:
--   * the cosmetic item (CosmeticCatalog.Items[id]) is the unit of ownership, equipping and preview;
--   * a collection groups item ids. It owns no geometry and no item is defined inside it;
--   * an outfit is a named arrangement of a collection's items for one body (what "preview the whole look" shows);
--   * a bundle is a sellable grouping that points at a collection (or a list of items). It has NO price field here:
--     pricing, discounting and what happens when some pieces are already owned are future design decisions.
--
-- Stable ids: "collection.<name>", "outfit.<name>", "bundle.<name>"; never reused, never renamed.
local Schema = require(script.Parent:WaitForChild("AppearanceSchema"))

local M = {}

-- how an item (or a whole collection) can be obtained. An item's own `availability` wins over its collection's.
--   default   : every player has it
--   shop      : obtainable in a future shop (single piece or through a bundle)
--   earned    : granted by play (progression, events)
--   limited   : obtainable only during a window (stays owned afterwards)
--   developer : developer-exclusive. Ownership must be granted and validated by the SERVER; never by the client.
--   test      : temporary local test pieces of Lobby Customization v1 (not production)
M.Availability = { "default", "shop", "earned", "limited", "developer", "test" }
M.ServerGrantOnly = { developer = true }

M.Collections = {
	["collection.starter"] = {
		id = "collection.starter", name = "STARTER", availability = "default",
		note = "The two default outfits from the owner-approved concept sheets (charcoal, lavender, white).",
		-- display order of the pieces in a collection view
		items = { "hair.starter_spike_tail", "hair.starter_spike_crop", "hair_acc.x_clip", "ear_acc.starter_stud", "face_acc.starter_mask", "undershirt.starter_crop",
			"undershirt.starter_tee", "outerwear.starter_jacket", "gloves.starter_fingerless", "lower.starter_cargo", "footwear.starter_chunk",
			"waist.starter_belt", "arm_acc.starter_cuff", "face.starter_f", "face.starter_m",
			"eyes.vesper", "pupils.vesper", "brows.vesper", "mouth.vesper" },
		outfits = { "outfit.starter_f", "outfit.starter_m" },
	},
	-- local benchmark assets of the standardized head review, not a production collection
	["collection.head_bench"] = {
		id = "collection.head_bench", name = "HEAD BENCHMARK", availability = "default",
		note = "Benchmark facial features of the standardized head review (2026-12-06). Its hairstyles, clip and mask are the starter collection pieces.",
		items = { "face.base_f", "eyes.orbit", "eyes.slash", "eyes.ember", "brows.thin_arch", "brows.block", "brows.feather", "mouth.small", "mouth.small_fang", "mouth.wide",
			"markings.tally", "markings.x_under", "markings.freckle_px" },
		outfits = {},
	},
	-- reference face of the accepted head, local technical tests only (licensed third-party art; no files in the repository)
	["collection.face_ref"] = {
		id = "collection.face_ref", name = "REFERENCE FACE", availability = "test",
		note = "Card-face rows of the accepted head (eyes, pupils, brows, mouth). Local test data, not production items.",
		items = { "eyes.ref_halflid", "pupils.ref_round", "brows.ref_flat", "mouth.ref_dash" },
		outfits = {},
	},
}

-- an outfit = body + { slot = { item, colourway } }. Stored as plain data, turned into an appearance by M.outfitAppearance.
M.Outfits = {
	["outfit.starter_f"] = { id = "outfit.starter_f", name = "STARTER // F", collection = "collection.starter", body = "fem_medium", skin = "skin.default",
		slots = { face = { "face.starter_f", "violet" }, hair = { "hair.starter_spike_tail", "ash" }, hair_acc = { "hair_acc.x_clip", "lavender" }, ear_acc = { "ear_acc.starter_stud", "lavender" },
			face_acc = { "face_acc.starter_mask", "charcoal" }, undershirt = { "undershirt.starter_crop", "white" },
			outerwear = { "outerwear.starter_jacket", "charcoal_lavender" }, gloves = { "gloves.starter_fingerless", "charcoal" },
			lower = { "lower.starter_cargo", "charcoal" }, footwear = { "footwear.starter_chunk", "white_lavender" }, waist = { "waist.starter_belt", "lavender" },
			eyes = { "eyes.vesper", "painted" }, pupils = { "pupils.vesper", "painted" }, brows = { "brows.vesper", "painted" }, mouth = { "mouth.vesper", "painted" } } },
	["outfit.starter_m"] = { id = "outfit.starter_m", name = "STARTER // M", collection = "collection.starter", body = "masc_medium", skin = "skin.default",
		slots = { face = { "face.starter_m", "violet" }, hair = { "hair.starter_spike_crop", "ash" }, hair_acc = { "hair_acc.x_clip", "lavender" },
			face_acc = { "face_acc.starter_mask", "charcoal" }, undershirt = { "undershirt.starter_tee", "white" },
			outerwear = { "outerwear.starter_jacket", "charcoal_lavender" }, gloves = { "gloves.starter_fingerless", "charcoal" },
			lower = { "lower.starter_cargo", "charcoal" }, footwear = { "footwear.starter_chunk", "white_lavender" }, waist = { "waist.starter_belt", "lavender" },
			eyes = { "eyes.vesper", "painted" }, pupils = { "pupils.vesper", "painted" }, brows = { "brows.vesper", "painted" }, mouth = { "mouth.vesper", "painted" } } },
}

-- a bundle = something a future shop could offer as one purchase. No price, no discount rule, no purchase code.
M.Bundles = {
	-- the starter collection is not for sale; this row only exercises the data shape
	["bundle.starter"] = { id = "bundle.starter", name = "STARTER SET", collection = "collection.starter", availability = "default" },
}

------------------------------------------------------------------------------------------------------------- queries
function M.availabilityOf(itemId: string, catalog): string
	local item = catalog.Items[itemId]
	if not item then return "unknown" end
	if item.availability then return item.availability end
	local col = item.collection and M.Collections[item.collection]
	return col and col.availability or "default"
end

-- items of a collection that exist in the catalog; with a body id, only the ones that body can wear
function M.itemsOf(collectionId: string, catalog, bodyId: string?)
	local col = M.Collections[collectionId]
	local out = {}
	if not col then return out end
	for _, id in ipairs(col.items) do
		local item = catalog.Items[id]
		if item then
			local fitsBody = true
			if bodyId then
				fitsBody = (not item.bodies or table.find(item.bodies, bodyId) ~= nil) and Schema.variant(item, bodyId, catalog) ~= nil
			end
			if fitsBody then table.insert(out, item) end
		end
	end
	return out
end

-- every collection an item belongs to (an item may be listed by more than one collection)
function M.collectionsOf(itemId: string)
	local out = {}
	for id, col in pairs(M.Collections) do
		if table.find(col.items, itemId) then table.insert(out, id) end
	end
	table.sort(out)
	return out
end

-- the item ids a bundle contains
function M.bundleItems(bundleId: string)
	local b = M.Bundles[bundleId]
	if not b then return {} end
	if b.items then return table.clone(b.items) end
	local col = b.collection and M.Collections[b.collection]
	return col and table.clone(col.items) or {}
end

------------------------------------------------------------------------------------------------------------ previews
-- Every preview returns a NEW appearance and a list of issues. The player's own appearance is never modified, so a
-- shop preview can be thrown away exactly like the customization menu's draft.

-- the complete outfit as designed (its own body)
function M.outfitAppearance(outfitId: string, catalog)
	local o = M.Outfits[outfitId]
	if not o then return nil, { "unknown outfit " .. tostring(outfitId) } end
	local a = { schema = Schema.VERSION, body = o.body, skin = o.skin, slots = {}, colors = {} }
	for slot, pair in pairs(o.slots) do
		a.slots[slot], a.colors[slot] = pair[1], pair[2]
	end
	return Schema.validate(a, catalog)
end

-- "preview the complete collection on MY character": the collection's pieces on the player's current body, over what
-- they already wear. Pieces with no fitted version for that body are skipped and reported.
function M.previewCollection(appearance, collectionId: string, catalog)
	local out = Schema.clone(appearance)
	local issues = {}
	local col = M.Collections[collectionId]
	if not col then return out, { "unknown collection " .. tostring(collectionId) } end
	-- colourways from the collection's outfit that was designed for a body with the same fit, when there is one
	-- where that outfit names a piece for a slot, that piece wins the slot over other pieces of the collection
	local ways, chosen = {}, {}
	for _, oid in ipairs(col.outfits or {}) do
		local o = M.Outfits[oid]
		if o and Schema.fitOf(o.body, catalog) == Schema.fitOf(out.body, catalog) then
			for slot, pair in pairs(o.slots) do ways[pair[1]] = pair[2]; chosen[slot] = pair[1] end
		end
	end
	for _, id in ipairs(col.items) do
		local item = catalog.Items[id]
		if item and (chosen[item.slot] == nil or chosen[item.slot] == id) then
			local ok, res = Schema.equip(out, id, catalog, ways[id])
			if not ok then table.insert(issues, id .. ": " .. tostring(res)) end
		end
	end
	return out, issues
end

-- "preview one piece alongside what I already wear"
function M.previewPiece(appearance, itemId: string, catalog, colourway)
	local out = Schema.clone(appearance)
	local ok, res = Schema.equip(out, itemId, catalog, colourway)
	if not ok then return out, { itemId .. ": " .. tostring(res) } end
	local issues = {}
	for _, removed in ipairs(res) do table.insert(issues, "replaces " .. removed.id) end
	return out, issues
end

----------------------------------------------------------------------------------------------- ownership (future, pure)
-- Ownership is tracked PER INDIVIDUAL COSMETIC. `owned` is a plain set { [itemId] = true } that a future server would
-- load from its own storage; nothing here stores or grants anything.
--   grants: optional set of server-side grants, e.g. { developer = true } for an authorised developer account.

function M.owns(itemId: string, catalog, owned, grants): boolean
	local how = M.availabilityOf(itemId, catalog)
	if how == "default" or how == "test" then return true end
	if M.ServerGrantOnly[how] then return grants ~= nil and grants[how] == true end
	return owned ~= nil and owned[itemId] == true
end

-- the function AppearanceSchema.validate takes as `entitlement` (SERVER use)
function M.entitlement(catalog, owned, grants)
	return function(itemId: string): boolean
		return M.owns(itemId, catalog, owned, grants)
	end
end

-- which pieces of a bundle the player does not have yet (what a "complete the set" offer would be based on)
function M.missing(bundleId: string, catalog, owned, grants)
	local out = {}
	for _, id in ipairs(M.bundleItems(bundleId)) do
		if catalog.Items[id] and not M.owns(id, catalog, owned, grants) then table.insert(out, id) end
	end
	return out
end

-- consistency check of the tables above against the catalog -> list of problems (empty = consistent)
function M.check(catalog)
	local problems = {}
	for id, col in pairs(M.Collections) do
		if col.id ~= id then table.insert(problems, id .. ": id field differs") end
		if not table.find(M.Availability, col.availability) then table.insert(problems, id .. ": unknown availability") end
		for _, itemId in ipairs(col.items) do
			if not catalog.Items[itemId] then table.insert(problems, id .. ": unknown item " .. itemId) end
		end
		for _, oid in ipairs(col.outfits or {}) do
			if not M.Outfits[oid] then table.insert(problems, id .. ": unknown outfit " .. oid) end
		end
	end
	for id, o in pairs(M.Outfits) do
		if not catalog.Bodies[o.body] then table.insert(problems, id .. ": unknown body " .. tostring(o.body)) end
		for slot, pair in pairs(o.slots) do
			local item = catalog.Items[pair[1]]
			if not item then
				table.insert(problems, id .. ": unknown item " .. tostring(pair[1]))
			else
				if item.slot ~= slot then table.insert(problems, id .. ": " .. pair[1] .. " is not a " .. slot .. " item") end
				if not Schema.wayIndex(item, pair[2]) then table.insert(problems, id .. ": " .. pair[1] .. " has no colourway " .. tostring(pair[2])) end
				if Schema.variant(item, o.body, catalog) == nil then table.insert(problems, id .. ": " .. pair[1] .. " has no fitted version for " .. o.body) end
			end
		end
	end
	for id, b in pairs(M.Bundles) do
		if b.collection and not M.Collections[b.collection] then table.insert(problems, id .. ": unknown collection") end
		if b.price ~= nil then table.insert(problems, id .. ": price fields are not allowed in this milestone") end
	end
	for id, item in pairs(catalog.Items) do
		if not table.find(M.Availability, M.availabilityOf(id, catalog)) then table.insert(problems, id .. ": unknown availability") end
		if item.collection and not M.Collections[item.collection] then table.insert(problems, id .. ": unknown collection " .. item.collection) end
	end
	table.sort(problems)
	return problems
end

return M
