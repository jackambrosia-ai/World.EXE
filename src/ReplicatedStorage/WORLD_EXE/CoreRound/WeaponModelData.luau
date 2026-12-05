--!strict
-- WeaponModelData (Weapon Integration v1): geometry facts for the three finished v2 weapon models, GENERATED from the
-- Session 3 handoff (handoff_final_v2_2026-12-04: ROBLOX_IMPORT_MANIFEST.json + HANDOFF.md sections 4-5) by
-- tools/studio/coreround/wi_10_gen_model_data.js. Do not edit by hand; re-run the generator.
-- WEAPON FRAME: +X gun right, +Y up, -Z muzzle, studs, origin GripR. (The imported files are turned 180 deg about Y.)
-- Asset ids (meshes, images) are NOT here: they live in WeaponAssets.luau, filled in at import.
local D = {}

D.Kestrel = {
	id = "kestrel", class = "Light", weapon = "smg", -- ClassKit.Weapons key this model presents
	size = Vector3.new(0.224, 0.818, 2.007), -- width, height, length
	triangles = 11712,
	bodyCentre = Vector3.new(0.021, 0.1252, -0.1307),
	eyeBehindAimSight = 0.78, -- recommended ADS eye distance (studs)
	attachments = {
		Muzzle = Vector3.new(0.0041, 0.3182, -1.2729),
		GripR = Vector3.new(0, 0, 0),
		ShoulderRef = Vector3.new(-0.0036, 0.3233, 0.7336),
		GripL = Vector3.new(0, 0.2156, -0.7504),
		MagWell = Vector3.new(0.0031, 0.2372, -0.3917),
		MagGrip = Vector3.new(0.0031, -0.0951, -0.3917),
		TriggerFinger = Vector3.new(0.0036, 0.1146, -0.1666),
		Ejection = Vector3.new(0.0766, 0.2878, -0.3287),
		AimSight = Vector3.new(0.0041, 0.5488, -0.0938),
		AimSightFront = Vector3.new(0.0041, 0.5488, -1.064),
	},
	-- parts: bounds centre and size in the weapon frame; set = "PBR" (4 maps) | "Parts" (3 maps, no normal) | "Dot" (neon)
	parts = {
		Barrel = { mesh = "WX_Kestrel_Barrel", tris = 692, set = "Parts", doubleSided = false, centre = Vector3.new(0.004, 0.318, -1.0865), size = Vector3.new(0.086, 0.086, 0.373) },
		Body = { mesh = "WX_Kestrel_Body", tris = 6091, set = "PBR", doubleSided = true, centre = Vector3.new(0.021, 0.1252, -0.1307), size = Vector3.new(0.2051, 0.5676, 1.6077) },
		ChargingHandle = { mesh = "WX_Kestrel_ChargingHandle", tris = 84, set = "Parts", doubleSided = false, centre = Vector3.new(0.007, 0.3965, 0.036), size = Vector3.new(0.146, 0.033, 0.1), pivot = Vector3.new(0.007, 0.3965, 0.036) },
		FrontSight = { mesh = "WX_Kestrel_FrontSight", tris = 348, set = "Parts", doubleSided = false, centre = Vector3.new(0.004, 0.409, -1.021), size = Vector3.new(0.092, 0.302, 0.138) },
		Handguard = { mesh = "WX_Kestrel_Handguard", tris = 2428, set = "Parts", doubleSided = false, centre = Vector3.new(0.004, 0.318, -0.725), size = Vector3.new(0.208, 0.208, 0.386) },
		Hardware = { mesh = "WX_Kestrel_Hardware", tris = 224, set = "Parts", doubleSided = false, centre = Vector3.new(-0.003, 0.238, -0.5268), size = Vector3.new(0.1115, 0.1161, 1.1197) },
		Mag = { mesh = "WX_Kestrel_Mag", tris = 671, set = "PBR", doubleSided = true, centre = Vector3.new(0.0031, -0.0002, -0.3916), size = Vector3.new(0.0666, 0.4748, 0.2471), pivot = Vector3.new(0.0031, 0.2372, -0.3917) },
		Rail = { mesh = "WX_Kestrel_Rail", tris = 368, set = "Parts", doubleSided = false, centre = Vector3.new(0.0005, 0.421, -0.235), size = Vector3.new(0.061, 0.026, 0.6) },
		RailSeat = { mesh = "WX_Kestrel_RailSeat", tris = 40, set = "Parts", doubleSided = false, centre = Vector3.new(0.0005, 0.3165, -0.2315), size = Vector3.new(0.097, 0.189, 0.607) },
		RearSight = { mesh = "WX_Kestrel_RearSight", tris = 392, set = "Parts", doubleSided = false, centre = Vector3.new(-0.009, 0.494, -0.095), size = Vector3.new(0.1101, 0.172, 0.11) },
		Stock = { mesh = "WX_Kestrel_Stock", tris = 292, set = "Parts", doubleSided = false, centre = Vector3.new(-0.002, 0.186, 0.5195), size = Vector3.new(0.124, 0.416, 0.429) },
		Trigger = { mesh = "WX_Kestrel_Trigger", tris = 82, set = "PBR", doubleSided = true, centre = Vector3.new(0.0036, 0.1146, -0.1364), size = Vector3.new(0.0184, 0.0913, 0.0605), pivot = Vector3.new(0.0036, 0.16, -0.136) },
	},
}

