--!nonstrict
-- Equipment (Weapon Stage C): the shared equipment definition. FOUR SEPARATE LAYERS per item:
--   gameplay  = a KEY into ClassKit (authoritative values live only there; nothing here is a gameplay number)
--   visual    = base model set, material slots, texture and full-model variants, animation / sound / FX sets
--   custom    = sight mount, compatible sights, cosmetic slots, animation compatibility
--   owner     = reserved item ids + source tags only (NO purchasing, currency, persistence or progression)
-- Everything a cosmetic can change is presentation. A variant (texture or full model) never changes the gameplay key,
-- so damage, projectile, accuracy, range, reload, ADS time and interruption rules cannot differ between variants.
-- Sights are client presentation only: shots use the camera ray (server-checked), never the sight.
-- Design: Coordination\WeaponGadget_v1_2026-12-10\1_S1_Engineering\S1_EQUIPMENT_ARCHITECTURE_AND_SIGHTS.md
local CoreRound = script.Parent
local Sockets = require(CoreRound:WaitForChild("WeaponSockets"))
local ModelData = require(CoreRound:WaitForChild("WeaponModelData"))
local ModelDataC = require(CoreRound:WaitForChild("WeaponModelDataC")) -- Stage C guns (PMX, HK416, M249, RPG7)

local E = {}

---------------------------------------------------------------------------------------------------- gameplay + layers
E.Defs = {
	smg = {
		id = "smg", kind = "weapon", class = "Light", gameplay = "smg",
		visual = { base = "pmx", animSet = "smg", soundSet = "smg_pmx", fxSet = "smg" },
		custom = { sights = { "iron", "reddot_01" }, slots = { "skin", "charm", "sticker", "inspect", "reload_anim" } },
		owner = { default = "eq.smg.base" },
	},
	ar = {
		id = "ar", kind = "weapon", class = "Medium", gameplay = "ar",
		visual = { base = "hk416", animSet = "rifle", soundSet = "ar_hk416", fxSet = "ar" },
		custom = { sights = { "iron", "reddot_01" }, slots = { "skin", "charm", "sticker", "inspect", "reload_anim" } },
		owner = { default = "eq.ar.base" },
	},
	lmg = {
		id = "lmg", kind = "weapon", class = "Heavy", gameplay = "lmg",
		visual = { base = "m249", animSet = "lmg", soundSet = "lmg_m249", fxSet = "lmg" },
		custom = { sights = { "iron", "reddot_01" }, slots = { "skin", "charm", "sticker", "inspect", "reload_anim" } },
		owner = { default = "eq.lmg.base" },
	},
	rpg = { -- Heavy gadget (ClassKit.Rpg); own ladder sight in v1, no sight slot
		id = "rpg", kind = "gadget", class = "Heavy", gameplay = "Rpg",
		visual = { base = "rpg7", animSet = "launcher", soundSet = "rpg7", fxSet = "rpg" },
		custom = { sights = { "iron" }, slots = { "skin", "full_model", "inspect" } },
		owner = { default = "eq.rpg.base" },
	},
}

------------------------------------------------------------------------------------------------------- visual sets
-- model     = child of ReplicatedStorage.WeaponModels once imported (upload-gated); until then the FP view uses the
--             stand-in (the Integration v1 model that presents the same gameplay key), so everything is testable now.
-- ironParts = parts hidden under an optic (or attribute HideWithOptic = true on the part).
-- sightMount on a stand-in: the rail top centre (weapon frame), measured from WeaponModelData.
-- variants  = texture variants (material slots only) or full-model variants (own model + own validated sockets).
E.Visual = {
	pmx = {
		sockets = "pmx", model = "PMX", standIn = "Kestrel",
		standInMount = Vector3.new(0.0005, 0.434, -0.235), standInIron = { "RearSight", "FrontSight" },
		materialSlots = { "Body", "Polymer", "Metal", "Mag" },
		variants = { base = { kind = "texture" } },
	},
	hk416 = {
		sockets = "hk416", model = "HK416", standIn = "Sextant",
		standInMount = nil, standInIron = {}, -- the Sextant stand-in has its own built-in optic
		materialSlots = { "Body", "Polymer", "Metal", "Mag" },
		variants = { base = { kind = "texture" } },
	},
	m249 = {
		sockets = "m249", model = "M249", standIn = "Bastion", standInMount = nil, standInIron = {},
		materialSlots = { "Body", "Polymer", "Metal", "Box" },
		variants = { base = { kind = "texture" } },
	},
	rpg7 = {
		sockets = "rpg7", model = "RPG7", standIn = nil,
		materialSlots = { "Wood", "Metal", "Olive", "Warhead" },
		ammoParts = { "Warhead" }, -- loaded / unloaded state: shown only while the RPG is ready (cooldown over)
		variants = {
			base = { kind = "texture" },
			ivan008 = { kind = "model", model = "RPG7_Ivan008", sockets = nil, status = "reserved; not imported" },
		},
	},
}

