--!nonstrict
-- CombatFx (Combat Polish v1, client, 2026-12-07). The ONE interface between combat code (Session 1: weapons,
-- abilities, gadgets, hit feedback, HUD) and presentation (Session 4: VFX, SFX, destruction presentation).
--
-- Combat code never calls Fx.* directly any more. It calls CombatFx.Emit(name, params). Every hook has a DEFAULT
-- handler (CombatFxDefault: the existing placeholder parts and pitched built-in sounds). Presentation code replaces or
-- adds to a hook without touching combat modules:
--
--   local restore = CombatFx.Override("weapon_fire", function(p, default) ... default(p) ... end)
--   local off     = CombatFx.Listen("explosion", function(p) ... end)       -- additive (e.g. a sound layer)
--
-- Rules:
--   * Hooks are PRESENTATION ONLY. The server has already decided every outcome; a handler must not change gameplay
--     state, velocity, camera FOV or collisions. (Camera shake is requested through p.shake, see "explosion".)
--   * Handlers run in pcall: a presentation error is logged once per hook and never stops combat.
--   * params tables are read-only and are reused by nobody else; do not keep Instances from them past the call.
--   * CombatFx.Quality() is "high" or "low" (the existing Reduced Effects switch); handlers must honour it.
--
-- Hook list (name -> params). `own` = caused by the local player. Positions are world space, studs.
local CombatFx = {}

CombatFx.Hooks = {
	-- weapons
	weapon_fire = "{ weapon: 'smg'|'ar'|'lmg', own, fp: boolean (first-person view model drawn), muzzle: Vector3, to: Vector3, ads: boolean, shot: number (index in the burst, 1 = first), model: Model? }",
	weapon_impact = "{ weapon, own, pos: Vector3, normal: Vector3?, material: Enum.Material?, instance: Instance?, kind: 'world'|'muzzle_blocked'|'body'|'head' }",
	weapon_dry = "{ weapon }   -- trigger pulled on an empty magazine (own only)",
	weapon_reload_start = "{ weapon, seconds: number }   -- own only; the server times the reload",
	weapon_reload_end = "{ weapon }",
	weapon_equip = "{ weapon }   -- own only: class or weapon change, respawn",
	weapon_ads = "{ weapon, on: boolean }   -- own only",
	-- hit feedback (own shots / own damage)
	hit_confirm = "{ dmg: number, head: boolean, kill: boolean, target: Model?, cause: string }",
	hit_blocked = "{ why: 'immune'|'resisted' }",
	hit_stun = "{ target: Model? }   -- own Stun Gun connected",
	hurt = "{ dmg: number, from: Vector3?, cause: string }   -- the local player took damage",
	kill = "{ victim: Model?, by: Model?, cause: string, own: boolean, ownDeath: boolean }",
	-- specializations
	ability_deny = "{ id: string, why: string }",
	ability_ready = "{ slot: 'spec'|'g1'|'g2', id: string }   -- own cooldown finished / stock returned",
	shockwave_windup = "{ model: Model?, pos: Vector3, windup: number, own }",
	shockwave = "{ model: Model?, origin: Vector3, dir: Vector3, range: number, half: number (degrees), travel: number (s), own }",
	shockwave_hold = "{ own } (v2: Q held, orb charging)",
	shockwave_orb = "{ id: number, model: Model?, origin: Vector3, dir: Vector3, speed: number, range: number, empowered: boolean, own }",
	shockwave_blast = "{ id: number, model: Model?, pos: Vector3, radius: number, empowered: boolean, own, near: boolean }",
	rampage_start = "{ model: Model?, dir: Vector3?, own }",
	slam_start = "{ model: Model?, own }",
	slam = "{ model: Model?, pos: Vector3, radius: number, own, near: boolean (local player inside 2 x radius) }",
	-- gadgets
	stun_beam = "{ model: Model?, from: Vector3, to: Vector3, width: number, hit: boolean, burst: boolean (draw the hit burst), own }",
	disrupted = "{ seconds: number }   -- the local player was disrupted",
	stun_darts = "{ model, from, to, anchor: () -> Vector3?, hit, target: Model?, glitch: number (s, 0 = resisted), applied, hitMe, own }  -- Nullifier",
	held = "{ seconds: number }   -- the local player is held in place (Nullifier)",
	tracking_pulse = "{ pos: Vector3, radius: number }",
	scanned = "{ }   -- the local player was revealed to an enemy team",
	mine_trigger = "{ pos: Vector3 }",
	jump_pad_launch = "{ pos: Vector3?, model: Model?, own }",
	rpg_launch = "{ pos: Vector3, dir: Vector3?, model: Model?, own }",
	gadget_gone = "{ pos: Vector3, what: string, why: string }",
	explosion = "{ pos: Vector3, radius: number, cause: string, near: boolean (local player inside 2.5 x radius) }",
	-- destruction (Session 4 owns the presentation; the default is the v1 placeholder debris)
	destruct_break = "{ part: Instance?, pos: Vector3, cf: CFrame, size: Vector3, color: Color3, kind: string (CC_Kind), cat: string (damage category), material: Enum.Material? }",
	destruct_crack = "{ part: Instance?, pos: Vector3, material: Enum.Material? }",
	-- HUD / objective cues (sound-only by default)
	ui_low_ammo = "{ weapon, frac: number }   -- crossed 25 % of the magazine",
	ui_objective = "{ event: string, id: string?, team: number?, own: boolean }   -- PROTOTYPE feed: vault_open, core_taken, core_dropped, upload_start, upload_contested, upload_stolen, upload_done",
	ui_collapse = "{ phase: string }   -- PROTOTYPE feed: collapse phase changed",
}

