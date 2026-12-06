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

local player = Players.LocalPlayer
local C = {}
local d -- deps: send, aimRay, movement, fx, toast, firstPerson
local Fx, Movement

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
local ads = false
local adsW = 0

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
local gui, hp, hpText, ammoText, nameText, specBox, gBoxes, status, hitMark, cross, feed, hurtFlash, reloadBar
local function mk(class, props, parent)
	local i = Instance.new(class)
	for k, v in props do
		i[k] = v
	end
	i.Parent = parent
	return i
end

local function box(name, x)
	local f = mk("Frame", { Name = name, Size = UDim2.fromOffset(118, 46), Position = UDim2.new(0.5, x, 1, -64), BackgroundColor3 = Color3.fromRGB(14, 18, 24), BackgroundTransparency = 0.25, BorderSizePixel = 0 }, gui)
	local fill = mk("Frame", { Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.fromRGB(70, 90, 110), BackgroundTransparency = 0.4, BorderSizePixel = 0 }, f)
	local key = mk("TextLabel", { Name = "Key", Size = UDim2.fromOffset(20, 16), Position = UDim2.fromOffset(4, 2), BackgroundTransparency = 1, TextColor3 = Color3.fromRGB(255, 220, 140), Font = Enum.Font.GothamBold, TextSize = 12, Text = "" }, f)
	local label = mk("TextLabel", { Name = "Label", Size = UDim2.new(1, -8, 0, 18), Position = UDim2.fromOffset(4, 4), BackgroundTransparency = 1, TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamBold, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right, Text = "" }, f)
	local sub = mk("TextLabel", { Name = "Sub", Size = UDim2.new(1, -8, 0, 18), Position = UDim2.fromOffset(4, 24), BackgroundTransparency = 1, TextColor3 = Color3.fromRGB(190, 220, 235), Font = Enum.Font.Code, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Right, Text = "" }, f)
	return { frame = f, fill = fill, key = key, label = label, sub = sub }
end

