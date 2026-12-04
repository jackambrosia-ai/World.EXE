--!strict
-- MoveKits (Movement Foundation v1, shared): the minimal class / loadout data the movement prototype needs.
--
--   * Three classes: Light, Medium, Heavy. Each has a movement profile (CoreConfig ClassLight / ClassMedium / ClassHeavy).
--   * A loadout = 1 weapon + 1 ability + 2 gadgets, all eligible for the class. Two starter presets per class; no
--     cross-class mixing (validated here and on the server).
--   * General traversal (walk, sprint, jump, crouch, slide, vault, mantle, ladders, wall-run when switched on) is NOT
--     part of a kit: every class has it. The grapple and the Super Dash are equipped ABILITIES only.
--   * Weapons and gadgets are PLACEHOLDER ids (no combat in this prototype). Only abilities have behaviour.
-- Server-side eligibility: MoveFoundation.Eligible(player, abilityId) uses Eligible() below with the SERVER's record of
-- the player's class and preset (never a client claim).

local MoveKits = {}

MoveKits.Classes = { "Light", "Medium", "Heavy" }

export type Item = { id: string, name: string, kind: string, classes: { string }, placeholder: boolean }

-- every item and the classes allowed to equip it
MoveKits.Items = {
	-- abilities (behaviour exists)
	grapple = { id = "grapple", name = "Grapple Hook", kind = "ability", classes = { "Light" }, placeholder = false },
	superdash = { id = "superdash", name = "Super Dash (experimental)", kind = "ability", classes = { "Light", "Medium" }, placeholder = false },
	dash = { id = "dash", name = "Dash", kind = "ability", classes = { "Medium", "Heavy" }, placeholder = false },
	-- weapons (placeholders: no firing in Movement Foundation v1)
	light_smg = { id = "light_smg", name = "SMG (placeholder)", kind = "weapon", classes = { "Light" }, placeholder = true },
	light_pistol = { id = "light_pistol", name = "Pistol (placeholder)", kind = "weapon", classes = { "Light" }, placeholder = true },
	medium_rifle = { id = "medium_rifle", name = "Rifle (placeholder)", kind = "weapon", classes = { "Medium" }, placeholder = true },
	medium_shotgun = { id = "medium_shotgun", name = "Shotgun (placeholder)", kind = "weapon", classes = { "Medium" }, placeholder = true },
	heavy_lmg = { id = "heavy_lmg", name = "LMG (placeholder)", kind = "weapon", classes = { "Heavy" }, placeholder = true },
	heavy_hammer = { id = "heavy_hammer", name = "Hammer (placeholder)", kind = "weapon", classes = { "Heavy" }, placeholder = true },
	-- gadgets (placeholders)
	smoke = { id = "smoke", name = "Smoke (placeholder)", kind = "gadget", classes = { "Light", "Medium", "Heavy" }, placeholder = true },
	decoy = { id = "decoy", name = "Decoy (placeholder)", kind = "gadget", classes = { "Light" }, placeholder = true },
	sensor = { id = "sensor", name = "Sensor (placeholder)", kind = "gadget", classes = { "Light", "Medium" }, placeholder = true },
	jump_pad = { id = "jump_pad", name = "Jump Pad (placeholder)", kind = "gadget", classes = { "Medium" }, placeholder = true },
	barrier = { id = "barrier", name = "Barrier (placeholder)", kind = "gadget", classes = { "Heavy" }, placeholder = true },
	breach = { id = "breach", name = "Breach Charge (placeholder)", kind = "gadget", classes = { "Heavy" }, placeholder = true },
	-- Three-Class Combat Prototype v1 (2026-12-02): the owner-selected base kits (preset "K"; behaviour in ClassCombat /
	-- CCKit, tuning in ClassKit). Used only where Workspace.WORLD_EXE_ClassCombat is set.
	smg = { id = "smg", name = "SMG", kind = "weapon", classes = { "Light" }, placeholder = false },
	ar = { id = "ar", name = "AR", kind = "weapon", classes = { "Medium" }, placeholder = false },
	lmg = { id = "lmg", name = "LMG", kind = "weapon", classes = { "Heavy" }, placeholder = false },
	shockwave = { id = "shockwave", name = "Shockwave", kind = "ability", classes = { "Medium" }, placeholder = false },
	rampage = { id = "rampage", name = "Rampage", kind = "ability", classes = { "Heavy" }, placeholder = false },
	stun_gun = { id = "stun_gun", name = "Stun Gun", kind = "gadget", classes = { "Light" }, placeholder = false },
	remote_det = { id = "remote_det", name = "Remote Detonators", kind = "gadget", classes = { "Light" }, placeholder = false },
	tracking_grenade = { id = "tracking_grenade", name = "Tracking Grenade", kind = "gadget", classes = { "Medium" }, placeholder = false },
	explosive_mine = { id = "explosive_mine", name = "Explosive Mine", kind = "gadget", classes = { "Heavy" }, placeholder = false },
	rpg = { id = "rpg", name = "RPG", kind = "gadget", classes = { "Heavy" }, placeholder = false },
} :: { [string]: Item }

