--!nonstrict
-- WORLD.EXE shared appearance schema, VERSION 1 (Lobby Character Customization v1, owner directive 2026-12-06).
-- One plain table describes how a character looks. It is meant to be read by the lobby character now and by the
-- arena character and the first-person rig later. It never contains gameplay data: class, hit volumes, movement and
-- damage do not read it and cosmetics cannot change them.
--
--   appearance = {
--     schema = 1,
--     body   = "neto_ref",            -- BASE BODY id (CosmeticCatalog.Bodies). Separate from cosmetics and from class.
--     skin   = "skin.default",        -- SKIN id (CosmeticCatalog.Skins)
--     slots  = { [slotId] = itemId }, -- at most one item per cosmetic slot; a missing key = nothing equipped
--     colors = { [slotId] = n },      -- colourway index of the equipped item (1 when missing)
--   }
--
-- Stable identifiers: slot ids below never change meaning; item ids are "<slotId>.<name>" and are never reused.
-- Adding a category = adding one row to S.Slots (the menu, the renderer and the adapter are driven by this list).
local S = {}

S.VERSION = 1

-- menu order. kind: "body" | "skin" | "cosmetic". fp = the first-person slot this category feeds (PR #30 names).
S.Slots = {
	{ id = "body", label = "BASE BODY", kind = "body" },
	{ id = "skin", label = "SKIN", kind = "skin" },
	{ id = "hair", label = "HAIR", kind = "cosmetic" },
	{ id = "face", label = "FACE", kind = "cosmetic" },
	{ id = "headwear", label = "HEADWEAR", kind = "cosmetic" },
	{ id = "face_acc", label = "FACE ACCESSORY", kind = "cosmetic" },
	{ id = "upper", label = "UPPER BODY", kind = "cosmetic", fp = "sleeve" },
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

-- body regions an item may ask the character to hide under it (schema support; see CosmeticRenderer for what v1 does)
S.Regions = { "hair_top", "hair_back", "face_upper", "face_lower", "torso", "arms_upper", "arms_lower", "hands", "legs_upper", "legs_lower", "feet", "midriff", "neck", "ears" }

-- attachment convention: every cosmetic piece is placed relative to one R15 part of the character rig.
-- Frame = that part's CFrame (origin at the part centre); +Y up, -Z the character's front, +X the character's right.
S.Attach = { "Head", "UpperTorso", "LowerTorso", "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand",
	"LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot" }

function S.new(body: string?, skin: string?)
	return { schema = S.VERSION, body = body or "neto_ref", skin = skin or "skin.default", slots = {}, colors = {} }
end

function S.clone(a)
	local b = S.new(a.body, a.skin)
	for k, v in pairs(a.slots) do b.slots[k] = v end
	for k, v in pairs(a.colors) do b.colors[k] = v end
	return b
end

function S.colorOf(a, slot: string): number
	return a.colors[slot] or 1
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

-- stable text form (slot order fixed): "v1|neto_ref|skin.default|headwear=headwear.cap_signal#2;back=back.pack_courier#1"
-- This is the form a future lobby -> arena hand-over would carry. No hand-over exists yet.
function S.encode(a): string
	local parts = {}
	for _, s in ipairs(S.Slots) do
		local id = a.slots[s.id]
		if id then table.insert(parts, s.id .. "=" .. id .. "#" .. tostring(S.colorOf(a, s.id))) end
	end
	return string.format("v%d|%s|%s|%s", a.schema or S.VERSION, a.body, a.skin, table.concat(parts, ";"))
end

function S.decode(str: string)
	local v, body, skin, rest = string.match(str, "^v(%d+)|([^|]*)|([^|]*)|(.*)$")
	if not v then return nil, "not an appearance string" end
	local a = S.new(body, skin)
	a.schema = tonumber(v)
	for entry in string.gmatch(rest, "[^;]+") do
		local slot, id, c = string.match(entry, "^([%w_]+)=([%w_%.]+)#(%d+)$")
		if slot then
			a.slots[slot] = id
			a.colors[slot] = tonumber(c)
		end
	end
	return S.migrate(a)
end

-- older schema versions are upgraded here (none exist yet)
function S.migrate(a)
	if (a.schema or 1) > S.VERSION then return nil, "appearance schema " .. tostring(a.schema) .. " is newer than this build" end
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

-- can this item be worn on this body at all? -> ok, reason
function S.canEquip(appearance, item): (boolean, string?)
	if item.bodies and not listHas(item.bodies, appearance.body) then
		return false, "Not available for this base body"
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
function S.equip(appearance, itemId: string, catalog, color: number?)
	local item = catalog.Items[itemId]
	if not item then return false, "Unknown item " .. tostring(itemId) end
	local ok, why = S.canEquip(appearance, item)
	if not ok then return false, why end
	local removed = S.blockedBy(appearance, item, catalog)
	for _, o in ipairs(removed) do
		appearance.slots[o.slot] = nil
		appearance.colors[o.slot] = nil
	end
	local n = item.colorways and #item.colorways or 1
	local keep = (appearance.slots[item.slot] == itemId) and appearance.colors[item.slot] or 1
	appearance.slots[item.slot] = itemId
	appearance.colors[item.slot] = math.clamp(color or keep or 1, 1, math.max(n, 1))
	return true, removed
end

function S.unequip(appearance, slot: string)
	appearance.slots[slot] = nil
	appearance.colors[slot] = nil
end

-- cleaned copy + list of problems (unknown ids, wrong slot, body restrictions, conflicts resolved in menu order)
function S.validate(appearance, catalog)
	local out, issues = S.new(appearance.body, appearance.skin), {}
	if not catalog.Bodies[out.body] then
		table.insert(issues, "unknown body " .. tostring(out.body)); out.body = catalog.DefaultBody
	end
	if not catalog.Skins[out.skin] then
		table.insert(issues, "unknown skin " .. tostring(out.skin)); out.skin = catalog.DefaultSkin
	end
	for _, s in ipairs(S.Slots) do
		local id = appearance.slots[s.id]
		if id then
			local item = catalog.Items[id]
			if not item or item.slot ~= s.id then
				table.insert(issues, "dropped " .. tostring(id) .. " (not an item of " .. s.id .. ")")
			else
				local ok, why = S.canEquip(out, item)
				local clash = ok and S.blockedBy(out, item, catalog) or {}
				if not ok then
					table.insert(issues, "dropped " .. id .. " (" .. tostring(why) .. ")")
				elseif #clash > 0 then
					table.insert(issues, "dropped " .. id .. " (conflicts with " .. clash[1].id .. ")")
				else
					out.slots[s.id] = id
					out.colors[s.id] = math.clamp(S.colorOf(appearance, s.id), 1, math.max(item.colorways and #item.colorways or 1, 1))
				end
			end
		end
	end
	return out, issues
end

-- set of body regions hidden by the equipped items
function S.hidden(appearance, catalog)
	local set = {}
	for _, id in pairs(appearance.slots) do
		local item = catalog.Items[id]
		if item and item.hides then
			for _, r in ipairs(item.hides) do set[r] = true end
		end
	end
	return set
end

return S
