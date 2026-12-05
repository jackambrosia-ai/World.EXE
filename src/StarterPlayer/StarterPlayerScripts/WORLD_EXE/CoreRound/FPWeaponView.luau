--!nonstrict
-- FPWeaponView (Weapon Integration v1, client, FIRST PERSON ONLY, presentation only): the finished v2 weapon models
-- (Kestrel / Sextant / Bastion, assembled in ReplicatedStorage.WeaponModels) and a first-person arms foundation.
-- Replaces the native-part proxy (CCViewModelProxy), which stays as the A/B baseline (VM.Tune.proxy = 1).
--   * Nothing here is authoritative: the server never sees these parts; they do not collide and are not queried.
--   * Geometry comes from WeaponModelData (handoff attachments.json): GripR is the model pivot, AimSight / Muzzle /
--     GripL are Attachments on the Body. Nothing is estimated from mesh bounds.
--   * Movement state comes from MoveEvents only (sprinting, sliding, airborne, speed, vy; "land" / "jump" events).
--   * Writes its own parts' CFrames after the camera update (Camera + 4); never writes the camera.
-- Layers, in order: base pose (hip <-> ADS), sprint pose, slide pose, air / landing offset, walk bob, look sway,
-- recoil springs (the same spring model and ClassKit recoil.model numbers as the proxy), reload dip, part motion
-- (trigger, magazine / box, Bastion belt rattle inside the handoff's tested envelope).
-- Arms: the local character's own R15 arm meshes are CLONED (no new assets) and posed by a two-bone solve from a
-- camera-space shoulder to GripR / GripL. V.Pose holds every number an animator will later replace.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CoreRound = ReplicatedStorage:WaitForChild("WORLD_EXE"):WaitForChild("CoreRound")
local Data = require(CoreRound:WaitForChild("WeaponModelData"))
local MoveEvents = require(script.Parent:WaitForChild("MoveEvents"))

local V = {}
local player = Players.LocalPlayer
local d -- deps from CCClient: weaponDef, kit, adsW, firing, reload
V.Tune = nil -- shared with the proxy (set by the facade): kick, roll multipliers; arms (0 / 1)

-- camera space: +X right, +Y up, -Z forward. Angles in degrees. `hip` is added to the ADS grip position.
V.Pose = {
	smg = {
		hip = Vector3.new(0.36, -0.04, -0.2), hipYaw = 3, hipRoll = -4,
		sprint = { pos = Vector3.new(-0.16, -0.16, 0.12), pitch = -14, yaw = 34, roll = 12 },
		slide = { pos = Vector3.new(-0.05, 0.03, 0.04), pitch = 2, yaw = 4, roll = -14 },
		bob = 0.014, lag = 0.9, weight = 1.0,
		shoulderR = Vector3.new(0.75, -0.8, 0.25), shoulderL = Vector3.new(-0.45, -0.8, 0.1),
	},
	ar = {
		hip = Vector3.new(0.38, -0.14, -0.1), hipYaw = 3, hipRoll = -4,
		sprint = { pos = Vector3.new(-0.2, -0.2, 0.18), pitch = -16, yaw = 36, roll = 12 },
		slide = { pos = Vector3.new(-0.05, 0.03, 0.05), pitch = 2, yaw = 4, roll = -13 },
		bob = 0.012, lag = 1.1, weight = 1.25,
		shoulderR = Vector3.new(0.75, -0.8, 0.25), shoulderL = Vector3.new(-0.45, -0.8, 0.1),
	},
	lmg = {
		hip = Vector3.new(0.42, -0.1, -0.05), hipYaw = 3, hipRoll = -4,
		sprint = { pos = Vector3.new(-0.18, -0.26, 0.2), pitch = -18, yaw = 30, roll = 8 },
		slide = { pos = Vector3.new(-0.04, 0.02, 0.06), pitch = 1, yaw = 3, roll = -10 },
		bob = 0.018, lag = 1.6, weight = 1.9,
		shoulderR = Vector3.new(0.75, -0.8, 0.25), shoulderL = Vector3.new(-0.45, -0.8, 0.1),
	},
}
-- First-person arm proportions (studs). The test avatar is the blocky default rig, whose arms are about 1 stud thick:
-- next to a 0.22-stud-wide weapon that reads as a giant. The clones are resized to human proportions at the project
-- scale (3.49 studs / m); no new assets. Hands have no fingers: the hand block ENCLOSES the grip.
V.Arm = { upper = Vector3.new(0.36, 1.15, 0.36), lower = Vector3.new(0.31, 1.05, 0.31), hand = Vector3.new(0.3, 0.44, 0.34) }
-- VIEW-MODEL LENS. Shooters draw the first-person weapon with a narrower field of view than the world (the world
-- camera here is 74 deg vertical; at that angle a true-size weapon looks small and steeply foreshortened). Roblox has
-- one camera, so the same picture is produced geometrically: the weapon is widened and heightened by V.Lens while
-- its length and its distance from the eye stay true (width / depth x Lens == the same weapon seen through a lens
-- with tan(fov / 2) / Lens). 1 = true size. First person only; world and third-person models are never scaled.
V.Lens = 1.35
V.DotSize = 0.009 -- studs (about 0.4 deg at the ADS eye distance)
local lensBuilt = 0
local function lens(v: Vector3): Vector3
	return Vector3.new(v.X * V.Lens, v.Y * V.Lens, v.Z)
end
local KICK_SCALE = 0.42 -- the proxy's part scale: keeps the recoil.model numbers at the play-tested screen size

local model, body, current
local joints = {} -- name -> { j = joint, c0 = base C0 }
local arms = nil -- { R = { upper, lower, hand, a, b }, L = ... }
local armsFor = nil
local shown = false

-- springs (critically damped, sub-stepped): recoil z / x / pitch / roll + landing dip
local s = { z = 0, vz = 0, x = 0, vx = 0, p = 0, vp = 0, r = 0, vr = 0, dip = 0, vdip = 0 }
local rate = 18
local shotSide, shotN = 1, 0
local swayT, swayW = 0, 0
local wSprint, wSlide, airY = 0, 0, 0
local bobT = 0
local lagX, lagY = 0, 0
local lastLook: Vector3? = nil
local beltT, lastShotT = 0, -10

function V.Available(): boolean
	return ReplicatedStorage:FindFirstChild("WeaponModels") ~= nil
end

local function strip(p: BasePart)
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Massless = true
end

local function build(id: string): boolean
	if model then
		model:Destroy()
		model = nil
	end
	current = id
	joints = {}
	local data = Data.ByWeapon[id]
	local folder = ReplicatedStorage:FindFirstChild("WeaponModels")
	local src = data and folder and folder:FindFirstChild(data.id:sub(1, 1):upper() .. data.id:sub(2))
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
			-- every part keeps the weapon frame (no rotation), so the joint offsets are pure translations
			p.C0 = CFrame.new(lens(p.C0.Position))
			p.C1 = CFrame.new(lens(p.C1.Position))
			joints[p.Name] = { j = p, c0 = p.C0 }
		elseif p:IsA("Attachment") then
			p.Position = lens(p.Position)
		end
	end
	body.PivotOffset = CFrame.new(lens(body.PivotOffset.Position))
	body.Anchored = true
	return true
end

-- the character's own arm meshes, cloned (rebuilt when the character changes)
local ARM = { R = { "RightUpperArm", "RightLowerArm", "RightHand" }, L = { "LeftUpperArm", "LeftLowerArm", "LeftHand" } }
local function buildArms()
	if arms then
		for _, side in arms do
			for _, p in { side.upper, side.lower, side.hand } do
				p:Destroy()
			end
		end
		arms = nil
	end
	local c = player.Character
	armsFor = c
	if not c then
		return
	end
	local out = {}
	for key, names in ARM do
		local set = {}
		for i, n in names do
			local src = c:FindFirstChild(n)
			if not (src and src:IsA("BasePart")) then
				return -- not an R15 rig: no arms (the weapon still shows)
			end
			local p = src:Clone()
			for _, ch in p:GetChildren() do
				if not (ch:IsA("SurfaceAppearance") or ch:IsA("Decal") or ch:IsA("Texture") or ch:IsA("SpecialMesh")) then
					ch:Destroy()
				end
			end
			strip(p)
			p.Name = "FP_" .. n
			p.LocalTransparencyModifier = 0
			p.Transparency = 0
			set[i] = p
		end
		set[1].Size, set[2].Size, set[3].Size = V.Arm.upper, V.Arm.lower, V.Arm.hand
		out[key] = { upper = set[1], lower = set[2], hand = set[3], a = V.Arm.upper.Y * 0.9, b = V.Arm.lower.Y * 0.9 }
	end
	arms = out
end

-- a segment whose +Y end is at `top` and -Y end at `bottom`; `right` hints the roll
local function segment(top: Vector3, bottom: Vector3, right: Vector3): CFrame
	local up = top - bottom
	if up.Magnitude < 1e-4 then
		up = Vector3.yAxis
	end
	up = up.Unit
	local r = right - up * right:Dot(up)
	if r.Magnitude < 1e-3 then
		r = up:Cross(Vector3.zAxis)
	end
	r = r.Unit
	return CFrame.fromMatrix((top + bottom) / 2, r, up)
end

local function solveArm(side, shoulder: Vector3, wrist: Vector3, pole: Vector3, right: Vector3)
	local a, b = side.a, side.b
	local reach = (a + b) * 0.985
	local to = wrist - shoulder
	if to.Magnitude > reach then
		shoulder = wrist - to.Unit * reach -- camera-space cheat: the shoulder follows a far hand
		to = wrist - shoulder
	end
	local dist = math.max(to.Magnitude, 0.05)
	local dir = to.Unit
	local x = (a * a - b * b + dist * dist) / (2 * dist)
	local h = math.sqrt(math.max(a * a - x * x, 0))
	local side2 = pole - dir * pole:Dot(dir)
	if side2.Magnitude < 1e-3 then
		side2 = Vector3.yAxis:Cross(dir)
	end
	local elbow = shoulder + dir * x + side2.Unit * h
	side.upper.CFrame = segment(shoulder, elbow, right)
	side.lower.CFrame = segment(elbow, wrist, right)
end

local function setShown(on: boolean)
	if on == shown then
		return
	end
	shown = on
	local cam = workspace.CurrentCamera
	if model then
		model.Parent = if on then cam else nil
	end
	if arms then
		for _, sd in arms do
			for _, p in { sd.upper, sd.lower, sd.hand } do
				p.Parent = if on and V.Tune.arms ~= 0 then cam else nil
			end
		end
	end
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
	local k = (if ads then (m.adsScale or 0.8) else 1) * V.Tune.kick
	s.vz += m.back * k * rate * e
	s.vp += m.up * k * rate * e
	s.vr += shotSide * (m.roll or 0) * k * V.Tune.roll * rate * e
	local side = (m.side or 0) * (shotSide * 0.6 + math.sin(shotN * 0.9) * 0.4)
	s.vx += side * k * rate * e
	lastShotT = os.clock()
	beltT = 0.06
end

function V.Reset()
	for key in s do
		s[key] = 0
	end
	shotN = 0
end

local function ease(a: number): number
	return a * a * (3 - 2 * a)
end
local function approach(cur: number, target: number, speed: number, dt: number): number
	return cur + (target - cur) * (1 - math.exp(-speed * dt))
end

function V.Start(deps)
	d = deps
	MoveEvents.Connect(function(name, data)
		if name == "land" then
			local f = math.clamp((data.fallSpeed or 0) / 60, 0.15, 1)
			s.vdip -= f * 0.9
		elseif name == "jump" then
			s.vdip += 0.25
		end
	end)
	RunService:BindToRenderStep("FP_WeaponView", Enum.RenderPriority.Camera.Value + 4, function(dt)
		if V.Gate and not V.Gate() then
			setShown(false)
			return
		end
		local def = d.weaponDef()
		local c = player.Character
		local hum = c and c:FindFirstChildOfClass("Humanoid")
		if player.CameraMode ~= Enum.CameraMode.LockFirstPerson or not def or not d.kit() or not hum or hum.Health <= 0 then
			setShown(false)
			return
		end
		if current ~= def.id or not model or lensBuilt ~= V.Lens then
			setShown(false)
			if not build(def.id) then
				return
			end
		end
		if armsFor ~= c then
			setShown(false)
			buildArms()
		end
		local data = Data.ByWeapon[def.id]
		local pose = V.Pose[def.id]
		local st = MoveEvents.State
		local firing = d.firing()
		local a = d.adsW()
		local e = ease(a)

		-- springs
		local n = math.max(1, math.ceil(dt * 240))
		local h = dt / n
		for _ = 1, n do
			for _, key in { "z", "x", "p", "r" } do
				local v = "v" .. key
				s[v] += (-rate * rate * s[key] - 2 * rate * s[v]) * h
				s[key] += s[v] * h
			end
			s.vdip += (-14 * 14 * s.dip - 2 * 14 * s.vdip) * h
			s.dip += s.vdip * h
		end

		-- movement layers (MoveEvents)
		local sprinting = st.sprinting and st.grounded and not st.sliding and st.speed > 12 and a < 0.05 and not firing and not d.reload()
		wSprint = approach(wSprint, if sprinting then 1 else 0, if sprinting then 9 else 14, dt)
		wSlide = approach(wSlide, if st.sliding then 1 else 0, 10, dt)
		airY = approach(airY, if st.airborne then math.clamp(-st.vy * 0.0035, -0.07, 0.09) else 0, 8, dt)
		local moving = st.grounded and not st.sliding and st.speed > 2
		bobT += dt * (if moving then math.clamp(st.speed, 6, 24) * 0.55 else 0)
		local bobA = pose.bob * (if moving then math.clamp(st.speed / 18, 0.3, 1.3) else 0) * (1 - 0.8 * e)
		local bobX, bobY = math.sin(bobT) * bobA, -math.abs(math.cos(bobT)) * bobA * 0.8

		-- look sway: the weapon trails the view a little, heavier weapons more
		local cam = workspace.CurrentCamera.CFrame
		local look = cam.LookVector
		if lastLook and dt > 0 then
			local loc = cam:VectorToObjectSpace(lastLook)
			local dyaw, dpitch = math.atan2(loc.X, -loc.Z), math.asin(math.clamp(loc.Y, -1, 1))
			lagX = approach(lagX, math.clamp(dyaw * pose.lag * 0.6, -0.08, 0.08), 10, dt)
			lagY = approach(lagY, math.clamp(dpitch * pose.lag * 0.6, -0.06, 0.06), 10, dt)
		end
		lastLook = look
		local lagK = 1 - 0.7 * e

		-- sustained-fire sway (LMG), as the proxy
		local m = def.recoil.model or {}
		swayW = math.clamp(swayW + (if firing then dt * 2 else -dt * 3), 0, 1)
		swayT += dt
		local swayX = (m.swayAmp or 0) * swayW * math.sin(swayT * math.pi * 2 * (m.swayHz or 1))
		local swayY = (m.swayAmp or 0) * 0.4 * swayW * math.sin(swayT * math.pi * 4 * (m.swayHz or 1))

		-- reload: lower and tilt the weapon; the magazine / box drops and returns
		local rf = d.reload()
		local rw = 0
		if rf then
			rw = math.clamp(math.min(rf / 0.18, (1 - rf) / 0.18), 0, 1)
			rw = ease(rw)
		end

		-- base pose: ADS puts AimSight on the view axis at the recommended eye distance
		local aim = lens(data.attachments.AimSight)
		local adsGrip = Vector3.new(0, 0, -data.eyeBehindAimSight) - aim
		local hipW = 1 - e
		local sp, sl = pose.sprint, pose.slide
		local gripPos = adsGrip
			+ pose.hip * hipW
			+ sp.pos * wSprint * hipW
			+ sl.pos * wSlide * hipW
			+ Vector3.new(bobX + lagX * lagK, bobY + lagY * lagK + airY * (1 - 0.6 * e) + s.dip * 0.12 * (1 - 0.6 * e), 0)
			+ Vector3.new(0.03, -0.16, 0.05) * rw
		local poseRot = CFrame.Angles(0, math.rad(pose.hipYaw * hipW + sp.yaw * wSprint * hipW + sl.yaw * wSlide * hipW), 0)
			* CFrame.Angles(math.rad(sp.pitch * wSprint * hipW + sl.pitch * wSlide * hipW + s.dip * 6 * hipW - 16 * rw), 0, 0)
			* CFrame.Angles(0, 0, math.rad(pose.hipRoll * hipW + sp.roll * wSprint * hipW + sl.roll * wSlide * hipW + 18 * rw))
		-- recoil turns the weapon about the grip at the hip and about the sight when aiming (the sight stays centred)
		local pivotLocal = aim * e
		local kick = Vector3.new(s.x + swayX, swayY, s.z) * KICK_SCALE
		local grip = cam
			* CFrame.new(gripPos + kick)
			* poseRot
			* CFrame.new(pivotLocal)
			* CFrame.Angles(math.rad(s.p), 0, math.rad(s.r))
			* CFrame.new(-pivotLocal)

		setShown(true)
		model:PivotTo(grip)

		-- part motion (joint C0 offsets in the weapon frame, about the handoff pivots)
		local trig = joints.Trigger
		if trig then
			trig.j.C0 = trig.c0 * CFrame.Angles(math.rad(if os.clock() - lastShotT < 0.09 then -12 else 0), 0, 0)
		end
		local drop = -0.3 * (if rf then ease(math.clamp(math.min((rf - 0.15) / 0.2, (0.85 - rf) / 0.2), 0, 1)) else 0)
		for _, name in { "Mag", "Box", "BoxLid" } do
			local j = joints[name]
			if j then
				j.j.C0 = j.c0 * CFrame.new(0, drop, 0)
			end
		end
		local belt = joints.Belt
		if belt then
			beltT = math.max(0, beltT - dt)
			local k = beltT / 0.06
			-- tested envelope (handoff): +Y up to 0.025, Z +-0.006; never down or toward the receiver
			belt.j.C0 = belt.c0 * CFrame.new(0, 0.006 * k, 0.004 * k * shotSide)
			belt.j.Part1.LocalTransparencyModifier = if rf and rf > 0.1 and rf < 0.9 then 1 else 0
		end

		-- arms
		if arms then
			local on = V.Tune.arms ~= 0
			if on then
				local right = grip.RightVector
				local gR = grip.Position
				local gL = (grip * CFrame.new(lens(data.attachments.GripL))).Position
				-- during a reload the support hand goes to the magazine / box
				if rw > 0 then
					gL = gL:Lerp((grip * CFrame.new(lens(data.attachments.MagGrip) + Vector3.new(0, drop, 0))).Position, rw)
				end
				-- hands: a block from the wrist to the knuckles, centred on the grip point (weapon-frame offsets)
				local hl = V.Arm.hand.Y / 2
				local axisR = grip:VectorToWorldSpace(Vector3.new(0.05, -0.22, 1).Unit) -- wrist behind and a little below the pistol grip
				local cR = (grip * CFrame.new(0, 0.02, 0.02)).Position
				local wristR = cR + axisR * hl
				arms.R.hand.CFrame = segment(wristR, cR - axisR * hl, right)
				local axisL = grip:VectorToWorldSpace(Vector3.new(-0.55, -0.45, 0.7).Unit) -- support hand comes from the left, under the handguard
				local cL = gL + grip:VectorToWorldSpace(Vector3.new(-0.03, -0.1, 0))
				local wristL = cL + axisL * hl
				arms.L.hand.CFrame = segment(wristL, cL - axisL * hl, right)
				solveArm(arms.R, (cam * CFrame.new(pose.shoulderR)).Position, wristR, cam:VectorToWorldSpace(Vector3.new(0.5, -1, 0.3)), right)
				solveArm(arms.L, (cam * CFrame.new(pose.shoulderL)).Position, wristL, cam:VectorToWorldSpace(Vector3.new(-0.6, -1, 0.2)), right)
			end
			for _, sd in arms do
				for _, p in { sd.upper, sd.lower, sd.hand } do
					local want = if on then workspace.CurrentCamera else nil
					if p.Parent ~= want then
						p.Parent = want
					end
				end
			end
		end
	end)
end

function V.Muzzle(): Vector3?
	if not (shown and model and body) then
		return nil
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
	local function add(p)
		if p:IsA("BasePart") and p.LocalTransparencyModifier < 1 then
			table.insert(list, { inv = p.CFrame:Inverse(), half = p.Size / 2 })
		end
	end
	for _, p in model:GetChildren() do
		add(p)
	end
	if arms and V.Tune.arms ~= 0 then
		for _, sd in arms do
			add(sd.upper)
			add(sd.lower)
			add(sd.hand)
		end
	end
	return list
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
	return {
		z = s.z, x = s.x, p = s.p, r = s.r, sight = sight, front = nil, muzzle = muzzle, weapon = current, real = true, shown = shown,
		sprint = wSprint, slide = wSlide, arms = arms ~= nil,
	}
end

return V
