--!nonstrict
-- Draws an appearance's cosmetic items on a character rig (CLIENT, presentation only).
-- Each equipped item becomes a handful of anchored native Parts that follow the rig's R15 part CFrames. A slot is
-- rebuilt only when its item or colourway changes; a pose change only moves the existing parts (one BulkMoveTo).
-- Parts never collide, are never queried and carry no gameplay meaning.
--   local r = Renderer.new(parent) ; r:Set(appearance, catalog) ; r:Update(partCFrames) ; r:Suppress({headwear = true})
-- Hidden body regions: the set is computed and exposed (r.hidden, attribute HiddenRegions). The v1 reference display
-- is one baked mesh per R15 part with her outfit in the texture, so no region is actually hidden yet.
local Schema = require(script.Parent:WaitForChild("AppearanceSchema"))

local R = {}
R.__index = R

local SHAPES = { Block = Enum.PartType.Block, Ball = Enum.PartType.Ball, Cylinder = Enum.PartType.Cylinder, Wedge = Enum.PartType.Wedge }

-- build one item's parts (not parented). Returns { {part, attach, cf} }
-- variant: the fitted variant for the current body (AppearanceSchema.variant); nil = the item's own piece list
function R.buildItem(item, colorIndex: number?, variant)
	local way = item.colorways and item.colorways[colorIndex or 1] or nil
	local out = {}
	for i, p in ipairs((variant and variant.pieces) or item.pieces or {}) do
		local part = Instance.new("Part")
		part.Name = item.id .. "_" .. i
		part.Shape = SHAPES[p.shape] or Enum.PartType.Block
		part.Size = p.size
		local col = p.color
		if col == "primary" then col = way and way.primary or Color3.fromRGB(120, 120, 120)
		elseif col == "accent" then col = way and way.accent or Color3.fromRGB(46, 232, 222) end
		part.Color = col
		part.Material = p.material or Enum.Material.SmoothPlastic
		part.Transparency = p.transparency or 0
		part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		part.Anchored = true
		part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
		part.CastShadow = false
		part.Massless = true
		table.insert(out, { part = part, attach = p.attach, cf = p.cf, seated = p.seated, size = p.size, seatedSize = p.seatedSize, seatedHide = p.seatedHide, mode = false })
	end
	return out
end

function R.new(parent: Instance)
	local self = setmetatable({}, R)
	local folder = Instance.new("Folder")
	folder.Name = "LobbyCosmetics"
	folder.Parent = parent
	self.folder = folder
	self.slots = {} -- slotId -> { key, list = { {part, attach, cf} } }
	self.suppressed = {}
	self.frames = nil
	self.created, self.destroyed = 0, 0 -- lifetime counters (leak checks)
	self.hidden = {}
	self.parts, self.cfs = {}, {}
	self.seat = 1 -- 1 = seated lobby pose (pieces use their optional seated offset), 0 = standing
	self.moveParts, self.moveCFs = {}, {}
	return self
end

function R:Count(): number
	local n = 0
	for _, s in pairs(self.slots) do n += #s.list end
	return n
end

local function dropSlot(self, slot)
	local s = self.slots[slot]
	if not s then return end
	for _, e in ipairs(s.list) do
		e.part:Destroy()
		self.destroyed += 1
	end
	self.slots[slot] = nil
end

-- show exactly the items of this appearance
function R:Set(appearance, catalog)
	local changed = false
	for _, def in ipairs(Schema.Slots) do
		local slot = def.id
		local id = def.kind == "cosmetic" and appearance.slots[slot] or nil
		local item = id and catalog.Items[id] or nil
		local key = item and (id .. "#" .. tostring(Schema.colorOf(appearance, slot)) .. "@" .. tostring(appearance.body)) or nil
		local cur = self.slots[slot]
		if (cur and cur.key) ~= key then
			changed = true
			dropSlot(self, slot)
			if item then
				local list = R.buildItem(item, Schema.colorOf(appearance, slot), Schema.variant(item, appearance.body, catalog))
				-- per-body socket offsets (future bodies): Bodies[id].sockets = { [R15 part] = CFrame } re-seats every piece
				local body = catalog.Bodies and catalog.Bodies[appearance.body]
				if body and body.sockets then
					for _, e in ipairs(list) do
						local sock = body.sockets[e.attach]
						if sock then
							e.cf = sock * e.cf
							if e.seated then e.seated = sock * e.seated end
						end
					end
				end
				self.created += #list
				local show = not self.suppressed[slot]
				for _, e in ipairs(list) do e.part.Parent = if show then self.folder else nil end
				self.slots[slot] = { key = key, list = list }
			end
		end
	end
	if changed then
		table.clear(self.parts)
		for _, s in pairs(self.slots) do
			for _, e in ipairs(s.list) do table.insert(self.parts, e) end
		end
		local names = {}
		self.hidden = Schema.hidden(appearance, catalog)
		for r in pairs(self.hidden) do table.insert(names, r) end
		table.sort(names)
		self.folder:SetAttribute("HiddenRegions", table.concat(names, ","))
		self.folder:SetAttribute("Parts", #self.parts)
		if self.frames then self:Update(self.frames) end
	end
	return changed
end

-- follow the rig: frames = { R15 part name = CFrame }
function R:Update(frames)
	self.frames = frames
	local parts, cfs = self.moveParts, self.moveCFs -- reused every frame (the idle motion updates each frame)
	table.clear(parts); table.clear(cfs)
	local seat = self.seat
	local mode = seat > 0.5 -- seated size / documented hide switch at the half-way point of the transition
	for _, e in ipairs(self.parts) do
		if e.mode ~= mode then
			e.mode = mode
			if e.seatedSize then e.part.Size = if mode then e.seatedSize else e.size end
			if e.seatedHide then e.part.LocalTransparencyModifier = if mode then 1 else 0 end
		end
		local f = frames[e.attach]
		if f and e.part.Parent then
			table.insert(parts, e.part)
			table.insert(cfs, f * (if e.seated and seat > 0 then e.cf:Lerp(e.seated, seat) else e.cf))
		end
	end
	if #parts > 0 then workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged) end
end

-- pose-dependent attachment: 1 = seated (use each piece's seated offset where it has one), 0 = standing
function R:SetSeat(seat: number)
	seat = math.clamp(seat, 0, 1)
	if math.abs(seat - self.seat) < 1e-3 then return end
	self.seat = seat
end

-- temporarily take slots off the character without changing the appearance (e.g. headwear under the VR headset)
function R:Suppress(set)
	local dirty = false
	for _, def in ipairs(Schema.Slots) do
		local want = set[def.id] == true
		if (self.suppressed[def.id] == true) ~= want then
			self.suppressed[def.id] = want or nil
			local s = self.slots[def.id]
			if s then
				for _, e in ipairs(s.list) do e.part.Parent = if want then nil else self.folder end
				dirty = true
			end
		end
	end
	if dirty and self.frames then self:Update(self.frames) end
end

function R:Destroy()
	for slot in pairs(self.slots) do dropSlot(self, slot) end
	self.folder:Destroy()
end

return R
