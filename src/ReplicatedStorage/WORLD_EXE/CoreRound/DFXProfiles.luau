--!strict
-- DFXProfiles (shared, Session 4 Destruction FX v1): material presentation profiles + effects quality levels.
-- Presentation data only: nothing here changes gameplay (HP, resistances and collision live in ClassKit / CCDestruct).
local P = {}

-- Roblox material -> destruction material class
local FROM: { [Enum.Material]: string } = {
	[Enum.Material.Brick] = "stone", [Enum.Material.Cobblestone] = "stone", [Enum.Material.Slate] = "stone",
	[Enum.Material.Granite] = "stone", [Enum.Material.Marble] = "stone", [Enum.Material.Rock] = "stone",
	[Enum.Material.Sandstone] = "stone", [Enum.Material.Limestone] = "stone", [Enum.Material.Basalt] = "stone",
	[Enum.Material.Concrete] = "concrete", [Enum.Material.Pavement] = "concrete", [Enum.Material.Asphalt] = "concrete",
	[Enum.Material.Plaster] = "concrete",
	[Enum.Material.Wood] = "wood", [Enum.Material.WoodPlanks] = "wood",
	[Enum.Material.Glass] = "glass", [Enum.Material.Ice] = "glass",
	[Enum.Material.Metal] = "metal", [Enum.Material.DiamondPlate] = "metal", [Enum.Material.CorrodedMetal] = "metal",
	[Enum.Material.Foil] = "metal",
}
function P.FromEnum(m: Enum.Material): string
	return FROM[m] or "stone"
end

-- chunk = main debris pieces; fine = small fast bits; dust/sparks = particle bursts (counts at High quality)
-- remnant = what stays around the opening while broken (cosmetic, no collision)
P.Materials = {
	stone = {
		chunk = { n = 9, min = 0.55, max = 1.5, flat = 0.75, mat = Enum.Material.Slate, speed = 22, up = 10, spin = 6, bounce = 0.25, life = 4.0 },
		fine = { n = 10, min = 0.15, max = 0.35, speed = 30 },
		dust = { n = 14, color = Color3.fromRGB(205, 196, 180), size = 2.6, life = 1.4, alpha = 0.55, drift = 4 },
		sparks = nil,
		remnant = "jagged",
		crack = { color = Color3.fromRGB(45, 40, 36), lines = 5, pits = 4, darken = 0.12 },
		snd = { hit = "dfx_stone_hit", damaged = "dfx_stone_crack", broken = "dfx_stone_break", land = "dfx_rubble" },
	},
	concrete = {
		chunk = { n = 8, min = 0.45, max = 1.3, flat = 0.9, mat = Enum.Material.Concrete, speed = 20, up = 9, spin = 5, bounce = 0.2, life = 4.0 },
		fine = { n = 16, min = 0.12, max = 0.3, speed = 26 },
		dust = { n = 18, color = Color3.fromRGB(190, 190, 186), size = 3.0, life = 1.7, alpha = 0.5, drift = 5 },
		sparks = nil,
		remnant = "rebar",
		crack = { color = Color3.fromRGB(60, 60, 58), lines = 6, pits = 5, darken = 0.10 },
		snd = { hit = "dfx_concrete_hit", damaged = "dfx_concrete_crack", broken = "dfx_concrete_break", land = "dfx_rubble" },
	},
	wood = {
		chunk = { n = 7, min = 0.2, max = 0.45, long = 3.2, mat = Enum.Material.WoodPlanks, speed = 26, up = 12, spin = 9, bounce = 0.35, life = 4.5 },
		fine = { n = 12, min = 0.08, max = 0.2, speed = 34, splinter = true },
		dust = { n = 8, color = Color3.fromRGB(160, 125, 90), size = 1.8, life = 1.0, alpha = 0.45, drift = 3 },
		sparks = nil,
		remnant = "splinter",
		crack = { color = Color3.fromRGB(222, 178, 124), lines = 5, pits = 2, darken = 0.1, grain = true, w = 0.13 }, -- fresh split wood
		snd = { hit = "dfx_wood_hit", damaged = "dfx_wood_crack", broken = "dfx_wood_break", land = "dfx_wood_land" },
	},
	glass = {
		chunk = { n = 16, min = 0.25, max = 0.9, thin = 0.06, mat = Enum.Material.Glass, speed = 18, up = 6, spin = 10, bounce = 0.15, life = 2.6, transp = 0.35 },
		fine = { n = 18, min = 0.06, max = 0.16, speed = 24, glint = true },
		dust = nil,
		sparks = { n = 10, color = Color3.fromRGB(220, 240, 255), life = 0.5, speed = 18 }, -- glints
		remnant = "shards",
		crack = { color = Color3.fromRGB(235, 245, 255), lines = 8, pits = 0, darken = 0, star = true },
		snd = { hit = "dfx_glass_hit", damaged = "dfx_glass_crack", broken = "dfx_glass_break", land = "dfx_glass_land" },
	},
	metal = {
		chunk = { n = 3, min = 0.08, max = 0.12, panel = true, mat = Enum.Material.DiamondPlate, speed = 16, up = 8, spin = 4, bounce = 0.45, life = 4.5 },
		fine = { n = 6, min = 0.1, max = 0.22, speed = 30 },
		dust = { n = 4, color = Color3.fromRGB(90, 88, 86), size = 1.6, life = 0.8, alpha = 0.4, drift = 2 },
		sparks = { n = 26, color = Color3.fromRGB(255, 190, 90), life = 0.6, speed = 36 },
		remnant = "bent",
		crack = { color = Color3.fromRGB(205, 208, 212), lines = 3, pits = 6, darken = 0.08, dents = true, w = 0.05 }, -- bright scratches + dents
		snd = { hit = "dfx_metal_hit", damaged = "dfx_metal_crack", broken = "dfx_metal_break", land = "dfx_metal_land" },
	},
}

