--!nonstrict
-- FPWeaponView (First-Person Animation Foundation v1, client, FIRST PERSON ONLY, presentation only): draws the
-- finished weapon models (Kestrel / Sextant / Bastion) and the local arms, driven by the animation framework.
--   FPAnimConfig   all data (weapon tables, clips, hand poses, presets)      FPAnimator   action states + clip sampling
--   FPRig          articulated arms / hands / gadget proxies (native parts)  this file    layers -> transforms
--   * Nothing here is authoritative: the server never sees these parts; they do not collide and are not queried.
--   * Movement state comes from MoveEvents only; nothing here moves the character (it is not a movement controller).
--   * Writes its own parts' CFrames after the camera update (Camera + 4); never writes the camera.
--   * Weapon geometry comes from WeaponModelData (handoff attachments); nothing is estimated from mesh bounds.
-- Layers, in order: base pose (hip <-> ADS) -> locomotion (idle, walk, sprint, crouch, slide, air, landing, look
-- sway, strafe lean; procedural) -> reload clip -> action clips (equip, gadget, ability) -> recoil springs -> moving
-- weapon parts -> hands (sockets + finger poses) -> arms (two-bone solve).
-- Reset rules: death, respawn, class / weapon change, camera replacement and returning to first person all clear the
-- animator and springs and start from an equip; nothing can stay frozen or half-played.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CoreRound = ReplicatedStorage:WaitForChild("WORLD_EXE"):WaitForChild("CoreRound")
local Data = require(CoreRound:WaitForChild("WeaponModelData"))
local CoreConfig = require(CoreRound:WaitForChild("CoreConfig"))
local Equipment = require(CoreRound:WaitForChild("Equipment"))
local MoveEvents = require(script.Parent:WaitForChild("MoveEvents"))
local Cfg = require(script.Parent:WaitForChild("FPAnimConfig"))
local Anim = require(script.Parent:WaitForChild("FPAnimator"))
local Rig = require(script.Parent:WaitForChild("FPRig"))
local FPHand = require(script.Parent:WaitForChild("FPHand"))
local Fx = require(script.Parent:WaitForChild("Fx"))

local V = {}
local player = Players.LocalPlayer
local d -- deps from CCClient: weaponDef, kit, adsW, firing, reload, moveState
V.Tune = nil -- shared with the proxy (set by the facade): kick, roll multipliers; arms (0 / 1)
V.Cfg, V.Anim, V.Rig = Cfg, Anim, Rig
V.Pose = Cfg.Weapons -- old name (test hooks)

V.PresetName = Cfg.DefaultPreset
V.Lens = Cfg.Presets[Cfg.DefaultPreset].lens -- width / height factor of the first-person copy (1 = true size)
V.DotSize = 0.009 -- studs (about 0.4 deg at the ADS eye distance); the first-person dot uses V.DotDeg instead
V.DotDeg = 0.8 -- first-person dot angular size (deg): constant on screen whatever the per-gun eye distance
V.DotRim = 2.0 -- dark outline diameter / dot diameter (readability on bright backgrounds)
V.DebugEye = nil :: CFrame?
V.DebugReload = nil :: number?
V.Motion = 1 -- extra multiplier on procedural motion (bob, sway, landing); Reduced Effects uses 0.35 on top
local lensBuilt = 0
local function lens(v: Vector3): Vector3
	return Vector3.new(v.X * V.Lens, v.Y * V.Lens, v.Z)
end
local NO_TUNE = {}
V.AdsTune = {} -- test hook: per-model ADS overrides { eye, dotEye } keyed by data.id
local KICK_SCALE = 0.42 -- the proxy's part scale: keeps the recoil.model numbers at the play-tested screen size

local SOUND = { mag_out = { "empty", 0.7 }, mag_in = { "reload", 0.85 }, charge = { "reload", 1.35 }, equip = { "catch", 1.2 }, throw = { "throw", 1 }, place = { "place", 1 }, beep = { "beep", 1 } }

local model, body, current
-- Weapon Stage C: resolved equipment (Equipment.Resolve) and the fitted sight, rebuilt when the preference changes
local res, sightKey, reticle = nil, nil, nil
local sightAimW: Vector3?, reticleW: Vector3?, eyeRelief: number? = nil, nil, nil
local joints = {} -- name -> { j = joint, c0 = base C0 }
local rearIron = {} -- Stage C rear iron sight parts (ghosted while aiming, per-model AdsTune rearFade)
local shown = false
local rigFor, camFor = nil, nil
local wasFirstPerson = false
local needEquip = true

-- springs (critically damped, sub-stepped): recoil z / x / pitch / roll, landing dip, roll impulse
local s = { z = 0, vz = 0, x = 0, vx = 0, p = 0, vp = 0, r = 0, vr = 0, dip = 0, vdip = 0, tilt = 0, vtilt = 0 }
local rate = 18
local shotSide, shotN = 1, 0
local swayT, swayW = 0, 0
local wSprint, wSlide, wCrouch, wTrig, airY, lean = 0, 0, 0, 1, 0, 0
local adsBank = 0 -- ADS movement tilt, degrees (smoothed)
local TILT_MUL = { smg = "MulSmg", ar = "MulAr", lmg = "MulLmg", rpg = "MulRpg" }
local bobT, idleT = 0, 0
local lagX, lagY = 0, 0
local lastLook: Vector3? = nil
local beltT, lastShotT = 0, -10
local loco = "idle"
local propTip: Vector3? = nil
local frameMs, frameN = 0, 0

