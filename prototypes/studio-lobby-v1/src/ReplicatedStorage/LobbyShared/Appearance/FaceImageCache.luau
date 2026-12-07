--!nonstrict
-- Shared face image cache (Modular Character Foundation v2, directive section 16). PURE LOGIC: it creates nothing by
-- itself. The caller passes the two functions that make and free a real image resource, so the same code is used by
-- the data self-test (with plain tables) and by a renderer (with in-memory or uploaded images).
--
-- Rule: one resource per KEY (AppearanceSchema.faceCards gives the keys). Every character that needs the same image
-- acquires the same resource; the resource is freed when the last user releases it. So identical faces cost one set
-- of images however many characters show them, a changed cosmetic touches only its own key, and nothing obsolete
-- stays in memory.
--
--   local cache = FaceImageCache.new(function(key) return makeImage(key) end, function(key, resource) resource:Destroy() end)
--   local image = cache:acquire(key)     -- creates on first use, otherwise returns the shared one
--   cache:release(key)                   -- frees when nobody uses it any more
--   cache:retarget(owner, keys)          -- one character's whole key set: acquires the new keys, releases the dropped ones
local Cache = {}
Cache.__index = Cache

function Cache.new(create, destroy)
	return setmetatable({ create = create, destroy = destroy, items = {}, owners = {}, created = 0, destroyed = 0 }, Cache)
end

function Cache:acquire(key: string)
	local it = self.items[key]
	if not it then
		it = { resource = self.create(key), users = 0 }
		self.items[key] = it
		self.created += 1
	end
	it.users += 1
	return it.resource
end

function Cache:release(key: string)
	local it = self.items[key]
	if not it then return end
	it.users -= 1
	if it.users <= 0 then
		self.items[key] = nil
		self.destroyed += 1
		if self.destroy then self.destroy(key, it.resource) end
	end
end

function Cache:get(key: string)
	local it = self.items[key]
	return it and it.resource or nil
end

-- Set the complete list of keys one owner (a character) uses. New keys are acquired BEFORE dropped ones are released,
-- so an image shared by the old and the new look is never destroyed and recreated. Returns created, destroyed counts.
-- If creating an image fails, the call raises the error and the owner keeps exactly its previous keys.
function Cache:retarget(owner, keys)
	local before, c0, d0 = self.owners[owner] or {}, self.created, self.destroyed
	local now, taken = {}, {}
	for _, k in ipairs(keys or {}) do
		if not now[k] then
			now[k] = true
			if not before[k] then
				-- a create function that fails must not leave half a look behind: give back what this call took, keep the old look
				local ok, err = pcall(self.acquire, self, k)
				if not ok then
					for _, t in ipairs(taken) do self:release(t) end
					error(err, 0)
				end
				table.insert(taken, k)
			end
		end
	end
	for k in pairs(before) do
		if not now[k] then self:release(k) end
	end
	self.owners[owner] = if next(now) then now else nil
	return self.created - c0, self.destroyed - d0
end

function Cache:drop(owner)
	return self:retarget(owner, {})
end

-- number of live resources, and total users across them
function Cache:count(): (number, number)
	local n, users = 0, 0
	for _, it in pairs(self.items) do n += 1; users += it.users end
	return n, users
end

return Cache
