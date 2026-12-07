--!nonstrict
-- WORLD.EXE shared appearance schema, VERSION 2 (Modular Character Foundation v1, owner directive 2026-12-06).
-- Version 1 = Lobby Character Customization v1 (draft PR #31). Version 1 text still loads (see S.migrate).
-- One plain table describes how a character looks. It is read by the lobby character now and by the arena character
-- and the first-person rig later. It never contains gameplay data: class, hit volumes, movement and damage do not read
-- it and cosmetics cannot change them.
--
--   appearance = {
--     schema = 2,
--     body   = "fem_medium",                -- BASE BODY id (CosmeticCatalog.Bodies). Separate from cosmetics and class.
--     skin   = "skin.default",              -- SKIN id (CosmeticCatalog.Skins)
--     slots  = { [slotId] = itemId },       -- at most one item per cosmetic slot; a missing key = nothing equipped
--     colors = { [slotId] = colourwayId },  -- STABLE colourway id of the equipped item (first colourway when missing)
--   }
--
-- What changed from version 1:
--   * colourways are stored by a stable id ("graphite"), not by list position. Text form: slot=item@colourway.
--   * "upper" is split into two independent layers: "undershirt" and "outerwear". Version 1 "upper" loads as outerwear.
--   * new slots "hair_acc" (hair clips and similar) and "ear_acc" (studs, rings; rigid to the head). "face" = facial appearance, "face_acc" = masks and face accessories.
--   * a body row carries `fit`; an item may carry fitted variants per fit under ONE item id (item.fits).
--   * facial features are independent picks in their own slots: "eyes", "brows", "mouth", "markings", plus "face" (the head's
--     base face). An expression is a runtime state, not a pick. See S.faceLayers. Added 2026-12-06 (head benchmark).
--   * "pupils" is its own slot and facial artwork may be given as one image per card and state (S.faceCards). Added
--     2026-12-07 (Modular Character Foundation v2: the accepted head draws eyes, pupils, brows and mouth on separate cards).
--   * region list extended for split production bodies (torso_upper / torso_lower); "torso" stays as an alias.
--
-- Stable identifiers: slot ids never change meaning; item ids and colourway ids are never reused or renamed.
-- An item id is historically "<slotId>.<name>"; the item's `slot` field is authoritative (three version 1 items keep
-- their "upper." ids and now live in the outerwear slot).
-- Adding a category = adding one row to S.Slots (the menu, the renderer and the adapter are driven by this list).
local S = {}

S.VERSION = 2

