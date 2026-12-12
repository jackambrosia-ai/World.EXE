--!strict
-- WeaponModelDataC (Weapon Stage C): geometry facts for the four Stage C guns, GENERATED from S4's
-- WeaponProductionV1/export/<KEY>_parts_sockets.json by tools/studio/coreround/wc_30_gen_model_data.js. Do not edit.
-- WEAPON FRAME: +X right, +Y up, -Z muzzle, studs, origin GripR. Uploaded as Model containers (owner-approved 48 assets);
-- the Roblox importer turns these files 180 deg about Y, the assembler turns them back.
-- Aliases marked "derived" are not S4 sockets: they map the new sockets onto the hand-pose names FPAnimConfig uses.
local D = {}

D.PMX = {
	id = "pmx", class = "Light", weapon = "smg", sourceAsset = 138924555854559,
	size = Vector3.new(0.2313, 1.0037, 2.2333), triangles = 6913,
	anchor = "PMX_Body_Polymer", bodyCentre = Vector3.new(0, 0.1721, -0.3669),
	eyeBehindAimSight = 0.78, -- stand-in value, tune by eye
	attachments = {
		AimSight = Vector3.new(0, 0.5653, 0.0977),
		AimSightFront = Vector3.new(0, 0.5653, -0.8794),
		AmmoSocket = Vector3.new(0, 0.0174, -0.4606),
		Ejection = Vector3.new(0.0698, 0.3839, -0.321),
		GripL = Vector3.new(0, 0.2443, -0.7398),
		GripR = Vector3.new(0, 0, 0),
		Muzzle = Vector3.new(0, 0.3629, -1.176),
		SightMount = Vector3.new(0, 0.4885, -0.1466),
		TriggerFinger = Vector3.new(0.0419, 0.1221, -0.1989),
		MagWell = Vector3.new(0, 0.0174, -0.4606), -- derived
		MagGrip = Vector3.new(0, -0.3126, -0.4606), -- derived
		ShoulderRef = Vector3.new(0, 0.3153, 1.0559), -- derived
	},
	parts = {
		PMX_Body_Mag = { mesh = "PMX_Body_Mag", tris = 84, color = "#5C5F64", material = "SmoothPlastic", centre = Vector3.new(0, 0.3639, -0.8628), size = Vector3.new(0.0593, 0.0685, 0.6291) },
		PMX_Body_MetalDark = { mesh = "PMX_Body_MetalDark", tris = 698, color = "#565A61", material = "Metal", centre = Vector3.new(-0.0013, 0.2092, -0.0852), size = Vector3.new(0.1148, 0.3589, 2.1842) },
		PMX_Body_Polymer = { mesh = "PMX_Body_Polymer", tris = 2549, color = "#4C4F54", material = "SmoothPlastic", centre = Vector3.new(0, 0.1721, -0.3669), size = Vector3.new(0.1835, 0.6505, 1.3402) },
		PMX_Body_Receiver = { mesh = "PMX_Body_Receiver", tris = 1466, color = "#6A6F78", material = "Metal", centre = Vector3.new(0.0017, 0.2418, -0.0143), size = Vector3.new(0.164, 0.4816, 2.0852) },
		PMX_Body_Rubber = { mesh = "PMX_Body_Rubber", tris = 272, color = "#303134", material = "Plastic", centre = Vector3.new(0, 0.191, 0.4512), size = Vector3.new(0.1217, 0.3669, 1.2095) },
		PMX_Body_Steel = { mesh = "PMX_Body_Steel", tris = 32, color = "#80848C", material = "Metal", centre = Vector3.new(-0.0015, 0.4972, -0.4523), size = Vector3.new(0.084, 0.0143, 0.994) },
		PMX_Bolt_Steel = { mesh = "PMX_Bolt_Steel", tris = 316, color = "#80848C", material = "Metal", centre = Vector3.new(-0.0419, 0.3763, -0.3506), size = Vector3.new(0.1953, 0.1365, 0.4456), joint = "ChargingHandle", lead = true, pivot = Vector3.new(-0.0419, 0.3763, -0.3506) },
		PMX_IronFront_MetalDark = { mesh = "PMX_IronFront_MetalDark", tris = 366, color = "#565A61", material = "Metal", centre = Vector3.new(-0.0063, 0.5564, -0.9243), size = Vector3.new(0.092, 0.1694, 0.1316), hideWithOptic = true },
		PMX_IronRear_MetalDark = { mesh = "PMX_IronRear_MetalDark", tris = 470, color = "#565A61", material = "Metal", centre = Vector3.new(-0.0063, 0.5577, 0.0575), size = Vector3.new(0.092, 0.1721, 0.1322), hideWithOptic = true },
		PMX_Mag_Brass = { mesh = "PMX_Mag_Brass", tris = 352, color = "#A8823E", material = "Metal", centre = Vector3.new(0.001, 0.3226, -0.4706), size = Vector3.new(0.0375, 0.0735, 0.1013), joint = "Mag", lead = true, pivot = Vector3.new(0, 0.0174, -0.4606) },
		PMX_Mag_Mag = { mesh = "PMX_Mag_Mag", tris = 308, color = "#5C5F64", material = "SmoothPlastic", centre = Vector3.new(0, -0.0041, -0.4784), size = Vector3.new(0.0752, 0.7117, 0.1558), joint = "Mag", lead = false, pivot = Vector3.new(0, 0.0174, -0.4606) },
		Mag = { pivot = Vector3.new(0, 0.0174, -0.4606) }, -- derived alias (no mesh)
		ChargingHandle = { pivot = Vector3.new(-0.0419, 0.3763, -0.3506) }, -- derived alias (no mesh)
	},
	ads = { eye = 1, drop = 0.076, rearFade = 0.8, dotEye = 0.8, adsKick = 0.5 }, -- per-model ADS presentation (wc_31_hands.json ads)
	hands = { }, -- per-model hand socket overrides (wc_31_hands.json)
}

