--!nonstrict
-- CCWeapons (Three-Class Combat Prototype v1, server): one weapon framework for SMG / AR / LMG, driven by ClassKit.
-- Shot validation is the Combat Lab A5 / Combat Lab model (alpha/combat-lab AlphaServer.shoot), adapted to Core Round:
--   * the client sends ONLY its camera-line start, centre direction and a fire stamp - never a hit, target or damage;
--   * cadence (60 / rpm, refused under CadenceSlack x interval), magazine, reload, equip time, disruption and the
--     server's own class / kit record decide whether a shot exists;
--   * spread is decided HERE (hip / ADS, speed, airborne, bloom; the LMG's negative bloom = spin-in) with a per-actor
--     server RNG;
--   * the shot is tested against every enemy's Combat Lab hit model at the shooter's VIEW time (Core Round recorded
--     pose: fire time - one-way latency - ViewDelay), then against the world (current), and the chest-to-aim muzzle line;
--   * damage = damage x range falloff x head multiplier; one ClassCombat.Damage per target per shot.
-- Known limit: structure is tested as it is NOW (no structure rewind; Combat Lab's AlphaDestruct history is not
-- ported). With authored breakables only, a wall that broke < 1 RTT ago can still block a shot.
local CoreRound = game:GetService("ReplicatedStorage"):WaitForChild("WORLD_EXE"):WaitForChild("CoreRound")
local ClassKit = require(CoreRound:WaitForChild("ClassKit"))
local CombatTuning = require(CoreRound:WaitForChild("CombatTuning")) -- structure-damage A/B presets; baseline = ClassKit
local CCHit = require(CoreRound:WaitForChild("CCHit"))
local CCDestruct = require(script.Parent:WaitForChild("CCDestruct"))

local W = {}
local CC, ctx
local SHOTLOG = {}

function W.Init(cc, c)
	CC, ctx = cc, c
end

local function now(): number
	return workspace:GetServerTimeNow()
end

function W.Reset(a)
	local kit = CC and CC.Kit(a)
	local id = kit and kit.weapon
	local def = id and ClassKit.Weapons[id]
	a.w = {
		id = id,
		ammo = if def then def.mag else 0,
		reloadUntil = 0,
		reloadToken = (a.w and a.w.reloadToken or 0) + 1,
		lastShot = -100,
		bloom = 0,
		bloomT = 0,
		ads = false,
		adsSince = 0,
		equipUntil = now() + (if def then def.equipSeconds else 0),
		rng = Random.new(),
		shotsWindow = {},
	}
	if a.player then
		a.player:SetAttribute("CC_Weapon", id or "none")
		a.player:SetAttribute("CC_Ammo", a.w.ammo)
		a.player:SetAttribute("CC_ReloadUntil", 0)
	end
end

local function publish(a)
	if a.player then
		a.player:SetAttribute("CC_Ammo", a.w.ammo)
		a.player:SetAttribute("CC_ReloadUntil", a.w.reloadUntil)
	end
end

local function reload(a)
	local w = a.w
	local def = w.id and ClassKit.Weapons[w.id]
	local t = now()
	if not def or t < w.reloadUntil or w.ammo >= def.mag then
		return false
	end
	w.reloadToken += 1
	local token = w.reloadToken
	w.reloadUntil = t + def.reload
	publish(a)
	task.delay(def.reload, function()
		if a.w == w and w.reloadToken == token and CC.Alive(a) then
			w.ammo = def.mag
			w.reloadUntil = 0
			publish(a)
		end
	end)
	ctx.log({ kind = "reload", player = a.name, weapon = w.id })
	return true
end

-- world blocker along a shot (anchored + unanchored world parts; characters, gadgets folder and fx excluded; gadgets
-- are tested separately so shots can destroy them)
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude

local function worldAt(origin: Vector3, far: Vector3): RaycastResult?
	params.FilterDescendantsInstances = CC.IgnoreList()
	return workspace:Raycast(origin, far, params)
end

local function shoot(a, payload)
	local w = a.w
	local p = a.player
	local def = w.id and ClassKit.Weapons[w.id]
	local t = now()
	local function no(why)
		CC.Refuse(p, "cc_fire", payload.n, why)
		return false
	end
	if not def then
		return no("no_weapon")
	end
	if CC.Disrupted(a) and a.disruptWeapon then
		return no("disrupted")
	end
	if t < w.equipUntil then
		return no("equip")
	end
	if t < w.reloadUntil then
		return no("reloading")
	end
	if w.ammo <= 0 then
		reload(a)
		return no("empty")
	end
	if t - w.lastShot < ClassKit.Interval(def) * ClassKit.Weapon.CadenceSlack then
		return no("cadence")
	end
	-- hard request cap per second (any weapon)
	local win = w.shotsWindow
	while #win > 0 and t - win[1] > 1 do
		table.remove(win, 1)
	end
	if #win >= ClassKit.Weapon.MaxShotsPerSecond then
		return no("rate")
	end
	table.insert(win, t)
	local origin, dir = CC.Vec(payload.origin), CC.Vec(payload.dir)
	local root = CC.Root(a)
	if not origin or not dir or dir.Magnitude < 0.5 or not root then
		return no("bad")
	end
	w.lastShot = t
	w.ammo -= 1
	local lat = ctx.latency(p)
	local fireT = t - lat
	if typeof(payload.stamp) == "number" and payload.stamp == payload.stamp then
		local tol = ClassKit.Weapon.StampTolerance
		fireT = math.clamp(payload.stamp, fireT - tol, math.min(t, fireT + tol))
	end
	local viewT = fireT - lat - ClassKit.Weapon.ViewDelay
	local chest = root.Position + Vector3.new(0, 1.2, 0)
	-- origin: the camera line must start near the shooter (speed x latency slack), with a clear line from the chest
	local speed = root.AssemblyLinearVelocity.Magnitude
	local tolO = ClassKit.Weapon.OriginTolerance + speed * math.min(0.3, lat * 2 + 0.05)
	if (origin - chest).Magnitude > tolO + 12 then -- the 3rd-person camera sits ~9 studs behind the chest
		origin = chest
	elseif (origin - chest).Magnitude > 0.5 then
		local hb = worldAt(chest, origin - chest)
		if hb then
			origin = chest
		end
	end
	-- spread (server): bloom decays toward 0 (LMG: spin-in decays back to 0 when the trigger is released)
	local sp = def.spread
	local dtB = t - w.bloomT
	if w.bloom > 0 then
		w.bloom = math.max(0, w.bloom - sp.recover * dtB)
	elseif w.bloom < 0 and dtB > ClassKit.Interval(def) * 2.5 then
		-- spin-in only unwinds after the trigger has been released for a moment (found in the v1 solo test: unwinding
		-- between shots cancelled the spin-in completely)
		w.bloom = math.min(0, w.bloom + sp.recover * (dtB - ClassKit.Interval(def) * 2.5))
	end
	local v = root.AssemblyLinearVelocity
	local hs = Vector3.new(v.X, 0, v.Z).Magnitude
	local hum = a.model:FindFirstChildOfClass("Humanoid")
	local airborne = hum ~= nil and hum.FloorMaterial == Enum.Material.Air
	local adsOn = w.ads and t - w.adsSince >= ClassKit.AdsSeconds(def) * 0.6
	local cone = ClassKit.Spread(def, adsOn, hs, airborne, w.bloom)
	w.bloom = math.clamp(w.bloom + sp.bloom, sp.bloomMin or 0, sp.bloomMax)
	w.bloomT = t
	local d = ClassKit.Scatter(dir.Unit, cone, w.rng)
	local far = d * def.range
	-- enemy volumes at the view time
	local bestD, bestA, bestZone
	for _, o in CC.Actors do
		if o ~= a and CC.Alive(o) and CC.Enemies(a, o) then
			local vol = CC.Volumes(o, viewT)
			if vol then
				local dd, zone = CCHit.Test(origin, far, vol)
				if dd and (not bestD or dd < bestD) then
					bestD, bestA, bestZone = dd, o, zone
				end
			end
		end
	end
	local hit = worldAt(origin, far)
	local block = hit and (hit.Position - origin).Magnitude
	local gadget, gd = CC.GadgetOnRay(origin, far)
	if bestD and block and block < bestD then
		bestD, bestA, bestZone = nil, nil, nil
	end
	local endD = bestD or block or def.range
	local result = if bestA then bestZone elseif hit then "WORLD" else "MISS"
	-- gadgets in front of everything else take the bullet
	if gadget and gd < endD then
		bestA, bestZone, hit = nil, nil, nil
		endD = gd
		result = "GADGET"
	end
	local endPos = origin + d * endD
	-- muzzle line: the aimed point must be reachable from the chest (no shooting round corners from a 3P camera)
	local line = endPos - chest
	if line.Magnitude > 1.5 then
		local hm = worldAt(chest, line.Unit * (line.Magnitude - 0.6))
		if hm then
			endPos = hm.Position
			bestA, bestZone, gadget = nil, nil, nil
			hit = hm
			result = "MUZZLE_BLOCKED"
		end
	end
	local dmgDone = 0
	if bestA then
		local dist = (endPos - origin).Magnitude
		local dmg = def.damage * ClassKit.Falloff(def, dist) * (if bestZone == "HEAD" then def.headMult else 1)
		dmgDone = CC.Damage(bestA, dmg, a, def.id, { head = bestZone == "HEAD", at = origin })
	elseif result == "GADGET" and gadget then
		CC.DamageGadget(gadget, def.damage, a)
	elseif hit and CCDestruct.IsBreakable(hit.Instance) then
		local sd = CCDestruct.Damage(hit.Instance, def.damage * CombatTuning.BulletScale(), "bullet", a.name)
		if a.player and ctx.fireTo then -- HUD feedback: did this shot damage the structure, or is it immune to bullets
			ctx.fireTo(a.player, "cc_struct", { dmg = sd, part = hit.Instance, group = hit.Instance:GetAttribute("DFX_Group") })
		end
	end
	SHOTLOG[#SHOTLOG + 1] = { t = t, shooter = a.name, weapon = def.id, result = result, dmg = dmgDone, cone = cone, back = t - viewT, d = (endPos - origin).Magnitude, target = bestA and bestA.name, ammo = w.ammo }
	if #SHOTLOG > 600 then
		table.remove(SHOTLOG, 1)
	end
	ctx.fireAll("cc_shot", { model = a.model, from = chest, to = endPos, kind = string.lower(result), weapon = def.id, n = payload.n })
	if w.ammo <= 0 then
		reload(a)
	end
	publish(a)
	return true
end

function W.Handle(a, op: string, payload)
	if op == "cc_fire" then
		shoot(a, payload)
	elseif op == "cc_reload" then
		if not reload(a) then
			CC.Refuse(a.player, op, nil, "no_reload")
		end
	elseif op == "cc_ads" then
		local on = payload.on == true
		if on ~= a.w.ads then
			a.w.ads = on
			a.w.adsSince = now()
		end
	end
end

function W.Update(_dt: number) end

function W.State(a)
	local w = a.w
	return w and { id = w.id, ammo = w.ammo, reloading = now() < w.reloadUntil, bloom = w.bloom, ads = w.ads }
end

function W.ShotLog(n: number?)
	local out = {}
	local from = math.max(1, #SHOTLOG - (n or 40) + 1)
	for i = from, #SHOTLOG do
		table.insert(out, SHOTLOG[i])
	end
	return out
end

return W
