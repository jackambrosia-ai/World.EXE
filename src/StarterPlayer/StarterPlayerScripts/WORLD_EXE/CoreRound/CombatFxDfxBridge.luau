--!nonstrict
-- CombatFxDfxBridge (Destruction Playtest v1, client, Session 1). Routes CombatFx hooks to Session 4's presentation
-- (DFX / Sfx) so real weapon and gadget use drives the material-specific effects. Presentation only: nothing here
-- reads or changes combat state.
--
-- Active only when Workspace.WORLD_EXE_DFX == true and the DFX folder exists. Otherwise every hook keeps its
-- CombatFxDefault placeholder and this module does nothing.
--
-- ONE HANDLER PER HOOK. A bridged hook is replaced with CombatFx.Override, so its placeholder does not run:
--   weapon_impact  -> DFX.Impact      (mark, dust, chips, material hit sound)   placeholder flash: not drawn
--   explosion      -> DFX.Explosion   (flash, ring, scorch, smoke, sound)       placeholder ball/burst/boom: not run
-- Until DFX has started (its folder exists) a bridged hook falls back to the placeholder, never both.
--
-- NOT bridged, on purpose:
--   * destruct_break / destruct_crack: with WORLD_EXE_DFX on the server sends "dfx_state", which DFXClient presents
--     itself; the legacy "cc_break" / "cc_crack" events are not sent, so these hooks do not fire at all.
--   * every sound-only hook (weapon fire, reload, dry, hit, abilities, gadgets): the placeholder calls Fx.Sound, and
--     Session 4's Fx.Sound already plays the new bank for those names. One call, one sound.
--   * camera shake: DFX.Explosion only REQUESTS shake (DFX.OnShake). Exactly one listener may forward it to the combat
--     client's capped shake. DFXClient registers that listener today, so the bridge does not add a second one unless
--     told to (deps.ownShake = true, for the day DFXClient drops its own).
--   * quality: DFX.SetQuality sets Fx.Reduced, and CombatFx.Quality follows Fx.Reduced. One source.
local CombatFx = require(script.Parent:WaitForChild("CombatFx"))

local B = {}
B.Active = false
-- per-hook counters for tests: how often the bridge ran DFX and how often it fell back to the placeholder
B.Stats = { impact = 0, impactFallback = 0, explosion = 0, explosionFallback = 0, shake = 0 }

-- explosion cause (CCKit) -> DFX kind
local KIND = { rpg = "rpg", explosive_mine = "mine", remote_det = "det" }

function B.Start(deps)
	if B.Active or workspace:GetAttribute("WORLD_EXE_DFX") ~= true then
		return false
	end
	local folder = script.Parent:FindFirstChild("DFX")
	local mod = folder and folder:FindFirstChild("DFX")
	if not mod then
		return false
	end
	local ok, DFX = pcall(require, mod)
	if not ok or typeof(DFX) ~= "table" then
		warn("[CombatFxDfxBridge] DFX could not be loaded; placeholders stay")
		return false
	end
	B.Active = true

	-- DFX.Start() (called by DFXClient) creates CoreRoundFx.DFX; before that DFX has nowhere to put parts
	-- Facility presentation preset "legacy" (Session 4's A/B switch): the bridge steps aside and the placeholders run,
	-- exactly as without DFX. Read on every call, so the preset can change during Play.
	local function ready(): boolean
		if workspace:GetAttribute("FAC_PresentationPreset") == "legacy" then
			return false
		end
		local root = workspace:FindFirstChild("CoreRoundFx")
		return root ~= nil and root:FindFirstChild("DFX") ~= nil
	end

	CombatFx.Override("weapon_impact", function(p, default)
		if not ready() then
			B.Stats.impactFallback += 1
			return default(p)
		end
		B.Stats.impact += 1
		local inst = if typeof(p.instance) == "Instance" and p.instance:IsA("BasePart") then p.instance else nil
		DFX.Impact(p.pos, p.normal, inst, p.weapon, { own = p.own == true, kind = p.kind or "world" })
	end)

	CombatFx.Override("explosion", function(p, default)
		if not ready() then
			B.Stats.explosionFallback += 1
			return default(p)
		end
		B.Stats.explosion += 1
		DFX.Explosion(p.pos, p.radius, KIND[p.cause] or "grenade")
	end)

	if deps and deps.ownShake and deps.shake then
		DFX.OnShake(function(amount: number)
			B.Stats.shake += 1
			deps.shake(amount)
		end)
	end
	return true
end

return B