D.Sextant = {
	id = "sextant", class = "Medium", weapon = "ar", -- ClassKit.Weapons key this model presents
	size = Vector3.new(0.228, 1.013, 3.071), -- width, height, length
	triangles = 11685,
	bodyCentre = Vector3.new(0.0109, 0.1329, 0.0822),
	eyeBehindAimSight = 1.1, -- recommended ADS eye distance (studs)
	attachments = {
		Muzzle = Vector3.new(0.0023, 0.3498, -2.172),
		GripR = Vector3.new(0, 0, 0),
		ShoulderRef = Vector3.new(-0.0008, 0.3341, 0.8989),
		GripL = Vector3.new(-0.0031, 0.2597, -1.198),
		MagWell = Vector3.new(-0.0047, 0.1407, -0.4322),
		MagGrip = Vector3.new(-0.0047, -0.1772, -0.4322),
		TriggerFinger = Vector3.new(0.0016, 0.1532, -0.1989),
		Ejection = Vector3.new(0.0529, 0.3491, -0.336),
		AimSight = Vector3.new(0.0039, 0.5973, -0.249),
		AimSightFront = Vector3.new(0.0039, 0.5973, -0.415),
	},
	-- parts: bounds centre and size in the weapon frame; set = "PBR" (4 maps) | "Parts" (3 maps, no normal) | "Dot" (neon)
	parts = {
		Barrel = { mesh = "WX_Sextant_Barrel", tris = 1420, set = "Parts", doubleSided = false, centre = Vector3.new(-0.003, 0.3565, -1.396), size = Vector3.new(0.098, 0.111, 1.552) },
		Body = { mesh = "WX_Sextant_Body", tris = 4103, set = "PBR", doubleSided = true, centre = Vector3.new(0.0109, 0.1329, 0.0822), size = Vector3.new(0.2083, 0.6139, 1.4704) },
		ChargingHandle = { mesh = "WX_Sextant_ChargingHandle", tris = 84, set = "Parts", doubleSided = false, centre = Vector3.new(0.008, 0.429, 0.072), size = Vector3.new(0.168, 0.026, 0.176), pivot = Vector3.new(0.008, 0.429, 0.072) },
		Handguard = { mesh = "WX_Sextant_Handguard", tris = 3268, set = "Parts", doubleSided = false, centre = Vector3.new(-0.003, 0.35, -1.119), size = Vector3.new(0.182, 0.182, 1.038) },
		Hardware = { mesh = "WX_Sextant_Hardware", tris = 28, set = "Parts", doubleSided = false, centre = Vector3.new(-0.0611, 0.2331, -0.3531), size = Vector3.new(0.011, 0.0274, 0.0274) },
		Mag = { mesh = "WX_Sextant_Mag", tris = 802, set = "PBR", doubleSided = true, centre = Vector3.new(-0.0047, -0.0864, -0.4322), size = Vector3.new(0.1018, 0.4541, 0.285), pivot = Vector3.new(-0.0047, 0.1407, -0.4322) },
		Rail = { mesh = "WX_Sextant_Rail", tris = 1048, set = "Parts", doubleSided = false, centre = Vector3.new(0.0005, 0.4495, -0.763), size = Vector3.new(0.093, 0.035, 1.778) },
		Sight = { mesh = "WX_Sextant_Sight", tris = 552, set = "Parts", doubleSided = false, centre = Vector3.new(0.024, 0.5735, -0.446), size = Vector3.new(0.2201, 0.253, 0.336) },
		SightDot = { mesh = "WX_Sextant_SightDot", tris = 2, set = "Dot", doubleSided = true, centre = Vector3.new(0.0039, 0.5973, -0.415), size = Vector3.new(0.024, 0.024, 0) },
		Stock = { mesh = "WX_Sextant_Stock", tris = 292, set = "Parts", doubleSided = false, centre = Vector3.new(-0.002, 0.1775, 0.587), size = Vector3.new(0.164, 0.473, 0.624) },
		Trigger = { mesh = "WX_Sextant_Trigger", tris = 86, set = "PBR", doubleSided = true, centre = Vector3.new(0.0016, 0.1532, -0.1636), size = Vector3.new(0.0297, 0.1159, 0.0705), pivot = Vector3.new(0.0016, 0.211, -0.164) },
	},
}