D.HK416 = {
	id = "hk416", class = "Medium", weapon = "ar", sourceAsset = 91791668801063,
	size = Vector3.new(0.2521, 1.032, 3.1407), triangles = 9252,
	anchor = "HK416_Body_Receiver", bodyCentre = Vector3.new(0.0136, 0.331, -1.0402),
	eyeBehindAimSight = 1.1, -- stand-in value, tune by eye
	attachments = {
		AimSight = Vector3.new(0, 0.6281, -0.1745),
		AimSightFront = Vector3.new(0, 0.6281, -1.6052),
		AmmoSocket = Vector3.new(0, 0.1221, -0.506),
		Ejection = Vector3.new(0.0872, 0.4362, -0.4536),
		GripL = Vector3.new(0, 0.2792, -1.0469),
		GripR = Vector3.new(0, 0, 0),
		Muzzle = Vector3.new(0, 0.4188, -2.188),
		SightMount = Vector3.new(0, 0.5583, -0.4188),
		TriggerFinger = Vector3.new(0.0419, 0.157, -0.2443),
		MagWell = Vector3.new(0, 0.1221, -0.506), -- derived
		MagGrip = Vector3.new(0, -0.2079, -0.506), -- derived
		ShoulderRef = Vector3.new(0, 0.3781, 0.9541), -- derived
	},
	parts = {
		HK416_Body_Grip = { mesh = "HK416_Body_Grip", tris = 356, color = "#3A3C40", material = "Plastic", centre = Vector3.new(-0.0009, 0.1203, -0.1284), size = Vector3.new(0.149, 0.5792, 0.5235) },
		HK416_Body_Mag = { mesh = "HK416_Body_Mag", tris = 28, color = "#5C5F64", material = "SmoothPlastic", centre = Vector3.new(-0.0241, 0.5187, -0.6121), size = Vector3.new(0.0739, 0.0951, 0.8968) },
		HK416_Body_MetalDark = { mesh = "HK416_Body_MetalDark", tris = 514, color = "#565A61", material = "Metal", centre = Vector3.new(0.0411, 0.3417, -0.3902), size = Vector3.new(0.2147, 0.4619, 2.0416) },
		HK416_Body_Receiver = { mesh = "HK416_Body_Receiver", tris = 4958, color = "#6A6F78", material = "Metal", centre = Vector3.new(0.0136, 0.331, -1.0402), size = Vector3.new(0.2345, 0.4571, 2.2927) },
		HK416_Bolt_Steel = { mesh = "HK416_Bolt_Steel", tris = 176, color = "#80848C", material = "Metal", centre = Vector3.new(0, 0.4179, -0.5027), size = Vector3.new(0.0751, 0.0751, 0.3427) },
		HK416_ChargingHandle_MetalDark = { mesh = "HK416_ChargingHandle_MetalDark", tris = 348, color = "#565A61", material = "Metal", centre = Vector3.new(-0.0051, 0.508, -0.2523), size = Vector3.new(0.1542, 0.0445, 0.5831), joint = "ChargingHandle", lead = true, pivot = Vector3.new(-0.0051, 0.508, -0.2523) },
		HK416_IronFront_MetalDark = { mesh = "HK416_IronFront_MetalDark", tris = 392, color = "#565A61", material = "Metal", centre = Vector3.new(0, 0.569, -1.6035), size = Vector3.new(0.0554, 0.2123, 0.0321), hideWithOptic = true },
		HK416_IronRear_MetalDark = { mesh = "HK416_IronRear_MetalDark", tris = 456, color = "#565A61", material = "Metal", centre = Vector3.new(0, 0.6093, -0.1818), size = Vector3.new(0.1069, 0.1557, 0.1333), hideWithOptic = true },
		HK416_Mag_Brass = { mesh = "HK416_Mag_Brass", tris = 564, color = "#A8823E", material = "Metal", centre = Vector3.new(0.0001, 0.3467, -0.512), size = Vector3.new(0.0651, 0.0713, 0.2079), joint = "Mag", lead = false, pivot = Vector3.new(0, 0.1221, -0.506) },
		HK416_Mag_Mag = { mesh = "HK416_Mag_Mag", tris = 780, color = "#5C5F64", material = "SmoothPlastic", centre = Vector3.new(0, 0.0201, -0.5507), size = Vector3.new(0.0966, 0.73, 0.317), joint = "Mag", lead = true, pivot = Vector3.new(0, 0.1221, -0.506) },
		HK416_Stock_Grip = { mesh = "HK416_Stock_Grip", tris = 70, color = "#3A3C40", material = "Plastic", centre = Vector3.new(0, 0.2553, 0.8539), size = Vector3.new(0.1766, 0.4709, 0.1002) },
		HK416_Stock_MetalDark = { mesh = "HK416_Stock_MetalDark", tris = 20, color = "#565A61", material = "Metal", centre = Vector3.new(0, 0.2337, 0.4464), size = Vector3.new(0.0595, 0.0109, 0.0095) },
		HK416_Stock_Polymer = { mesh = "HK416_Stock_Polymer", tris = 500, color = "#4C4F54", material = "SmoothPlastic", centre = Vector3.new(0, 0.2531, 0.5469), size = Vector3.new(0.1734, 0.4631, 0.637) },
		HK416_Stock_Rubber = { mesh = "HK416_Stock_Rubber", tris = 90, color = "#303134", material = "Plastic", centre = Vector3.new(0, 0.2542, 0.9026), size = Vector3.new(0.176, 0.4707, 0.1031) },
		Mag = { pivot = Vector3.new(0, 0.1221, -0.506) }, -- derived alias (no mesh)
		ChargingHandle = { pivot = Vector3.new(-0.0051, 0.508, -0.2523) }, -- derived alias (no mesh)
	},
	ads = { eye = 1.1, drop = 0.047, rearFade = 0.8, dotEye = 0.8, adsKick = 0.4 }, -- per-model ADS presentation (wc_31_hands.json ads)
	hands = {
		supportL = { at = "GripL", pos = Vector3.new(0.03, 0.05, 0) },
	}, -- per-model hand socket overrides (wc_31_hands.json)
}

