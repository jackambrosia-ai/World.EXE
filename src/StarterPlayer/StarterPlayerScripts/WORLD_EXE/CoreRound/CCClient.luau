--!nonstrict
-- CCClient (Three-Class Combat Prototype v1, client). Started by MoveFoundationClient only when CoreConfig.ClassCombat().
-- Owns: weapon input (fire / ADS / reload), the recoil overlay (ported from the Combat Lab AlphaFeel recoil: fixed
-- per-bullet climb pattern + spring view kick + climb recovery), specialization input for Shockwave / Rampage (the
-- grapple stays in Grapple.luau), gadget input, the combat HUD (health, ammo, cooldowns, status, hit markers), the
-- team-only tracking highlights and every combat effect. The SERVER decides every outcome; the client predicts only
-- presentation (tracers, ammo count, the Rampage drive through Movement, its own jump pad launch).
-- Movement stays the ONLY velocity / WalkSpeed / FOV writer (Movement.ExternalBurst / Impulse / adsFov hooks).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")

local CoreRound = game:GetService("ReplicatedStorage"):WaitForChild("WORLD_EXE"):WaitForChild("CoreRound")
local ClassKit = require(CoreRound:WaitForChild("ClassKit"))
local CoreConfig = require(CoreRound:WaitForChild("CoreConfig"))
-- Combat Polish v1: every effect / sound goes through CombatFx hooks (Session 4 overrides them); the HUD is CombatHud
local CombatFx = require(script.Parent:WaitForChild("CombatFx"))
local CombatFxDefault = require(script.Parent:WaitForChild("CombatFxDefault"))
local HUD = require(script.Parent:WaitForChild("CombatHud"))
local emit = CombatFx.Emit

local player = Players.LocalPlayer
local C = {}
local d -- deps: send, aimRay, movement, fx, toast, firstPerson
local Fx, Movement

local OC = require(script.Parent:WaitForChild("OCClient")) -- Killstreak & Overclock v1
C.OC = OC

local function now(): number
	return workspace:GetServerTimeNow()
end

local function char()
	local c = player.Character
	local hum = c and c:FindFirstChildOfClass("Humanoid")
	local root = c and c:FindFirstChild("HumanoidRootPart")
	return c, hum, root
end

-- the owner-selected kit (server attributes; preset K only)
function C.Kit()
	if player:GetAttribute("MF_Preset") ~= "K" then
		return nil
	end
	return ClassKit.Kits[player:GetAttribute("MF_Class") or ""]
end

local function weaponDef()
	local id = player:GetAttribute("CC_Weapon")
	return id and ClassKit.Weapons[id]
end

local function disrupted(): (boolean, boolean)
	local c = player.Character
	if not c then
		return false, false
	end
	local u = c:GetAttribute("CC_DisruptUntil")
	local on = typeof(u) == "number" and now() < u
	return on, on and c:GetAttribute("CC_DisruptWeapon") == true
end

-- Nullifier hold (owner 2026-12-12): while the character's CC_HeldUntil (server time) is ahead, a LinearVelocity pins
-- the horizontal velocity at zero (gravity still acts); Locomotion / MoveFoundationClient refuse jump, vault, grapple
-- and dash through the same attribute. Removed the moment it runs out, on death and on a new character.
local holdLV: LinearVelocity? = nil
local function held(): boolean
	local c = player.Character
	local u = c and c:GetAttribute("CC_HeldUntil")
	return typeof(u) == "number" and now() < u
end
C.Held = held
local function holdStep()
	local c = player.Character
	local hrp = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = c and c:FindFirstChildOfClass("Humanoid")
	local on = hrp ~= nil and hum ~= nil and hum.Health > 0 and held()
	if on then
		if not (holdLV and holdLV.Parent and holdLV.Parent.Parent == hrp) then
			if holdLV then
				holdLV:Destroy()
			end
			local att = hrp:FindFirstChild("CC_HoldAttachment") or Instance.new("Attachment")
			att.Name = "CC_HoldAttachment"
			att.Parent = hrp
			local lv = Instance.new("LinearVelocity")
			lv.Name = "CC_HoldLock"
			lv.Attachment0 = att
			lv.RelativeTo = Enum.ActuatorRelativeTo.World
			lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
			lv.ForceLimitMode = Enum.ForceLimitMode.PerAxis
			local m = hrp.AssemblyMass
			lv.MaxAxesForce = Vector3.new(m * 20000, 0, m * 20000)
			lv.VectorVelocity = Vector3.zero
			lv.Parent = att
			holdLV = lv
		end
		hum.Jump = false
	elseif holdLV then
		holdLV:Destroy()
		holdLV = nil
	end
end

---------------------------------------------------------------------------------------------------------- recoil
-- (Combat Lab AlphaFeel 2026-11-30: kick = transient view jolt that springs back; climb = fixed per-bullet pattern that
-- stays in the aim and recovers part-way after a pause)
local offP, velP, offY, velY = 0, 0, 0, 0
local pendP, pendY, owedP = 0, 0, 0
-- v1.3 (Gunplay Lab preset D, opt-in per weapon through recoil flags; shipped tables leave both off so behaviour is
-- unchanged): owedY = sideways climb to give back on release (rc.recoverYaw); rc.compensate = the player's own counter
-- mouse movement cancels owed recoil, so recovery returns only what the player did NOT pull back (no drop below target
-- after a controlled spray). lastP / lastY = camera pitch / yaw at the end of the previous recoil pre-step.
local owedY = 0
local lastP, lastY = nil, nil
local applied = CFrame.new()
local lastShotT, lastRecT = -10, nil
local patIndex, patLastT, patDef = 0, -10, nil
local rc = ClassKit.Weapons.ar.recoil
local yawSide = 1
-- ADS state (Weapon Stage C, 2026-12-11 owner bug: right-click during a reload zoomed the camera while the weapon could
-- not aim). adsHeld = the player's input only; ads = the ONE effective state every consumer reads (camera FOV via
-- Movement.adsFov, view-model weight adsW, recoil scale, HUD spread, the server's cc_ads). ads is true only while
-- adsHeld and the weapon is ready: not reloading (server CC_ReloadUntil, or a reload we just asked for / an empty mag
-- the server is about to reload), not equipping, alive and holding a kit weapon. Releasing during a reload clears
-- adsHeld, so nothing aims afterwards; still holding when the weapon becomes ready resumes aiming.
local ads = false
local adsHeld = false
local adsW = 0
local reloadPend = 0 -- os.clock() deadline of a reload we requested and the server has not confirmed yet
local equipUntilC = 0 -- os.clock() end of the local equip window (ClassKit equipSeconds, same as the server)

