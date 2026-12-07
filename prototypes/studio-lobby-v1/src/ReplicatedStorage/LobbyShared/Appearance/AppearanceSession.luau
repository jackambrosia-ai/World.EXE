--!nonstrict
-- Session-local customization state (CLIENT). Nothing is saved, owned, bought or sent anywhere.
--   applied = the outfit the lobby character wears; draft = what the menu is previewing.
--   Select / unequip / colour change the DRAFT only (live preview). Apply copies draft -> applied. Cancel copies
--   applied -> draft. Reset empties the draft. Presets are three in-memory slots for this play session.
local Schema = require(script.Parent:WaitForChild("AppearanceSchema"))

local Session = {}
Session.__index = Session

function Session.new(catalog)
	local self = setmetatable({}, Session)
	self.catalog = catalog
	Schema.use(catalog)
	self.applied = Schema.new(catalog.DefaultBody, catalog.DefaultSkin)
	self.draft = Schema.clone(self.applied)
	self.presets = {} -- [1..3] = encoded string
	self.listeners = {}
	self.lastNotice = nil
	return self
end

function Session:on(fn) table.insert(self.listeners, fn) end
function Session:changed(what: string, notice: string?)
	self.lastNotice = notice
	for _, fn in ipairs(self.listeners) do fn(what, notice) end
end

function Session:dirty(): number
	return Schema.diff(self.draft, self.applied)
end

-- equip an item (or change its colourway). Returns ok, notice
function Session:select(itemId: string, color)
	local ok, res = Schema.equip(self.draft, itemId, self.catalog, color)
	if not ok then
		self:changed("refused", res)
		return false, res
	end
	local notice
	if #res > 0 then
		local names = {}
		for _, o in ipairs(res) do table.insert(names, o.name) end
		notice = "Removed " .. table.concat(names, ", ") .. " (cannot be worn with " .. self.catalog.Items[itemId].name .. ")"
	end
	self:changed("draft", notice)
	return true, notice
end

function Session:unequip(slot: string)
	if self.draft.slots[slot] == nil then return end
	Schema.unequip(self.draft, slot)
	self:changed("draft")
end

function Session:setColor(slot: string, color: number)
	local id = self.draft.slots[slot]
	if id then return self:select(id, color) end
	return false
end

-- change the base body (draft only). Pieces with no fitted version for the new body are removed and named.
function Session:setBody(bodyId: string)
	local body = self.catalog.Bodies[bodyId]
	if not body then
		self:changed("refused", "Unknown base body")
		return false
	end
	if body.pending then
		self:changed("refused", body.name .. " is not available yet")
		return false
	end
	if self.draft.body == bodyId then return true end
	local clean, issues = Schema.withBody(self.draft, bodyId, self.catalog)
	self.draft = clean
	self:changed("draft", body.name .. " selected" .. (if #issues > 0 then " (" .. #issues .. " piece(s) have no fitted version and were removed)" else "") .. " - not applied yet")
	return true, issues
end

function Session:setSkin(skinId: string)
	if not self.catalog.Skins[skinId] then
		self:changed("refused", "Unknown skin")
		return false
	end
	if self.draft.skin == skinId then return true end
	self.draft.skin = skinId
	self:changed("draft")
	return true
end

function Session:apply()
	self.applied = Schema.clone(self.draft)
	self:changed("applied", "Outfit applied for this session")
end

function Session:cancel(silent: boolean?)
	if Schema.equal(self.draft, self.applied) then return false end
	self.draft = Schema.clone(self.applied)
	self:changed("draft", if silent then nil else "Changes discarded")
	return true
end

function Session:reset()
	self.draft = Schema.new(self.catalog.DefaultBody, self.catalog.DefaultSkin)
	self:changed("draft", "Reset to default (not applied yet)")
end

function Session:load(text: string, label: string?)
	local a, err = Schema.decode(text)
	if not a then
		self:changed("refused", "Outfit could not be read: " .. tostring(err))
		return false
	end
	local clean, issues = Schema.validate(a, self.catalog)
	self.draft = clean
	self:changed("draft", (label or "Outfit") .. " loaded" .. (if #issues > 0 then " (" .. #issues .. " piece(s) skipped)" else "") .. " - not applied yet")
	return true, issues
end

function Session:savePreset(i: number)
	self.presets[i] = Schema.encode(self.draft, self.catalog)
	self:changed("presets", "Saved to outfit slot " .. i .. " (this session only)")
end

function Session:loadPreset(i: number)
	local text = self.presets[i]
	if not text then
		self:changed("refused", "Outfit slot " .. i .. " is empty")
		return false
	end
	return self:load(text, "Outfit slot " .. i)
end

return Session