D.M249 = {
	id = "m249", class = "Heavy", weapon = "lmg", sourceAsset = 76074303568714,
	size = Vector3.new(0.7308, 1.0625, 3.6292), triangles = 12279,
	anchor = "M249_Body_Polymer", bodyCentre = Vector3.new(0.1005, 0.2486, -0.1808),
	eyeBehindAimSight = 0.8, -- stand-in value, tune by eye
	attachments = {
		AimSight = Vector3.new(0, 0.5932, 0.1396),
		AimSightFront = Vector3.new(0, 0.5932, -1.7448),
		AmmoSocket = Vector3.new(0, 0.1221, -0.5583),
		Ejection = Vector3.new(0.0523, 0.1396, -0.6979),
		GripL = Vector3.new(0, 0.1047, -1.1865),
		GripR = Vector3.new(0, 0, 0),
		Muzzle = Vector3.new(0, 0.3734, -2.5125),
		SightMount = Vector3.new(0, 0.5514, -0.3141),
		TriggerFinger = Vector3.new(0.0419, 0.1047, -0.2792),
		MagWell = Vector3.new(0, 0.1221, -0.5583), -- derived
		MagGrip = Vector3.new(0, -0.2079, -0.5583), -- derived
		ShoulderRef = Vector3.new(0, 0.3432, 1.1179), -- derived
	},
	parts = {
		M249_AmmoBox_OliveDrab = { mesh = "M249_AmmoBox_OliveDrab", tris = 392, color = "#5B6046", material = "SmoothPlastic", centre = Vector3.new(0.0121, -0.0142, -0.5563), size = Vector3.new(0.7308, 0.66, 0.3167), joint = "Box", lead = true, pivot = Vector3.new(0.0121, 0.3158, -0.5563) },
		M249_Belt_Brass = { mesh = "M249_Belt_Brass", tris = 2256, color = "#A8823E", material = "Metal", centre = Vector3.new(-0.1197, 0.2762, -0.556), size = Vector3.new(0.2722, 0.3311, 0.2147), joint = "Belt", lead = true, pivot = Vector3.new(-0.1197, 0.2762, -0.556) },
		M249_Belt_MetalDark = { mesh = "M249_Belt_MetalDark", tris = 1760, color = "#565A61", material = "Metal", centre = Vector3.new(-0.1198, 0.2766, -0.5302), size = Vector3.new(0.274, 0.3328, 0.0889), joint = "Belt", lead = false, pivot = Vector3.new(-0.1197, 0.2762, -0.556) },
		M249_Body_MetalDark = { mesh = "M249_Body_MetalDark", tris = 1072, color = "#565A61", material = "Metal", centre = Vector3.new(0.1018, 0.3485, -0.6967), size = Vector3.new(0.3601, 0.7067, 3.6292) },
		M249_Body_Polymer = { mesh = "M249_Body_Polymer", tris = 1786, color = "#4C4F54", material = "SmoothPlastic", centre = Vector3.new(0.1005, 0.2486, -0.1808), size = Vector3.new(0.3985, 0.9393, 2.5291) },
		M249_Body_Receiver = { mesh = "M249_Body_Receiver", tris = 1121, color = "#6A6F78", material = "Metal", centre = Vector3.new(0.0064, 0.3833, -0.7918), size = Vector3.new(0.3764, 0.4625, 1.9732) },
		M249_Body_Steel = { mesh = "M249_Body_Steel", tris = 1450, color = "#80848C", material = "Metal", centre = Vector3.new(-0.0408, 0.2685, -1.0547), size = Vector3.new(0.2424, 0.4668, 2.6988) },
		M249_ChargingHandle_MetalDark = { mesh = "M249_ChargingHandle_MetalDark", tris = 204, color = "#565A61", material = "Metal", centre = Vector3.new(0.097, 0.3818, -0.5201), size = Vector3.new(0.2253, 0.1022, 0.3248), joint = "ChargingHandle", lead = true, pivot = Vector3.new(0.097, 0.3818, -0.5201) },
		M249_TopCover_MetalDark = { mesh = "M249_TopCover_MetalDark", tris = 431, color = "#565A61", material = "Metal", centre = Vector3.new(0.0031, 0.4932, -0.179), size = Vector3.new(0.1428, 0.1256, 0.7313) },
		M249_TopCover_Polymer = { mesh = "M249_TopCover_Polymer", tris = 80, color = "#4C4F54", material = "SmoothPlastic", centre = Vector3.new(-0.081, 0.5399, 0.1006), size = Vector3.new(0.0255, 0.072, 0.2066) },
		M249_TopCover_Receiver = { mesh = "M249_TopCover_Receiver", tris = 1447, color = "#6A6F78", material = "Metal", centre = Vector3.new(-0.0184, 0.5051, -0.2715), size = Vector3.new(0.2221, 0.2126, 1.0119) },
		M249_TopCover_Steel = { mesh = "M249_TopCover_Steel", tris = 280, color = "#80848C", material = "Metal", centre = Vector3.new(0.003, 0.4557, -0.1941), size = Vector3.new(0.1495, 0.0704, 0.6718) },
		Mag = { pivot = Vector3.new(0, 0.1221, -0.5583) }, -- derived alias (no mesh)
		ChargingHandle = { pivot = Vector3.new(0.097, 0.3818, -0.5201) }, -- derived alias (no mesh)
	},
	ads = { eye = 1, drop = 0.035, rearFade = 0.6, fadeParts = { "M249_TopCover_Receiver" }, dotEye = 0.75, adsKick = 0.3, riser = 0.1 }, -- per-model ADS presentation (wc_31_hands.json ads)
	hands = {
		supportL = { at = "GripL", pos = Vector3.new(0.06, 0.06, 0) },
	}, -- per-model hand socket overrides (wc_31_hands.json)
}