function V.Available(): boolean
	return ReplicatedStorage:FindFirstChild("WeaponModels") ~= nil
end

local function build(id: string): boolean
	if model then
		model:Destroy()
		model = nil
	end
	current = id
	joints = {}
	rearIron = {}
	local folder = ReplicatedStorage:FindFirstChild("WeaponModels")
	local prefs = Equipment.Prefs(player, id)
	res = Equipment.Resolve(id, prefs, folder)
	sightKey = Equipment.Key(prefs)
	sightAimW, reticleW, eyeRelief, reticle = nil, nil, nil, nil
	local src = res and folder:FindFirstChild(res.modelName)
	if not src then
		return false
	end
	model = src:Clone()
	model.Name = "FP_Weapon"
	body = model.PrimaryPart
	lensBuilt = V.Lens
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.Size = lens(p.Size)
			if p.Name == "SightDot" then
				-- the Sextant reticle: the supplied 0.024-stud dot covers a head at 25 studs once lens-scaled and bloomed;
				-- the first-person copy is drawn at V.DotSize instead (centre unchanged, so the alignment is unchanged)
				p.Size = Vector3.new(V.DotSize, V.DotSize, p.Size.Z)
			end
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.CastShadow = false
		elseif p:IsA("JointInstance") then
			-- v2 models keep the weapon frame (no rotation); Stage C models are turned 180 deg about Y, so the joint keeps
			-- its rotation (identity for v2) and only the offset is lensed
			p.C0 = p.C0.Rotation + lens(p.C0.Position)
			p.C1 = p.C1.Rotation + lens(p.C1.Position)
			if p:IsA("Motor6D") or not (p.Part1 and p.Part1:GetAttribute("JointGroup")) then
				joints[p.Name] = { j = p, c0 = p.C0, followers = {} }
			end
		elseif p:IsA("Attachment") then
			p.Position = lens(p.Position)
		end
	end
	-- Stage C: parts welded to a moving part's leader move and hide with it. Rear-sight parts ghost while aiming:
	-- "_IronRear_" parts, plus any part a model's ADS settings name in fadeParts (2026-12-11: the M249 rear sight is part
	-- of its top-cover mesh, so that whole mesh is the part that fades)
	local fadeNames = {}
	local tn0 = res.data and res.sight.kind ~= "optic" and (V.AdsTune[res.data.id] or res.data.ads)
	for _, n in (tn0 and tn0.fadeParts) or {} do
		fadeNames[n] = true
	end
	for _, p in model:GetDescendants() do
		local g = p:IsA("BasePart") and p:GetAttribute("JointGroup")
		if g and joints[g] and joints[g].j.Part1 ~= p then
			table.insert(joints[g].followers, p)
		end
		if p:IsA("BasePart") and (string.find(p.Name, "_IronRear_", 1, true) or fadeNames[p.Name]) then
			table.insert(rearIron, p)
		end
	end
	body.PivotOffset = body.PivotOffset.Rotation + lens(body.PivotOffset.Position)
	body.Anchored = true
	V.FitSight(prefs)
	return true
end

local function setShown(on: boolean)
	if on == shown then
		return
	end
	shown = on
	if model then
		model.Parent = if on then workspace.CurrentCamera else nil
	end
	Rig.SetShown(on and V.Tune.arms ~= 0)
	if not on then
		propTip = nil
	end
end

-- Weapon Stage C sight fitting (presentation only; the server never sees these parts).
-- Optic: iron parts hidden, sight parts (native placeholder) placed so SightBase = the model's SightMount; the ADS aim
-- point becomes SightMount + SightAim and the eye distance the sight's EyeRelief. Weapon frame -> body-local is
-- PivotOffset * lens(p): the pivot frame IS the weapon frame (pivot = GripR). Stage C fix 2026-12-11: the Stage C
-- bodies are turned 180 deg, so PivotOffset carries a rotation; the old Position-only mapping mirrored the optic back
-- toward the eye (lens 0.21 studs away instead of EyeRelief). No-op for the unrotated v2 models.
local function wToBody(p: Vector3): CFrame
	return body.PivotOffset * CFrame.new(lens(p))
