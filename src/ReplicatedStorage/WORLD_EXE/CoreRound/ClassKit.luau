--!nonstrict
-- ClassKit (Three-Class Combat Prototype v1, shared, 2026-12-02). ONE table set drives the server (ClassCombat,
-- CCWeapons, CCKit, CCDestruct), the client (CCWeaponClient, CCKitClient) and the balance document
-- (docs/prototypes/CLASS_COMBAT_V1.md). Every number is PROVISIONAL (owner + ChatGPT review decides).
-- Units: studs (1 m = 3.4896 studs), seconds, degrees. Reference numbers from THE FINALS are noted as references only.
--
-- Owner-selected base kits (directive 2026-12-02; names are the owner's):
--   LIGHT   SMG  | Grappling Hook | Stun Gun        | Remote Detonators
--   MEDIUM  AR   | Shockwave      | Jump Pad        | Tracking Grenade
--   HEAVY   LMG  | Rampage        | Explosive Mine  | RPG
local K = {}

K.Classes = { "Light", "Medium", "Heavy" }

-- class health. Reference (THE FINALS 12.0, 2026-10-20): Light 150 -> 175, Heavy 350 -> 325, Medium 250 (unchanged).
-- WORLD.EXE starts from the same 0.7 : 1 : 1.3 ratio. Regen: Light reference delay 7 -> 8 s; here one delay for all.
K.Health = { Light = 175, Medium = 250, Heavy = 325 }
K.Regen = { Delay = 7.0, PerSecond = 40 }

-- the kit of each class (one weapon, one specialization, two gadgets)
K.Kits = {
	Light = { weapon = "smg", spec = "grapple", gadgets = { "stun_gun", "remote_det" } },
	Medium = { weapon = "ar", spec = "shockwave", gadgets = { "jump_pad", "tracking_grenade" } },
	Heavy = { weapon = "lmg", spec = "rampage", gadgets = { "explosive_mine", "rpg" } },
}

K.Names = {
	smg = "SMG", ar = "AR", lmg = "LMG",
	grapple = "Grappling Hook", shockwave = "Shockwave", rampage = "Rampage",
	stun_gun = "Stun Gun", remote_det = "Remote Detonators", jump_pad = "Jump Pad", tracking_grenade = "Tracking Grenade",
	explosive_mine = "Explosive Mine", rpg = "RPG",
}

------------------------------------------------------------------------------------------------------------- weapons
-- The hit model is the Combat Lab one (vault L-0166; Combat Lab commit 42c8688 WeaponDefs.Hit), at standard scale 1:
--   head sphere around the drawn head (server Head part / Step 1E wall-run head, slide-aware), upper-body capsule,
--   leg capsule. The volumes are built from Core Round's RECORDED pose (CoreCombat.Sample) at the shooter's view time.
K.Hit = {
	HeadRadius = 0.6, BodyRadius = 1.0, LegRadius = 0.8, HeadDrop = -0.18,
	UpperBottom = 0.3, UpperTopBelowHead = 1.39, LegBottom = 2.61, LegTop = 0.83,
	SlideBodyTop = 0.0, SlideBodyBottom = -1.9, SlideHead = 0.5,
}

local function falloff(full, zero, minMult)
	return { full = full, zero = zero, min = minMult }
end

K.Weapons = {}

-- LIGHT SMG. Starts from the Combat Lab SMG (owner-play-tested slot, 2026-11-29/30): 18 / 24.3 dmg, 900 rpm, 32 rounds.
-- Reference XP-54 (12.0: ammo 36 -> 34, small damage cut, no number published). Falloff is the SMG's main limit:
-- full to 25 studs (~7 m), 50 % from 70 studs (~20 m).
K.Weapons.smg = {
	id = "smg", name = "SMG", role = "Close range on the move",
	damage = 18, headMult = 1.35, rpm = 900, mag = 32, reload = 1.35,
	range = 400, falloff = falloff(25, 70, 0.5),
	spread = { hip = 1.6, ads = 0.9, move = 0.25, air = 0.3, bloom = 0.06, bloomMax = 0.9, recover = 7 },
	adsSpread = 0.3, adsBloom = false,
	-- v1.1 (owner footage XP-54 + directive: "fast, controllable bursts", v1 zig-zag "too artificial"): the square
	-- +-0.07 zig-zag is replaced by a smooth deterministic wander (two slow sines, slight right bias) under a small
	-- steady climb; smaller first shot, tiny alternating kick, fast recovery. Visible per-shot jolt moves to the
	-- first-person weapon proxy (model) instead of the view. v1 values: kick 0.08, recoverRate 6, delay 0.15,
	-- climb 0.16 x6 then 0.12, zig-zag yaw.
	recoil = { kick = 0.07, yawKick = 0.03, firstShot = 0.6, max = 1.6, recover = 0.7, airScale = 1.0,
		recoverRate = 8, recoverDelay = 0.12, returnRate = 30, hipScale = 1.25, adsScale = 0.6, patternReset = 0.3,
		pattern = (function()
			local p = {}
			local function wander(i)
				return 0.45 * math.sin(i * 0.33) + 0.15 * math.sin(i * 0.81 + 1.1)
			end
			for i = 1, 34 do
				p[i] = { if i <= 5 then 0.13 else 0.1, (wander(i) - wander(i - 1)) + 0.012 }
			end
			return p
		end)(),
		model = { back = 0.045, up = 1.1, side = 0.01, roll = 0.9, rate = 26, adsScale = 0.6 } },
	ads = { fov = 62, seconds = 0.10 },
	equipSeconds = 0.28,
	fx = { tracer = Color3.fromRGB(255, 220, 120), flash = 0.5, sound = 3.9, volume = 0.18 },
}

-- MEDIUM AR = the existing Combat Lab CARBINE, copied UNCHANGED (Combat Lab WeaponDefs.carbine, branch alpha/combat-lab
-- 42c8688; recoil pattern measured from the owner's ADS wall spray in commit 6a1c014: ~6.9 deg up / ~2.9 deg right over
-- 20 rounds). 25 body / 37.5 head, 500 rpm, 20 rounds, 1.3 s reload (FCAR-inspired, footage-matched; NOT final).
K.Weapons.ar = {
	id = "ar", name = "AR", role = "Versatile medium range", source = "Combat Lab carbine (alpha/combat-lab 42c8688)",
	damage = 25, headMult = 1.5, rpm = 500, mag = 20, reload = 1.3,
	range = 600, falloff = falloff(70, 160, 0.70),
	spread = { hip = 1.2, ads = 0.12, move = 0.5, air = 0.7, bloom = 0.12, bloomMax = 1.2, recover = 14 },
	adsSpread = 0.02, adsBloom = false,
	-- v1.1: engine fields the v1 port dropped are restored to the Combat Lab values (firstShot 0.4, max 2.5, recover
	-- 0.75, yaw kick from Lab yaw 0.2 = 0.6 * 0.2 * kick / pitch = 0.024, airborne scale 1.0); pattern unchanged.
	recoil = { kick = 0.12, yawKick = 0.024, firstShot = 0.4, max = 2.5, recover = 0.75, airScale = 1.0,
		recoverRate = 7, recoverDelay = 0.2, returnRate = 22, hipScale = 1.25, adsScale = 0.5, patternReset = 0.35,
		model = { back = 0.07, up = 1.8, side = 0.008, roll = 1.1, rate = 20, adsScale = 0.7 },
		pattern = {
			{ 0.39, 0 }, { 0.39, 0 }, { 0.39, 0 },
			{ 0.64, 0 },
			{ 0.64, 0.6 }, { 0.64, 0.6 }, { 0.64, 0.6 }, { 0.64, 0.6 },
			{ 0.21, 0.04 }, { 0.21, 0.04 }, { 0.21, 0.04 }, { 0.21, 0.04 }, { 0.21, 0.04 }, { 0.21, 0.04 },
			{ 0.21, 0.04 }, { 0.21, 0.04 }, { 0.21, 0.04 }, { 0.21, 0.04 }, { 0.21, 0.04 }, { 0.21, 0.04 },
		} },
	ads = { fov = 54, seconds = 0.12 },
	equipSeconds = 0.35,
	fx = { tracer = Color3.fromRGB(120, 235, 255), flash = 0.7, sound = 3.2, volume = 0.22 },
}

-- HEAVY LMG (new). Reference M60 (12.0: 580 -> 600 rpm). Sustained fire: 70 rounds, slow 3.2 s reload, slow ADS and
-- equip, wide hip spread that tightens while the trigger is held (spin-in), recoil that climbs steadily with a slow
-- left-right sway. Lower burst DPS than the SMG up close (200 vs 270 /s) and less precise than the AR at range.
K.Weapons.lmg = {
	id = "lmg", name = "LMG", role = "Sustained suppressive fire",
	damage = 20, headMult = 1.4, rpm = 600, mag = 70, reload = 3.2,
	range = 550, falloff = falloff(50, 140, 0.65),
	spread = { hip = 2.4, ads = 0.5, move = 0.6, air = 1.4, bloom = -0.05, bloomMax = 0, bloomMin = -1.2, recover = 4 },
	adsSpread = 0.25, adsBloom = true,
	-- v1.1 (owner footage M60 + directive: heavier initial response, controllable sustained fire, weight and
	-- recovery): big first kick (firstShot 2.4), a fast early climb over the first ~12 rounds that settles into a small
	-- steady climb, and only a small steady sideways drift (the footage shows the aim drifting < 1/8 of the climb; the
	-- visible slow side-to-side sway is the WEAPON, so it lives on the FP proxy, not the view). Replaces v1's linear
	-- 1 deg/s climb for the whole belt and its synthetic sine yaw. Recovery is slower but the owed cap is raised so
	-- long sprays no longer leave several degrees behind. Spin-in (spread) and mag / damage / rpm unchanged.
	-- v1 values: kick 0.18, firstShot none, climb 0.22 x10 then 0.10, yaw sin(i/6)*0.12, recoverRate 5, delay 0.25,
	-- owed cap 6.
	recoil = { kick = 0.11, yawKick = 0.04, firstShot = 2.4, max = 2.2, recover = 0.65, airScale = 1.0, owedCap = 8,
		recoverRate = 3.5, recoverDelay = 0.35, returnRate = 12, hipScale = 1.4, adsScale = 0.7, patternReset = 0.45,
		pattern = (function()
			local p = {}
			for i = 1, 70 do
				p[i] = { if i <= 4 then 0.3 elseif i <= 12 then 0.15 else 0.055, if i <= 12 then 0.03 else 0.008 }
			end
			return p
		end)(),
		model = { back = 0.1, up = 1.4, side = 0.015, roll = 0.6, rate = 12, adsScale = 0.85, swayAmp = 0.025, swayHz = 0.4 } },
	ads = { fov = 58, seconds = 0.22 },
	equipSeconds = 0.6,
	fx = { tracer = Color3.fromRGB(255, 150, 90), flash = 0.9, sound = 2.4, volume = 0.26 },
}

K.Weapon = {
	StampTolerance = 0.1, -- s: a client fire stamp may move the server fire time this much
	ViewDelay = 0.05, -- s: clients draw others this much behind (Core Round InterpPlayerSeconds)
	OriginTolerance = 6, -- studs: camera-line start must be this close to the chest (+ speed * latency)
	CadenceSlack = 0.8, -- a shot sooner than this x the interval is refused
	MaxShotsPerSecond = 20, -- hard request cap (any weapon)
	StructureBulletScale = 1.0, -- bullet damage to breakables (x the per-kind resistance)
}

function K.Interval(def)
	return 60 / def.rpm
end
-- v1.3 gunplay lab: ADS transition time, with a Studio A/B override (Workspace attribute CC_TuneAds_<id>, set only by the
-- Studio test host through cc_dev "tune_ads"). Server (ADS accuracy timing) and client (zoom / proxy) both read it here,
-- so the two never disagree. No attribute = the table value.
function K.AdsSeconds(def)
	local v = workspace:GetAttribute("CC_TuneAds_" .. def.id)
	if typeof(v) == "number" and v >= 0.05 and v <= 0.5 then
		return v
	end
	return def.ads.seconds
end
function K.Falloff(def, dist)
	local f = def.falloff
	if dist <= f.full then
		return 1
	end
	if dist >= f.zero then
		return f.min
	end
	return 1 + (f.min - 1) * (dist - f.full) / (f.zero - f.full)
end
-- spread cone (degrees) for a weapon in a state; bloom = the actor's accumulated bloom (negative = LMG spin-in)
function K.Spread(def, ads, speed, airborne, bloom)
	local s = def.spread
	local base = if ads then (def.adsSpread or s.ads) else s.hip
	if ads and def.adsBloom == false then
		bloom = 0
	end
	local moveK = math.clamp((speed - 6) / 30, 0, 1.4)
	local v = base + s.move * moveK * (if ads then 0.4 else 1) + (if airborne then s.air * (if ads then 0.35 else 1) else 0) + (bloom or 0)
	return math.max(if ads then 0 else 0.15, v)
end
function K.Scatter(unit, coneDeg, rng)
	if coneDeg <= 1e-4 then
		return unit
	end
	local cf = CFrame.lookAt(Vector3.zero, unit)
	local r = math.rad(coneDeg) * math.sqrt(rng:NextNumber())
	local a = rng:NextNumber() * math.pi * 2
	return (cf * CFrame.Angles(0, 0, a) * CFrame.Angles(r, 0, 0)).LookVector
end

-------------------------------------------------------------------------------------------------------- specializations
-- Grappling Hook: Grapple v2.4 variant B, UNCHANGED (CoreConfig.Grapple; MoveFoundation + Grapple.luau).

-- Shockwave (Medium): a projected, telegraphed kinetic wave. 0.25 s wind-up (visible ring), then a cone that travels
-- forward. Displacement is the primary effect; damage is small; Glitch (ability / gadget lockout) is OFF by default.
-- Reference 12.3 (2026-11-11/12): cooldown 12 -> 15 s, Glitch 2 -> 1 s, building damage 3000 -> 1000, "can feel very
-- spammy for the players it hits".
K.Shockwave = {
	Cooldown = 15,
	Windup = 0.25,
	Range = 26, -- studs the wave travels forward
	HalfAngle = 50, -- degrees either side of the aim direction
	SelfRadius = 7, -- also hits anything this close (point-blank)
	TravelSeconds = 0.22,
	PushOut = 62, -- studs/s horizontal away from the wave origin (full at the origin, 60 % at Range)
	PushUp = 34, -- studs/s up
	Damage = 10,
	GlitchSeconds = 0, -- 0 = off (default). Comparison value 1 (12.3 reference). Blocks specs + gadgets only.
	KnockImmune = 0.8, -- s: a target cannot be knocked again (by Shockwave or Rampage) this soon
	PropImpulse = 60, -- studs/s velocity change for unanchored props (v1 test: 140 threw 3-stud crates ~100 studs)
	SelfPush = 0, -- no self-launch (prevents Shockwave-jumping acceleration stacking)

	-- v2 (owner 2026-12-12: "2 charges, a projectile like in THE FINALS, apply the FINALS hit effects + balance").
	-- Reference (THE FINALS patch notes 10.0 / 10.3 / 11.7 / 12.3 / 12.7 + community wiki): Medium specialization, 2
	-- charges, 15 s each; an orb thrown straight at the crosshair, no gravity, detonates on the first surface or enemy it
	-- touches; NO damage, knockback only, away from the blast point; also launches the user (rocket-jump); teammates
	-- ignored; tap = knockback only, hold >= 0.5 s = empowered orb that also Glitches (2 s: no specialization / gadgets);
	-- minor structure damage. Speed, blast radius and push strength are NOT published: first-pass values, tune in the
	-- Tuning Lab. Projectile = 0 returns the v1 cone wave above (one 15 s cooldown, no charges).
	Projectile = 1,
	Charges = 2, -- each recharges over Cooldown (15 s), one after the other
	MinGap = 0.4, -- s between two throws
	Speed = 140, -- studs/s (~40 m/s), straight line, no gravity
	MaxRange = 420, -- studs: safety end of flight (reference: unlimited until it hits something)
	OrbRadius = 1.0, -- studs: collision radius of the orb
	BlastRadius = 14, -- studs (~4 m)
	BlastPushOut = 60, -- studs/s away from the blast at the centre ...
	BlastPushUp = 30, -- ... plus this much up ...
	BlastEdgeFrac = 0.55, -- ... scaled down to this fraction at the edge
	BlastDamage = 0, -- reference: no damage
	SelfScale = 0.6, -- the user is launched by their own blast this much (0 = no rocket-jump; 1.0 measured ~39 studs up from a blast at the feet, 0.6 ~15)
	EmpowerSeconds = 0.5, -- hold Q at least this long = empowered orb
	EmpowerGlitch = 2.0, -- s of Glitch from an empowered orb (reference 12.7: 2 s); a tap applies none
}

-- Rampage (Heavy): ground = steerable charge that breaks designated structures and staggers enemies; air = slam.
-- Inspired by Charge 'N' Slam (12.0: slam damage only to targets close to the ground; airborne targets get knockback).
K.Rampage = {
	Cooldown = 16, -- from the end of the charge / slam
	ChargeSpeed = 44, -- studs/s (Heavy sprint 20.9; below the run speed cap 52)
	ChargeSeconds = 1.6,
	TurnRate = 1.4, -- rad/s steering
	HitRadius = 4.5, -- enemies this close in front of the root are hit (once per activation)
	HitDamage = 35,
	HitPushOut = 50, HitPushUp = 28,
	SlamHop = 34, -- studs/s up when a slam is started from the ground (press Q again during the charge)
	SlamDownSpeed = 120, -- studs/s downward drive in the air
	SlamMinHeight = 4, -- must be at least this high above the ground to slam from the air
	SlamTimeout = 2.5, -- no landing within this -> the slam is cancelled (no damage)
	SlamRadius = 13,
	SlamDamage = 60, SlamMinDamage = 20,
	SlamGroundBand = 4.5, -- only targets within this height of the landing point take slam damage (reference 12.0)
	SlamPushOut = 46, SlamPushUp = 40,
	StructureReach = 5.5, -- breakables within this in front of / below the Heavy are hit
	ServerSlack = 0.35, -- s of server window beyond the client's charge time
}

------------------------------------------------------------------------------------------------------------- gadgets
-- Stun Gun (Light): Nullifier-inspired targeted disruption. The target keeps moving; it cannot fire, use its spec or
-- gadgets for DisruptSeconds. DamageImmuneSeconds (separately switchable) is the reference trade-off: a disrupted
-- target cannot be damaged either, so the gun is a disarm / escape tool, not a free kill. After any disruption (Stun
-- Gun or Shockwave Glitch) the target is immune to further disruption for ReDisruptImmune.
K.StunGun = {
	Cooldown = 18, Range = 55, Windup = 0.0,
	DisruptSeconds = 2.0,
	DamageImmuneSeconds = 2.0, -- comparison: 0 (no immunity)
	ReDisruptImmune = 5.0,
	-- owner 2026-12-12 (THE FINALS Nullifier clip, private intake 92a957d6...): a hit glitches the target ~4 s (red glow,
	-- seen through walls by the shooter, red-particle break-up at the end) and - the owner's change - HOLDS them in place
	-- for that time. Two darts on wires fly to the target (visual; the hit is still the instant server ray).
	-- Nullifier = 0 restores the old 2 s disrupt with no hold and the purple beam.
	Nullifier = 1,
	NullifySeconds = 4.0, -- glitch length (measured in the clip: about 4 s)
	HoldSeconds = 4.0, -- held in place (horizontal movement, jump, vault, grapple / dash); 0 = no hold
	DartSpeed = 260, DartScale = 2.5, -- visual dart flight (studs/s)
	DartSpread = 0.14, -- lower dart drop per stud of distance (a real cartridge's second probe flies about 8 deg low)
	WireBreak = 80, -- the wires snap if shooter and target end up further apart than this (visual)
}

-- Remote Detonators (Light): up to 3 charges (owner 2026-12-11: was 2), THROWN while equipped (left click), stick
-- where they land, arm, detonate together on right click. Throw numbers are first-pass (owner play-test).
K.RemoteDet = {
	Stock = 3, Regen = 22, MaxPlaced = 3, PlaceRange = 12, ArmSeconds = 0.6,
	ThrowSpeed = 65, ThrowUp = 8, Gravity = 100, MaxFlight = 3,
	Radius = 13, Damage = 115, MinDamageFrac = 0.15, SelfScale = 0.5, Hp = 30, Lifetime = 90,
	HoldToDetonate = 0.35,
	DetonateAll = 1, -- owner 2026-12-12: detonate sets off every charge at once, arming / in flight included (0 = armed only)
}

-- Jump Pad (Medium): one pad, anyone may use it (teammates and enemies, as in the reference); up launch + part of the
-- user's horizontal momentum (capped). Per-character reuse delay prevents bouncing chains.
-- owner 2026-12-12 (THE FINALS clip, private intake 28bd6e47...): 2 charges that recharge one after the other until
-- both are back; the pad is tossed ahead while running, and the bounce carries the runner's movement on (full
-- horizontal speed kept, was 0.6 / cap 40). Old behaviour: Stock 1, MaxPlaced 1, KeepHorizontal 0.6, MaxHorizontal 40,
-- ArmSeconds 0.4, DropAhead 0.
K.JumpPad = {
	Stock = 1, Regen = 18, MaxPlaced = 2, UseDelay = 0.5,
	Cooldown = 18, PlaceRange = 12, ArmSeconds = 0.25, Lifetime = 30, Hp = 150, -- ArmSeconds 0.1: launches as it lands (clip)
	DropAhead = 1, -- aimed at nothing in range (running, looking ahead): the pad lands on the ground PlaceRange ahead (0 = at the feet)
	-- LaunchUp 39 (owner 2026-12-12: "should feel the same" as the clip). Measured in the clip (two bounces, 0.1 s frame
	-- steps): the pad is dropped at the feet and launches about 0.1 s later, 1.25 s in the air, apex about 4.5-5 m (over a
	-- small tree, below the two-storey roof line). 39 gives about 16.8 studs = 4.8 m under the base jump gravity (owner rule
	-- 2026-12-11: base gravity always), which makes the airtime about 1.7 s; matching 1.25 s too would need about 1.9x
	-- gravity during the pad flight (not done: owner call). Was 92 (94 studs).
	-- owner 2026-12-12 "Yes, match airtime": the pad flight has its own gravity, FlightGravity 86 studs/s^2 (about 1.9x the
	-- Medium jump gravity), until the landing; with LaunchUp 54 that is the bounce in the clip: about 17 studs (4.8 m) up
	-- and about 1.25 s in the air. Base-gravity version (same height, 1.68 s): FlightGravity 0, LaunchUp 39.
	FlightGravity = 86,
	-- CORRECTION (owner 2026-12-12 "not accurate to THE FINALS", "only one charge"): the bounce measured before was not
	-- the pad. The real pad bounce in the clip (36.0-37.5 s): placed, launch about 0.3 s later, about 0.9 s of rise to
	-- roughly 10 m (lands on the high platform). FlightGravity 86 + LaunchUp 80 = about 37 studs (10.7 m), 0.93 s rise.
	-- HUD in the clip shows 1 charge. Previous value: LaunchUp 54 (4.9 m).
	LaunchUp = 80, KeepHorizontal = 1.0, MaxHorizontal = 60, Radius = 3.4, ReuseDelay = 0.9,
	LaunchWindow = 2.5, -- s: the server speed monitor accepts the launch speeds this long
	Equip = 1, -- owner 2026-12-12: E / F takes it out, left click throws it (0 = old instant use on the key)
}

-- Tracking Grenade (Medium): thrown, sticks, pulses; enemies in range are revealed ONLY to the thrower's team.
-- owner 2026-12-12 (sonar grenade in the same clip): 2 charges, thrown one after the other, recharging until both are
-- back. Old behaviour: Stock 1.
K.Tracking = {
	Stock = 2, Regen = 22, UseDelay = 0.5,
	Cooldown = 22, ThrowSpeed = 75, Gravity = 120, MaxFlight = 3, Radius = 24,
	Pulses = 4, PulseEvery = 1.6, FirstPulse = 0.5, RevealSeconds = 2.0, Hp = 20,
	Equip = 1, -- owner 2026-12-12: E / F takes it out, left click throws it (0 = old instant use on the key)
}

-- Explosive Mine (Heavy): placed, visible arming, proximity trigger with a short audible delay (counterplay), no
-- chain explosions, no stacking. Reference 12.0 damage 120 -> 145; here 125 so a Light survives one at full health.
K.Mine = {
	Stock = 2, Regen = 20, MaxPlaced = 2, PlaceRange = 10, ArmSeconds = 1.5, TriggerRadius = 5, TriggerDelay = 0.4,
	Radius = 10, Damage = 125, MinDamageFrac = 0.2, Hp = 40, Lifetime = 120, MinSpacing = 7,
}

-- RPG (Heavy): one rocket per load; long reload stops spam.
K.Rpg = {
	Cooldown = 12, Speed = 150, Gravity = 6, MaxRange = 450, Radius = 12, Damage = 110, DirectBonus = 25,
	MinDamageFrac = 0.2, SelfScale = 0.5, ArmDistance = 6,
}

-- explosions (shared): line of sight from the blast centre (no damage through solid walls); per-target explosive
-- damage within ChainWindow is capped (stops mine + RPG + detonator stacks from deleting a full-health target).
K.Explosion = {
	ChainWindow = 0.6, ChainCap = 160, KnockPerDamage = 0.35, KnockUp = 22, MaxKnock = 55,
}

---------------------------------------------------------------------------------------------------------- destruction
-- Authored breakables only (CollectionService tag "CC_Breakable"; attribute CC_Kind). Damage = amount x Resist[kind][cat].
-- Deterministic: state "intact" -> "damaged" (<= 50 %) -> "broken" (collision + queries off, hidden). Debris is
-- client-only cosmetic (no server physics), capped per client.
K.Breakable = {
	Hp = { weak_wall = 300, door = 160, barricade = 120, floor = 260, cover = 220 },
	Resist = {
		-- category:   bullet  explosive  rpg   rampage  slam  shockwave
		weak_wall = { bullet = 0, explosive = 1, rpg = 1.2, rampage = 10, slam = 1, shockwave = 0 },
		door = { bullet = 0.25, explosive = 1.5, rpg = 2, rampage = 10, slam = 1, shockwave = 1.2 },
		barricade = { bullet = 0.4, explosive = 1.5, rpg = 2, rampage = 10, slam = 1.5, shockwave = 1.5 },
		floor = { bullet = 0, explosive = 1, rpg = 1, rampage = 0, slam = 2.5, shockwave = 0 },
		cover = { bullet = 0.2, explosive = 1, rpg = 1.5, rampage = 10, slam = 1, shockwave = 0.5 },
	},
	ShockwaveDamage = 120, RampageDamage = 400, SlamDamage = 160,
	DebrisPerBreak = 8, DebrisBudget = 60, DebrisSeconds = 3.5,
}

---------------------------------------------------------------------------------------------------------- Overclock
-- KILLSTREAK & OVERCLOCK v1 (owner directive 2026-12-16). Every value here is provisional and live-tunable (Tuning Lab,
-- tab "Overclock"). Server: CCOverclock. Client: OCClient + OverclockHud.
K.Overclock = {
	Kills = 6, -- consecutive credited enemy-player eliminations without dying
	SpeedMult = 1.10, -- ground movement speed (walk / sprint target only; slides, carries and impulses are not scaled)
	JumpApexMult = 1.15, -- ordinary jump apex (launch speed rises by sqrt; the jump gravity is unchanged)
	DamageResist = 0.05, -- fraction of incoming damage removed
}
-- Light: Dual Grapple. Slot 1 = the standard grapple (Q, unchanged). Slot 2 = the Overclock tether (second key).
-- Either slot can latch an enemy: the enemy is pulled along the cable toward the Light, and the Light's speed AWAY from
-- the enemy along the cable is added (momentum transfer).
K.OcGrapple = {
	Cooldown2 = 6, MissCooldown2 = 0.6, MaxSeconds2 = 4,
	PullAccel2 = 150, PullSpeed2 = 62, ArriveDistance2 = 6, -- slot 2 on a surface, on its own
	AssistAccel2 = 90, -- slot 2 on a surface while slot 1 is also attached: extra pull toward the second anchor
	EnemySeconds = 1.6, -- longest an enemy stays on the cable
	EnemyReel = 34, -- base speed the enemy is reeled toward the Light (studs/s) with the Light standing still
	EnemyTransfer = 0.9, -- fraction of the Light's speed along the cable that is added to the enemy
	EnemyMaxSpeed = 90, -- bound on the enemy's speed along the cable
	EnemyLift = 9, -- small upward part so a grounded enemy leaves the floor
	EnemyNear = 7, -- the cable lets go when the enemy is this close
	EnemyBreak = 115, -- ... or this far
	EnemyImmune = 2.5, -- after a release the enemy cannot be latched again for this long
	EnemyLosGrace = 0.3, -- cable blocked by geometry this long = release
	EnemyCooldown = 6, -- cooldown of the slot that latched an enemy, from release
	HitRadius = 2.2, -- hook-to-enemy hit distance (client probe; the server checks range and line of sight)
}
-- Medium: Gravity Lock (Overclocked Shockwave).
K.GravityLock = {
	Suspend = 1.5, -- seconds every enemy caught by the blast hangs in place
	HoldMax = 1.5, -- extra seconds the ONE selected enemy can be held
	HoldDistance = 15, -- held position: this far along the Medium's aim
	HoldSpeed = 34, -- bound on how fast the held enemy follows the aim
	ThrowSpeed = 64, ThrowUp = 8, -- first test 78 / 10: an upward throw carried a dummy ~130 studs
	Stun = 0.5, -- after a thrown enemy hits something
	Immune = 4, -- after any gravity lock ends, no new one on that enemy for this long
	SelectAngle = 18, -- degrees from the crosshair to pick a suspended enemy
	SelectRange = 90,
}
-- Heavy: Seismic Leap (hold Q to charge, release to leap, Q again in the air = crash). Rampage stays on a Q tap.
-- Overclock look: the original Super Dash afterimages (OCAfterimage, client). Pool / Life / MinInterval are the
-- original's values; Spacing (studs travelled per copy) makes the rate follow the speed; MinSpeed = standing still.
K.OcAfterimage = { Pool = 16, Life = 0.65, MinInterval = 0.042, Spacing = 2.5, MinSpeed = 3, MaxActive = 24 }

K.SeismicLeap = {
	HoldToCharge = 0.22, -- Q held longer than this starts the leap charge (shorter = Rampage)
	ChargeSeconds = 1.0, -- hold time from minimum to full charge
	MinApex = 9, MaxApex = 30, -- studs above the launch height
	MinDistance = 18, MaxDistance = 62, -- horizontal travel on level ground
	Cooldown = 14,
	AirControl = 14, -- studs/s^2 of steering in the air (never faster than the launch speed)
	CrashMinHeight = 5, CrashSpeed = 120, CrashKeep = 0.3,
	Radius = 14, Damage = 110, MinDamage = 30, -- centre / edge
	PushOut = 62, PushUp = 26, EdgeFrac = 0.35, -- knockback at the centre; EdgeFrac of it at the edge
	StructRadius = 9, StructDamage = 200, -- designated breakables only (CCDestruct)
	Timeout = 6,
}

---------------------------------------------------------------------------------------------------------- helpers
function K.KitOf(class)
	return K.Kits[class]
end
function K.HasGadget(class, id)
	local k = K.Kits[class]
	return k ~= nil and table.find(k.gadgets, id) ~= nil
end
function K.GadgetSlot(class, slot)
	local k = K.Kits[class]
	return k and k.gadgets[slot]
end
function K.IsClass(c)
	return typeof(c) == "string" and K.Kits[c] ~= nil
end


------------------------------------------------------------------------------------------------- combat tuning lab
-- Combat Tuning Lab (2026-12-12, TuneLab.luau): ONLY when Workspace.WORLD_EXE_TuningLab = true (the isolated tuning
-- place), a Workspace number attribute "CKTune__<path>" (e.g. CKTune__Shockwave__Cooldown, CKTune__Weapons__smg__damage)
-- overrides that numeric leaf of these tables in place, on the server and every client (the attributes replicate).
-- Clearing the attribute restores the shipped value (TuneDefaults). Recoil / ADS / fx are not covered (Gunplay Lab, G).
K.TuneDefaults = {}
do
	local SKIP = { recoil = true, fx = true, ads = true, pattern = true }
	local leaves = {}
	local function walk(t, path)
		for k, v in t do
			if type(k) == "string" then
				local name = path .. "__" .. k
				if type(v) == "number" then
					leaves[name] = { t = t, k = k }
					K.TuneDefaults[name] = v
				elseif type(v) == "table" and not SKIP[k] then
					walk(v, name)
				end
			end
		end
	end
	for _, root in { "Health", "Regen", "Weapons", "StunGun", "RemoteDet", "Shockwave", "Rampage", "JumpPad", "Tracking", "Mine", "Rpg", "Explosion", "Breakable", "Overclock", "OcGrapple", "GravityLock", "SeismicLeap", "OcAfterimage" } do
		walk(K[root], "CKTune__" .. root)
	end
	local function apply(attr)
		local l = leaves[attr]
		if not l then
			return
		end
		local v = workspace:GetAttribute(attr)
		if typeof(v) == "number" and v == v then
			l.t[l.k] = v
		else
			l.t[l.k] = K.TuneDefaults[attr]
		end
	end
	if workspace:GetAttribute("WORLD_EXE_TuningLab") == true then
		for attr in leaves do
			apply(attr)
		end
		workspace.AttributeChanged:Connect(function(attr)
			if leaves[attr] then
				apply(attr)
			end
		end)
	end
end

return K
