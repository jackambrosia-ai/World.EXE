--!strict
-- WeaponSockets (Weapon Stage C): attachment points of the confirmed base weapons, GENERATED from Session 4's Stage A
-- socket files by tools/studio/coreround/wc_10_gen_sockets.js. Do not edit by hand; re-run the generator.
-- WEAPON FRAME: +X gun right, +Y up, -Z muzzle, studs, origin GripR. Placement by S4 (side renders, about +-1 cm);
-- ADS points are refined by the Studio check once the meshes are imported.
local W = {}

W.pmx = {
	source = "PMX_sockets.json", lengthM = 0.64, heightM = 0.2876,
	attachments = {
		GripR = Vector3.new(0, 0, 0),
		TriggerFinger = Vector3.new(0.042, 0.122, -0.199),
		GripL = Vector3.new(0, 0.244, -0.74),
		Muzzle = Vector3.new(0, 0.363, -1.176),
		AmmoSocket = Vector3.new(0, 0.017, -0.461),
		Ejection = Vector3.new(0.07, 0.384, -0.321),
		AimSight = Vector3.new(0, 0.565, 0.098),
		AimSightFront = Vector3.new(0, 0.565, -0.879),
		SightMount = Vector3.new(0, 0.489, -0.147),
	},
	components = { "Body", "Bolt", "Mag", "Round" },
}

W.hk416 = {
	source = "HK416_sockets.json", lengthM = 0.9, heightM = 0.2957,
	attachments = {
		GripR = Vector3.new(0, 0, 0),
		TriggerFinger = Vector3.new(0.042, 0.157, -0.244),
		GripL = Vector3.new(0, 0.279, -1.047),
		Muzzle = Vector3.new(0, 0.419, -2.188),
		AmmoSocket = Vector3.new(0, 0.122, -0.506),
		Ejection = Vector3.new(0.087, 0.436, -0.454),
		AimSight = Vector3.new(0, 0.628, -0.174),
		AimSightFront = Vector3.new(0, 0.628, -1.605),
		SightMount = Vector3.new(0, 0.558, -0.419),
	},
	components = { "Body", "Bolt", "ChargingHandle", "Mag", "Rounds", "Stock" },
}

W.m249 = {
	source = "M249_sockets.json", lengthM = 1.04, heightM = 0.3045,
	attachments = {
		GripR = Vector3.new(0, 0, 0),
		TriggerFinger = Vector3.new(0.042, 0.105, -0.279),
		GripL = Vector3.new(0, 0.105, -1.186),
		Muzzle = Vector3.new(0, 0.373, -2.513),
		AmmoSocket = Vector3.new(0, 0.122, -0.558),
		Ejection = Vector3.new(0.052, 0.14, -0.698), -- EjectDir down
		AimSight = Vector3.new(0, 0.593, 0.14),
		AimSightFront = Vector3.new(0, 0.593, -1.745),
		SightMount = Vector3.new(0, 0.551, -0.314),
	},
	components = { "AmmoBox", "Belt", "Body", "Button", "TopCover" },
}

W.rpg7 = {
	source = "RPG_sockets.json", lengthM = 1.3346, heightM = 0.2689,
	attachments = {
		GripR = Vector3.new(0, 0, 0),
		TriggerFinger = Vector3.new(0.042, 0.22, 0.07),
		GripL = Vector3.new(0, 0.122, 0.523),
		Muzzle = Vector3.new(0, 0.433, -0.663),
		AmmoSocket = Vector3.new(0, 0.433, -0.663),
		AimSight = Vector3.new(0, 0.698, 0.482),
		AimSightFront = Vector3.new(0, 0.698, -0.558),
	},
	components = { "Body", "GripRear", "GripTrigger", "HeatGuard", "SightFront", "SightRear", "TriggerGroup", "Warhead" },
}

return W
