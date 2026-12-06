--!nonstrict
-- Lobby appearance -> REAL first-person rig bridge (test fixture for the combat place, Lobby Customization v1).
-- Takes the same serialized appearance string the lobby produces ("v1|body|skin|slot=item#colour;...") and returns the
-- table the First-Person Animation Foundation accepts through VM.Cosmetics (draft PR #30, commit aea4d2c).
--     local Bridge = require(<this>)
--     local r = Bridge(text, FPAnimConfig)          -- FPAnimConfig = the combat place's own config module (required)
--     VM.Cosmetics(r.loadout)                       -- or the test hook: Invoke("CC", "Cosmetics", { r.loadout })
-- r = { ok, loadout = { body, gloves, sleeve, arm }, notes = {..}, issues = {..}, mirror = "match" | "<difference>" }
-- Every id is checked against the REAL config, not the adapter's mirror. An id the rig does not have falls back to
-- "none" (bare hand / no sleeve / no accessory) and a body it does not have falls back to "Medium"; both are reported.
-- This proves DATA compatibility only. Nothing here carries an appearance from the lobby place to another place.
local Schema = require(script.Parent:WaitForChild("AppearanceSchema"))
local Catalog = require(script.Parent:WaitForChild("CosmeticCatalog"))
local Adapter = require(script.Parent:WaitForChild("FirstPersonAdapter"))

local function mirrorCheck(real): string
	local M = Adapter.Mirror
	local diff = {}
	for _, slot in ipairs({ "gloves", "sleeve", "arm" }) do
		for id in pairs(M.Cosmetics[slot]) do
			if not (real.Cosmetics and real.Cosmetics[slot] and real.Cosmetics[slot][id]) then table.insert(diff, slot .. "." .. id .. " missing in the rig") end
		end
		for id in pairs((real.Cosmetics and real.Cosmetics[slot]) or {}) do
			if not M.Cosmetics[slot][id] then table.insert(diff, slot .. "." .. id .. " missing in the mirror") end
		end
	end
	for id in pairs(M.Bodies) do
		if not (real.Bodies and real.Bodies[id]) then table.insert(diff, "body " .. id .. " missing in the rig") end
	end
	table.sort(diff)
	return if #diff == 0 then "match" else table.concat(diff, "; ")
end

return function(text: string, real)
	local out = { ok = false, loadout = nil, notes = {}, issues = {}, mirror = mirrorCheck(real) }
	local a = Schema.decode(text)
	if not a then
		table.insert(out.issues, "appearance string could not be read; class default kept")
		return out
	end
	local clean, issues = Schema.validate(a, Catalog)
	for _, s in ipairs(issues) do table.insert(out.issues, s) end
	local fp, notes, fpIssues = Adapter.toFirstPerson(clean, Catalog)
	for _, s in ipairs(notes or {}) do table.insert(out.notes, s) end
	for _, s in ipairs(fpIssues or {}) do table.insert(out.issues, s) end
	if not (real.Bodies and real.Bodies[fp.body]) then
		table.insert(out.issues, "body " .. tostring(fp.body) .. " is not in the rig; using Medium")
		fp.body = "Medium"
	end
	for _, slot in ipairs({ "gloves", "sleeve", "arm" }) do
		if not (real.Cosmetics and real.Cosmetics[slot] and real.Cosmetics[slot][fp[slot]]) then
			table.insert(out.issues, slot .. " " .. tostring(fp[slot]) .. " is not in the rig; using none")
			fp[slot] = "none"
		end
	end
	out.ok, out.loadout, out.appearance = true, fp, Schema.encode(clean)
	return out
end