end
function V.FitSight(prefs)
	if not (res and model) then
		return
	end
	local sight = res.sight
	if sight.kind ~= "optic" then
		return
	end
	local hide = {}
	for _, n in res.iron or {} do
		hide[n] = true
	end
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") and (hide[p.Name] or p:GetAttribute("HideWithOptic")) then
			p.Transparency = 1
		end
	end
	-- per-model optic riser (weapon studs, AdsTune / data.ads riser): lifts the optic so the gun's own iron sight,
	-- which is part of a body mesh and cannot be hidden on its own, sits under the window instead of inside it
	local tn = V.AdsTune[res.data.id] or res.data.ads or NO_TUNE
	local riser = tn.riser or 0
	local mount = res.mount + Vector3.new(0, riser, 0)
	if riser > 0 then
		local body0 = sight.parts[1]
		local rp = Instance.new("Part")
		rp.Name = "SightRiser"
		rp.Size = lens(Vector3.new(body0[2].X * 0.5, riser, body0[2].Z * 0.6))
		rp.Color, rp.Material = body0[4], Enum.Material.SmoothPlastic
		rp.CanCollide, rp.CanQuery, rp.CanTouch, rp.CastShadow, rp.Anchored = false, false, false, false, false
		local at = res.mount + Vector3.new(0, riser * 0.5, body0[3].Z)
		rp.CFrame = body.CFrame * wToBody(at)
		local w = Instance.new("Weld")
		w.Part0, w.Part1, w.C0 = body, rp, wToBody(at)
		w.Parent = rp
		rp.Parent = model
	end
	for _, spec in sight.parts do
		local p = Instance.new("Part")
		p.Name = spec[1]
		p.Size = lens(spec[2])
		p.Color, p.Material, p.Transparency = spec[4], Enum.Material[spec[5]], spec[6]
		p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow, p.Anchored = false, false, false, false, false
		p.CFrame = body.CFrame * wToBody(mount + spec[3])
		local w = Instance.new("Weld")
		w.Part0, w.Part1, w.C0 = body, p, wToBody(mount + spec[3])
		w.Parent = p
		p.Parent = model
	end
	sightAimW, reticleW, eyeRelief = mount + sight.SightAim, mount + sight.ReticleAnchor, sight.EyeRelief
	local dot = Instance.new("Part")
	dot.Name = "Reticle"
	dot.Shape = Enum.PartType.Ball
	dot.Size = Vector3.one * V.DotSize
	dot.Material = Enum.Material.Neon
	dot.Color = Equipment.Reticle.colours[prefs.colour] or Equipment.Reticle.colours.red
	-- 2026-12-11 review (readability on bright and dark): the core is near-opaque neon (glows on dark), and a thin dark
	-- rim sits just behind it so it still reads against bright sky / walls. The core keeps its V.DotDeg size meaning.
	dot.Transparency = 1 - math.clamp(0.8 * (Equipment.Reticle.brightness[prefs.bright] or 1), 0, 1)
	dot.CanCollide, dot.CanQuery, dot.CanTouch, dot.CastShadow, dot.Anchored = false, false, false, false, true
	dot.Parent = model
	local rim = Instance.new("Part")
	rim.Name = "ReticleRim"
	rim.Shape = Enum.PartType.Ball
	rim.Size = Vector3.one * V.DotSize
	rim.Material = Enum.Material.SmoothPlastic
	rim.Color = Color3.fromRGB(12, 12, 14)
	rim.CanCollide, rim.CanQuery, rim.CanTouch, rim.CastShadow, rim.Anchored = false, false, false, false, true
	rim.Transparency = 1
	rim.Parent = model
	reticle = { part = dot, rim = rim, alpha = dot.Transparency, rimAlpha = 0.15, window = sight.window }
end
-- The dot behaves like a red dot focused at infinity: it is drawn where the CAMERA CENTRE RAY crosses the lens plane,
-- and only while that point is inside the lens window. So when it is visible it is on the shot line (0 deg) through
-- movement, visual recoil and ADS blending; the window edge (not the dot) moves with the weapon. V.ReticleStat records
-- the last check for the test hook.
V.ReticleStat = nil
function V.PlaceReticle(camCF: CFrame)
	if not (reticle and reticleW and body) then
		return
	end
	local anchor = body.CFrame * wToBody(reticleW)
	local n = anchor.LookVector -- weapon -Z
	local o, dir = camCF.Position, camCF.LookVector
	local den = dir:Dot(n)
	local shown = false
	local off = math.huge
	if math.abs(den) > 1e-4 then
		local t = (anchor.Position - o):Dot(n) / den
		if t > 0 then
			local hit = o + dir * t
			off = (hit - anchor.Position).Magnitude
			if off <= reticle.window * V.Lens then
				local core = t * math.rad(V.DotDeg)
				local rimD = core * V.DotRim
				reticle.part.Size = Vector3.one * core
				reticle.part.CFrame = CFrame.new(hit - dir * (0.002 + core * 0.5))
				reticle.rim.Size = Vector3.one * rimD
				reticle.rim.CFrame = CFrame.new(hit + dir * (rimD * 0.5)) -- whole rim behind the core: never covers it
				shown = true
			end
		end
	end
	reticle.part.Transparency = if shown then reticle.alpha else 1
	reticle.rim.Transparency = if shown then reticle.rimAlpha else 1
	V.ReticleStat = { shown = shown, offCentre = off, lensWindow = reticle.window * V.Lens }
end

function V.Hide()
	setShown(false)
end

-- one shot: impulse into each spring (same model as the proxy)
function V.Shot(def)
	local m = def.recoil.model
	if not m then
		return
	end
	rate = m.rate or 18
	shotN += 1
	shotSide = -shotSide
	local e = math.exp(1)
	local ads = d.adsW() > 0.5
	-- Stage C sight review: per-model ADS scale for this VIEW-MODEL jolt only (camera recoil, spread and the shot are
	-- untouched), so the front sight / optic does not climb over the target during sustained fire
	local md = res and res.data
	local tn = md and (V.AdsTune[md.id] or md.ads)
	local k = (if ads then (m.adsScale or 0.8) * (tn and tn.adsKick or 1) else 1) * V.Tune.kick
	s.vz += m.back * k * rate * e
	s.vp += m.up * k * rate * e
	s.vr += shotSide * (m.roll or 0) * k * V.Tune.roll * rate * e
	local side = (m.side or 0) * (shotSide * 0.6 + math.sin(shotN * 0.9) * 0.4)
	s.vx += side * k * rate * e
	lastShotT = os.clock()
	beltT = 0.06
end

