--!nonstrict
-- CombatTuning (Destruction Playtest v1, shared, Session 1). TEMPORARY A/B candidates for how weapons, abilities and
-- gadgets act on breakable structures. NOT approved balance. The owner chooses after play-testing.
--
--   * ClassKit is not edited by this module and stays the reproducible BASELINE. Preset "baseline" changes nothing:
--     every getter below returns exactly the ClassKit value (or the literal that used to be in the server code).
--   * A preset is only honoured in a place that sets Workspace.WORLD_EXE_TuneLab = true (the destruction test
--     facility). Everywhere else the answer is always the baseline, whatever CC_TunePreset says.
--   * The active preset is the Workspace attribute CC_TunePreset (string id). The server owns that attribute; change it
--     through the facility controls, then reset the facility so health pools take the new maximum.
--   * Scope: structure interaction only. Player damage, recoil, movement, cooldowns and hit volumes are not here.
--
-- Readers: CCWeapons (bullet scale), CCKit (structure damage of gadgets / abilities), and CCDestruct for resistance
-- (Session 4 file: it must read resistance through T.Breakable() for the resist overrides to act; presets that need
-- this carry needsDestruct = true and T.List() reports it).
local ClassKit = require(script.Parent:WaitForChild("ClassKit"))

local T = {}

-- structure-damage multipliers that were literals in CCKit (x the gadget's player damage)
local BASE_STRUCT = {
	remote_det = 2.6, -- Remote Detonator blast
	mine = 2, -- Explosive Mine blast
	rpg_direct = 3, -- rocket hits a breakable directly (that part / group)
	rpg_blast_wall = 2, -- the blast after a wall hit
	rpg_blast_actor = 3, -- the blast after a direct hit on a character
}

-- Each preset: id, label (button text), summary (one line for the panel and the guide), and overrides:
--   hpScale: number                       all kinds' health x this
--   hp: { [kind] = number }               explicit health for a kind
--   resist: { [kind] = { [cat] = n } }    resistance overrides (damage multiplier per category)
--   struct: { [key] = n }                 BASE_STRUCT overrides
--   bulletScale: number                   ClassKit.Weapon.StructureBulletScale override
--   shockwave / rampage / slam: number    ClassKit.Breakable.<X>Damage overrides
T.Presets = {
	{
		id = "baseline",
		label = "A  Baseline",
		summary = "Class Combat v1 values, unchanged. The comparison reference.",
	},
	{
		id = "near_miss",
		label = "B  Near-miss fix",
		summary = "One use finishes what it now misses by a hair: one detonator opens a weak wall (was 299 of 300), a mine opens the floor under it (was 250 of 260), one Shockwave opens a door (was 144 of 160).",
		struct = { remote_det = 3.0, mine = 2.2 },
		resist = { door = { shockwave = 1.35 } },
		needsDestruct = true,
	},
	-- Whole-facility health scale (tougher / softer structures) is NOT a preset here: Session 4 owns it as the
	-- facility durability presets (CCDestruct.Configure hpScale: Fragile x0.5, Baseline, Sturdy x2). One switch only.
	{
		id = "bullets_chip",
		label = "C  Bullets chip walls",
		summary = "Weak walls take 15 % of bullet damage (baseline: none). Sustained fire can finish a wall; about 100 LMG rounds for a fresh one.",
		resist = { weak_wall = { bullet = 0.15 } },
		needsDestruct = true,
	},
}

local byId = {}
for _, p in T.Presets do
	byId[p.id] = p
end

local warned = {}
function T.ActiveId(): string
	if workspace:GetAttribute("WORLD_EXE_TuneLab") ~= true then
		return "baseline"
	end
	local id = workspace:GetAttribute("CC_TunePreset")
	if id == nil or id == "" or id == "baseline" then
		return "baseline"
	end
	if typeof(id) ~= "string" or not byId[id] then
		if not warned[tostring(id)] then
			warned[tostring(id)] = true
			warn("[CombatTuning] unknown preset " .. tostring(id) .. "; baseline used")
		end
		return "baseline"
	end
	return id
end

function T.List()
	local out = {}
	for _, p in T.Presets do
		table.insert(out, { id = p.id, label = p.label, summary = p.summary, needsDestruct = p.needsDestruct == true })
	end
	return out
end

local cache = {}
local function build(id: string)
	local p = byId[id]
	local B = ClassKit.Breakable
	local out = {
		Hp = {},
		Resist = {},
		ShockwaveDamage = p.shockwave or B.ShockwaveDamage,
		RampageDamage = p.rampage or B.RampageDamage,
		SlamDamage = p.slam or B.SlamDamage,
		BulletScale = p.bulletScale or ClassKit.Weapon.StructureBulletScale,
		Struct = {},
	}
	for kind, hp in B.Hp do
		local v = hp * (p.hpScale or 1)
		if p.hp and p.hp[kind] then
			v = p.hp[kind]
		end
		out.Hp[kind] = math.floor(v + 0.5)
	end
	for kind, row in B.Resist do
		local r = table.clone(row)
		local o = p.resist and p.resist[kind]
		if o then
			for cat, v in o do
				r[cat] = v
			end
		end
		out.Resist[kind] = r
	end
	for key, v in BASE_STRUCT do
		out.Struct[key] = (p.struct and p.struct[key]) or v
	end
	return out
end

-- { Hp = { [kind] = n }, Resist = { [kind] = { [cat] = n } }, ShockwaveDamage, RampageDamage, SlamDamage,
--   BulletScale, Struct = { [key] = n } } for the active preset. Treat as read-only.
function T.Breakable()
	local id = T.ActiveId()
	local c = cache[id]
	if not c then
		c = build(id)
		cache[id] = c
	end
	return c
end

function T.BulletScale(): number
	return T.Breakable().BulletScale
end

function T.Struct(key: string): number
	local v = T.Breakable().Struct[key]
	assert(v, "CombatTuning.Struct: unknown key " .. tostring(key))
	return v
end

-- test helper: every value of the active preset that differs from the baseline, as text lines
function T.Diff(): { string }
	local a, b = T.Breakable(), build("baseline")
	local out = {}
	for kind, hp in a.Hp do
		if hp ~= b.Hp[kind] then
			table.insert(out, string.format("health %s %d -> %d", kind, b.Hp[kind], hp))
		end
	end
	for kind, row in a.Resist do
		for cat, v in row do
			if v ~= b.Resist[kind][cat] then
				table.insert(out, string.format("resist %s.%s %s -> %s", kind, cat, tostring(b.Resist[kind][cat]), tostring(v)))
			end
		end
	end
	for key, v in a.Struct do
		if v ~= b.Struct[key] then
			table.insert(out, string.format("structure multiplier %s %s -> %s", key, tostring(b.Struct[key]), tostring(v)))
		end
	end
	for _, k in { "ShockwaveDamage", "RampageDamage", "SlamDamage", "BulletScale" } do
		if a[k] ~= b[k] then
			table.insert(out, string.format("%s %s -> %s", k, tostring(b[k]), tostring(a[k])))
		end
	end
	table.sort(out)
	return out
end

return T