-- Requirements a full-model variant must meet (checked by validateVariant; also listed in the design doc §8).
E.RequiredSockets = { "GripR", "GripL", "Muzzle", "AmmoSocket", "AimSight", "AimSightFront", "TriggerFinger" }
function E.validateVariant(baseKey: string, sockets): (boolean, string?)
	local base = Sockets[E.Visual[baseKey].sockets]
	for _, n in E.RequiredSockets do
		if not sockets[n] then
			return false, "missing socket " .. n
		end
	end
	if base and base.attachments.SightMount and not sockets.SightMount then
		return true, "no SightMount: this variant is iron-sight only"
	end
	local a, f = sockets.AimSight, sockets.AimSightFront
	if math.abs(a.X - f.X) > 1e-3 or math.abs(a.Y - f.Y) > 1e-3 then
		return false, "iron aim line not parallel to -Z"
	end
	if base then
		local m0, m1 = base.attachments.Muzzle, sockets.Muzzle
		if math.abs(m0.X - m1.X) > 0.05 or math.abs(m0.Y - m1.Y) > 0.05 or math.abs(m0.Z - m1.Z) > 0.5 then
			return false, "muzzle moved off the base axis"
		end
	end
	return true, nil
end

------------------------------------------------------------------------------------------------------------- sights
-- Sight geometry is in the sight's own frame: origin = SightBase (mounting face centre), +Y up, -Z forward.
-- SightAim = optical-axis point of the window; ReticleAnchor = reticle plane centre; EyeRelief = ADS eye distance.
-- reddot_01 is a placeholder made of native parts (no upload); the final model comes from S4 with the same names.
E.Sights = {
	iron = { id = "iron", kind = "iron" },
	reddot_01 = {
		id = "reddot_01", kind = "optic", name = "Red dot",
		SightAim = Vector3.new(0, 0.115, -0.03), ReticleAnchor = Vector3.new(0, 0.115, -0.07),
		EyeRelief = 1.15, window = 0.06, -- lens window radius (studs): the reticle is drawn only inside it
		parts = { -- name, size, centre (sight frame), colour, material, transparency
			{ "SightBody", Vector3.new(0.09, 0.03, 0.17), Vector3.new(0, 0.015, -0.03), Color3.fromRGB(46, 48, 52), "SmoothPlastic", 0 },
			-- hood: a thin short frame round a wider lens (2026-12-11 review: the 0.12-deep, 0.018-thick tube round a
			-- 0.106 x 0.118 window read as a heavy box round the target). Opening now x +-0.066, y 0.03..0.176.
			{ "SightHoodL", Vector3.new(0.011, 0.157, 0.045), Vector3.new(-0.0715, 0.1085, -0.07), Color3.fromRGB(56, 58, 63), "SmoothPlastic", 0 },
			{ "SightHoodR", Vector3.new(0.011, 0.157, 0.045), Vector3.new(0.0715, 0.1085, -0.07), Color3.fromRGB(56, 58, 63), "SmoothPlastic", 0 },
			{ "SightHoodTop", Vector3.new(0.154, 0.011, 0.045), Vector3.new(0, 0.1815, -0.07), Color3.fromRGB(56, 58, 63), "SmoothPlastic", 0 },
			{ "SightLens", Vector3.new(0.132, 0.146, 0.004), Vector3.new(0, 0.103, -0.07), Color3.fromRGB(150, 190, 200), "Glass", 0.85 },
		},
	},
}