-- clear every transient: springs, weights, the animator. `equip` = start from an equip next frame.
function V.Reset(equip: boolean?)
	for key in s do
		s[key] = 0
	end
	shotN = 0
	if equip then
		Anim.Reset()
		wSprint, wSlide, wCrouch, airY, lean, lagX, lagY, swayW = 0, 0, 0, 0, 0, 0, 0, 0
		adsBank = 0
		lastLook = nil
		needEquip = true
	end
end

-- first-person cosmetics (gloves / sleeve / arm accessory ids from FPAnimConfig.Cosmetics, and optionally body = a
-- FPAnimConfig.Bodies name; nil = the class body and its default look). Presentation only. A future customization system calls this with the player's equipped pieces; nothing else
-- in the animation system changes.
V.Cosmetics = nil
function V.SetCosmetics(loadout)
	V.Cosmetics = loadout
end

-- composition preset (owner comparison): "A" | "B" | "C"; nil cycles
function V.Preset(name: string?): string
	if not name then
		local i = table.find(Cfg.PresetOrder, V.PresetName) or 0
		name = Cfg.PresetOrder[i % #Cfg.PresetOrder + 1]
	end
	local p = Cfg.Presets[name]
	if p then
		V.PresetName = name
		V.Lens = p.lens
	end
	return Cfg.Presets[V.PresetName].label
end

-- presentation hook for abilities and gadgets (called by CCClient / FPHand; never decides an outcome).
-- kind: "gadget" | "ability"; id: FPAnimConfig.Present key. Returns true when a clip started.
function V.Present(kind: string, id: string): boolean
	local name = Cfg.Present[kind] and Cfg.Present[kind][id]
	if not name or not shown then
		return false
	end
	return Anim.Play(kind, name, nil, id)
end

-- Combat Dev (equipped gadgets): the held clip was used / jump it to a hold; Held() = current clip name and time
function V.Spend()
	Anim.Spend()
end
function V.Seek(t: number)
	Anim.Seek(t)
end
function V.Held(): (string?, number?)
	local st = Anim.State()
	return st.clip, st.t
end

local function ease(a: number): number
	return a * a * (3 - 2 * a)
end
local function approach(cur: number, target: number, speed: number, dt: number): number
	return cur + (target - cur) * (1 - math.exp(-speed * dt))
end

-- scratch (no per-frame garbage that matters): joint offsets and blended finger poses
local jp, jr, jhide = {}, {}, {}
local function newPose()
	return { f = { { 0, 0, 0 }, { 0, 0, 0 }, { 0, 0, 0 }, { 0, 0, 0 } }, t = { 0, 0, 0, 0 }, sp = 0 }
end
local poseL, poseR, poseT = newPose(), newPose(), newPose()
local function mix(dst, a, b, t: number)
	for i = 1, 4 do
		local fa, fb, fd = a.f[i], b.f[i], dst.f[i]
		fd[1], fd[2], fd[3] = fa[1] + (fb[1] - fa[1]) * t, fa[2] + (fb[2] - fa[2]) * t, fa[3] + (fb[3] - fa[3]) * t
	end
	for i = 1, 4 do
		dst.t[i] = a.t[i] + (b.t[i] - a.t[i]) * t
	end
	dst.sp = a.sp + (b.sp - a.sp) * t
end

function V.Start(deps)
	d = deps
	Anim.Conditions.rampage = function()
		return d.moveState and d.moveState() == "rampage"
	end
	-- Combat Dev (equipped gadgets): CCClient reports what is held; det_ready = a remote charge is in hand to throw
	Anim.Conditions.equipped = function()
		return d.equipped ~= nil and d.equipped() ~= nil
	end
	Anim.Conditions.det_ready = function()
		return d.detReady ~= nil and d.detReady() == true
	end
	Anim.Conditions.grapple = function()
		return FPHand.Holding ~= nil and FPHand.Holding()
	end
	Anim.OnEvent = function(name)
		local snd = SOUND[name]
		if snd then
			Fx.Sound(snd[1], nil, snd[2])
		end
	end
	FPHand.OnThrow = function()
		V.Present("ability", "grapple")
	end
	MoveEvents.Connect(function(name, data)
		local cfg = current and Cfg.Weapons[current]
		local heavy = if cfg then cfg.weight else 1
		if name == "land" then
			local f = math.clamp((data.fallSpeed or 0) / 60, 0.15, 1)
			s.vdip -= f * 0.9 * (0.8 + 0.2 * heavy)
			s.vtilt += f * 0.5
		elseif name == "jump" then
			local slide = data.kind == "slide"
			s.vdip += if slide then 0.42 else 0.25
			s.vtilt -= if slide then 0.5 else 0.12
		elseif name == "slide_start" then
			s.vdip -= 0.22
			s.vtilt += 0.35
		end
	end)
	RunService:BindToRenderStep("FP_WeaponView", Enum.RenderPriority.Camera.Value + 4, function(dt)
		local t0 = os.clock()
		if V.Gate and not V.Gate() then
			setShown(false)
			return
		end
		local def = d.weaponDef()
		local c = player.Character
		local hum = c and c:FindFirstChildOfClass("Humanoid")
		local firstPerson = player.CameraMode == Enum.CameraMode.LockFirstPerson
		if not firstPerson or not def or not d.kit() or not hum or hum.Health <= 0 then
			if shown or wasFirstPerson then
				V.Reset(true) -- death / third person / no kit: next appearance starts clean, from an equip
			end
			wasFirstPerson = false
			setShown(false)
			FPHand.SetExternal(nil)
			return
		end
		wasFirstPerson = true
		local camObj = workspace.CurrentCamera
		if camFor ~= camObj then -- camera replaced: everything parented to the old one is gone or orphaned
			camFor = camObj
			setShown(false)
			if model then
				model:Destroy()
				model = nil
			end
			Rig.Destroy()
			V.Reset(true)
		end
		local pf = Equipment.Prefs(player, def.id)
		if current ~= def.id or not model or lensBuilt ~= V.Lens or sightKey ~= Equipment.Key(pf) then
			local sameWeapon = current == def.id and model ~= nil
			setShown(false)
			if not build(def.id) then
				return
			end
			if not sameWeapon then
				V.Reset(true)
			end
		end
		if rigFor ~= c then
			rigFor = c
			V.Reset(true)
		end
		local data = (res and res.data) or Data.ByWeapon[def.id]
		local cfg = Cfg.Weapons[def.id]
		local preset = Cfg.Presets[V.PresetName]
		Rig.Build((V.Cosmetics and V.Cosmetics.body) or data.class, V.Lens, V.Cosmetics)
		if needEquip then
			needEquip = false
			Anim.Reset()
			Anim.Play("equip", cfg.equipClip, cfg.equip)
		end

		local st = MoveEvents.State
		local firing = d.firing()
		local a = d.adsW()
		local L = V.Lens
		local motion = V.Motion * (if Fx.Reduced then 0.35 else 1)

		-- animator
		local rf = V.DebugReload or d.reload() -- DebugReload: test hook, freezes the reload clip at a time
		Anim.Step(dt, cfg.reload, rf, firing)
		local stow = Anim.Stow()
		local e = ease(a) * (1 - stow)

		-- springs
		local n = math.max(1, math.ceil(dt * 240))
		local h = dt / n
		local sr = cfg.settle
		for _ = 1, n do
			for _, key in { "z", "x", "p", "r" } do
				local v = "v" .. key
				s[v] += (-rate * rate * s[key] - 2 * rate * s[v]) * h
				s[key] += s[v] * h
			end
			s.vdip += (-sr * sr * s.dip - 2 * sr * s.vdip) * h
			s.dip += s.vdip * h
			s.vtilt += (-sr * sr * s.tilt - 2 * sr * s.vtilt) * h
			s.tilt += s.vtilt * h
		end

		-- locomotion layers (MoveEvents)
		local sprinting = st.sprinting and st.grounded and not st.sliding and st.speed > 12 and a < 0.05 and not firing and stow < 0.3
		local moving = st.grounded and not st.sliding and st.speed > 2
		loco = if st.sliding then "slide" elseif st.airborne then "air" elseif sprinting then "sprint" elseif st.crouching then "crouch" elseif moving then "walk" else "idle"
		wSprint = approach(wSprint, if sprinting then 1 else 0, if sprinting then 9 else 14, dt)
		wSlide = approach(wSlide, if st.sliding then 1 else 0, 10, dt)
		wCrouch = approach(wCrouch, if st.crouching and not st.sliding then 1 else 0, 9, dt)
		airY = approach(airY, if st.airborne then math.clamp(-st.vy * 0.0035, -0.07, 0.09) else 0, 8, dt)
		bobT += dt * (if moving then math.clamp(st.speed, 6, 24) * 0.55 else 0)
		idleT += dt
		local calm = 1 - 0.8 * e
		local bobA = cfg.bob * (if moving then math.clamp(st.speed / 18, 0.3, 1.3) else 0) * (1 + 1.1 * wSprint) * calm * motion
		local bobX, bobY = math.sin(bobT) * bobA, -math.abs(math.cos(bobT)) * bobA * 0.8
		local bobRoll = math.sin(bobT) * bobA * 70 -- degrees
		local bobYaw = math.cos(bobT) * bobA * 110 * wSprint
		local breathe = math.sin(idleT * 1.7) * 0.0035 * calm * motion
		-- strafe lean from the input direction (read only)
		local md = hum.MoveDirection
		local camCF = camObj.CFrame
		if V.DebugEye then
			camCF *= V.DebugEye -- test hook: draw the view model for a virtual eye so it can be inspected from outside
		end
		local side = if md.Magnitude > 0.1 then camCF.RightVector:Dot(md) else 0
		lean = approach(lean, side * (if st.grounded then 1 else 0.4), 7, dt)
		-- ADS movement tilt target (owner 2026-12-12): strafe from the input direction; slide from the real horizontal
		-- travel direction relative to the camera (held while keys are released). Forward slides bank one fixed way; the
		-- lateral part only takes over once the slide is clearly sideways, so a forward slide never flips. Positive =
		-- top of the gun to the left.
		local tiltT, tiltMax, tiltRate = 0, 15, 9
		if CoreConfig.Tune("AdsTilt", "Enabled") >= 0.5 then
			local T = function(k) return CoreConfig.Tune("AdsTilt", k) end
			tiltMax, tiltRate = T("MaxDeg"), math.max(0.5, T("Response"))
			local strafeB = -side * T("StrafeDeg") * (if st.grounded then 1 else T("AirScale"))
			local slideB = 0
			local rp = hum.RootPart
			local hv = if rp then rp.AssemblyLinearVelocity * Vector3.new(1, 0, 1) else Vector3.zero
			local fl = camCF.LookVector * Vector3.new(1, 0, 1)
			if hv.Magnitude > 3 and fl.Magnitude > 0.05 then
				local u, f = hv.Unit, fl.Unit
				local r = Vector3.new(-f.Z, 0, f.X) -- camera right, flat
				local lat = u:Dot(r)
				local wl = math.clamp((math.abs(lat) - 0.25) / 0.35, 0, 1)
				wl = wl * wl * (3 - 2 * wl)
				local fwdB = T("SlideForwardDeg") * (if T("ForwardLeft") >= 0.5 then 1 else -1)
				slideB = fwdB * (1 - wl) - math.sign(lat) * T("SlideSideDeg") * math.abs(lat) * wl
			end
			tiltT = strafeB * (1 - wSlide) + slideB * wSlide
			tiltT = math.clamp(tiltT, -tiltMax, tiltMax)
		end
		adsBank = approach(adsBank, tiltT, tiltRate, dt)
		local function tiltMul(id: string): number
			local mk = TILT_MUL[id]
			return if mk then CoreConfig.Tune("AdsTilt", mk) else 1
		end

		-- look sway: the weapon trails the view, heavier weapons more, and banks into the turn
		local look = camCF.LookVector
		if lastLook and dt > 0 then
			local loc = camCF:VectorToObjectSpace(lastLook)
			local dyaw, dpitch = math.atan2(loc.X, -loc.Z), math.asin(math.clamp(loc.Y, -1, 1))
			lagX = approach(lagX, math.clamp(dyaw * cfg.lag * 0.6, -0.08, 0.08), 10, dt)
			lagY = approach(lagY, math.clamp(dpitch * cfg.lag * 0.6, -0.06, 0.06), 10, dt)
		end
		lastLook = look
		local lagK = (1 - 0.7 * e) * motion

		-- sustained-fire sway (LMG), as the proxy
		local m = def.recoil.model or {}
		swayW = math.clamp(swayW + (if firing then dt * 2 else -dt * 3), 0, 1)
		swayT += dt
		local swayX = (m.swayAmp or 0) * swayW * math.sin(swayT * math.pi * 2 * (m.swayHz or 1))
		local swayY = (m.swayAmp or 0) * 0.4 * swayW * math.sin(swayT * math.pi * 4 * (m.swayHz or 1))

		-- clips: weapon offset, moving parts
		local cp, cr = Vector3.zero, Vector3.zero
		table.clear(jp)
		table.clear(jr)
		table.clear(jhide)
		local propId = nil
		local propLoaded = true -- Stage C: false from the clip's prop.fire time (warhead gone)
		local shake = 0
		Anim.Layers(function(clip, t, w, rec)
			if clip.w then
				local k0, k1, al = Anim.Span(clip.w, t)
				cp += k0.p:Lerp(k1.p, al) * w
				cr += k0.r:Lerp(k1.r, al) * w
			end
			if clip.j then
				for name, track in clip.j do
					local k0, k1, al = Anim.Span(track, t)
					local scale = if name == "ChargingHandle" then cfg.chargeTravel else 1
					jp[name] = (jp[name] or Vector3.zero) + k0.p:Lerp(k1.p, al) * (w * scale)
					jr[name] = (jr[name] or Vector3.zero) + (k0.r or Vector3.zero):Lerp(k1.r or Vector3.zero, al) * w
					if w > 0.5 and ((k0.hide and k1.hide) or (k0 == k1 and k0.hide)) then
						jhide[name] = true
					end
				end
				if clip.follow then
					for name, src in clip.follow do
						jp[name], jr[name], jhide[name] = jp[src], jr[src], jhide[src]
					end
				end
			end
			if clip.prop and w > 0.5 and t >= clip.prop.from and t < clip.prop.to then
				propId = if clip.prop.id == "$gadget" then rec.id else clip.prop.id
				if clip.prop.fire == "spent" then
					propLoaded = not rec.spent -- Combat Dev: an equipped RPG shows its warhead until it is fired
				else
					propLoaded = not (clip.prop.fire and t >= clip.prop.fire)
				end
			end
			if clip.shake then
				shake = math.max(shake, clip.shake * w)
			end
		end)

		-- base pose: ADS puts AimSight on the view axis at the eye distance
		-- per-model ADS presentation (Stage C sight review 2026-12-11): data.ads from wc_31_hands.json, live override
		-- V.AdsTune[id] (test hook). eye = irons (behind AimSight), dotEye = optic (behind SightAim), drop = irons only:
		-- the view line is raised this far above AimSight (weapon studs) so the TOP of a solid front-sight block sits on
		-- the aim point and the target above it stays clear. Visual only: the shot is the camera ray.
		local tune = V.AdsTune[data.id] or data.ads or NO_TUNE
		local aim = lens((sightAimW or data.attachments.AimSight) + Vector3.new(0, if sightAimW then 0 else (tune.drop or 0), 0))
		local eyeD = if sightAimW then (tune.dotEye or eyeRelief) else (tune.eye or cfg.adsEye or data.eyeBehindAimSight)
		local adsGrip = Vector3.new(0, 0, -eyeD) - aim
		local hipW = 1 - e
		local sp, sl, cr2 = cfg.sprint, cfg.slide, cfg.crouch
		local hip = cfg.hip + preset.hip[def.id]
		local jitter = if shake > 0 then Vector3.new(math.noise(idleT * 23, 1), math.noise(idleT * 23, 7), 0) * shake * motion else Vector3.zero
		local gripPos = adsGrip
			+ hip * hipW
			+ sp.pos * wSprint * hipW
			+ sl.pos * wSlide * hipW
			+ cr2.pos * wCrouch * hipW
			+ Vector3.new(
				bobX + lagX * lagK - lean * 0.012 * hipW * motion,
				bobY + breathe + lagY * lagK + (airY + s.dip * 0.12) * (1 - 0.6 * e) * motion,
				0
			)
			+ cp
			+ jitter
		local yaw = (cfg.hipYaw + sp.yaw * wSprint + sl.yaw * wSlide + cr2.yaw * wCrouch) * hipW + cr.Y + (bobYaw - lagX * cfg.turn * 1.2 * lagK) * hipW
		local pitch = (sp.pitch * wSprint + sl.pitch * wSlide + cr2.pitch * wCrouch + s.dip * 6 * motion - airY * 55 * motion) * hipW + cr.X + lagY * cfg.turn * lagK * hipW
		local roll = (cfg.hipRoll + sp.roll * wSprint + sl.roll * wSlide + cr2.roll * wCrouch) * hipW
			+ cr.Z
			+ (bobRoll - lagX * cfg.turn * 2.2 * lagK - lean * 2.2 * motion + s.tilt * 14 * motion) * (1 - 0.75 * e)
		local poseRot = CFrame.Angles(0, math.rad(yaw), 0) * CFrame.Angles(math.rad(pitch), 0, 0) * CFrame.Angles(0, 0, math.rad(roll))
		-- recoil turns the weapon about the grip at the hip and about the sight when aiming (the sight stays centred)
		local pivotLocal = aim * e
		local kick = Vector3.new(s.x + swayX, swayY, s.z) * KICK_SCALE
		local gripLocal = CFrame.new(gripPos + kick)
			* poseRot
			* CFrame.new(pivotLocal)
			* CFrame.Angles(math.rad(s.p), 0, math.rad(s.r))
			* CFrame.new(-pivotLocal)
		-- ADS movement tilt: rolled about the camera's view axis (the aimed sight / optic lies on it, so the sight picture
		-- stays on the aim point; partial ADS fades it in). Weapon + arms only; the camera does not roll.
		local bankK = adsBank * tiltMul(def.id) * e * motion
		if bankK ~= 0 then
			gripLocal = CFrame.Angles(0, 0, math.rad(bankK)) * gripLocal
		end
		local grip = camCF * gripLocal

		setShown(true)
		model:PivotTo(grip)
		V.PlaceReticle(camCF)

		-- moving weapon parts (joint C0 offsets in the weapon frame, about the handoff pivots)
		local trigPull = os.clock() - lastShotT < 0.09
		for name, jn in joints do
			local p, r = jp[name], jr[name]
			local cf = jn.c0
			if p or r then
				p, r = p or Vector3.zero, r or Vector3.zero
				cf = cf * CFrame.new(lens(p)) * CFrame.Angles(math.rad(r.X), math.rad(r.Y), math.rad(r.Z))
			end
			if name == "Trigger" then
				cf = cf * CFrame.Angles(math.rad(if trigPull then -12 else 0), 0, 0)
			elseif name == "Belt" then
				-- cosmetic belt motion inside the handoff's tested envelope (+Y up to 0.025, Z +-0.006; never down or
				-- toward the receiver): shot rattle + a little carry bounce while moving
				beltT = math.max(0, beltT - dt)
				local k = beltT / 0.06
				local carry = (if moving then math.abs(math.sin(bobT)) * (0.004 + 0.006 * wSprint) else 0) + math.clamp(-s.dip * 0.05, 0, 0.008)
				local by = math.clamp(0.008 * k + carry * motion, 0, 0.025)
				local bz = math.clamp(0.004 * k * shotSide + math.sin(bobT) * 0.002 * (if moving then 1 else 0), -0.006, 0.006)
				cf = cf * CFrame.new(lens(Vector3.new(0, by, bz)))
			end
			jn.j.C0 = cf
			local part = jn.j.Part1
			if part then
				part.LocalTransparencyModifier = if jhide[name] then 1 else 0
			end
			for _, f in jn.followers or {} do
				f.LocalTransparencyModifier = if jhide[name] then 1 else 0
			end
		end
		-- Stage C sight review: the solid rear peep block hid the target, so it ghosts as the gun comes up (the front
		-- post tip stays the aiming point, on the same axis). rearFade 0..1 per model.
		local rf = (V.AdsTune[data.id] or data.ads or NO_TUNE).rearFade or 0
		for _, p in rearIron do
			p.LocalTransparencyModifier = rf * e
		end

		-- hands
		if V.Tune.arms ~= 0 then
			local glInv = gripLocal:Inverse()
			local rpgAim = if propId == "rpg" then ease(d.adsW()) else 0
			-- ADS movement tilt for the aimed RPG (its tube is placed from the camera, not the gun grip)
			local rpgRoll = CFrame.Angles(0, 0, math.rad(adsBank * tiltMul("rpg") * rpgAim * motion))
			local function socket(name: string): CFrame
				-- Stage C: a real model may override a hand socket's anchor offset (WeaponModelDataC hands)
				local spec = cfg[name]
				local ov = data.hands and data.hands[name]
				if ov and typeof(spec) == "table" then
					spec = { at = ov.at, cf = spec.cf.Rotation + (spec.cf.Position + ov.pos), follow = spec.follow }
				end
				if typeof(spec) == "CFrame" then
					return spec
				elseif spec then
					local base = data.attachments[spec.at] or (data.parts[spec.at] and data.parts[spec.at].pivot) or (cfg.extra and cfg.extra[spec.at]) or Vector3.zero
					local cf = spec.cf + base
					if spec.follow and jp[spec.follow] then
						cf += jp[spec.follow]
					end
					return cf
				end
				local cs = Cfg.CamSockets[name] or Cfg.CamSockets.low
				if name == "tube" and rpgAim > 0 then
					cs = rpgRoll * (cs + Rig.RpgAimShift * rpgAim) -- aimed RPG: the support hand stays under the raised tube
				end
				local q = glInv * cs
				local p = q.Position
				return q.Rotation + Vector3.new(p.X / L, p.Y / L, p.Z)
			end
			-- left: support hand, replaced by clip tracks
			local cfL = socket("supportL")
			mix(poseL, Cfg.Hands.support, Cfg.Hands.support, 0)
			Anim.Layers(function(clip, t, w)
				if clip.L and w > 0 then
					local k0, k1, al = Anim.Span(clip.L, t)
					local c0, c1 = socket(k0.s), socket(k1.s)
					if k0.lift then
						c0 *= CFrame.new(0, k0.lift, 0)
					end
					if k1.lift then
						c1 *= CFrame.new(0, k1.lift, 0)
					end
					local ew = ease(w)
					cfL = cfL:Lerp(c0:Lerp(c1, al), ew)
					mix(poseT, Cfg.Hands[k0.pose], Cfg.Hands[k1.pose], al)
					mix(poseL, poseL, poseT, ew)
				end
			end)
			-- right: on the grip; index on the trigger when the weapon is ready
			wTrig = approach(wTrig, if stow < 0.3 and wSprint < 0.5 then 1 else 0, 14, dt)
			mix(poseR, Cfg.Hands.gripSafe, Cfg.Hands.trigger, wTrig)
			if trigPull then
				poseR.f[1][2] += 12
				poseR.f[1][3] += 8
			end
			local _, handL = Rig.Hand("L", cfL, poseL, grip, L)
			local _, handR = Rig.Hand("R", cfg.gripR, poseR, grip, L)
			Rig.Arm("R", camCF * cfg.shoulderR, handR.Position, camCF:VectorToWorldSpace(Cfg.PoleR))
			Rig.Arm("L", camCF * cfg.shoulderL, handL.Position, camCF:VectorToWorldSpace(Cfg.PoleL))
			propTip = Rig.Prop(propId, handL, propLoaded, if rpgAim > 0 then camCF * rpgRoll else camCF, if propId == "rpg" then ease(d.adsW()) else 0)
			local st2 = Anim.State()
			FPHand.SetExternal(if st2.clip == "a_grapple" then handL * CFrame.new(0, -0.08, -0.22) else nil)
			Rig.SetShown(true)
			Rig.Flush()
		else
			Rig.SetShown(false)
			FPHand.SetExternal(nil)
			propTip = nil
		end
		frameMs += (os.clock() - t0) * 1000
		frameN += 1
	end)