-- v1.1: the four parts are kept separate and each is configured per weapon in ClassKit recoil:
--   kick (transient spring jolt: kick, yawKick, firstShot, max cap), persistent displacement (pattern climb / yaw,
--   hipScale / adsScale), recovery (recover fraction, recoverRate, recoverDelay, owedCap), and spread (ClassKit
--   spread, server-side, untouched here). v1 dropped firstShot, the max cap, the Lab yaw kick and the per-weapon recover
--   fraction (fixed 0.75), and used a fixed airborne scale of 1.2; these are restored as engine features (Combat Lab
--   AlphaFeel). The weapon-model jolt (what the owner's reference footage mostly shows) goes to the FP proxy.
local VM -- CCViewModel (set in Start)
local function recoilShot(def)
	rc = def.recoil
	local t = os.clock()
	local _, hum = char()
	local scale = if ads then rc.adsScale else 1
	if hum and hum.FloorMaterial == Enum.Material.Air then
		scale *= rc.airScale or 1.2
	end
	local first = t - lastShotT > 0.35
	local kscale = scale * (if first then (rc.firstShot or 1) else 1)
	yawSide = -yawSide
	local w = math.max(1, rc.returnRate)
	velP += rc.kick * kscale * w * math.exp(1)
	velY += yawSide * (rc.yawKick or rc.kick * 0.3) * kscale * w * math.exp(1)
	if t - patLastT > rc.patternReset or patDef ~= def then
		patIndex = 0
	end
	patLastT, patDef = t, def
	patIndex += 1
	local step = rc.pattern[math.min(patIndex, #rc.pattern)]
	local k = if ads then 1 else rc.hipScale
	pendP += step[1] * k
	pendY += -step[2] * k
	owedP = math.min(owedP + step[1] * k * (rc.recover or 0.75), rc.owedCap or 6)
	if rc.recoverYaw then
		local cap = rc.owedCap or 6
		owedY = math.clamp(owedY - step[2] * k * (rc.recover or 0.75), -cap, cap)
	end
	lastShotT = t
	if VM then
		VM.Shot(def)
	end
end

-- v1.1 Rampage pass-through (local only): model -> { untilT, parts = { [part] = original CanCollide } }
local ghosted = {}
local function ghost(m: Model)
	local g = ghosted[m]
	if g then
		g.untilT = os.clock() + 0.6
		return
	end
	g = { untilT = os.clock() + 0.6, parts = {} }
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") and p.CanCollide then
			g.parts[p] = true
			p.CanCollide = false
		end
	end
	ghosted[m] = g
end
local function unghost(force: boolean?)
	local t = os.clock()
	for m, g in ghosted do
		if force or t > g.untilT or not m.Parent then
			for p in g.parts do
				if p.Parent then
					p.CanCollide = true
				end
			end
			ghosted[m] = nil
		end
	end
end

-- v1.1: clear every recoil state at once (respawn / class switch) so no stale kick or climb is applied to a new camera
local function recoilClear()
	offP, velP, offY, velY = 0, 0, 0, 0
	pendP, pendY, owedP = 0, 0, 0
	owedY, lastP, lastY = 0, nil, nil
	local cam = workspace.CurrentCamera
	cam.CFrame = cam.CFrame * applied:Inverse() -- take the current kick out once instead of leaving it baked in
	applied = CFrame.new()
	patIndex = 0
	lastRecT = nil
	if VM then
		VM.Reset()
	end
end

---------------------------------------------------------------------------------------------------------- HUD
-- Combat Polish v1: the HUD moved to CombatHud (HUD.Update / Hit / Hurt / Feed / Banner). Highlights (reveals, disrupted
-- outlines) are parented to HUD.WorldGui().
local function showHit(kind: string, dmg: number?, target: any)
	HUD.Hit(kind, dmg, target)
end

---------------------------------------------------------------------------------------------------------- weapon
local trigger = false
local equipped: number? = nil -- Combat Dev: the equipped gadget slot (nil = the gun)
local seq = 0
local predAmmo = 0
local lastLocalFire = -10
local localShotT = -10
local aimOverride: Vector3? = nil -- Studio test hook: fixed aim direction

local function aim(): (Vector3, Vector3)
	if aimOverride then
		local _, _, root = char()
		local o = (root and root.Position or Vector3.zero) + Vector3.new(0, 1.5, 0)
		return o, aimOverride
	end
	local r = d.aimRay()
	return r.Origin, r.Direction.Unit
end

local function muzzle(): Vector3?
	local c = player.Character
	local g = c and c:FindFirstChild("CC_Gun")
	local m = g and g:FindFirstChild("Muzzle")
	if m then
		return m.Position
	end
	local _, _, root = char()
	return root and root.Position + Vector3.new(0, 1.2, 0)
end

local tracerParams = RaycastParams.new()
tracerParams.FilterType = Enum.RaycastFilterType.Exclude

local function tryFire()
	local def = weaponDef()
	local c, hum = char()
	if not def or not c or not hum or hum.Health <= 0 then
		return
	end
	if OC.Crashing() then
		return -- no weapon during the committed Seismic crash (the server refuses it too)
	end
	local t = os.clock()
	if t - lastLocalFire < 60 / def.rpm then
		return
	end
	local _, noWeapon = disrupted()
	if noWeapon then
		if t - lastLocalFire > 0.4 then
			emit("ability_deny", { id = def.id, why = "disrupted" })
			lastLocalFire = t
		end
		return
	end
	local ru = player:GetAttribute("CC_ReloadUntil") or 0
	if now() < ru then
		return
	end
	if predAmmo <= 0 then
		if t - lastLocalFire > 0.3 then
			emit("weapon_dry", { weapon = def.id })
			lastLocalFire = t
			requestReload()
		end
		return
	end
	-- cadence accumulator: holding the trigger keeps the exact interval (not rounded up to whole frames)
	local iv = 60 / def.rpm
	lastLocalFire = if t - lastLocalFire < iv * 2 then lastLocalFire + iv else t
	localShotT = t
	predAmmo -= 1
	seq += 1
	local origin, dir = aim()
	d.send("cc_fire", { n = seq, origin = origin, dir = dir, stamp = now() })
	recoilShot(def)
	-- predicted tracer from the muzzle to whatever the centre line hits (presentation only)
	tracerParams.FilterDescendantsInstances = { c, Fx.Folder() }
	local hit = workspace:Raycast(origin, dir * def.range, tracerParams)
	local to = if hit then hit.Position else origin + dir * def.range
	if C.LabHook then
		C.LabHook("shot", { def = def, hit = hit, to = to, origin = origin, first = patIndex == 1 })
	end
	-- v1.2 fix: in first person the character's gun sits at the camera, so a flash there filled half the screen.
	-- Use the first-person proxy's barrel tip instead, with a flash and tracer scaled to the proxy (presentation only).
	local fpMuzzle = VM and VM.Muzzle and VM.Muzzle()
	local m = fpMuzzle or muzzle()
	emit("weapon_fire", { weapon = def.id, own = true, fp = fpMuzzle ~= nil, muzzle = m, to = to, ads = ads, shot = patIndex, model = c })
	if hit then
		-- own shots: the impact is presented at the predicted point (it carries the surface material and normal); the
		-- server's cc_shot echo is used for other players' shots only
		local hm = hit.Instance:FindFirstAncestorOfClass("Model")
		local body = hm ~= nil and (hm:GetAttribute("CR_Dummy") == true or hm:FindFirstChildOfClass("Humanoid") ~= nil)
		emit("weapon_impact", { weapon = def.id, own = true, pos = hit.Position, normal = hit.Normal, material = hit.Material, instance = hit.Instance, kind = if body then "body" else "world" })
	end
end

-- why the weapon cannot aim right now (nil = ready)
local function adsBlock(): string?
	local def = weaponDef()
	if not def or not C.Kit() then
		return "noweapon"
	end
	local _, hum = char()
	if not hum or hum.Health <= 0 then
		return "dead"
	end
	if equipped then
		return nil -- Combat Dev: an equipped stun gun / RPG aims whatever the gun is doing
	end
	if now() < (player:GetAttribute("CC_ReloadUntil") or 0) then
		return "reloading"
	end
	if os.clock() < reloadPend or predAmmo <= 0 then
		return "reloading" -- requested / empty: the server reload is on its way (no zoom for one ping first)
	end
	if os.clock() < equipUntilC then
		return "equipping"
	end
	return nil
end

-- recompute the effective state; called on input and every frame (so a reload starting or ending applies at once)
local function refreshAds()
	local on = adsHeld and adsBlock() == nil
	if on == ads then
		return
	end
	ads = on
	d.send("cc_ads", { on = on })
	local def = weaponDef()
	if def then
		emit("weapon_ads", { weapon = def.id, on = on })
	end
end

local function setAds(held: boolean)
	adsHeld = held
	refreshAds()
end

-- every reload request goes through here, so ADS drops the same frame the request is made
local function requestReload()
	local def = weaponDef()
	if def and predAmmo < def.mag and now() >= (player:GetAttribute("CC_ReloadUntil") or 0) then
		reloadPend = os.clock() + 0.5
		refreshAds()
	end
	d.send("cc_reload", {})
end

---------------------------------------------------------------------------------------------------------- abilities
local specSeq = 0
local rampN = 0

local function groundHeight(): number?
	local c, hum, root = char()
	if not root or not hum then
		return nil
	end
	tracerParams.FilterDescendantsInstances = { c, Fx.Folder() }
	local r = workspace:Raycast(root.Position, Vector3.new(0, -80, 0), tracerParams)
	return r and (root.Position.Y - r.Position.Y - hum.HipHeight - root.Size.Y / 2)
end

local swHold: number? = nil -- Shockwave v2: os.clock() when Q went down (nil = not holding)

-- Q released: throw the held Shockwave orb (v2)
function C.AbilityUp()
	if OC.AbilityUp() then
		return
	end
	local t0 = swHold
	swHold = nil
	local kit = C.Kit()
	if not t0 or not kit or kit.spec ~= "shockwave" then
		return
	end
	if disrupted() then
		emit("ability_deny", { id = kit.spec, why = "disrupted" })
		return
	end
	specSeq += 1
	local origin, dir = aim()
	d.send("cc_spec", { n = specSeq, phase = "fire", origin = origin, dir = dir })
	VM.Present("ability", "shockwave")
end

local function abilityCore(): string
	local kit = C.Kit()
	if not kit then
		return "none"
	end
	local dis = disrupted()
	if dis then
		emit("ability_deny", { id = kit.spec, why = "disrupted" })
		return "disrupted"
	end
	local c, hum, root = char()
	if not root or not hum or hum.Health <= 0 then
		return "nochar"
	end
	local state = player:GetAttribute("CC_SpecState") or ""
	local look = workspace.CurrentCamera.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	flat = if flat.Magnitude > 0.1 then flat.Unit else Vector3.new(0, 0, -1)
	if kit.spec == "shockwave" and ClassKit.Shockwave.Projectile >= 0.5 then
		-- v2 orb: Q down starts the hold, Q up throws (held >= EmpowerSeconds = empowered)
		if (player:GetAttribute("CC_SpecCharges") or 0) <= 0 then
			emit("ability_deny", { id = kit.spec, why = "cooldown" })
			return "cooldown"
		end
		specSeq += 1
		swHold = os.clock()
		d.send("cc_spec", { n = specSeq, phase = "begin" })
		emit("shockwave_hold", { own = true })
		return "shockwave_hold"
	elseif kit.spec == "shockwave" then
		if now() < (player:GetAttribute("CC_SpecReadyAt") or 0) then
			emit("ability_deny", { id = kit.spec, why = "cooldown" })
			return "cooldown"
		end
		specSeq += 1
		d.send("cc_spec", { n = specSeq, dir = flat })
		VM.Present("ability", "shockwave")
		return "shockwave"
	elseif kit.spec == "rampage" then
		local R = ClassKit.Rampage
		if Movement.State() == "rampage" then
			-- slam from the charge: hop, then drive down
			specSeq += 1
			d.send("cc_spec", { n = specSeq, mode = "slam" })
			Movement.EndExternal("rampage", "slam")
			VM.Present("ability", "slam")
			Movement.Impulse(Vector3.new(0, R.SlamHop, 0) + flat * 10, 0, "slam_hop")
			task.delay(0.3, function()
				Movement.Impulse(Vector3.new(0, -R.SlamDownSpeed, 0), 0, "slam_drive")
			end)
			return "slam"
		end
		if state ~= "" or now() < (player:GetAttribute("CC_SpecReadyAt") or 0) then
			emit("ability_deny", { id = kit.spec, why = "cooldown" })
			return "cooldown"
		end
		local h = groundHeight()
		local airborne = hum.FloorMaterial == Enum.Material.Air
		if airborne and h and h >= R.SlamMinHeight then
			specSeq += 1
			d.send("cc_spec", { n = specSeq, mode = "slam" })
			local v = root.AssemblyLinearVelocity
			Movement.Impulse(Vector3.new(v.X * 0.25, -R.SlamDownSpeed, v.Z * 0.25), 0, "slam_drive")
			VM.Present("ability", "slam")
			return "slam"
		elseif airborne then
			emit("ability_deny", { id = kit.spec, why = "too_low" })
			return "too_low"
		end
		specSeq += 1
		rampN = specSeq
		d.send("cc_spec", { n = specSeq, mode = "charge", dir = flat })
		Movement.ExternalBurst("rampage", flat, R.ChargeSpeed, R.ChargeSeconds, R.TurnRate, specSeq)
		VM.Present("ability", "charge")
		return "charge"
	end
	return "none"
end

-- Q down. Overclock first (Gravity Lock grab / throw, Seismic Leap hold / crash); without Overclock, or when it has
-- nothing to do with this press, the unchanged ability.
function C.Ability(): string
	local kit = C.Kit()
	local _, hum = char()
	if kit and hum and hum.Health > 0 and not disrupted() then
		local r = OC.AbilityDown(kit, abilityCore)
		if r then
			return r
		end
	end
	return abilityCore()
end

-- gadgets: most act on press; Remote Detonators act on release (tap = place, hold = detonate all)
local gDown = {}

-- Combat Dev (owner 2026-12-11): equipped gadgets, as in THE FINALS. E / F (gadget slot keys) take the gadget out
-- (the gun goes away); left click uses it, right click aims it (stun gun, RPG) or detonates (remote charges); the same
-- key again or 1 puts it away. The stun gun and RPG go back to the gun after one use; the charges stay out while there
-- is a charge to throw or one placed to detonate. Presentation + input only: the server rules are unchanged except
-- that a remote charge is now thrown (CCKit).
-- owner 2026-12-12: the Jump Pad and Tracking Grenade are equipped too (left click throws, then back to the gun)
local EQUIP = { stun_gun = true, remote_det = true, rpg = true, jump_pad = true, tracking_grenade = true }
local HELD_CLIP = { stun_gun = "e_stun", remote_det = "e_det", rpg = "e_rpg", jump_pad = "e_pad", tracking_grenade = "e_track" }
local NO_AIM = { jump_pad = true, tracking_grenade = true } -- right click does nothing while these are held
-- switch (ClassKit JumpPad.Equip / Tracking.Equip): 0 = the old instant use on the key press
local function isEquip(id: string?): boolean
	if id == "jump_pad" then
		return ClassKit.JumpPad.Equip >= 0.5
	elseif id == "tracking_grenade" then
		return ClassKit.Tracking.Equip >= 0.5
	end
	return id ~= nil and EQUIP[id] == true
end
local detThrowT = -10
local heldSeen = false -- the held clip has been seen playing (a later different clip = something replaced it)
local function gattr(slot: number, k: string): number
	return player:GetAttribute("CC_G" .. slot .. k) or 0
end
local function equippedId(): string?
	local kit = C.Kit()
	return equipped and kit and kit.gadgets[equipped] or nil
end
C.EquippedId = equippedId
function C.Equip(slot: number?)
	local kit = C.Kit()
	if slot and kit then
		local id = kit.gadgets[slot]
		local ok
		if id == "remote_det" then
			ok = gattr(slot, "Stock") > 0 or gattr(slot, "Placed") > 0
		elseif id == "jump_pad" or id == "tracking_grenade" then
			ok = gattr(slot, "Stock") > 0 -- charges (owner 2026-12-12)
		else
			ok = now() >= gattr(slot, "Ready")
		end
		if not ok then
			emit("ability_deny", { id = id, why = "not_ready" })
			return false
		end
		trigger = false
		equipped = slot
		heldSeen = false
		if VM then
			VM.Present("held", id)
			if id == "remote_det" and gattr(slot, "Stock") <= 0 then
				VM.Seek(0.6) -- nothing in hand: straight to the empty-hand hold (can still detonate)
			end
		end
		setAds(false)
		emit("gadget_equip", { id = id })
		return true
	end
	if equipped then
		equipped = nil -- the held clip's condition ends: it plays out back to the gun
		setAds(false)
	end
	return true
end
function C.Unequip()
	C.Equip(nil)
end
-- left click / right click while a gadget is equipped
local function useEquipped(alt: boolean, down: boolean)
	local id = equippedId()
	if not id then
		return
	end
	local slot = equipped :: number
	if id ~= "remote_det" and alt then
		if not NO_AIM[id] then
			setAds(down) -- stun gun / RPG: right click aims
		end
		return
	end
	if not down then
		return
	end
	if disrupted() then
		emit("ability_deny", { id = id, why = "disrupted" })
		return
	end
	specSeq += 1
	local origin, dir = aim()
	if id == "remote_det" then
		if alt then
			if gattr(slot, "Placed") <= 0 then
				emit("ability_deny", { id = id, why = "none_placed" })
				return
			end
			d.send("cc_gadget", { slot = slot, n = specSeq, origin = origin, dir = dir, hold = true })
			Fx.Sound("beep")
			return
		end
		local clip, t
		if VM then
			clip, t = VM.Held()
		end
		if not heldSeen then
			clip, t = "e_det", 0.3 -- no first-person view (third person): no clip to wait for
		end
		if gattr(slot, "Stock") <= 0 or os.clock() - detThrowT < 0.35 or clip ~= "e_det" or (t or 0) < 0.29 then
			return
		end
		detThrowT = os.clock()
		d.send("cc_gadget", { slot = slot, n = specSeq, origin = origin, dir = dir, hold = false })
		return
	end
	-- stun gun / RPG / jump pad / tracking grenade: one use, then back to the gun
	local charged = id == "jump_pad" or id == "tracking_grenade"
	if now() < gattr(slot, "Ready") or (charged and gattr(slot, "Stock") <= 0) then
		emit("ability_deny", { id = id, why = "not_ready" })
		return
	end
	local left = gattr(slot, "Stock") - 1
	d.send("cc_gadget", { slot = slot, n = specSeq, origin = origin, dir = dir, hold = false })
	if VM then
		VM.Spend()
	end
	equipped = nil
	setAds(false)
	-- owner 2026-12-12 (clip): with a charge left, the next one comes straight back into the hand
	if charged and left > 0 then
		task.delay(0.45, function()
			local kit = C.Kit()
			if not equipped and kit and kit.gadgets[slot] == id and gattr(slot, "Stock") > 0 and not disrupted() then
				C.Equip(slot)
			end
		end)
	end
end
-- every frame: drop an equip that no longer applies; the remote charge hand refills when a charge is in stock
local function equipStep()
	if not equipped then
		return
	end
	local kit = C.Kit()
	local id = equippedId()
	local _, hum = char()
	if not kit or not id or not isEquip(id) or not hum or hum.Health <= 0 then
		equipped = nil
		return
	end
	local clip, t
	if VM then
		clip, t = VM.Held()
	end
	if clip == HELD_CLIP[id] then
		heldSeen = true
	elseif heldSeen then
		equipped = nil -- another action (grapple, ability clip, ...) replaced the held clip: back to the gun
		return
	end
	if id == "remote_det" then
		local stock, placed = gattr(equipped, "Stock"), gattr(equipped, "Placed")
		if clip == "e_det" and t and t >= 0.59 and t <= 0.61 and stock > 0 and os.clock() - detThrowT > 0.35 then
			VM.Seek(0.3) -- same chest pose: the next charge appears in the hand
		elseif stock <= 0 and placed <= 0 and os.clock() - detThrowT > 0.6 then
			equipped = nil -- nothing left to throw or detonate
		end
	end
end

function C.Gadget(slot: number, down: boolean)
	local kit = C.Kit()
	if not kit then
		return false
	end
	local id = kit.gadgets[slot]
	if isEquip(id) then
		-- Combat Dev (owner 2026-12-11): stun gun, remote charges and RPG are EQUIPPED (press = hold it / put it away)
		if down then
			C.Equip(if equipped == slot then nil else slot)
		end
		return true
	end
	if down then
		gDown[slot] = os.clock()
		if id == "remote_det" then
			return true
		end
	else
		if id ~= "remote_det" or not gDown[slot] then
			return true
		end
	end
	local held = if down then 0 else os.clock() - (gDown[slot] or os.clock())
	gDown[slot] = nil
	local dis = disrupted()
	if dis then
		emit("ability_deny", { id = id, why = "disrupted" })
		return true
	end
	specSeq += 1
	local origin, dir = aim()
	local hold = held >= ClassKit.RemoteDet.HoldToDetonate
	-- First-Person Animation Foundation v1: presentation only. The clip plays when the HUD shows the gadget as usable
	-- (the server still decides; a refused use costs nothing but a short hand motion). Read BEFORE the request is sent.
	local stock = player:GetAttribute("CC_G" .. slot .. "Stock") or 0
	local placed = player:GetAttribute("CC_G" .. slot .. "Placed") or 0
	local ready = player:GetAttribute("CC_G" .. slot .. "Ready") or 0
	local usable
	if id == "remote_det" then
		usable = if hold then placed > 0 else stock > 0
	elseif id == "explosive_mine" or id == "jump_pad" or id == "tracking_grenade" then
		usable = stock > 0
	else
		usable = now() >= ready
	end
	d.send("cc_gadget", { slot = slot, n = specSeq, origin = origin, dir = dir, hold = hold })
	if usable then
		VM.Present("gadget", if id == "remote_det" and hold then "remote_det_hold" else id)
	else
		emit("ability_deny", { id = id, why = "not_ready" })
	end
	return true
end

---------------------------------------------------------------------------------------------------------- jump pads (own launch)
local padUseT = -10
local function padCheck()
	local c, hum, root = char()
	local folder = workspace:FindFirstChild("CC_Gadgets")
	if not root or not hum or not folder or hum.Health <= 0 then
		return
	end
	local J = ClassKit.JumpPad
	if os.clock() - padUseT < J.ReuseDelay then
		return
	end
	local feet = root.Position.Y - hum.HipHeight - root.Size.Y / 2
	for _, p in folder:GetChildren() do
		if p:GetAttribute("CC_Kind") == "jump_pad" and now() >= (p:GetAttribute("CC_ArmAt") or 0) then
			local rel = root.Position - p.Position
			local top = p.Position.Y + 0.3
			if Vector3.new(rel.X, 0, rel.Z).Magnitude <= J.Radius and feet >= top - 1.2 and feet <= top + 1.5 then
				padUseT = os.clock()
				local v = root.AssemblyLinearVelocity
				local h = Vector3.new(v.X, 0, v.Z) * J.KeepHorizontal
				if h.Magnitude > J.MaxHorizontal then
					h = h.Unit * J.MaxHorizontal
				end
				Movement.Impulse(h + Vector3.new(0, J.LaunchUp, 0), 0.8, "jump_pad")
				if d.padFlight then
					d.padFlight(if J.FlightGravity > 0 then J.FlightGravity else nil) -- clip airtime (owner 2026-12-12)
				end
				d.send("cc_pad_use", { id = p:GetAttribute("CC_Id") })
				emit("jump_pad_launch", { pos = p.Position, model = c, own = true })
				return
			end
		end
	end
end

---------------------------------------------------------------------------------------------------------- reveal + status highlights
local reveals = {} -- model -> { hl, untilT }
local function reveal(models, untilT)
	for _, m in models do
		if typeof(m) == "Instance" and m.Parent then
			local r = reveals[m]
			if not r then
				local hl = Instance.new("Highlight")
				hl.Name = "CC_Reveal"
				hl.FillTransparency = 1
				hl.OutlineColor = Color3.fromRGB(255, 70, 70)
				hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
				hl.Adornee = m
				hl.Parent = HUD.WorldGui()
				r = { hl = hl, untilT = untilT }
				reveals[m] = r
			end
			r.untilT = math.max(r.untilT, untilT)
		end
	end
end

local statusHl = {} -- model -> Highlight (disrupted characters, everyone sees)

---------------------------------------------------------------------------------------------------------- effects
-- Server events -> HUD calls + CombatFx hooks. No effect or sound is drawn here (CombatFxDefault / Session 4 do that).
local function nearMe(pos: Vector3, dist: number): boolean
	local _, _, root = char()
	return root ~= nil and (root.Position - pos).Magnitude < dist
end
local function displayName(m): string
	if m == nil then
		return "?"
	end
	if m == player.Character then
		return "YOU"
	end
	-- never print an account name: other players show as OPERATOR; dummies keep their yard names
	if Players:GetPlayerFromCharacter(m) then
		return "OPERATOR"
	end
	return m.Name
end

local function onEvent(kind: string, e)
	if kind == "cc_shot" then
		local own = e.model == player.Character
		if not own then
			emit("weapon_fire", { weapon = e.weapon, own = false, fp = false, muzzle = e.from, to = e.to, ads = false, shot = 0, model = e.model })
		end
		if not own then
			emit("weapon_impact", { weapon = e.weapon, own = false, pos = e.to, kind = e.kind })
		end
	elseif kind == "cc_hit" then
		if C.LabHook then
			C.LabHook("hit", e)
		end
		if e.stun then
			showHit(if e.applied then "stun" else "resist")
			if e.applied then
				emit("hit_stun", { target = e.target })
			else
				emit("hit_blocked", { why = "resisted" })
			end
		elseif e.immune then
			showHit("immune")
			emit("hit_blocked", { why = "immune" })
		else
			showHit(if e.kill then "kill" elseif e.head then "head" else "body", e.dmg, e.target)
			emit("hit_confirm", { dmg = e.dmg, head = e.head == true, kill = e.kill == true, target = e.target, cause = e.cause })
		end
	elseif kind == "cc_hurt" then
		HUD.Hurt(e.dmg or 0, e.from)
		emit("hurt", { dmg = e.dmg, from = e.from, cause = e.cause })
	elseif kind == "cc_kill" then
		HUD.Feed(displayName(e.by), tostring(e.cause), displayName(e.victim))
		emit("kill", { victim = e.victim, by = e.by, cause = e.cause, own = e.by == player.Character, ownDeath = e.victim == player.Character })
	elseif kind == "cc_knock" then
		Movement.Impulse(e.v, 0.6, "knock_" .. tostring(e.cause))
	elseif kind == "cc_boom" then
		emit("explosion", { pos = e.pos, radius = e.radius, cause = e.cause, near = nearMe(e.pos, e.radius * 2.5) })
	elseif kind == "cc_break" then
		local part = e.part
		emit("destruct_break", { part = part, pos = e.pos, cf = e.cf, size = e.size, color = e.color, kind = e.kind, cat = e.cat, material = typeof(part) == "Instance" and part:IsA("BasePart") and part.Material or nil })
	elseif kind == "cc_crack" then
		local part = e.part
		emit("destruct_crack", { part = part, pos = e.pos, material = typeof(part) == "Instance" and part:IsA("BasePart") and part.Material or nil })
	elseif kind == "cc_reveal" then
		reveal(e.models, e.untilT)
	elseif kind == "cc_scanned" then
		C.Banner("SCANNED - YOU ARE REVEALED", Color3.fromRGB(255, 90, 90), 1.6)
		emit("scanned", {})
	elseif kind == "cc_status" then
		if e.kind == "disrupted" then
			C.Banner("DISRUPTED", Color3.fromRGB(190, 120, 255), e.untilT - now())
			emit("disrupted", { seconds = e.untilT - now() })
		elseif e.kind == "held" then
			C.Banner("NULLIFIED - HELD", Color3.fromRGB(255, 70, 80), e.untilT - now())
			emit("held", { seconds = e.untilT - now() })
		end
	elseif kind == "cc_end" then
		if e.what == "rampage" then
			Movement.EndExternal("rampage", "server_" .. tostring(e.why))
		end
	elseif kind == "cc_refuse" then
		if e.op == "cc_reload" then
			reloadPend = 0 -- the server did not start a reload (full mag): aim again if still held
		end
		if e.op == "cc_fire" and (e.why == "empty" or e.why == "reloading") then
			return
		end
		d.toast(string.format("refused %s: %s", tostring(e.op), tostring(e.why)))
	elseif kind == "cc_oc" then
		OC.OnEvent(e)
	elseif kind == "cc_fx" then
		if not OC.Fx(e) then
			C.Fx(e)
		end
	end
end

function C.Fx(e)
	local k = e.kind
	local own = e.model ~= nil and e.model == player.Character
	if k == "shockwave_windup" then
		local root = e.model and e.model:FindFirstChild("HumanoidRootPart")
		if root then
			emit("shockwave_windup", { model = e.model, pos = root.Position, windup = e.windup, own = own })
		end
	elseif k == "sw_orb" then
		emit("shockwave_orb", { id = e.id, model = e.model, origin = e.origin, dir = e.dir, speed = e.speed, range = e.range, empowered = e.empowered, own = own })
	elseif k == "sw_blast" then
		emit("shockwave_blast", { id = e.id, model = e.model, pos = e.pos, radius = e.radius, empowered = e.empowered, own = own, near = nearMe(e.pos, e.radius * 2) })
	elseif k == "shockwave" then
		emit("shockwave", { model = e.model, origin = e.origin, dir = e.dir, range = e.range, half = e.half, travel = e.travel, own = own })
	elseif k == "rampage_start" then
		emit("rampage_start", { model = e.model, dir = e.dir, own = own })
	elseif k == "slam_start" then
		emit("slam_start", { model = e.model, own = own })
	elseif k == "slam" then
		emit("slam", { model = e.model, pos = e.pos, radius = e.radius, own = own, near = nearMe(e.pos, e.radius * 2) })
	elseif k == "stun_beam" then
		-- v1.2a presentation fix (mechanics unchanged): the beam starts at the shooter's chest, which in first person
		-- sits just under the camera, so the 0.25-wide beam drew a large pink flare over the shooter's view; the hit
		-- burst at the target's chest did the same on the target's own screen.
		--   shooter (me, first person): start at the view-model barrel tip, thin beam.
		--   target (me): stop the beam short of my camera and skip the burst (DISRUPTED banner + zap still play).
		local from, to, width = e.from, e.to, 0.25
		local fpMuzzle = own and VM and VM.Muzzle and VM.Muzzle()
		if fpMuzzle then
			from, width = fpMuzzle, 0.06
		end
		local hitMe = e.hit and e.target ~= nil and e.target == player.Character
		if hitMe then
			local dv = to - from
			local stop = math.max(0, dv.Magnitude - 3)
			to = from + (if dv.Magnitude > 0 then dv.Unit else Vector3.zero) * stop
		end
		if ClassKit.StunGun.Nullifier >= 0.5 then
			-- Nullifier (owner 2026-12-12): two darts on wires instead of the beam. The wire start follows the shooter's
			-- muzzle every frame (own: the first-person prop tip; others: their right hand).
			local shooter = e.model
			local function anchor(): Vector3?
				if own then
					local m = VM and VM.Muzzle and VM.Muzzle()
					if m then
						return m
					end
					local cam = workspace.CurrentCamera
					return (cam.CFrame * CFrame.new(0.45, -0.55, -1.2)).Position
				end
				if typeof(shooter) == "Instance" and shooter.Parent then
					local h = shooter:FindFirstChild("RightHand") or shooter:FindFirstChild("Right Arm") or shooter:FindFirstChild("HumanoidRootPart")
					if h and h:IsA("BasePart") then
						return h.Position
					end
				end
				return nil
			end
			emit("stun_darts", { model = shooter, from = e.from, to = e.to, anchor = anchor, hit = e.hit == true, target = e.target,
				glitch = e.glitch or 0, applied = e.applied == true, hitMe = hitMe, own = own })
			return
		end
		emit("stun_beam", { model = e.model, from = from, to = to, width = width, hit = e.hit == true, burst = e.hit == true and not hitMe, own = own })
	elseif k == "pulse" then
		emit("tracking_pulse", { pos = e.pos, radius = e.radius })
	elseif k == "mine_trigger" then
		emit("mine_trigger", { pos = e.pos })
	elseif k == "pad" then
		if not own then -- the local player's own launch was already presented at the predicted moment (padCheck)
			emit("jump_pad_launch", { pos = e.pos, model = e.model, own = false })
		end
	elseif k == "rpg_launch" then
		emit("rpg_launch", { pos = e.pos, dir = e.dir, model = e.model, own = own })
	elseif k == "gadget_gone" then
		emit("gadget_gone", { pos = e.pos, what = e.what, why = e.why })
	end
end

local shakeAmt = 0
function C.Shake(a: number)
	shakeAmt = math.max(shakeAmt, a)
end

function C.Banner(text: string, color: Color3, secs: number)
	HUD.Banner(text, color, secs)
end

---------------------------------------------------------------------------------------------------------- per frame
local function fmtReady(readyAt: number): string?
	local left = readyAt - now()
	if left > 0 then
		return string.format("%.1fs", left)
	end
	return nil
end

-- one ability tile: state "ready" | "active" | "cooldown" | "empty" | "blocked", frac = cooldown fill 0..1
local GADGET_CFG = { stun_gun = ClassKit.StunGun, jump_pad = ClassKit.JumpPad, tracking_grenade = ClassKit.Tracking, rpg = ClassKit.Rpg }
local hudS = { slots = { {}, {}, {} } }
local wasReloading = false
local function updateHud(dt)
	local c, hum = char()
	local kit = C.Kit()
	local S = hudS
	S.on = kit ~= nil and c ~= nil
	if not kit or not c then
		HUD.Update(S, dt)
		return
	end
	local dis = disrupted()
	S.class = player:GetAttribute("MF_Class") or "?"
	S.hp = c:GetAttribute("CC_Hp") or (hum and hum.Health) or 0
	S.max = c:GetAttribute("CC_MaxHp") or 1
	-- ammo (predicted; resynced from the server when not firing)
	local def = weaponDef()
	local srvAmmo = player:GetAttribute("CC_Ammo") or 0
	if os.clock() - localShotT > 0.35 then
		predAmmo = srvAmmo
	end
	local ru = player:GetAttribute("CC_ReloadUntil") or 0
	S.weaponId = def and def.id
	S.weaponName = def and string.upper(def.name) or ""
	S.ammo = predAmmo
	S.mag = def and def.mag or 0
	local reloading = def ~= nil and now() < ru
	S.reloadFrac = if reloading then math.clamp(1 - (ru - now()) / def.reload, 0, 1) else nil
	if reloading ~= wasReloading then
		wasReloading = reloading
		if not reloading then
			predAmmo = srvAmmo -- the magazine is full the moment the server reload ends (no stale low count for a frame)
			S.ammo = predAmmo
		end
		if def then
			emit(if reloading then "weapon_reload_start" else "weapon_reload_end", { weapon = def.id, seconds = if reloading then ru - now() else nil })
		end
	end
	-- specialization
	local slot = S.slots[1]
	local specState = player:GetAttribute("CC_SpecState") or ""
	slot.id, slot.name, slot.maxStock, slot.stock = kit.spec, string.upper(ClassKit.Names[kit.spec]), nil, nil
	if kit.spec == "grapple" then
		local r = (player:GetAttribute("MF_GrappleReadyAt") or 0) - now()
		slot.state = if r >= 100 then "active" elseif r > 0 then "cooldown" else "ready"
		slot.seconds = if r > 0 and r < 100 then r else nil
		slot.frac = if r > 0 and r < 100 then 1 - r / 7.5 else 1
		slot.text = if r >= 100 then "ATTACHED" elseif r > 0 then "" else "READY"
	elseif kit.spec == "shockwave" and player:GetAttribute("CC_SpecCharges") ~= nil then
		-- v2: charges (pips) + the time to the next charge
		local ch = player:GetAttribute("CC_SpecCharges") or 0
		local left = (player:GetAttribute("CC_SpecNextAt") or 0) - now()
		local cooling = left > 0 and left < 100
		slot.maxStock, slot.stock = math.floor(ClassKit.Shockwave.Charges + 0.5), ch
		slot.state = if swHold then "active" elseif ch > 0 then "ready" else "cooldown"
		slot.seconds = if cooling then left else nil
		slot.frac = if cooling then 1 - left / ClassKit.Shockwave.Cooldown else 1
		slot.text = if swHold then (if os.clock() - swHold >= ClassKit.Shockwave.EmpowerSeconds then "EMPOWERED" else "HOLD") elseif ch > 0 then "READY" else ""
	else
		local ra = player:GetAttribute("CC_SpecReadyAt") or 0
		local cd = if kit.spec == "shockwave" then ClassKit.Shockwave.Cooldown else ClassKit.Rampage.Cooldown
		local left = ra - now()
		local cooling = left > 0 and left < 100
		slot.state = if specState ~= "" then "active" elseif cooling then "cooldown" else "ready"
		slot.seconds = if cooling and specState == "" then left else nil
		slot.frac = if cooling then 1 - left / cd else 1
		slot.text = if specState ~= "" then string.upper(specState) elseif cooling then "" else "READY"
		if kit.spec == "rampage" and specState == "charge" then
			slot.text = "Q: SLAM"
		end
	end
	OC.Tile(slot, kit) -- Overclock: enhanced ability name, both grapple charges
	if dis then
		slot.state, slot.text = "blocked", "BLOCKED"
	end
	-- gadgets
	for g = 1, 2 do
		local b = S.slots[g + 1]
		local id = kit.gadgets[g]
		b.id, b.name = id, string.upper(ClassKit.Names[id])
		local stock = player:GetAttribute("CC_G" .. g .. "Stock") or 0
		local placed = player:GetAttribute("CC_G" .. g .. "Placed") or 0
		local ready = player:GetAttribute("CC_G" .. g .. "Ready") or 0
		local regen = player:GetAttribute("CC_G" .. g .. "Regen") or 0
		if id == "remote_det" or id == "explosive_mine" or id == "jump_pad" or id == "tracking_grenade" then
			local cfg = if id == "remote_det" then ClassKit.RemoteDet elseif id == "explosive_mine" then ClassKit.Mine elseif id == "jump_pad" then ClassKit.JumpPad else ClassKit.Tracking
			local left = regen - now()
			local max = math.floor(cfg.Stock + 0.5)
			b.maxStock, b.stock = max, stock
			b.state = if stock > 0 then "ready" else "empty"
			-- owner 2026-12-12: the recharge shows whenever a charge is missing (not only at zero), until all are back
			b.seconds = if stock < max and left > 0 then left else nil
			b.frac = if stock < max and left > 0 then 1 - left / cfg.Regen else 1
			if id == "remote_det" then
				b.text = if placed > 0 then string.format("%d SET · HOLD", placed) elseif stock > 0 then "READY" else ""
				if placed > 0 and stock <= 0 then
					b.state = "active" -- nothing left to throw, but the placed charges can still be detonated
				end
			elseif id == "explosive_mine" then
				b.text = if placed > 0 then string.format("%d ARMED", placed) elseif stock > 0 then "READY" else ""
			else
				b.text = if stock > 0 then "READY" elseif placed > 0 then "PLACED" else ""
			end
		else
			local cfg = GADGET_CFG[id]
			local left = ready - now()
			b.maxStock, b.stock = nil, nil
			b.state = if left > 0 then "cooldown" else "ready"
			b.seconds = if left > 0 then left else nil
			b.frac = if left > 0 and cfg then 1 - left / cfg.Cooldown else 1
			b.text = if left > 0 then (if placed > 0 then "PLACED" else "") elseif placed > 0 then "PLACED" else "READY"
		end
		if dis then
			b.state, b.text = "blocked", "BLOCKED"
		end
	end
	-- status line
	local imm = c:GetAttribute("CC_ImmuneUntil") or 0
	if dis then
		S.statusText = string.format("DISRUPTED %.1f", (c:GetAttribute("CC_DisruptUntil") or 0) - now())
	elseif now() < imm then
		S.statusText = "DAMAGE IMMUNE"
	else
		S.statusText = ""
	end
	-- crosshair: tick gap from the weapon's current spread estimate (degrees -> pixels)
	-- v1.1: hidden while aiming down the FP sight (the sight is the reticle; the hip ticks overlapped it)
	S.crossVisible = not (def and def.recoil.model and adsW > 0.6 and player.CameraMode == Enum.CameraMode.LockFirstPerson)
	if def then
		local _, h2, root = char()
		local v = root and root.AssemblyLinearVelocity or Vector3.zero
		local cone = ClassKit.Spread(def, ads and adsW > 0.6, Vector3.new(v.X, 0, v.Z).Magnitude, h2 and h2.FloorMaterial == Enum.Material.Air, 0)
		local cam = workspace.CurrentCamera
		S.crossGap = math.tan(math.rad(cone)) / math.tan(math.rad(cam.FieldOfView / 2)) * (cam.ViewportSize.Y / 2)
	end
	HUD.Update(S, dt)
	-- reveal highlights expire
	for m, r in reveals do
		if now() > r.untilT or not m.Parent then
			r.hl:Destroy()
			reveals[m] = nil
		end
	end
	-- disrupted characters (everyone sees the status)
	local list = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(list, p.Character)
		end
	end
	local yard = workspace:FindFirstChild("CoreRoundYard")
	local dum = yard and yard:FindFirstChild("Dummies")
	if dum then
		for _, m in dum:GetChildren() do
			table.insert(list, m)
		end
	end
	local seen = {}
	for _, m in list do
		local u = m:GetAttribute("CC_DisruptUntil")
		local hu = m:GetAttribute("CC_HeldUntil") -- Nullifier: its own red glow (stun_darts fx) replaces the purple one
		if typeof(u) == "number" and now() < u and not (typeof(hu) == "number" and now() < hu) then
			seen[m] = true
			if not statusHl[m] then
				local hl = Instance.new("Highlight")
				hl.FillColor = Color3.fromRGB(190, 120, 255)
				hl.FillTransparency = 0.55
				hl.OutlineColor = Color3.fromRGB(230, 200, 255)
				hl.DepthMode = Enum.HighlightDepthMode.Occluded
				hl.Adornee = m
				hl.Parent = HUD.WorldGui()
				statusHl[m] = hl
			end
		end
	end
	for m, hl in statusHl do
		if not seen[m] then
			hl:Destroy()
			statusHl[m] = nil
		end
	end
end

local blinkT = 0
local function gadgetVisuals()
	local folder = workspace:FindFirstChild("CC_Gadgets")
	if not folder then
		return
	end
	local t = now()
	for _, p in folder:GetChildren() do
		local light = p:FindFirstChild("Light") or p:FindFirstChild("Ring")
		if light and light:IsA("BasePart") then
			local armAt = p:GetAttribute("CC_ArmAt") or 0
			local trig = p:GetAttribute("CC_TriggerAt")
			if trig then
				light.Transparency = if math.floor(t * 16) % 2 == 0 then 0 else 0.8
			elseif t < armAt then
				light.Transparency = if math.floor(t * 6) % 2 == 0 then 0 else 0.7 -- arming: slow blink
			else
				light.Transparency = if p:GetAttribute("CC_Kind") == "explosive_mine" then (if math.floor(t * 1.5) % 2 == 0 then 0 else 0.5) else 0
			end
		end
	end
end

---------------------------------------------------------------------------------------------------------- start
function C.Start(deps)
	d = deps
	Fx = deps.fx
	Movement = deps.movement
	CombatFxDefault.Start({ fx = Fx, shake = function(a)
		C.Shake(a)
	end })
	HUD.Start({ emit = emit })
	OC.Start({ send = deps.send, aim = aim, movement = Movement, fx = Fx, shake = C.Shake, kit = C.Kit, disrupted = function()
		return (disrupted())
	end, held = held, groundHeight = groundHeight, rebase = deps.rebase })
	Movement.SetCombatHooks({
		adsFov = function(): number?
			local def = weaponDef()
			if ads and def and C.Kit() then
				return def.ads.fov
			end
			return nil
		end,
		burstEnd = function(kind: string, reason: string, n: number)
			if kind == "rampage" then
				d.send("cc_spec_end", { n = n, why = reason })
			end
		end,
		breakable = function(inst: Instance): boolean
			if inst:GetAttribute("CC_Kind") ~= nil and inst:GetAttribute("CC_State") ~= "broken" and inst:GetAttribute("CC_Id") == nil then
				return true
			end
			-- v1 solo test fix: a Rampage also drives THROUGH characters (dummies / players); the server applies the hit and
			-- the knockback, so the charge must not end on contact like a dash into a wall
			local m = inst:FindFirstAncestorOfClass("Model")
			local isChar = m ~= nil and m ~= player.Character and (m:GetAttribute("CR_Dummy") == true or m:FindFirstChildOfClass("Humanoid") ~= nil)
			if isChar and Movement.State() == "rampage" then
				-- v1.1 (re-run of the relocated course): the charge still pushed against the body for ~0.2 s until the
				-- server's knock moved it aside, losing ~7 studs of reach per contact. Locally (this client only, not
				-- replicated) the hit body stops colliding for 0.6 s so the charge drives through it.
				ghost(m)
			end
			return isChar
		end,
	})
	-- weapon input (one priority above the movement map; fire / ADS / reload only while a kit weapon is held)
	local PRIORITY = Enum.ContextActionPriority.High.Value + 11
	ContextActionService:BindActionAtPriority("CC_Fire", function(_, state)
		if not weaponDef() then
			return Enum.ContextActionResult.Pass
		end
		if equipped then
			trigger = false
			useEquipped(false, state == Enum.UserInputState.Begin)
			return Enum.ContextActionResult.Pass
		end
		trigger = state == Enum.UserInputState.Begin
		if trigger then
			tryFire()
		end
		return Enum.ContextActionResult.Pass -- the camera / aim lock still sees the mouse
	end, false, PRIORITY, Enum.UserInputType.MouseButton1, Enum.KeyCode.ButtonR2)
	ContextActionService:BindActionAtPriority("CC_Ads", function(_, state)
		if not weaponDef() then
			return Enum.ContextActionResult.Pass
		end
		if equipped then
			useEquipped(true, state == Enum.UserInputState.Begin)
			return Enum.ContextActionResult.Pass
		end
		setAds(state == Enum.UserInputState.Begin)
		return Enum.ContextActionResult.Pass
	end, false, PRIORITY, Enum.UserInputType.MouseButton2, Enum.KeyCode.ButtonL2)
	-- Combat Dev: 1 = back to the gun (put the equipped gadget away)
	ContextActionService:BindActionAtPriority("CC_Primary", function(_, state)
		if state == Enum.UserInputState.Begin and equipped then
			C.Unequip()
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end, false, PRIORITY, Enum.KeyCode.One)
	ContextActionService:BindActionAtPriority("CC_Reload", function(_, state)
		if state == Enum.UserInputState.Begin and weaponDef() and not equipped then
			requestReload() -- the reload sound follows the server reload start (hook weapon_reload_start)
		end
		return Enum.ContextActionResult.Sink
	end, false, PRIORITY, Enum.KeyCode.R, Enum.KeyCode.ButtonY)
	UserInputService.WindowFocusReleased:Connect(function()
		trigger = false
		setAds(false)
	end)
	-- First-Person Animation Foundation v1: B cycles the view-model composition preset (owner comparison, local only)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.B and VM and weaponDef() then
			d.toast("View preset: " .. VM.Preset(nil))
		end
	end)
	-- v1.2 fix (leftover test): dying while ADS kept the ADS zoom, the held trigger and the first-person proxy on
	-- screen for the whole respawn wait. Death now ends them at once, like a class switch does.
	local function onDeath(c: Model)
		local h = c:WaitForChild("Humanoid", 5)
		if h and h:IsA("Humanoid") then
			h.Died:Connect(function()
				trigger = false
				setAds(false)
				recoilClear()
			end)
		end
	end
	if player.Character then
		task.spawn(onDeath, player.Character)
	end
	player.CharacterAdded:Connect(function(c)
		trigger = false
		reloadPend = 0
		setAds(false) -- respawn never starts aimed (the server Reset also clears its ads)
		recoilClear()
		task.spawn(onDeath, c)
	end)
	-- v1.1: a class / weapon switch ends the spray: no carried climb, kick or proxy jolt into the new weapon
	player:GetAttributeChangedSignal("CC_Weapon"):Connect(function()
		trigger = false
		recoilClear()
		-- switch: the old weapon's reload is cancelled by the server; the new one cannot aim until equipped
		reloadPend = 0
		local nd = weaponDef()
		equipUntilC = os.clock() + (if nd then nd.equipSeconds or 0 else 0)
		refreshAds()
		local w = player:GetAttribute("CC_Weapon")
		if w then
			emit("weapon_equip", { weapon = w })
		end
	end)
	VM = require(script.Parent:WaitForChild("CCViewModel"))
	VM.Start({
		weaponDef = weaponDef,
		kit = C.Kit,
		adsW = function()
			return adsW
		end,
		-- Combat Dev (equipped gadgets): what is held; whether a remote charge is in hand to throw
		equipped = function()
			return equippedId()
		end,
		detReady = function()
			return equippedId() == "remote_det" and gattr(equipped :: number, "Stock") > 0 and os.clock() - detThrowT > 0.35
		end,
		firing = function()
			return trigger and os.clock() - lastShotT < 0.2
		end,
		moveState = function()
			return Movement.State()
		end,
		-- Weapon Integration v1: reload progress 0..1 (nil when not reloading), from the server's CC_ReloadUntil
		reload = function()
			local def = weaponDef()
			local ru = player:GetAttribute("CC_ReloadUntil") or 0
			if not def or now() >= ru then
				return nil
			end
			return math.clamp(1 - (ru - now()) / def.reload, 0, 1)
		end,
	})
	-- recoil overlay (Combat Lab order: undo last frame's kick, apply the climb before the camera, kick after it)
	RunService:BindToRenderStep("CC_RecoilPre", Enum.RenderPriority.Camera.Value - 1, function()
		local cam = workspace.CurrentCamera
		cam.CFrame = cam.CFrame * applied:Inverse()
		applied = CFrame.new()
		-- v1.3 compensation: camera movement since the end of the last pre-step is the player's (mouse / camera module);
		-- movement against the owed direction cancels that much owed recoil
		if rc.compensate and lastP and (owedP > 0 or owedY ~= 0) then
			local p, y = cam.CFrame:ToOrientation()
			local dp = math.deg(p - lastP)
			local dy = math.deg((y - lastY + math.pi) % (2 * math.pi) - math.pi)
			if dp < 0 and owedP > 0 then
				owedP = math.max(0, owedP + dp)
			end
			if owedY > 0 and dy < 0 then
				owedY = math.max(0, owedY + dy)
			elseif owedY < 0 and dy > 0 then
				owedY = math.min(0, owedY + dy)
			end
		end
		if pendP ~= 0 or pendY ~= 0 then
			cam.CFrame = cam.CFrame * CFrame.Angles(math.rad(pendP), 0, 0)
			cam.CFrame = CFrame.Angles(0, math.rad(pendY), 0) * (cam.CFrame - cam.CFrame.Position) + cam.CFrame.Position
			pendP, pendY = 0, 0
		end
		local t = os.clock()
		if (owedP > 0 or owedY ~= 0) and t - lastShotT > rc.recoverDelay then
			-- one step along the owed (pitch, yaw) vector; with owedY = 0 this is the original pitch-only recovery
			local mag = math.sqrt(owedP * owedP + owedY * owedY)
			local len = math.min(mag, rc.recoverRate * (t - (lastRecT or t)))
			if len > 0 and mag > 0 then
				local sp, sy = owedP * len / mag, owedY * len / mag
				owedP -= sp
				owedY -= sy
				cam.CFrame = cam.CFrame * CFrame.Angles(math.rad(-sp), 0, 0)
				if sy ~= 0 then
					cam.CFrame = CFrame.Angles(0, math.rad(-sy), 0) * (cam.CFrame - cam.CFrame.Position) + cam.CFrame.Position
				end
			end
		end
		lastRecT = t
		lastP, lastY = cam.CFrame:ToOrientation()
	end)
	RunService:BindToRenderStep("CC_Recoil", Enum.RenderPriority.Camera.Value + 2, function(dt)
		local w = math.max(1, rc.returnRate)
		local n = math.max(1, math.ceil(dt * 240))
		local h = dt / n
		for _ = 1, n do
			velP += (-w * w * offP - 2 * w * velP) * h
			offP += velP * h
			velY += (-w * w * offY - 2 * w * velY) * h
			offY += velY * h
		end
		if math.abs(offP) < 1e-4 and math.abs(velP) < 1e-3 then
			offP, velP = 0, 0
		end
		-- v1.1: Lab overlay cap (kick never exceeds max; yaw within +-max/2)
		local cap = rc.max or 99
		offP = math.clamp(offP, -cap, cap)
		offY = math.clamp(offY, -cap / 2, cap / 2)
		local sx, sy = 0, 0
		if shakeAmt > 0 then
			sx, sy = (math.random() - 0.5) * shakeAmt, (math.random() - 0.5) * shakeAmt
			shakeAmt = math.max(0, shakeAmt - dt * 3)
		end
		applied = CFrame.Angles(math.rad(offP + sy), math.rad(offY + sx), 0)
		local cam = workspace.CurrentCamera
		cam.CFrame = cam.CFrame * applied
		refreshAds()
		local def = weaponDef()
		local want = if ads then 1 else 0
		local secs = def and ClassKit.AdsSeconds(def) or 0.12
		adsW += math.clamp(want - adsW, -dt / math.max(0.04, secs * 0.65), dt / math.max(0.05, secs))
	end)
	RunService.Heartbeat:Connect(function(dt)
		holdStep()
		equipStep()
		if trigger and not equipped then
			tryFire()
		end
		padCheck()
		if next(ghosted) then
			unghost(false)
		end
		blinkT += dt
		if blinkT > 0.08 then
			blinkT = 0
			gadgetVisuals()
			CombatFx.SetQuality(if Fx.Reduced then "low" else "high")
		end
		updateHud(dt)
	end)
	print("[ClassCombat] client running")
end

function C.OnEvent(kind: string, e)
	if string.sub(kind, 1, 3) == "cc_" then
		onEvent(kind, e)
		return true
	end
	return false
end

-- v1.3 gunplay lab (CCGunLab): read-only state + an optional event hook ("shot" / "hit"); no outcome is decided here
C.LabHook = nil :: ((string, any) -> ())?
function C.LabState()
	return { def = weaponDef(), ads = ads, adsW = adsW, trigger = trigger, vm = VM, owed = owedP, owedY = owedY, patIndex = patIndex }
end
C.RecoilClear = function()
	recoilClear()
end

-- Studio-only scripted tests
local recoilOriginal = {}
function C.GhostCount(): number
	local n = 0
	for _ in ghosted do
		n += 1
	end
	return n
end
function C.Test(op: string, a, b)
	if op == "Aim" then
		aimOverride = if typeof(a) == "Vector3" then a.Unit else nil
		return true
	elseif op == "Trigger" then
		trigger = a == true
		if trigger then
			tryFire()
		end
		return true
	elseif op == "Ads" then
		setAds(a == true)
		return ads -- effective state (false while reloading / equipping even when held)
	elseif op == "OC" then -- Killstreak & Overclock: a = op, b = argument
		return OC.Test(a, b)
	elseif op == "Ability" then
		return C.Ability()
	elseif op == "AbilityUp" then
		C.AbilityUp()
		return true
	elseif op == "Use" then -- Combat Dev: a = "fire" | "alt", b = down (default true)
		useEquipped(a == "alt", b ~= false)
		return equippedId() or "none"
	elseif op == "Equipped" then
		local clip, t
		if VM then
			clip, t = VM.Held()
		end
		return { id = equippedId(), slot = equipped, clip = clip, t = t, adsW = adsW }
	elseif op == "Gadget" then
		local r = C.Gadget(a, true)
		if b ~= nil then
			if b > 0 then
				gDown[a] = os.clock() - b
			end
			r = C.Gadget(a, false)
		end
		return r
	elseif op == "State" then
		local def = weaponDef()
		local cam = workspace.CurrentCamera
		local x, y, _ = cam.CFrame:ToOrientation()
		return { weapon = def and def.id, predAmmo = predAmmo, ammo = player:GetAttribute("CC_Ammo"), ads = ads, adsW = adsW, pitch = math.deg(x), yaw = math.deg(y), fov = cam.FieldOfView, patIndex = patIndex, owed = owedP, kickP = offP, kickY = offY, vm = VM and VM.State(), move = Movement.State() }
	elseif op == "Recoil" then -- v1.1 A/B: swap a weapon's recoil table (a = weapon id, b = table; nil b restores)
		local w = ClassKit.Weapons[a]
		if not w then
			return "no weapon"
		end
		recoilOriginal[a] = recoilOriginal[a] or w.recoil
		w.recoil = if type(b) == "table" then b else recoilOriginal[a]
		recoilClear()
		return w.recoil == recoilOriginal[a] and "v1.1" or "swapped"
	elseif op == "VMSet" then -- Weapon Integration v1 test hook: set a first-person presentation number, e.g. "Pose.smg.hip"
		local t = VM.Real
		local keys = string.split(a, ".")
		for i = 1, #keys - 1 do
			t = t[tonumber(keys[i]) or keys[i]]
		end
		t[tonumber(keys[#keys]) or keys[#keys]] = b
		return true
	elseif op == "Present" then -- First-Person Animation Foundation v1 test hooks
		return VM.Present(a, b)
	elseif op == "Preset" then
		return VM.Preset(a)
	elseif op == "Cosmetics" then
		VM.Cosmetics(a)
		return true
	elseif op == "VMCost" then
		return VM.Real.Cost()
	elseif op == "VMState" then
		return VM.State()
	elseif op == "VMCoverage" then
		return VM.Coverage(a, b)
	elseif op == "Hud" then
		local snap = HUD.Snapshot()
		local n = 0
		for _ in reveals do
			n += 1
		end
		snap.reveals = n
		return snap
	elseif op == "HudOpt" then -- presentation options: a = name, b = value
		if HUD.Opt[a] ~= nil then
			HUD.Opt[a] = b
		end
		return HUD.Opt
	elseif op == "FxTrace" then -- a = true: record hook names fired since the last call (Studio checks)
		if a == true and not CombatFx.Trace then
			C._trace = {}
			CombatFx.Trace = function(name)
				C._trace[name] = (C._trace[name] or 0) + 1
			end
		end
		local out = C._trace or {}
		C._trace = {}
		return out
	end
	return "unknown"
end

return C
