--!nonstrict
-- Studio tool (Edit mode): return require(game.ServerStorage.LobbyTools.SyncCustomize:Clone())()
return function()
	local HS = game:GetService("HttpService")
	local BASE = "http://127.0.0.1:8795"
	local was = HS.HttpEnabled
	HS.HttpEnabled = true
	local ok, out = pcall(function()
		local list = HS:JSONDecode(HS:GetAsync(BASE .. "/list", true))
		local log = {}
		for _, rel in ipairs(list) do
			local segs = string.split(rel, "/")
			local file = table.remove(segs)
			local parent: Instance = game:GetService(table.remove(segs, 1))
			for _, s in ipairs(segs) do
				local nxt = parent:FindFirstChild(s)
				if not nxt then
					nxt = Instance.new("Folder"); nxt.Name = s; nxt.Parent = parent
				end
				parent = nxt
			end
			local name, kind = string.match(file, "^(.-)%.client%.luau$"), "LocalScript"
			if not name then name, kind = string.match(file, "^(.-)%.luau$"), "ModuleScript" end
			local src = HS:GetAsync(BASE .. "/src/" .. rel, true)
			local inst = parent:FindFirstChild(name)
			local state = "same"
			if not inst then
				inst = Instance.new(kind); inst.Name = name; inst.Parent = parent; state = "created"
			end
			if inst.Source ~= src then
				inst.Source = src
				if state == "same" then state = "updated" end
			end
			if state ~= "same" then table.insert(log, rel .. ": " .. state) end
		end
		return (#list) .. " files; " .. (if #log > 0 then table.concat(log, "\n") else "no changes")
	end)
	HS.HttpEnabled = was
	return if ok then out else ("SYNC FAILED: " .. tostring(out))
end