-- reality corruption / simulation collapse palettes (original WORLD.EXE look: cyan + magenta data glitch)
P.Corrupt = {
	a = Color3.fromRGB(70, 240, 255), b = Color3.fromRGB(255, 60, 200), white = Color3.fromRGB(235, 255, 255),
	voxel = 0.9, -- studs per voxel edge (capped by quality)
	life = 0.9, repair = 0.55,
	snd = { broken = "dfx_corrupt_break", repair = "dfx_corrupt_repair" },
}
P.Collapse = {
	grid = Color3.fromRGB(80, 230, 255), warn = Color3.fromRGB(255, 70, 70),
	snd = { warn = "dfx_collapse_warn", rumble = "dfx_collapse_rumble", physwarn = "dfx_creak" },
}

-- Effects quality. Budgets are per client. "debris" scales piece counts; "maxLive" caps simultaneous cosmetic pieces;
-- "near"/"far" are distance LOD bands (studs): full detail inside near, x0.5 to far, x0.2 beyond (min 1 piece).
P.Quality = {
	High = { overlayMax = 1200, remnantMax = 500, frameBudgetMs = 4.0, debris = 1.0, fine = 1.0, particles = 1.0, maxLive = 220, remnants = true, cracks = true, shake = 1.0, lights = true, landSounds = true, near = 70, far = 180, voxelMax = 64 },
	Medium = { overlayMax = 700, remnantMax = 300, frameBudgetMs = 3.0, debris = 0.7, fine = 0.6, particles = 0.7, maxLive = 140, remnants = true, cracks = true, shake = 0.8, lights = true, landSounds = true, near = 55, far = 140, voxelMax = 36 },
	Low = { overlayMax = 300, remnantMax = 0, frameBudgetMs = 2.0, debris = 0.4, fine = 0.25, particles = 0.4, maxLive = 70, remnants = false, cracks = true, shake = 0.5, lights = false, landSounds = false, near = 40, far = 100, voxelMax = 16 },
	Minimal = { overlayMax = 0, remnantMax = 0, frameBudgetMs = 1.2, debris = 0.15, fine = 0, particles = 0.2, maxLive = 25, remnants = false, cracks = false, shake = 0, lights = false, landSounds = false, near = 30, far = 70, voxelMax = 6 },
}
P.QualityOrder = { "High", "Medium", "Low", "Minimal" }

-- camera shake: hard cap (studs of offset at shake 1) so explosions never blur aim
P.ShakeCap = 0.35

return P