D.Bastion = {
	id = "bastion", class = "Heavy", weapon = "lmg", -- ClassKit.Weapons key this model presents
	size = Vector3.new(0.557, 1.071, 3.629), -- width, height, length
	triangles = 15404,
	bodyCentre = Vector3.new(0.0287, 0.1484, -0.4136),
	eyeBehindAimSight = 0.8, -- recommended ADS eye distance (studs)
	attachments = {
		Muzzle = Vector3.new(-0.0046, 0.3602, -2.6298),
		GripR = Vector3.new(0, 0, 0),
		ShoulderRef = Vector3.new(-0.0046, 0.1659, 0.9994),
		GripL = Vector3.new(0.0527, 0.2811, -1.3251),
		MagWell = Vector3.new(0.0185, 0.189, -0.6228),
		MagGrip = Vector3.new(0.0185, -0.1983, -0.6228),
		TriggerFinger = Vector3.new(0.013, 0.0688, -0.1166),
		Ejection = Vector3.new(0.081, 0.3582, -0.509),
		AimSight = Vector3.new(-0.0019, 0.611, 0.1481),
		AimSightFront = Vector3.new(-0.0019, 0.611, -2.1958),
	},
	-- parts: bounds centre and size in the weapon frame; set = "PBR" (4 maps) | "Parts" (3 maps, no normal) | "Dot" (neon)
	parts = {
		Barrel = { mesh = "WX_Bastion_Barrel", tris = 588, set = "Parts", doubleSided = false, centre = Vector3.new(-0.0035, 0.361, -1.81), size = Vector3.new(0.088, 0.088, 1.64) },
		Belt = { mesh = "WX_Bastion_Belt", tris = 4800, set = "Parts", doubleSided = false, centre = Vector3.new(-0.0495, 0.2488, -0.617), size = Vector3.new(0.294, 0.3275, 0.2108), pivot = Vector3.new(0, 0, 0) },
		Body = { mesh = "WX_Bastion_Body", tris = 4836, set = "PBR", doubleSided = true, centre = Vector3.new(0.0287, 0.1484, -0.4136), size = Vector3.new(0.3146, 0.7995, 2.826) },
		Box = { mesh = "WX_Bastion_Box", tris = 1385, set = "PBR", doubleSided = true, centre = Vector3.new(0.0185, -0.1092, -0.6228), size = Vector3.new(0.5534, 0.5103, 0.3165), pivot = Vector3.new(0.0185, 0.146, -0.6228) },
		BoxLid = { mesh = "WX_Bastion_BoxLid", tris = 76, set = "Parts", doubleSided = false, centre = Vector3.new(0.0185, 0.08, -0.623), size = Vector3.new(0.557, 0.144, 0.32), pivot = Vector3.new(0.0185, 0.146, -0.6228) },
		CarryHandle = { mesh = "WX_Bastion_CarryHandle", tris = 1652, set = "Parts", doubleSided = false, centre = Vector3.new(0.057, 0.5695, -0.9315), size = Vector3.new(0.238, 0.275, 0.373) },
		FeedTray = { mesh = "WX_Bastion_FeedTray", tris = 36, set = "Parts", doubleSided = false, centre = Vector3.new(-0.075, 0.3885, -0.6175), size = Vector3.new(0.15, 0.073, 0.285) },
		FrontSight = { mesh = "WX_Bastion_FrontSight", tris = 392, set = "Parts", doubleSided = false, centre = Vector3.new(-0.0019, 0.486, -2.202), size = Vector3.new(0.12, 0.332, 0.072) },
		Hardware = { mesh = "WX_Bastion_Hardware", tris = 1008, set = "Parts", doubleSided = false, centre = Vector3.new(-0.0048, 0.3042, -0.8116), size = Vector3.new(0.2123, 0.4025, 1.9969) },
		RearSight = { mesh = "WX_Bastion_RearSight", tris = 536, set = "Parts", doubleSided = false, centre = Vector3.new(-0.002, 0.569, 0.092), size = Vector3.new(0.164, 0.198, 0.2) },
		Trigger = { mesh = "WX_Bastion_Trigger", tris = 95, set = "PBR", doubleSided = true, centre = Vector3.new(0.013, 0.0687, -0.0907), size = Vector3.new(0.0721, 0.1333, 0.0518), pivot = Vector3.new(0.013, 0.135, -0.091) },
	},
}

D.Order = { "Kestrel", "Sextant", "Bastion" }
D.ByWeapon = { smg = D.Kestrel, ar = D.Sextant, lmg = D.Bastion }

return D