local defaults = {}
local overrides = {}
local listeners = {}
local warned = {}
local quality = "high"

local function run(name, fn, a, b)
	local ok, err = pcall(fn, a, b)
	if not ok and not warned[name] then
		warned[name] = true
		warn("[CombatFx] handler error in " .. name .. ": " .. tostring(err))
	end
end

function CombatFx.Emit(name: string, p)
	p = p or {}
	local def = defaults[name]
	local ov = overrides[name]
	if ov then
		run(name, ov, p, def or function() end)
	elseif def then
		run(name, def, p)
	end
	local ls = listeners[name]
	if ls then
		for _, fn in ls do
			run(name, fn, p)
		end
	end
	if CombatFx.Trace then
		CombatFx.Trace(name, p)
	end
end

-- Session 1 placeholder for a hook (one per hook; set once by CombatFxDefault)
function CombatFx.SetDefault(name: string, fn)
	assert(CombatFx.Hooks[name], "unknown hook " .. tostring(name))
	defaults[name] = fn
end

-- replace the default. fn(params, default). Returns a function that restores the previous state.
function CombatFx.Override(name: string, fn)
	assert(CombatFx.Hooks[name], "unknown hook " .. tostring(name))
	local prev = overrides[name]
	overrides[name] = fn
	return function()
		if overrides[name] == fn then
			overrides[name] = prev
		end
	end
end

-- add a handler that runs after the default / override. Returns a disconnect function.
function CombatFx.Listen(name: string, fn)
	assert(CombatFx.Hooks[name], "unknown hook " .. tostring(name))
	local ls = listeners[name]
	if not ls then
		ls = {}
		listeners[name] = ls
	end
	table.insert(ls, fn)
	return function()
		local i = table.find(ls, fn)
		if i then
			table.remove(ls, i)
		end
	end
end

function CombatFx.Quality(): string
	return quality
end
function CombatFx.SetQuality(q: string)
	quality = if q == "low" then "low" else "high"
end

-- optional test tap: function(name, params) called after every Emit (Studio checks only)
CombatFx.Trace = nil :: ((string, any) -> ())?

return CombatFx