-- menu order. kind: "body" | "skin" | "cosmetic". fp = the first-person slot this category feeds (PR #30 names);
-- fpLayer orders slots that feed the same first-person slot (the higher layer wins when it has a visible form).
S.Slots = {
	{ id = "body", label = "BASE BODY", kind = "body" },
	{ id = "skin", label = "SKIN", kind = "skin" },
	{ id = "face", label = "FACE", kind = "cosmetic", faceLayer = 1 },
	{ id = "eyes", label = "EYES", kind = "cosmetic", faceLayer = 5 },
	{ id = "pupils", label = "PUPILS", kind = "cosmetic", faceLayer = 4 },
	{ id = "brows", label = "BROWS", kind = "cosmetic", faceLayer = 6 },
	{ id = "mouth", label = "MOUTH", kind = "cosmetic", faceLayer = 3 },
	{ id = "markings", label = "FACE MARKINGS", kind = "cosmetic", faceLayer = 2 },
	{ id = "hair", label = "HAIR", kind = "cosmetic" },
	{ id = "hair_acc", label = "HAIR ACCESSORY", kind = "cosmetic" },
	{ id = "ear_acc", label = "EARS", kind = "cosmetic" },
	{ id = "headwear", label = "HEADWEAR", kind = "cosmetic" },
	{ id = "face_acc", label = "MASK / FACE", kind = "cosmetic" },
	{ id = "undershirt", label = "UNDERSHIRT", kind = "cosmetic", fp = "sleeve", fpLayer = 1 },
	{ id = "outerwear", label = "OUTERWEAR", kind = "cosmetic", fp = "sleeve", fpLayer = 2 },
	{ id = "lower", label = "LOWER BODY", kind = "cosmetic" },
	{ id = "gloves", label = "GLOVES", kind = "cosmetic", fp = "gloves" },
	{ id = "footwear", label = "FOOTWEAR", kind = "cosmetic" },
	{ id = "back", label = "BACK", kind = "cosmetic" },
	{ id = "arm_acc", label = "ARM / WRIST", kind = "cosmetic", fp = "arm" },
	{ id = "waist", label = "WAIST", kind = "cosmetic" },
}
S.SlotById = {}
for i, s in ipairs(S.Slots) do
	s.order = i
	S.SlotById[s.id] = s
end
-- slot ids of older schema versions -> current slot id
S.SlotAlias = { upper = "outerwear" }

-- body regions an item may hide under it. Production bodies are split into these; the renderer hides the union.
S.Regions = { "hair_top", "hair_back", "face_upper", "face_lower", "ears", "neck", "torso_upper", "midriff", "torso_lower",
	"arms_upper", "arms_lower", "hands", "legs_upper", "legs_lower", "feet" }
S.RegionAlias = { torso = { "torso_upper", "torso_lower" } }

-- attachment convention: every rigid cosmetic piece is placed relative to one R15 part of the character rig.
-- Frame = that part's CFrame (origin at the part centre); +Y up, -Z the character's front, +X the character's right.
S.Attach = { "Head", "UpperTorso", "LowerTorso", "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand",
	"LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot" }

-- Facial features (standardized head benchmark, 2026-12-06). PROPOSAL until the head benchmark is reviewed.
-- Every feature layer is painted in the same full-face cell: the cell has the framing of the face mesh's UV square,
-- transparent where the layer has no paint. An image holds cols x rows cells; columns are expressions, rows are
-- designs or painted colour variants. Layers are stacked in faceLayer order (S.Slots), lowest first.
S.Expressions = { "neutral", "happy", "angry", "shock", "blink" } -- runtime states, never owned; every style paints the first four
S.ExpressionSet = {}
for _, e in ipairs(S.Expressions) do S.ExpressionSet[e] = true end
S.FaceCell = { px = 256, cols = 4, rows = 4 } -- 256-pixel cells in a 1024 image (artist: 128 loses lash notches and iris highlights)
-- where the face canvas sits in the shared head UV (agreed with Session 3): u 0..0.625, v 0.375..1.0, Blender UV convention
-- (v up). A feature cell has exactly this framing. The face planes are a separate mesh object using these same UVs.
S.FaceFrame = { u0 = 0, v0 = 0.375, size = 0.625 }
-- landmarks inside the face canvas (0..1 across the canvas, v up), from the female benchmark head; fixed for every future head
S.FaceLandmarks = { eyeLeft = Vector2.new(0.653, 0.459), eyeRight = Vector2.new(0.347, 0.459), browLine = 0.573, noseTip = 0.317, mouth = Vector2.new(0.5, 0.203) }
-- head attachment points every standard head provides (same names, positions on the bare head)
S.HeadAttach = { "HairAttachment", "HatAttachment", "HairAccessoryAttachment", "FaceFrontAttachment", "FaceCenterAttachment",
	"NeckAttachment", "LeftEarAttachment", "RightEarAttachment", "HeadsetAttachment" }

-- limits applied before any text is parsed (server-side hardening; see S.decode)
S.Limits = { textLength = 1024, idLength = 64 }

-- The catalog most functions need. Set once by S.use(catalog); functions that receive a catalog also remember it.
S.catalog = nil
function S.use(catalog)
	S.catalog = catalog
	return S
end
local function cat(catalog)
	if catalog then
		S.catalog = S.catalog or catalog
		return catalog
	end
	if not S.catalog then
		local m = script and script.Parent and script.Parent:FindFirstChild("CosmeticCatalog")
		if m then S.catalog = require(m) end
	end
	return S.catalog
end

function S.new(body: string?, skin: string?)
	local c = S.catalog
	return { schema = S.VERSION, body = body or (c and c.DefaultBody) or "neto_ref", skin = skin or (c and c.DefaultSkin) or "skin.default", slots = {}, colors = {} }
end

function S.clone(a)
	local b = S.new(a.body, a.skin)
	for k, v in pairs(a.slots) do b.slots[k] = v end
	for k, v in pairs(a.colors) do b.colors[k] = v end
	return b
end

-- colourway helpers. A colourway = { id (stable), name, primary, accent, ... }.
function S.wayIndex(item, wayId): number?
	if not item or not item.colorways then return nil end
	for i, w in ipairs(item.colorways) do
		if w.id == wayId then return i end
	end
	return nil
end
-- position of the equipped colourway in the item's list (what the menu and the renderer draw). 1 when unknown.
function S.colorOf(a, slot: string, catalog): number
	local c = cat(catalog)
	local item = c and c.Items[a.slots[slot] or ""]
	local v = a.colors[slot]
	if type(v) == "number" then return v end -- a version 1 appearance that has not been validated yet
	return S.wayIndex(item, v) or 1
end
-- the stable colourway id (nil when the slot is empty)
function S.colorId(a, slot: string, catalog): string?
	local c = cat(catalog)
	local item = c and c.Items[a.slots[slot] or ""]
	if not item then return nil end
	local w = item.colorways and item.colorways[S.colorOf(a, slot, c)]
	return w and w.id or nil
end
function S.way(a, slot: string, catalog)
	local c = cat(catalog)
	local item = c and c.Items[a.slots[slot] or ""]
	return item and item.colorways and item.colorways[S.colorOf(a, slot, c)] or nil
end

function S.equal(a, b): boolean
	if a.body ~= b.body or a.skin ~= b.skin then return false end
	for _, s in ipairs(S.Slots) do
		if a.slots[s.id] ~= b.slots[s.id] then return false end
		if a.slots[s.id] and S.colorOf(a, s.id) ~= S.colorOf(b, s.id) then return false end
	end
	return true
end

-- number of slots that differ (for the "unapplied changes" indicator)
function S.diff(a, b): number
	local n = 0
	if a.body ~= b.body then n += 1 end
	if a.skin ~= b.skin then n += 1 end
	for _, s in ipairs(S.Slots) do
		if a.slots[s.id] ~= b.slots[s.id] or (a.slots[s.id] and S.colorOf(a, s.id) ~= S.colorOf(b, s.id)) then n += 1 end
	end
	return n
end

-- stable text form (slot order fixed):
--   "v2|fem_medium|skin.default|outerwear=outerwear.starter_jacket@lavender;lower=lower.starter_cargo@charcoal"
-- This is the form a lobby -> arena hand-over and any later storage would carry. No hand-over or storage exists yet.
function S.encode(a, catalog): string
	local parts = {}
	for _, s in ipairs(S.Slots) do
		local id = a.slots[s.id]
		if id then
			local way = S.colorId(a, s.id, catalog)
			table.insert(parts, s.id .. "=" .. id .. (if way then "@" .. way else ""))
		end
	end
	return string.format("v%d|%s|%s|%s", S.VERSION, a.body, a.skin, table.concat(parts, ";"))
end

-- text -> appearance (not yet validated: always pass the result through S.validate before use).
-- Refuses: non-strings, over-long text, characters outside the id alphabet, newer versions, duplicate slots.
function S.decode(str)
	if type(str) ~= "string" then return nil, "not an appearance string" end
	if #str > S.Limits.textLength then return nil, "appearance text too long" end
	if string.find(str, "[^%w_%.|=;@#%-]") then return nil, "appearance text has characters that are not allowed" end
	local v, body, skin, rest = string.match(str, "^v(%d+)|([%w_%.%-]*)|([%w_%.%-]*)|(.*)$")
	if not v then return nil, "not an appearance string" end
	if #body > S.Limits.idLength or #skin > S.Limits.idLength then return nil, "identifier too long" end
	local a = { schema = tonumber(v), body = body, skin = skin, slots = {}, colors = {} }
	local count = 0
	for entry in string.gmatch(rest, "[^;]+") do
		count += 1
		if count > #S.Slots then return nil, "too many entries" end
		local slot, id, sep, c = string.match(entry, "^([%w_]+)=([%w_%.%-]+)([@#]?)([%w_%-]*)$")
		if slot and #id <= S.Limits.idLength and #c <= S.Limits.idLength then
			if a.slots[slot] ~= nil then return nil, "slot " .. slot .. " appears twice" end
			a.slots[slot] = id
			if sep == "#" then
				a.colors[slot] = tonumber(c) -- version 1: list position; S.validate turns it into the stable id
			elseif sep == "@" and c ~= "" then
				a.colors[slot] = c
			end
		end
	end
	return S.migrate(a)
end

-- older schema versions are upgraded here
function S.migrate(a)
	local v = a.schema or 1
	if v > S.VERSION then return nil, "appearance schema " .. tostring(v) .. " is newer than this build" end
	if v < 2 then
		-- version 1 -> 2: renamed slots. Colour positions stay numbers until S.validate resolves them against the catalog
		-- (version 1 colourway lists are frozen: entries are only ever appended, so a position still names the same colour).
		for old, new in pairs(S.SlotAlias) do
			if a.slots[old] ~= nil and a.slots[new] == nil then
				a.slots[new], a.colors[new] = a.slots[old], a.colors[old]
			end
			a.slots[old], a.colors[old] = nil, nil
		end
	end
	a.schema = S.VERSION
	return a
end

------------------------------------------------------------------------------------------------------- compatibility
local function listHas(list, v)
	if not list then return false end
	for _, x in ipairs(list) do if x == v then return true end end
	return false
end

-- does item A forbid item B? conflicts entries are item ids or "slot:<slotId>" (everything in that slot)
local function forbids(a, b): boolean
	return listHas(a.conflicts, b.id) or listHas(a.conflicts, "slot:" .. b.slot)
end
function S.conflict(a, b): boolean
	return forbids(a, b) or forbids(b, a)
end

-- the fit key of a body ("f", "m", ...). Bodies without one use their own id.
function S.fitOf(bodyId: string, catalog): string
	local c = cat(catalog)
	local body = c and c.Bodies[bodyId]
	return body and body.fit or bodyId
end

-- Fitted variants: ONE logical item id, one fitted mesh / piece list per body fit.
--   item.fits = { f = { pieces = {...}, mesh = "...", hides = {...}? }, m = { ... } }
-- An item without `fits` is one shape for every body (rigid accessories, version 1 test pieces).
-- Returns the variant table for this body (the item itself when it has no fitted variants), or nil when none fits.
function S.variant(item, bodyId: string, catalog)
	if not item.fits then return item end
	return item.fits[S.fitOf(bodyId, catalog)]
end

-- can this item be worn on this body at all? -> ok, reason
function S.canEquip(appearance, item, catalog): (boolean, string?)
	if item.bodies and not listHas(item.bodies, appearance.body) then
		return false, "Not available for this base body"
	end
	if S.variant(item, appearance.body, catalog) == nil then
		return false, "No fitted version for this base body yet"
	end
	if item.placeholder then return false, "No usable asset yet" end
	return true
end

-- items currently equipped that would be removed if `item` were equipped (other slots only)
function S.blockedBy(appearance, item, catalog)
	local out = {}
	for slot, id in pairs(appearance.slots) do
		local other = catalog.Items[id]
		if other and slot ~= item.slot and S.conflict(item, other) then table.insert(out, other) end
	end
	table.sort(out, function(x, y) return x.id < y.id end)
	return out
end

-- equip (replaces the slot's item, removes conflicting items in other slots) -> ok, removedItems | reason
-- color: a colourway id, or a list position (the menu passes positions)
function S.equip(appearance, itemId: string, catalog, color)
	cat(catalog)
	local item = catalog.Items[itemId]
	if not item then return false, "Unknown item " .. tostring(itemId) end
	local ok, why = S.canEquip(appearance, item, catalog)
	if not ok then return false, why end
	local removed = S.blockedBy(appearance, item, catalog)
	for _, o in ipairs(removed) do
		appearance.slots[o.slot] = nil
		appearance.colors[o.slot] = nil
	end
	local ways = item.colorways or {}
	local index
	if type(color) == "number" then
		index = math.clamp(color, 1, math.max(#ways, 1))
	elseif type(color) == "string" then
		index = S.wayIndex(item, color) or 1
	elseif appearance.slots[item.slot] == itemId then
		index = S.colorOf(appearance, item.slot, catalog)
	else
		index = 1
	end
	appearance.slots[item.slot] = itemId
	appearance.colors[item.slot] = ways[index] and ways[index].id or nil
	return true, removed
end

function S.unequip(appearance, slot: string)
	appearance.slots[slot] = nil
	appearance.colors[slot] = nil
end

-- Cleaned copy + list of problems. Never throws, never returns a broken appearance.
--   unknown ids, wrong slot, body restrictions, missing fitted variant, conflicts (resolved in menu order),
--   unknown colourway (-> the item's first), version 1 colour positions (-> stable ids).
-- entitlement (optional, SERVER): function(itemId, colourwayId) -> boolean. Items it refuses are dropped.
--   Without it nothing is checked for ownership (the local prototype owns nothing and stores nothing).
function S.validate(appearance, catalog, entitlement)
	cat(catalog)
	local issues = {}
	if type(appearance) ~= "table" or type(appearance.slots) ~= "table" then
		return S.new(catalog.DefaultBody, catalog.DefaultSkin), { "not an appearance" }
	end
	local out = { schema = S.VERSION, body = appearance.body, skin = appearance.skin, slots = {}, colors = {} }
	local body = type(out.body) == "string" and catalog.Bodies[out.body] or nil
	if not body or body.pending then
		table.insert(issues, (if body then "body not available yet " else "unknown body ") .. tostring(out.body)); out.body = catalog.DefaultBody
	end
	if type(out.skin) ~= "string" or not catalog.Skins[out.skin] then
		table.insert(issues, "unknown skin " .. tostring(out.skin)); out.skin = catalog.DefaultSkin
	end
	local colors = type(appearance.colors) == "table" and appearance.colors or {}
	for _, s in ipairs(S.Slots) do
		local id = appearance.slots[s.id]
		if id ~= nil then
			local item = type(id) == "string" and catalog.Items[id] or nil
			if not item or item.slot ~= s.id then
				table.insert(issues, "dropped " .. tostring(id) .. " (not an item of " .. s.id .. ")")
			else
				local ok, why = S.canEquip(out, item, catalog)
				local clash = ok and S.blockedBy(out, item, catalog) or {}
				local ways = item.colorways or {}
				local c = colors[s.id]
				local index
				if type(c) == "number" then
					index = math.clamp(math.floor(c), 1, math.max(#ways, 1))
				elseif type(c) == "string" then
					index = S.wayIndex(item, c)
					if not index then
						table.insert(issues, id .. ": unknown colourway " .. c .. ", using " .. tostring(ways[1] and ways[1].id))
						index = 1
					end
				else
					index = 1
				end
				local wayId = ways[index] and ways[index].id or nil
				if not ok then
					table.insert(issues, "dropped " .. id .. " (" .. tostring(why) .. ")")
				elseif #clash > 0 then
					table.insert(issues, "dropped " .. id .. " (conflicts with " .. clash[1].id .. ")")
				elseif entitlement and not entitlement(id, wayId) then
					table.insert(issues, "dropped " .. id .. " (not owned)")
				else
					out.slots[s.id] = id
					out.colors[s.id] = wayId
				end
			end
		end
	end
	for slot in pairs(appearance.slots) do
		if not S.SlotById[slot] then table.insert(issues, "dropped unknown slot " .. tostring(slot)) end
	end
	return out, issues
end

-- change the base body; items without a fitted version for the new body are dropped -> cleaned appearance, issues
function S.withBody(appearance, bodyId: string, catalog)
	local b = S.clone(appearance)
	b.body = bodyId
	return S.validate(b, catalog)
end

-- set of body regions hidden by the equipped items (aliases expanded; a fitted variant may carry its own list)
function S.hidden(appearance, catalog)
	local set = {}
	for _, id in pairs(appearance.slots) do
		local item = catalog.Items[id]
		local v = item and S.variant(item, appearance.body, catalog)
		local hides = (v and v.hides) or (item and item.hides)
		if hides then
			for _, r in ipairs(hides) do
				local alias = S.RegionAlias[r]
				if alias then
					for _, x in ipairs(alias) do set[x] = true end
				else
					set[r] = true
				end
			end
		end
	end
	return set
end

-- Ordered face layers for a renderer (pure data; no instances). expression: a runtime expression id, default "neutral". Each entry: { slot, item, colourway, atlas, col, row, cols, rows, uvScale, uvOffset, tint, z }.
-- A feature without a cell for the expression falls back to its neutral cell. Items without `art` give no layer.
function S.faceLayers(appearance, catalog, expression: string?)
	local c = cat(catalog)
	local expr = (expression and S.ExpressionSet[expression]) and expression or "neutral"
	local out = {}
	for _, s in ipairs(S.Slots) do
		local item = s.faceLayer and c.Items[appearance.slots[s.id] or ""] or nil
		local art = item and item.art
		if art and type(art.cells) == "table" then
			local col = art.cells[expr] or art.cells.neutral
			if col then
				local w = S.way(appearance, s.id, c)
				local cols, rows = art.cols or S.FaceCell.cols, art.rows or S.FaceCell.rows
				local row = (w and w.row) or art.row or 1
				table.insert(out, { slot = s.id, item = item.id, colourway = w and w.id or nil, atlas = art.atlas, col = col, row = row, cols = cols, rows = rows,
					uvScale = Vector2.new(1 / cols, 1 / rows), uvOffset = Vector2.new((col - 1) / cols, (row - 1) / rows),
					tint = (art.tint and w) and w.primary or nil, z = s.faceLayer, expression = art.cells[expr] and expr or "neutral" })
			end
		end
	end
	table.sort(out, function(a, b) return a.z < b.z end)
	return out
end

-- CARD FACES (Modular Character Foundation v2, 2026-12-07).
-- The accepted head draws its face on small separate meshes ("cards") that sit just in front of the skin and are rigid
-- to the head: pupils behind eyes behind brows, and the mouth on its own. Each card shows ONE whole image; a card cannot pick a cell
-- out of an atlas (SurfaceAppearance has no UV offset; measured in Studio). So card artwork is listed as one image per
-- state, and a state change is an image change on a card that already exists. No geometry is rebuilt.
--   art = {
--     card   = "eyes",                         -- the card this item paints. Without it the image belongs to the head skin
--                                              -- texture (base face, markings) and is laid over the skin in faceLayer order.
--     images = { neutral = <image name>, blink = <image name>, ... },   -- "neutral" required; others fall back to it
--     fitImages = { m = { neutral = ..., ... } }?,    -- artwork redrawn for another head variant, under the SAME item id
--     hide   = { blink = { "pupils" } }?,      -- cards that must not be drawn while this item shows that state
--     tint   = true?,                          -- neutral-value artwork coloured from the colourway's primary colour
--   }
-- A colourway may carry its own `images` table (a painted colour variant). Image names are source names, not asset ids.
S.FaceCards = { "pupils", "eyes", "brows", "mouth" } -- pupils, eyes, brows: back to front
S.FaceCardSet = {}
for _, c in ipairs(S.FaceCards) do S.FaceCardSet[c] = true end

-- What a renderer needs to draw a card face (pure data; no instances). expression: runtime state, default "neutral".
-- Returns {
--   expression = <state asked for, or "neutral">,
--   cards = { [cardId] = { card, slot, item, colourway, image, key, tint, visible, expression } },
--   skin  = { ordered layers of the head skin texture: same fields, no card },
--   skinKey = one string naming the composed skin texture,
-- }
-- `key` names a finished image (source image plus tint). Two characters with the same key can show the SAME image
-- resource; two characters with the same skinKey can share one composed skin texture. See FaceImageCache.
function S.faceCards(appearance, catalog, expression: string?)
	local c = cat(catalog)
	local expr = (expression and S.ExpressionSet[expression]) and expression or "neutral"
	local fit = S.fitOf(appearance.body, c)
	local out = { expression = expr, cards = {}, skin = {}, skinKey = "" }
	local hidden = {}
	for _, s in ipairs(S.Slots) do
		local item = s.faceLayer and c.Items[appearance.slots[s.id] or ""] or nil
		local art = item and item.art
		if art and type(art.images) == "table" then
			local w = S.way(appearance, s.id, c)
			local set = (w and w.images) or (art.fitImages and art.fitImages[fit]) or art.images
			local image = set[expr] or set.neutral or art.images[expr] or art.images.neutral
			if image then
				local tint = (art.tint and w) and w.primary or nil
				local e = { slot = s.id, item = item.id, colourway = w and w.id or nil, image = image, tint = tint, z = s.faceLayer,
					key = image .. (if tint then "#" .. tint:ToHex() else ""), expression = if set[expr] then expr else "neutral", visible = true }
				if art.card and S.FaceCardSet[art.card] then
					e.card = art.card
					out.cards[art.card] = e
				else
					table.insert(out.skin, e)
				end
				local hide = art.hide and art.hide[expr]
				if hide then
					for _, cardId in ipairs(hide) do hidden[cardId] = true end
				end
			end
		end
	end
	for cardId in pairs(hidden) do
		if out.cards[cardId] then out.cards[cardId].visible = false end
	end
	table.sort(out.skin, function(a, b) return a.z < b.z end)
	local keys = { appearance.skin }
	for _, l in ipairs(out.skin) do table.insert(keys, l.key) end
	out.skinKey = table.concat(keys, "+")
	return out
end

-- every image key a character's face needs in ANY expression (what a cache would keep ready), sorted
function S.faceImageKeys(appearance, catalog)
	local set = {}
	for _, expr in ipairs(S.Expressions) do
		local f = S.faceCards(appearance, catalog, expr)
		for _, e in pairs(f.cards) do set[e.key] = true end
		set["skin:" .. f.skinKey] = true
	end
	local out = {}
	for k in pairs(set) do table.insert(out, k) end
	table.sort(out)
	return out
end

return S