-- reticle options (free; basic aiming preferences are never owned items)
E.Reticle = {
	shapes = { "dot" }, -- v1; reserved: "cross", "circle_dot", "chevron", "ring"
	colours = {
		red = Color3.fromRGB(255, 45, 45), green = Color3.fromRGB(60, 255, 90), cyan = Color3.fromRGB(60, 230, 255),
		yellow = Color3.fromRGB(255, 230, 60), magenta = Color3.fromRGB(255, 70, 220), white = Color3.fromRGB(255, 255, 255),
	},
	order = { "red", "green", "cyan", "yellow", "magenta", "white" },
	brightness = { 0.6, 1.0, 1.4 }, -- low / normal / high (neon dot transparency scale)
}

-------------------------------------------------------------------------------------------------- ownership (reserved)
-- Item id = "<type>.<equipment>.<name>". source: default | shop | blackmarket | earned | mastery | quest:<map> | season:<n>
-- No logic: a future inventory service answers owns(player, id). Basic aiming (sights, reticle shape/colour) is "free".
E.Catalog = {
	["eq.smg.base"] = { source = "default" }, ["eq.ar.base"] = { source = "default" },
	["eq.lmg.base"] = { source = "default" }, ["eq.rpg.base"] = { source = "default" },
	["sight.iron"] = { source = "free" }, ["sight.reddot_01"] = { source = "free" },
	["reticle.dot"] = { source = "free" },
	["skin.rpg.ivan008"] = { source = "reserved" }, -- first full-model cosmetic; source not decided
}
function E.Owns(_player, itemId: string): boolean
	local it = E.Catalog[itemId]
	return it ~= nil and (it.source == "default" or it.source == "free") -- nothing else is grantable yet
end

------------------------------------------------------------------------------------------------------------ resolve
-- Client preferences (presentation only, kept as LocalPlayer attributes, not persisted):
--   WX_Sight_<weaponId> = sight id;  WX_ReticleColour = colour name;  WX_ReticleBright = 1..3;  WX_Variant_<id> = variant
function E.Prefs(player, weaponId: string)
	local sight = player and player:GetAttribute("WX_Sight_" .. weaponId) or "iron"
	local def = E.Defs[weaponId]
	if not (def and table.find(def.custom.sights, sight) and E.Owns(player, "sight." .. sight)) then
		sight = "iron"
	end
	return {
		sight = sight,
		colour = player and player:GetAttribute("WX_ReticleColour") or "red",
		bright = player and player:GetAttribute("WX_ReticleBright") or 2,
		variant = player and player:GetAttribute("WX_Variant_" .. weaponId) or "base",
	}
end

function E.Key(p): string
	return table.concat({ p.sight, p.variant, tostring(p.colour), tostring(p.bright) }, "|")
end

-- Returns what the FP view should draw for a gameplay weapon id:
--   { def, visualKey, variant, modelName, data (WeaponModelData-shaped), standIn (bool), mount (Vector3?), iron, sight }
-- `folder` = ReplicatedStorage.WeaponModels. A real model is used only when it AND its generated model data exist.
function E.Resolve(weaponId: string, prefs, folder)
	local def = E.Defs[weaponId]
	if not def then
		return nil
	end
	local vk = def.visual.base
	local vis = E.Visual[vk]
	local variant = vis.variants[prefs and prefs.variant or "base"] or vis.variants.base
	local modelName = variant.model or vis.model
	local realData = ModelDataC[modelName] or ModelData[modelName]
	local real = folder and folder:FindFirstChild(modelName) and realData
	local r = { def = def, visualKey = vk, variant = variant, sight = E.Sights[prefs and prefs.sight or "iron"] or E.Sights.iron }
	if real then
		r.modelName, r.data, r.standIn = modelName, realData, false
		local sk = Sockets[variant.sockets or vis.sockets]
		r.mount = sk and sk.attachments.SightMount
		r.iron = {}
	elseif vis.standIn and folder and folder:FindFirstChild(vis.standIn) then
		r.modelName, r.data, r.standIn = vis.standIn, ModelData[vis.standIn], true
		r.mount, r.iron = vis.standInMount, vis.standInIron
	else
		return nil
	end
	if r.sight.kind == "optic" and not r.mount then
		r.sight = E.Sights.iron -- no mount on this model: iron sights only
	end
	return r
end

return E
