--!nonstrict
-- TuneLab (Combat Tuning Lab, shared, owner request 2026-12-12: "switch between all classes, independently tune every
-- ability"). The catalogue of every live-tunable number of the current combat, grouped by class and ability, plus the
-- Workspace attribute each one lives in. Only active in the isolated tuning place (Workspace.WORLD_EXE_TuningLab = true).
--
-- Two kinds of value:
--   "core"  CoreConfig.Tuning[group][key]   attribute CoreTune_<group>_<key>  (CoreConfig.Tune already reads it live)
--   "kit"   ClassKit numeric leaf (path)    attribute CKTune__<a>__<b>[__<c>]  (ClassKit applies it live, both sides)
-- The server sets / clears the attributes (cc_dev "tune", test host only); they replicate, so server and every client
-- use the same numbers. Nothing is written to the saved tables: stopping Play returns every value to its default.
local CoreConfig = require(script.Parent:WaitForChild("CoreConfig"))
local ClassKit = require(script.Parent:WaitForChild("ClassKit"))

local TuneLab = {}

TuneLab.Gate = "WORLD_EXE_TuningLab"
function TuneLab.Enabled(): boolean
	return workspace:GetAttribute(TuneLab.Gate) == true
end

-- core keys that are anti-cheat tolerances / network slack, not feel (hidden from the panel)
local function hiddenCore(key: string): boolean
	return key:match("^Server") ~= nil or key:match("Tolerance$") ~= nil or key == "LosEvery"
end

-- one section = one ability / weapon / profile. src: { kind = "core", group } or { kind = "kit", path = {...} }
TuneLab.Tabs = {
	{ name = "Light", class = "Light", sections = {
		{ title = "Light movement", kind = "core", group = "ClassLight" },
		{ title = "Grappling Hook", kind = "core", group = "Grapple" },
		{ title = "SMG", kind = "kit", path = { "Weapons", "smg" } },
		{ title = "Stun Gun", kind = "kit", path = { "StunGun" } },
		{ title = "Remote Detonators", kind = "kit", path = { "RemoteDet" } },
		{ title = "Light health", kind = "kit", path = { "Health" }, only = "Light" },
	} },
	{ name = "Medium", class = "Medium", sections = {
		{ title = "Medium movement", kind = "core", group = "ClassMedium" },
		{ title = "Shockwave", kind = "kit", path = { "Shockwave" } },
		{ title = "AR", kind = "kit", path = { "Weapons", "ar" } },
		{ title = "Jump Pad", kind = "kit", path = { "JumpPad" } },
		{ title = "Tracking Grenade", kind = "kit", path = { "Tracking" } },
		{ title = "Medium health", kind = "kit", path = { "Health" }, only = "Medium" },
	} },
	{ name = "Heavy", class = "Heavy", sections = {
		{ title = "Heavy movement", kind = "core", group = "ClassHeavy" },
		{ title = "Rampage", kind = "kit", path = { "Rampage" } },
		{ title = "LMG", kind = "kit", path = { "Weapons", "lmg" } },
		{ title = "Explosive Mine", kind = "kit", path = { "Mine" } },
		{ title = "RPG", kind = "kit", path = { "Rpg" } },
		{ title = "Heavy health", kind = "kit", path = { "Health" }, only = "Heavy" },
	} },
	{ name = "Movement", sections = {
		{ title = "Jump (all classes)", kind = "core", group = "Jump3" },
		{ title = "Slide (all classes)", kind = "core", group = "Slide3" },
		{ title = "Vault / mantle", kind = "core", group = "Vault" },
		{ title = "Wall-run", kind = "core", group = "WallRun2" },
		{ title = "Sprint / air / crouch", kind = "core", group = "Found" },
		{ title = "Speed carry + camera", kind = "core", group = "Move" },
	} },
	{ name = "Overclock", sections = {
		{ title = "Killstreak + universal buffs", kind = "kit", path = { "Overclock" } },
		{ title = "Light: Dual Grapple", kind = "kit", path = { "OcGrapple" } },
		{ title = "Medium: Gravity Lock", kind = "kit", path = { "GravityLock" } },
		{ title = "Heavy: Seismic Leap", kind = "kit", path = { "SeismicLeap" } },
		{ title = "Look: afterimages", kind = "kit", path = { "OcAfterimage" } },
	} },
	{ name = "Shared", sections = {
		{ title = "ADS movement tilt", kind = "core", group = "AdsTilt" },
		{ title = "Health regen", kind = "kit", path = { "Regen" } },
		{ title = "Explosions", kind = "kit", path = { "Explosion" } },
		{ title = "Breakables", kind = "kit", path = { "Breakable" } },
	} },
}

-- weapon sub-tables that are NOT tuned here (recoil + ADS live in the Gunplay Lab, G; fx are cosmetic)
local SKIP_SUB = { recoil = true, fx = true, ads = true, pattern = true }
-- integer-only kit keys
TuneLab.IntegerKeys = { Kills = true, Pool = true, MaxActive = true, Stock = true, MaxPlaced = true, Pulses = true, mag = true, DebrisPerBreak = true, DebrisBudget = true }

function TuneLab.KitAttr(path: { string }): string
	return "CKTune__" .. table.concat(path, "__")
end
function TuneLab.CoreAttr(group: string, key: string): string
	return "CoreTune_" .. group .. "_" .. key
end

local function sortedKeys(t)
	local ks = {}
	for k in t do
		if type(k) == "string" then
			table.insert(ks, k)
		end
	end
	table.sort(ks)
	return ks
end

-- rows of a section: { label, attr, default, kind, path? / group+key }
function TuneLab.Rows(sec): { any }
	local rows = {}
	if sec.kind == "core" then
		local g = (CoreConfig.Tuning :: any)[sec.group]
		for _, k in sortedKeys(g) do
			if type(g[k]) == "number" and not hiddenCore(k) then
				local fo = (CoreConfig.FoundationOverrides :: any)[sec.group]
				local d = if fo and fo[k] ~= nil then fo[k] else g[k]
				table.insert(rows, { label = k, attr = TuneLab.CoreAttr(sec.group, k), default = d, kind = "core", group = sec.group, key = k })
			end
		end
	else
		local defaults = ClassKit.TuneDefaults or {}
		local function walk(t, path, prefix)
			for _, k in sortedKeys(t) do
				local v = t[k]
				local p = table.clone(path)
				table.insert(p, k)
				if type(v) == "number" then
					if not sec.only or k == sec.only then
						local attr = TuneLab.KitAttr(p)
						table.insert(rows, { label = prefix .. k, attr = attr, default = defaults[attr] or v, kind = "kit", path = p })
					end
				elseif type(v) == "table" and not SKIP_SUB[k] and #p < 4 then
					walk(v, p, prefix .. k .. ".")
				end
			end
		end
		local t = ClassKit
		for _, k in sec.path do
			t = t[k]
		end
		walk(t, sec.path, "")
	end
	return rows
end

-- every tunable attribute -> its row (server validation, export)
local index: { [string]: any }? = nil
function TuneLab.Index(): { [string]: any }
	if not index then
		local ix = {}
		for _, tab in TuneLab.Tabs do
			for _, sec in tab.sections do
				for _, r in TuneLab.Rows(sec) do
					r.section = sec.title
					ix[r.attr] = r
				end
			end
		end
		index = ix
	end
	return index :: any
end

-- the value in effect for a row
function TuneLab.Current(r): number
	local v = workspace:GetAttribute(r.attr)
	if typeof(v) == "number" and v == v then
		return v
	end
	return r.default
end

-- a value the server accepts for a row (nil = refuse). Core values must stay in CoreConfig.Tune's 0..10000 window.
function TuneLab.Clean(r, v: any): number?
	if typeof(v) ~= "number" or v ~= v or math.abs(v) == math.huge then
		return nil
	end
	if r.kind == "core" then
		if v < 0 or v >= 10000 then
			return nil
		end
	else
		if math.abs(v) >= 100000 or (v < 0 and r.default >= 0) then
			return nil
		end
		if TuneLab.IntegerKeys[r.path[#r.path]] then
			v = math.floor(v + 0.5)
		end
	end
	return math.floor(v * 10000 + 0.5) / 10000
end

return TuneLab
