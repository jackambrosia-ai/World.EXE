--!nonstrict
-- Appearance -> first-person rig adapter (Lobby Character Customization v1).
-- Turns a shared appearance into the table the First-Person Animation Foundation (draft PR #30) already accepts:
--     VM.Cosmetics({ body = <FPAnimConfig.Bodies id>, gloves = <id>, sleeve = <id>, arm = <id> })
-- The tables below MIRROR PR #30's FPAnimConfig.Bodies / Cosmetics / resolve() at commit aea4d2c so the mapping can be
-- validated and previewed in this place, which does not contain the combat code. They are a test fixture, not a second
-- source of truth: when the branches meet, delete Mirror and read FPAnimConfig directly.
-- NOT implemented: carrying the appearance from the lobby place to an arena place. Nothing here saves or transfers.
local Schema = require(script.Parent:WaitForChild("AppearanceSchema"))

local A = {}

local rgb = Color3.fromRGB
A.Mirror = {
	source = "World.EXE draft PR #30, proto/fp-animation-v1 @ aea4d2c, FPAnimConfig.luau",
	Bodies = {
		Light = { scale = 0.96, skin = rgb(214, 170, 140) }, Medium = { scale = 1.0, skin = rgb(214, 170, 140) },
		Heavy = { scale = 1.1, skin = rgb(214, 170, 140) }, NetoRef = { scale = 0.8, skin = rgb(226, 190, 170) },
	},
	Cosmetics = {
		gloves = {
			none = { fingers = "none" },
			light_std = { color = rgb(84, 86, 92), fingers = "full", back = rgb(70, 200, 230), cuff = rgb(70, 200, 230) },
			medium_std = { color = rgb(86, 86, 80), fingers = "full", back = rgb(235, 190, 60), cuff = rgb(235, 190, 60) },
			heavy_std = { color = rgb(84, 78, 72), fingers = "full", back = rgb(235, 120, 50), cuff = rgb(235, 120, 50) },
			fingerless = { color = rgb(58, 58, 62), fingers = "half", cuff = rgb(40, 40, 44) },
		},
		sleeve = {
			none = { cover = 0 },
			light_std = { color = rgb(62, 70, 84), cover = 1, bulk = 1 }, medium_std = { color = rgb(96, 104, 84), cover = 1, bulk = 1 },
			heavy_std = { color = rgb(104, 86, 70), cover = 1, bulk = 1 }, short = { color = rgb(70, 74, 82), cover = 0.5, bulk = 1.04 },
		},
		arm = { none = {}, heavy_plate = { plate = rgb(235, 120, 50), material = Enum.Material.Metal } },
	},
	Hand = { -- FPAnimConfig.Hand (studs)
		palm = Vector3.new(0.30, 0.105, 0.37),
		fingers = { { x = -0.108, z = -0.36, len = { 0.155, 0.09, 0.075 }, d = 0.078 }, { x = -0.036, z = -0.37, len = { 0.17, 0.105, 0.08 }, d = 0.08 },
			{ x = 0.036, z = -0.355, len = { 0.155, 0.095, 0.078 }, d = 0.075 }, { x = 0.105, z = -0.325, len = { 0.12, 0.07, 0.065 }, d = 0.066 } },
		thumb = { base = Vector3.new(-0.115, -0.025, -0.06), len = { 0.15, 0.115, 0.095 }, d = 0.088 },
		forearm = 0.92, upper = 1.05, wrist = 0.215, elbow = 0.31, shoulder = 0.36,
	},
}

-- appearance -> { body, gloves, sleeve, arm } + notes (things first person cannot show yet) + issues (invalid ids)
function A.toFirstPerson(appearance, catalog)
	local M = A.Mirror
	local body = catalog.Bodies[appearance.body]
	local out = { body = body and body.fpBody or "Medium", gloves = "none", sleeve = "none", arm = "none" }
	local notes, issues = {}, {}
	-- Layers (schema 2): undershirt and outerwear both feed the first-person sleeve. The higher layer wins when it has
	-- a visible sleeve; an outer layer without one (a vest) lets the undershirt sleeve show.
	-- tint[fpSlot] = the colourway record of the piece that won that slot: the SAME record the lobby and third-person
	-- renderers read, so first person can take its colours from it. PR #30's rig does not read tint yet (it uses the
	-- colours of its own ids); wiring it is an integration step, not done here.
	local layerOf = {}
	out.tint = {}
	if not M.Bodies[out.body] then
		table.insert(issues, "body " .. tostring(out.body) .. " is not a PR #30 body; using Medium"); out.body = "Medium"
	end
	for _, def in ipairs(Schema.Slots) do
		local id = appearance.slots[def.id]
		local item = id and catalog.Items[id]
		if item then
			local way = item.colorways and item.colorways[Schema.colorOf(appearance, def.id)]
			local fp = (way and way.fp) or item.fp
			if def.fp then
				local v = fp and fp[def.fp]
				if v and M.Cosmetics[def.fp][v] then
					local layer = def.fpLayer or 1
					local visible = v ~= "none"
					if (layerOf[def.fp] or 0) < layer and (visible or out[def.fp] == "none") then
						out[def.fp] = v
						if visible then
							layerOf[def.fp] = layer
							out.tint[def.fp] = { item = item.id, colourway = way and way.id, primary = way and way.primary, accent = way and way.accent, trim = way and way.trim }
						end
					end
				elseif v then
					table.insert(issues, item.id .. " maps to unknown " .. def.fp .. " id " .. tostring(v))
				end
				if item.fpNote then table.insert(notes, item.name .. ": " .. item.fpNote) end
			end
		end
	end
	return out, notes, issues
end

-- PR #30 FPRig.resolve(): body + slot ids -> the colour of every rig region
function A.resolve(fp)
	local M = A.Mirror
	local body = M.Bodies[fp.body] or M.Bodies.Medium
	local g = M.Cosmetics.gloves[fp.gloves] or M.Cosmetics.gloves.none
	local s = M.Cosmetics.sleeve[fp.sleeve] or M.Cosmetics.sleeve.none
	local a = M.Cosmetics.arm[fp.arm] or M.Cosmetics.arm.none
	local skin = body.skin
	local bare = g.fingers == "none"
	local hand = if bare then skin else g.color
	local cover = s.cover or 0
	local st = {
		scale = body.scale, glove = hand, tip = if g.fingers == "half" then skin else hand,
		accent = (not bare and g.back) or hand, cuff = (not bare and g.cuff) or (if cover >= 1 then s.color else skin),
		wrist = hand, upper = if cover > 0 then s.color else skin, elbow = if cover >= 0.5 then s.color else skin,
		fore = {}, bulk = s.bulk or 1, plate = a.plate, plateMat = a.material,
	}
	for j = 1, 6 do
		st.fore[j] = if cover >= 0.5 + 0.5 * (j - 0.5) / 6 then s.color else skin
	end
	return st
end

function A.describe(fp): string
	return string.format("body %s  //  gloves %s  //  sleeve %s  //  arm %s", fp.body, fp.gloves, fp.sleeve, fp.arm)
end

return A