end

-- where effects that leave "the weapon" start: a gadget proxy's tip while one is shown, otherwise the muzzle
function V.Muzzle(): Vector3?
	if not (shown and model and body) then
		return nil
	end
	if propTip then
		return propTip
	end
	local att = body:FindFirstChild("Muzzle")
	return att and att.WorldPosition
end

-- boxes for the screen-coverage measure (weapon parts + arms)
function V.Boxes()
	if not (shown and model) then
		return nil
	end
	local list = {}
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") and p.LocalTransparencyModifier < 1 then
			table.insert(list, { inv = p.CFrame:Inverse(), half = p.Size / 2 })
		end
	end
	if V.Tune.arms ~= 0 then
		Rig.Boxes(list)
	end
	return list
end

-- average script cost of this view per frame since the last call (milliseconds)
function V.Cost()
	local r = { ms = if frameN > 0 then frameMs / frameN else 0, frames = frameN }
	frameMs, frameN = 0, 0
	return r
end

function V.State()
	local sight, muzzle
	if shown and body then
		local cam = workspace.CurrentCamera
		local function scr(name)
			local att = body:FindFirstChild(name)
			if not att then
				return nil
			end
			local v = cam:WorldToViewportPoint(att.WorldPosition)
			return { x = v.X - cam.ViewportSize.X / 2, y = v.Y - cam.ViewportSize.Y / 2, depth = v.Z }
		end
		sight = scr("AimSight")
		muzzle = scr("Muzzle")
	end
	local an = Anim.State()
	return {
		z = s.z, x = s.x, p = s.p, r = s.r, sight = sight, front = nil, muzzle = muzzle, weapon = current, real = true, shown = shown,
		sprint = wSprint, slide = wSlide, crouch = wCrouch, arms = Rig.Count() > 0, rigParts = Rig.Count(),
		loco = loco, aim = if d and d.adsW() > 0.5 then "ads" else "hip", action = an.action, clip = an.clip, clipT = an.t,
		reload = an.reload, reloadT = an.reloadT, fading = an.fading, lastEnd = an.lastEnd, stow = Anim.Stow(),
		preset = V.PresetName, lens = V.Lens, prop = propTip ~= nil, bank = adsBank,
	}
end

return V