export type Preset = { id: string, class: string, weapon: string, ability: string, gadgets: { string } }

-- two starter presets per class (A / B)
MoveKits.Presets = {
	Light = {
		A = { id = "A", class = "Light", weapon = "light_smg", ability = "grapple", gadgets = { "smoke", "decoy" } },
		B = { id = "B", class = "Light", weapon = "light_pistol", ability = "superdash", gadgets = { "sensor", "smoke" } },
	},
	Medium = {
		A = { id = "A", class = "Medium", weapon = "medium_rifle", ability = "dash", gadgets = { "jump_pad", "smoke" } },
		B = { id = "B", class = "Medium", weapon = "medium_shotgun", ability = "superdash", gadgets = { "sensor", "smoke" } },
	},
	Heavy = {
		A = { id = "A", class = "Heavy", weapon = "heavy_lmg", ability = "dash", gadgets = { "barrier", "smoke" } },
		B = { id = "B", class = "Heavy", weapon = "heavy_hammer", ability = "dash", gadgets = { "breach", "barrier" } },
	},
} :: { [string]: { [string]: Preset } }

-- Three-Class Combat Prototype v1: the owner-selected base kit of each class (preset "K"). The jump pad keeps the
-- existing id (now a real gadget there); Medium K has no Dash (one specialization per kit).
MoveKits.Presets.Light.K = { id = "K", class = "Light", weapon = "smg", ability = "grapple", gadgets = { "stun_gun", "remote_det" } }
MoveKits.Presets.Medium.K = { id = "K", class = "Medium", weapon = "ar", ability = "shockwave", gadgets = { "jump_pad", "tracking_grenade" } }
MoveKits.Presets.Heavy.K = { id = "K", class = "Heavy", weapon = "lmg", ability = "rampage", gadgets = { "explosive_mine", "rpg" } }

MoveKits.DefaultClass = "Light"
MoveKits.DefaultPreset = "A"

function MoveKits.IsClass(c: any): boolean
	return typeof(c) == "string" and MoveKits.Presets[c] ~= nil
end

function MoveKits.Preset(class: string, preset: string): Preset?
	local p = MoveKits.Presets[class]
	return p and p[preset]
end

function MoveKits.ItemAllowed(class: string, itemId: string, kind: string?): boolean
	local it = MoveKits.Items[itemId]
	if not it or (kind ~= nil and it.kind ~= kind) then
		return false
	end
	return table.find(it.classes, class) ~= nil
end

-- a loadout is valid only if every slot holds an item of the right kind that the class may use, and the gadgets differ
function MoveKits.Validate(class: string, p: Preset): (boolean, string?)
	if not MoveKits.IsClass(class) or p.class ~= class then
		return false, "class"
	end
	if not MoveKits.ItemAllowed(class, p.weapon, "weapon") then
		return false, "weapon"
	end
	if not MoveKits.ItemAllowed(class, p.ability, "ability") then
		return false, "ability"
	end
	if #p.gadgets ~= 2 or p.gadgets[1] == p.gadgets[2] then
		return false, "gadgets"
	end
	for _, g in p.gadgets do
		if not MoveKits.ItemAllowed(class, g, "gadget") then
			return false, "gadget"
		end
	end
	return true, nil
end

-- the equipped ability for a class + preset (nil if the combination is invalid)
function MoveKits.Ability(class: string, preset: string): string?
	local p = MoveKits.Preset(class, preset)
	if not p or not (MoveKits.Validate(class, p)) then
		return nil
	end
	return p.ability
end

-- may a player with this class + preset use this ability right now?
function MoveKits.Eligible(class: string, preset: string, abilityId: string): boolean
	return MoveKits.Ability(class, preset) == abilityId
end

-- the movement profile group in CoreConfig (EqualSpeed comparison -> Medium for everyone)
function MoveKits.ProfileGroup(class: string, equalSpeed: boolean): string
	if equalSpeed or not MoveKits.IsClass(class) then
		return "ClassMedium"
	end
	return "Class" .. class
end

return MoveKits