local function buildHud()
	gui = mk("ScreenGui", { Name = "CC_Hud", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 5 }, player:WaitForChild("PlayerGui"))
	local hpFrame = mk("Frame", { Size = UDim2.fromOffset(260, 16), Position = UDim2.new(0.5, -400, 1, -46), BackgroundColor3 = Color3.fromRGB(14, 18, 24), BackgroundTransparency = 0.2, BorderSizePixel = 0 }, gui)
	hp = mk("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(235, 235, 235), BorderSizePixel = 0 }, hpFrame)
	hpText = mk("TextLabel", { Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, -20), BackgroundTransparency = 1, TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamBold, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, Text = "" }, hpFrame)
	nameText = mk("TextLabel", { Size = UDim2.fromOffset(260, 18), Position = UDim2.new(0.5, -400, 1, -86), BackgroundTransparency = 1, TextColor3 = Color3.fromRGB(150, 220, 255), Font = Enum.Font.GothamBold, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, Text = "" }, gui)
	ammoText = mk("TextLabel", { Size = UDim2.fromOffset(160, 40), Position = UDim2.new(0.5, 240, 1, -70), BackgroundTransparency = 1, TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamBlack, TextSize = 30, TextXAlignment = Enum.TextXAlignment.Right, Text = "" }, gui)
	reloadBar = mk("Frame", { Size = UDim2.fromOffset(0, 4), Position = UDim2.new(0.5, 240, 1, -26), BackgroundColor3 = Color3.fromRGB(255, 220, 140), BorderSizePixel = 0 }, gui)
	specBox = box("Spec", -126)
	gBoxes = { box("G1", -2), box("G2", 122) }
	specBox.key.Text = "Q"
	gBoxes[1].key.Text = "E"
	gBoxes[2].key.Text = "F"
	status = mk("TextLabel", { Size = UDim2.fromOffset(420, 30), Position = UDim2.new(0.5, -210, 0.62, 0), BackgroundTransparency = 1, TextColor3 = Color3.fromRGB(255, 230, 90), Font = Enum.Font.GothamBlack, TextSize = 22, TextStrokeTransparency = 0.4, Text = "" }, gui)
	cross = mk("Frame", { Size = UDim2.fromOffset(4, 4), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 }, gui)
	cross:SetAttribute("Gap", 8)
	for i, v in { Vector2.new(0, -1), Vector2.new(0, 1), Vector2.new(-1, 0), Vector2.new(1, 0) } do
		mk("Frame", { Name = "T" .. i, Size = if v.X == 0 then UDim2.fromOffset(2, 7) else UDim2.fromOffset(7, 2), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 }, cross):SetAttribute("Dir", v)
	end
	hitMark = mk("TextLabel", { Size = UDim2.fromOffset(120, 40), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, -34), BackgroundTransparency = 1, TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamBlack, TextSize = 20, TextStrokeTransparency = 0.3, TextTransparency = 1, Text = "" }, gui)
	feed = mk("TextLabel", { Size = UDim2.fromOffset(360, 80), Position = UDim2.new(1, -370, 0, 240), BackgroundTransparency = 1, TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.Code, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Right, TextYAlignment = Enum.TextYAlignment.Top, Text = "" }, gui)
	hurtFlash = mk("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(200, 20, 20), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 0 }, gui)
end

local hitT, hitColor = -10, Color3.new(1, 1, 1)
local function showHit(text: string, color: Color3)
	hitMark.Text = text
	hitColor = color
	hitT = os.clock()
end
local feedLines = {}
local function addFeed(s: string)
	table.insert(feedLines, 1, s)
	while #feedLines > 5 do
		table.remove(feedLines)
	end
	feed.Text = table.concat(feedLines, "\n")
end

---------------------------------------------------------------------------------------------------------- weapon
local trigger = false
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

local function tracer(from: Vector3, to: Vector3, color: Color3, width: number)
	local dist = (to - from).Magnitude
	if dist < 0.5 then
		return
	end
	local mid = (from + to) / 2
	Fx.Play(Enum.PartType.Block, CFrame.lookAt(mid, to), color, Vector3.new(width, width, dist), Vector3.new(width * 0.3, width * 0.3, dist), 0.07, 0.2, 1)
end

local function tryFire()
	local def = weaponDef()
	local c, hum = char()
	if not def or not c or not hum or hum.Health <= 0 then
		return
	end
	local t = os.clock()
	if t - lastLocalFire < 60 / def.rpm then
		return
	end
	local _, noWeapon = disrupted()
	if noWeapon then
		if t - lastLocalFire > 0.4 then
			Fx.Sound("deny")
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
			Fx.Sound("empty")
			lastLocalFire = t
			d.send("cc_reload", {})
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
	if m then
		local k = if fpMuzzle then 0.18 else 1
		tracer(m, to, def.fx.tracer, if fpMuzzle then 0.05 else 0.12)
		Fx.Play(Enum.PartType.Ball, CFrame.new(m), Color3.fromRGB(255, 230, 160), Vector3.one * 0.6 * def.fx.flash * k, Vector3.one * 1.2 * def.fx.flash * k, 0.05, 0.1, 1)
	end
	Fx.Sound("throw", nil, def.fx.sound / 1.7)
end

local function setAds(on: boolean)
	if on == ads then
		return
	end
	ads = on
	d.send("cc_ads", { on = on })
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

function C.Ability(): string
	local kit = C.Kit()
	if not kit then
		return "none"
	end
	local dis = disrupted()
	if dis then
		Fx.Sound("deny")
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
	if kit.spec == "shockwave" then
		if now() < (player:GetAttribute("CC_SpecReadyAt") or 0) then
			Fx.Sound("deny")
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
			Fx.Sound("deny")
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
			Fx.Sound("deny")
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

-- gadgets: most act on press; Remote Detonators act on release (tap = place, hold = detonate all)
local gDown = {}
function C.Gadget(slot: number, down: boolean)
	local kit = C.Kit()
	if not kit then
		return false
	end
	local id = kit.gadgets[slot]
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
		Fx.Sound("deny")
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
	elseif id == "explosive_mine" then
		usable = stock > 0
	else
		usable = now() >= ready
	end
	d.send("cc_gadget", { slot = slot, n = specSeq, origin = origin, dir = dir, hold = hold })
	if usable then
		VM.Present("gadget", if id == "remote_det" and hold then "remote_det_hold" else id)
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
				d.send("cc_pad_use", { id = p:GetAttribute("CC_Id") })
				Fx.Sound("pad")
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
				hl.Parent = gui
				r = { hl = hl, untilT = untilT }
				reveals[m] = r
			end
			r.untilT = math.max(r.untilT, untilT)
		end
	end
end

local statusHl = {} -- model -> Highlight (disrupted characters, everyone sees)

---------------------------------------------------------------------------------------------------------- effects
local debrisLive = 0
local function onEvent(kind: string, e)
	if kind == "cc_shot" then
		if e.model ~= player.Character then
			local def = ClassKit.Weapons[e.weapon]
			tracer(e.from, e.to, def and def.fx.tracer or Color3.new(1, 1, 1), 0.1)
			Fx.Sound("throw", e.from, (def and def.fx.sound or 3) / 1.7)
		end
		if e.kind == "world" or e.kind == "muzzle_blocked" then
			Fx.Play(Enum.PartType.Ball, CFrame.new(e.to), Color3.fromRGB(255, 240, 200), Vector3.one * 0.3, Vector3.one * 0.8, 0.12, 0.2, 1)
		end
	elseif kind == "cc_hit" then
		if C.LabHook then
			C.LabHook("hit", e)
		end
		if e.stun then
			showHit(if e.applied then "DISRUPTED" else "RESISTED", Color3.fromRGB(190, 120, 255))
			Fx.Sound("zap")
		elseif e.immune then
			showHit("IMMUNE", Color3.fromRGB(190, 120, 255))
		elseif e.kill then
			showHit("ELIMINATED " .. tostring(e.dmg), Color3.fromRGB(255, 70, 60))
			Fx.Sound("kill")
		else
			showHit((if e.head then "HEAD " else "") .. tostring(e.dmg), if e.head then Color3.fromRGB(255, 210, 60) else Color3.new(1, 1, 1))
			Fx.Sound(if e.head then "hit_head" else "hit_body")
		end
	elseif kind == "cc_hurt" then
		hurtFlash.BackgroundTransparency = 0.72
	elseif kind == "cc_kill" then
		local by = e.by and e.by.Name or "?"
		local v = e.victim and e.victim.Name or "?"
		if e.by == player.Character then
			by = "YOU"
		end
		if e.victim == player.Character then
			v = "YOU"
		end
		addFeed(string.format("%s  [%s]  %s", by, string.upper(tostring(e.cause)), v))
	elseif kind == "cc_knock" then
		Movement.Impulse(e.v, 0.6, "knock_" .. tostring(e.cause))
	elseif kind == "cc_boom" then
		local col = Color3.fromRGB(255, 160, 60)
		Fx.Play(Enum.PartType.Ball, CFrame.new(e.pos), col, Vector3.one * 2, Vector3.one * e.radius * 2, 0.35, 0.25, 1)
		Fx.Burst(e.pos, Color3.fromRGB(255, 220, 120), 4)
		Fx.Sound(if e.radius >= 12 then "boom" else "boom_small", e.pos)
		local _, _, root = char()
		if root and not Fx.Reduced and (root.Position - e.pos).Magnitude < e.radius * 2.5 then
			C.Shake(0.6)
		end
	elseif kind == "cc_break" then
		if not Fx.Reduced or debrisLive < 10 then
			local B = ClassKit.Breakable
			local n = math.min(if Fx.Reduced then 3 else B.DebrisPerBreak, B.DebrisBudget - debrisLive)
			for _ = 1, n do
				local cf = e.cf * CFrame.new((math.random() - 0.5) * e.size.X, (math.random() - 0.5) * e.size.Y, (math.random() - 0.5) * e.size.Z)
				local vel = Vector3.new(math.random() - 0.5, math.random() * 0.8, math.random() - 0.5) * 30
				local s = Vector3.new(0.6 + math.random() * 1.2, 0.5 + math.random(), 0.4 + math.random() * 0.6)
				Fx.Play(Enum.PartType.Block, cf, e.color, s, s * 0.6, B.DebrisSeconds * 0.3, 0, 1, Enum.Material.Concrete, vel)
				debrisLive += 1
				task.delay(B.DebrisSeconds * 0.3, function()
					debrisLive -= 1
				end)
			end
		end
		Fx.Burst(e.pos, Color3.fromRGB(200, 190, 170), 3)
		Fx.Sound("block", e.pos, 0.6)
	elseif kind == "cc_crack" then
		Fx.Burst(e.pos, Color3.fromRGB(150, 140, 130), 1.5)
	elseif kind == "cc_reveal" then
		reveal(e.models, e.untilT)
	elseif kind == "cc_scanned" then
		C.Banner("SCANNED - YOU ARE REVEALED", Color3.fromRGB(255, 90, 90), 1.6)
		Fx.Sound("pulse")
	elseif kind == "cc_status" then
		if e.kind == "disrupted" then
			C.Banner("DISRUPTED", Color3.fromRGB(190, 120, 255), e.untilT - now())
			Fx.Sound("zap")
		end
	elseif kind == "cc_end" then
		if e.what == "rampage" then
			Movement.EndExternal("rampage", "server_" .. tostring(e.why))
		end
	elseif kind == "cc_refuse" then
		if e.op == "cc_fire" and (e.why == "empty" or e.why == "reloading") then
			return
		end
		d.toast(string.format("refused %s: %s", tostring(e.op), tostring(e.why)))
	elseif kind == "cc_fx" then
		C.Fx(e)
	end
end

function C.Fx(e)
	local k = e.kind
	if k == "shockwave_windup" then
		local root = e.model and e.model:FindFirstChild("HumanoidRootPart")
		if root then
			Fx.Ring(root.Position - Vector3.new(0, 2.8, 0), Vector3.new(0, 1, 0), Color3.fromRGB(120, 200, 255), 9, e.windup)
			Fx.Play(Enum.PartType.Ball, CFrame.new(root.Position), Color3.fromRGB(120, 200, 255), Vector3.one * 7, Vector3.one * 3, e.windup, 0.6, 0.9)
		end
	elseif k == "shockwave" then
		Fx.Sound("shockwave", e.origin)
		local steps = if Fx.Reduced then 3 else 6
		for i = 1, steps do
			task.delay(e.travel * (i - 1) / steps, function()
				local dist = e.range * i / steps
				local pos = e.origin + e.dir * dist
				local width = 2 * dist * math.tan(math.rad(e.half)) + 3
				Fx.Play(Enum.PartType.Block, CFrame.lookAt(pos, pos + e.dir), Color3.fromRGB(140, 210, 255), Vector3.new(width, 5, 0.6), Vector3.new(width * 1.05, 6, 0.3), 0.18, 0.35, 1)
			end)
		end
	elseif k == "rampage_start" then
		Fx.Sound("rampage", nil)
	elseif k == "slam_start" then
		Fx.Sound("rampage", nil, 0.8)
	elseif k == "slam" then
		Fx.Ring(e.pos + Vector3.new(0, 0.3, 0), Vector3.new(0, 1, 0), Color3.fromRGB(255, 170, 70), e.radius * 2, 0.4)
		Fx.Burst(e.pos, Color3.fromRGB(255, 200, 120), 5)
		Fx.Sound("boom", e.pos, 0.7)
		local _, _, root = char()
		if root and not Fx.Reduced and (root.Position - e.pos).Magnitude < e.radius * 2 then
			C.Shake(0.8)
		end
	elseif k == "stun_beam" then
		-- v1.2a presentation fix (mechanics unchanged): the beam starts at the shooter's chest, which in first person
		-- sits just under the camera, so the 0.25-wide beam drew a large pink flare over the shooter's view; the hit
		-- burst at the target's chest did the same on the target's own screen.
		--   shooter (me, first person): start at the proxy barrel tip, thin beam.
		--   target (me): stop the beam short of my camera and skip the burst (DISRUPTED banner + zap still play).
		local from, to, width = e.from, e.to, 0.25
		local mine = e.model ~= nil and e.model == player.Character
		local fpMuzzle = mine and VM and VM.Muzzle and VM.Muzzle()
		if fpMuzzle then
			from, width = fpMuzzle, 0.06
		end
		local cam = workspace.CurrentCamera
		local hitMe = e.hit and e.target ~= nil and e.target == player.Character
		if hitMe and cam then
			local d = to - from
			local stop = math.max(0, d.Magnitude - 3)
			to = from + (if d.Magnitude > 0 then d.Unit else Vector3.zero) * stop
		end
		tracer(from, to, Color3.fromRGB(190, 120, 255), width)
		if e.hit and not hitMe then
			Fx.Burst(e.to, Color3.fromRGB(190, 120, 255), if mine and fpMuzzle then 1.5 else 2.5)
		end
		Fx.Sound("zap", e.from)
	elseif k == "pulse" then
		Fx.Play(Enum.PartType.Ball, CFrame.new(e.pos), Color3.fromRGB(80, 220, 160), Vector3.one * 2, Vector3.one * e.radius * 2, 0.6, 0.6, 1, Enum.Material.ForceField)
		Fx.Sound("pulse", e.pos)
	elseif k == "mine_trigger" then
		Fx.Sound("beep", e.pos)
		Fx.Burst(e.pos, Color3.fromRGB(255, 60, 50), 1.5)
	elseif k == "pad" then
		Fx.Ring(e.pos + Vector3.new(0, 0.4, 0), Vector3.new(0, 1, 0), Color3.fromRGB(120, 255, 160), 8, 0.3)
	elseif k == "rpg_launch" then
		Fx.Sound("boom_small", e.pos, 1.4)
	elseif k == "gadget_gone" then
		Fx.Burst(e.pos, Color3.fromRGB(180, 180, 180), 1)
	end
end

local shakeAmt = 0
function C.Shake(a: number)
	shakeAmt = math.max(shakeAmt, a)
end

local bannerUntil = 0
function C.Banner(text: string, color: Color3, secs: number)
	status.Text = text
	status.TextColor3 = color
	bannerUntil = os.clock() + secs
end

---------------------------------------------------------------------------------------------------------- per frame
local function fmtReady(readyAt: number): string?
	local left = readyAt - now()
	if left > 0 then
		return string.format("%.1fs", left)
	end
	return nil
end

local function updateHud(dt)
	local c, hum = char()
	local kit = C.Kit()
	gui.Enabled = kit ~= nil
	if not kit or not c then
		return
	end
	local class = player:GetAttribute("MF_Class") or "?"
	local hpN = c:GetAttribute("CC_Hp") or (hum and hum.Health) or 0
	local max = c:GetAttribute("CC_MaxHp") or 1
	hp.Size = UDim2.fromScale(math.clamp(hpN / max, 0, 1), 1)
	hpText.Text = string.format("%s  %d / %d", string.upper(class), hpN, max)
	nameText.Text = string.format("%s  ·  %s  ·  %s / %s", ClassKit.Names[kit.weapon], ClassKit.Names[kit.spec], ClassKit.Names[kit.gadgets[1]], ClassKit.Names[kit.gadgets[2]])
	-- ammo (predicted; resynced from the server when not firing)
	local def = weaponDef()
	local srvAmmo = player:GetAttribute("CC_Ammo") or 0
	if os.clock() - localShotT > 0.35 then
		predAmmo = srvAmmo
	end
	local ru = player:GetAttribute("CC_ReloadUntil") or 0
	if def then
		ammoText.Text = string.format("%d / %d", predAmmo, def.mag)
		if now() < ru then
			local f = 1 - (ru - now()) / def.reload
			reloadBar.Size = UDim2.fromOffset(160 * math.clamp(f, 0, 1), 4)
			ammoText.Text = "RELOAD"
		else
			reloadBar.Size = UDim2.fromOffset(0, 4)
		end
	end
	-- specialization
	local specState = player:GetAttribute("CC_SpecState") or ""
	specBox.label.Text = ClassKit.Names[kit.spec]
	if kit.spec == "grapple" then
		local r = (player:GetAttribute("MF_GrappleReadyAt") or 0) - now()
		specBox.sub.Text = if r > 0 and r < 100 then string.format("%.1fs", r) elseif r >= 100 then "ACTIVE" else "READY"
		specBox.fill.Size = UDim2.fromScale(if r > 0 and r < 100 then 1 - r / 7.5 else 1, 1)
	else
		local ra = player:GetAttribute("CC_SpecReadyAt") or 0
		local cd = if kit.spec == "shockwave" then ClassKit.Shockwave.Cooldown else ClassKit.Rampage.Cooldown
		local left = ra - now()
		specBox.sub.Text = if specState ~= "" then string.upper(specState) elseif left > 0 and left < 100 then string.format("%.1fs", left) else "READY"
		specBox.fill.Size = UDim2.fromScale(if left > 0 and left < 100 then 1 - left / cd else 1, 1)
	end
	-- gadgets
	for slot = 1, 2 do
		local b = gBoxes[slot]
		local id = kit.gadgets[slot]
		b.label.Text = ClassKit.Names[id]
		local stock = player:GetAttribute("CC_G" .. slot .. "Stock") or 0
		local placed = player:GetAttribute("CC_G" .. slot .. "Placed") or 0
		local ready = player:GetAttribute("CC_G" .. slot .. "Ready") or 0
		local regen = player:GetAttribute("CC_G" .. slot .. "Regen") or 0
		if id == "remote_det" or id == "explosive_mine" then
			local r = fmtReady(regen)
			b.sub.Text = string.format("%d left  %d set%s", stock, placed, if r then "  +" .. r else "")
			b.fill.Size = UDim2.fromScale(stock / 2, 1)
		else
			local r = fmtReady(ready)
			b.sub.Text = r or (if placed > 0 then "SET" else "READY")
			local cfg = ({ stun_gun = ClassKit.StunGun, jump_pad = ClassKit.JumpPad, tracking_grenade = ClassKit.Tracking, rpg = ClassKit.Rpg })[id]
			local left = ready - now()
			b.fill.Size = UDim2.fromScale(if left > 0 and cfg then 1 - left / cfg.Cooldown else 1, 1)
		end
	end
	-- status banner
	local dis = disrupted()
	local imm = c:GetAttribute("CC_ImmuneUntil") or 0
	if os.clock() > bannerUntil then
		if dis then
			status.Text = string.format("DISRUPTED %.1f", (c:GetAttribute("CC_DisruptUntil") or 0) - now())
			status.TextColor3 = Color3.fromRGB(190, 120, 255)
		elseif now() < imm then
			status.Text = "DAMAGE IMMUNE"
			status.TextColor3 = Color3.fromRGB(190, 120, 255)
		else
			status.Text = ""
		end
	end
	-- crosshair: tick gap from the weapon's current spread estimate (degrees -> pixels)
	-- v1.1: hidden while aiming down the FP proxy sight (the sight is the reticle; the hip ticks overlapped it)
	cross.Visible = not (def and def.recoil.model and adsW > 0.6 and player.CameraMode == Enum.CameraMode.LockFirstPerson)
	if def then
		local _, h2, root = char()
		local v = root and root.AssemblyLinearVelocity or Vector3.zero
		local cone = ClassKit.Spread(def, ads and adsW > 0.6, Vector3.new(v.X, 0, v.Z).Magnitude, h2 and h2.FloorMaterial == Enum.Material.Air, 0)
		local cam = workspace.CurrentCamera
		local px = math.tan(math.rad(cone)) / math.tan(math.rad(cam.FieldOfView / 2)) * (cam.ViewportSize.Y / 2)
		local gap = math.clamp(px, 3, 80)
		for _, t in cross:GetChildren() do
			local dir = t:GetAttribute("Dir")
			if dir then
				t.Position = UDim2.new(0.5, dir.X * (gap + 4), 0.5, dir.Y * (gap + 4))
			end
		end
	end
	-- hit marker fade
	local hk = math.clamp((os.clock() - hitT) / 0.45, 0, 1)
	hitMark.TextTransparency = hk
	hitMark.TextStrokeTransparency = 0.3 + 0.7 * hk
	hitMark.TextColor3 = hitColor
	hurtFlash.BackgroundTransparency = math.min(1, hurtFlash.BackgroundTransparency + dt * 1.5)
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
		if typeof(u) == "number" and now() < u then
			seen[m] = true
			if not statusHl[m] then
				local hl = Instance.new("Highlight")
				hl.FillColor = Color3.fromRGB(190, 120, 255)
				hl.FillTransparency = 0.55
				hl.OutlineColor = Color3.fromRGB(230, 200, 255)
				hl.DepthMode = Enum.HighlightDepthMode.Occluded
				hl.Adornee = m
				hl.Parent = gui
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
	buildHud()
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
		setAds(state == Enum.UserInputState.Begin)
		return Enum.ContextActionResult.Pass
	end, false, PRIORITY, Enum.UserInputType.MouseButton2, Enum.KeyCode.ButtonL2)
	ContextActionService:BindActionAtPriority("CC_Reload", function(_, state)
		if state == Enum.UserInputState.Begin and weaponDef() then
			d.send("cc_reload", {})
			Fx.Sound("reload")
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
		ads = false
		recoilClear()
		task.spawn(onDeath, c)
	end)
	-- v1.1: a class / weapon switch ends the spray: no carried climb, kick or proxy jolt into the new weapon
	player:GetAttributeChangedSignal("CC_Weapon"):Connect(function()
		trigger = false
		recoilClear()
	end)
	VM = require(script.Parent:WaitForChild("CCViewModel"))
	VM.Start({
		weaponDef = weaponDef,
		kit = C.Kit,
		adsW = function()
			return adsW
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
		local def = weaponDef()
		local want = if ads then 1 else 0
		local secs = def and ClassKit.AdsSeconds(def) or 0.12
		adsW += math.clamp(want - adsW, -dt / math.max(0.04, secs * 0.65), dt / math.max(0.05, secs))
	end)
	RunService.Heartbeat:Connect(function(dt)
		if trigger then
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
		return ads
	elseif op == "Ability" then
		return C.Ability()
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
		return { hp = hpText.Text, ammo = ammoText.Text, spec = specBox.sub.Text, g1 = gBoxes[1].sub.Text, g2 = gBoxes[2].sub.Text, status = status.Text, hit = hitMark.Text, reveals = (function()
			local n = 0
			for _ in reveals do
				n += 1
			end
			return n
		end)() }
	end
	return "unknown"
end

return C