D.RPG7 = {
	id = "rpg7", class = "Heavy", weapon = "Rpg", sourceAsset = 81704268049940,
	size = Vector3.new(0.4483, 0.9383, 4.6572), triangles = 3174,
	anchor = "RPG_Body_MetalDark", bodyCentre = Vector3.new(0, 0.3121, 1.0142),
	eyeBehindAimSight = 1, -- stand-in value, tune by eye
	attachments = {
		AimSight = Vector3.new(0, 0.6979, 0.4816),
		AimSightFront = Vector3.new(0, 0.6979, -0.5583),
		AmmoSocket = Vector3.new(0, 0.4327, -0.663),
		GripL = Vector3.new(0, 0.1221, 0.5234),
		GripR = Vector3.new(0, 0, 0),
		Muzzle = Vector3.new(0, 0.4327, -0.663),
		TriggerFinger = Vector3.new(0.0419, 0.2198, 0.0698),
		MagWell = Vector3.new(0, 0.4327, -0.663), -- derived
		MagGrip = Vector3.new(0, 0.1027, -0.663), -- derived
		ShoulderRef = Vector3.new(0, 0.4479, 2.6898), -- derived
	},
	parts = {
		RPG_Body_Brass = { mesh = "RPG_Body_Brass", tris = 300, color = "#A8823E", material = "Metal", centre = Vector3.new(-0.0133, 0.2992, -0.0344), size = Vector3.new(0.1203, 0.8158, 1.1355) },
		RPG_Body_GripWood = { mesh = "RPG_Body_GripWood", tris = 184, color = "#6A3A28", material = "Wood", centre = Vector3.new(0, 0.0943, 0.2814), size = Vector3.new(0.0864, 0.4374, 0.6964) },
		RPG_Body_MetalDark = { mesh = "RPG_Body_MetalDark", tris = 1682, color = "#565A61", material = "Metal", centre = Vector3.new(0, 0.3121, 1.0142), size = Vector3.new(0.4483, 0.8733, 3.3513) },
		RPG_Body_Steel = { mesh = "RPG_Body_Steel", tris = 590, color = "#80848C", material = "Metal", centre = Vector3.new(0, 0.5563, 0.7126), size = Vector3.new(0.2693, 0.5149, 2.6643) },
		RPG_Body_Wood = { mesh = "RPG_Body_Wood", tris = 134, color = "#7A4A2C", material = "Wood", centre = Vector3.new(0, 0.4335, 1.3419), size = Vector3.new(0.2617, 0.2617, 1.4634) },
		RPG_Warhead_Brass = { mesh = "RPG_Warhead_Brass", tris = 28, color = "#A8823E", material = "Metal", centre = Vector3.new(0, 0.4335, -1.2114), size = Vector3.new(0.1374, 0.1374, 1.512), ammo = true },
		RPG_Warhead_Warhead = { mesh = "RPG_Warhead_Warhead", tris = 256, color = "#5E6440", material = "SmoothPlastic", centre = Vector3.new(0, 0.4335, -1.1782), size = Vector3.new(0.3097, 0.3097, 1.4456), ammo = true },
		Mag = { pivot = Vector3.new(0, 0.4327, -0.663) }, -- derived alias (no mesh)
		ChargingHandle = { pivot = Vector3.new(0, 0.4327, -0.663) }, -- derived alias (no mesh)
	},
	hands = { }, -- per-model hand socket overrides (wc_31_hands.json)
}

D.Order = { "PMX", "HK416", "M249", "RPG7" }
return D
