--!nonstrict
-- CCViewModel (Three-Class Combat v1.1, client, FIRST PERSON ONLY): a TEMPORARY native-part weapon proxy so recoil can
-- be judged the way the owner's reference footage shows it. In those recordings the aim point barely moves; what kicks
-- is the WEAPON (the sight housing dips / jumps and settles each shot, the LMG sways). Without a first-person gun that
-- cue was missing entirely in v1. This is a test proxy, not a production model: three silhouettes (SMG ring scope,
-- AR rectangular holo sight with a dot, LMG iron sight), original shapes, no imported assets.
-- Writes only its own parts' CFrames after the camera update (Camera + 4); never writes the camera.
-- Per-weapon motion lives in ClassKit recoil.model: { back, up, side, roll, rate, swayAmp, swayHz } (studs / degrees).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local VM = {}
local player = Players.LocalPlayer
local d -- { weaponDef = fn, adsW = fn, firing = fn }
local model, parts, current = nil, {}, nil
-- spring state (critically damped, sub-stepped): z back (studs), x side (studs), pitch / roll (degrees)
local s = { z = 0, vz = 0, x = 0, vx = 0, p = 0, vp = 0, r = 0, vr = 0 }
local rate = 18
local swayT, swayW = 0, 0
local shotSide = 1
local shotN = 0
-- part scale (layouts authored at 1.0; the sight stays at vmSightDistance, so 0.42 makes the AR holo window ~8 deg wide)
local SCALE = 0.42
-- v1.3 gunplay lab A/B (cosmetic only; never touches camera recoil or aim): proxy size, hip pose, kick / roll multipliers
VM.Tune = { scale = 0.42, hipX = 0.32, hipY = -0.26, hipZ = 0.1, kick = 1, roll = 1 }

local function piece(name, size, color, mat, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = mat or Enum.Material.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = model
	return p
end

-- each layout: list of { name, size, offset (from the sight centre, camera space: +x right, +y up, -z forward), color, mat }
local DARK, MID, DOT = Color3.fromRGB(30, 32, 36), Color3.fromRGB(70, 74, 82), Color3.fromRGB(255, 40, 40)
-- v1.2a: sight obstruction reduced (presentation only; recoil motion, sight centre and ADS pose unchanged): thinner,
-- wider sight frames; body / barrel / magazine dropped lower so less of the gun sits under the aim point; the LMG front
-- post's tip sits just below the aim point instead of covering it. Silhouettes kept (ring / holo window / aperture).
local LAYOUT = {
	smg = { -- compact body, ring-style scope (square ring of 4 bars)
		{ "Body", Vector3.new(0.2, 0.24, 1.0), Vector3.new(0, -0.42, 0.3), MID },
		{ "Barrel", Vector3.new(0.08, 0.08, 0.5), Vector3.new(0, -0.4, -0.25), DARK },
		{ "Grip", Vector3.new(0.14, 0.4, 0.18), Vector3.new(0, -0.71, 0.5), DARK },
		{ "RingT", Vector3.new(0.46, 0.03, 0.1), Vector3.new(0, 0.23, 0.2), DARK },
		{ "RingB", Vector3.new(0.46, 0.03, 0.1), Vector3.new(0, -0.23, 0.2), DARK },
		{ "RingL", Vector3.new(0.03, 0.46, 0.1), Vector3.new(-0.23, 0, 0.2), DARK },
		{ "RingR", Vector3.new(0.03, 0.46, 0.1), Vector3.new(0.23, 0, 0.2), DARK },
		{ "Mount", Vector3.new(0.08, 0.08, 0.2), Vector3.new(0, -0.28, 0.25), DARK },
		{ "Dot", Vector3.new(0.025, 0.025, 0.01), Vector3.new(0, 0, 0.14), DOT, Enum.Material.Neon },
	},
	ar = { -- longer body, rectangular holo window with a dot
		{ "Body", Vector3.new(0.2, 0.26, 1.3), Vector3.new(0, -0.44, 0.3), MID },
		{ "Barrel", Vector3.new(0.07, 0.07, 0.7), Vector3.new(0, -0.41, -0.35), DARK },
		{ "Mag", Vector3.new(0.14, 0.42, 0.22), Vector3.new(0, -0.74, 0.1), DARK },
		{ "HoloT", Vector3.new(0.52, 0.035, 0.08), Vector3.new(0, 0.18, 0.25), DARK },
		{ "HoloB", Vector3.new(0.52, 0.05, 0.12), Vector3.new(0, -0.18, 0.25), DARK },
		{ "HoloL", Vector3.new(0.035, 0.36, 0.08), Vector3.new(-0.26, 0, 0.25), DARK },
		{ "HoloR", Vector3.new(0.035, 0.36, 0.08), Vector3.new(0.26, 0, 0.25), DARK },
		{ "Dot", Vector3.new(0.03, 0.03, 0.01), Vector3.new(0, 0, 0.2), DOT, Enum.Material.Neon },
	},
	lmg = { -- big body, tall rear aperture + front post
		{ "Body", Vector3.new(0.28, 0.32, 1.7), Vector3.new(0, -0.52, 0.45), MID },
		{ "Barrel", Vector3.new(0.1, 0.1, 1.0), Vector3.new(0, -0.44, -0.5), DARK },
		{ "Box", Vector3.new(0.3, 0.32, 0.36), Vector3.new(0.2, -0.78, 0.3), DARK },
		{ "RearL", Vector3.new(0.04, 0.36, 0.06), Vector3.new(-0.17, -0.01, 0.4), DARK },
		{ "RearR", Vector3.new(0.04, 0.36, 0.06), Vector3.new(0.17, -0.01, 0.4), DARK },
		{ "RearT", Vector3.new(0.38, 0.035, 0.06), Vector3.new(0, 0.17, 0.4), DARK },
		{ "RearB", Vector3.new(0.38, 0.05, 0.06), Vector3.new(0, -0.17, 0.4), DARK },
		{ "Front", Vector3.new(0.025, 0.1, 0.03), Vector3.new(0, -0.055, -0.75), DARK },
	},
}

local function build(id)
	if model then
		model:Destroy()
	end
	model = Instance.new("Model")
	model.Name = "CC_ViewModel"
	parts = {}
	for _, l in LAYOUT[id] or {} do
		local p = piece(l[1], l[2] * SCALE, l[4], l[5])
		parts[p] = l[3] * SCALE
	end
	model.Parent = workspace.CurrentCamera
	current = id
end

local function hide()
	if model then
		for p in parts do
			p.LocalTransparencyModifier = 1
		end
	end
end

-- one shot: impulse into each spring (peak displacement x = v0 / (w e) for a critically damped spring from rest)
function VM.Shot(def)
	local m = def.recoil.model
	if not m then
		return
	end
	rate = m.rate or 18
	shotN += 1
	shotSide = -shotSide
	local e = math.exp(1)
	local ads = d.adsW() > 0.5
	local k = (if ads then (m.adsScale or 0.8) else 1) * VM.Tune.kick
	s.vz += m.back * k * rate * e
	s.vp += m.up * k * rate * e
	s.vr += shotSide * (m.roll or 0) * k * VM.Tune.roll * rate * e
	-- sideways: alternating with a slow deterministic drift (no RNG: the same every spray)
	local side = (m.side or 0) * (shotSide * 0.6 + math.sin(shotN * 0.9) * 0.4)
	s.vx += side * k * rate * e
end

function VM.Reset()
	for key in s do
		s[key] = 0
	end
	shotN = 0
end

function VM.Start(deps)
	d = deps
	RunService:BindToRenderStep("CC_ViewModel", Enum.RenderPriority.Camera.Value + 4, function(dt)
		local def = d.weaponDef()
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		-- v1.2: no proxy while dead (it stayed on screen for the whole respawn wait)
		if player.CameraMode ~= Enum.CameraMode.LockFirstPerson or not def or not d.kit() or not def.recoil.model or not hum or hum.Health <= 0 then
			hide()
			return
		end
		if VM.Tune.scale ~= SCALE then
			SCALE = math.clamp(VM.Tune.scale, 0.2, 0.8)
			VM.Tune.scale = SCALE
			current = nil -- rebuild at the new size
		end
		if current ~= def.id or not model or not model.Parent then
			build(def.id)
		end
		-- springs (time based)
		local n = math.max(1, math.ceil(dt * 240))
		local h = dt / n
		for _ = 1, n do
			for _, key in { "z", "x", "p", "r" } do
				local v = "v" .. key
				s[v] += (-rate * rate * s[key] - 2 * rate * s[v]) * h
				s[key] += s[v] * h
			end
		end
		-- sustained-fire sway (LMG): a slow figure while the trigger is held, fading out after release
		local m = def.recoil.model or {}
		local firing = d.firing()
		swayW = math.clamp(swayW + (if firing then dt * 2 else -dt * 3), 0, 1)
		swayT += dt
		local swayX = (m.swayAmp or 0) * swayW * math.sin(swayT * math.pi * 2 * (m.swayHz or 1))
		local swayY = (m.swayAmp or 0) * 0.4 * swayW * math.sin(swayT * math.pi * 4 * (m.swayHz or 1))
		-- hip pose (lower right) <-> ADS pose (sight centred on the screen centre)
		local a = d.adsW()
		local e = a * a * (3 - 2 * a)
		local dist = def.vmSightDistance or 1.15
		local hip = Vector3.new(VM.Tune.hipX, VM.Tune.hipY, -dist - VM.Tune.hipZ)
		local adsPos = Vector3.new(0, 0, -dist)
		local base = hip:Lerp(adsPos, e)
		local cam = workspace.CurrentCamera.CFrame
		local cf = cam
			* CFrame.new(base + Vector3.new(s.x + swayX, swayY, s.z) * SCALE)
			* CFrame.Angles(math.rad(s.p), 0, math.rad(s.r))
			* CFrame.Angles(0, math.rad((1 - e) * -4), 0)
		for p, off in parts do
			p.CFrame = cf * CFrame.new(off)
			p.LocalTransparencyModifier = 0
		end
	end)
end

-- v1.2: world position of the proxy's barrel tip while the proxy is shown (first person), else nil
function VM.Muzzle(): Vector3?
	if not model or not model.Parent then
		return nil
	end
	for p in parts do
		if p.Name == "Barrel" and p.LocalTransparencyModifier < 1 then
			return (p.CFrame * CFrame.new(0, 0, -p.Size.Z / 2)).Position
		end
	end
	return nil
end

-- v1.3 objective measure: fraction of the screen covered by the proxy (analytic ray / box test on an nx x ny grid of
-- pixel centres) and the fraction of a central box (half-width `centre` of the screen height, default 0.1) around the
-- aim point. Uses the parts' current CFrames, so call it while the proxy is shown.
function VM.Coverage(nx: number?, ny: number?, centre: number?)
	nx, ny, centre = nx or 128, ny or 72, centre or 0.1
	if not model or not model.Parent then
		return nil
	end
	local list = {}
	for p in parts do
		if p.LocalTransparencyModifier < 1 then
			table.insert(list, { inv = p.CFrame:Inverse(), half = p.Size / 2 })
		end
	end
	local cam = workspace.CurrentCamera
	local vs = cam.ViewportSize
	local all, hit, cAll, cHit = 0, 0, 0, 0
	local cw = centre * vs.Y
	for iy = 0, ny - 1 do
		for ix = 0, nx - 1 do
			local px, py = (ix + 0.5) / nx * vs.X, (iy + 0.5) / ny * vs.Y
			local ray = cam:ViewportPointToRay(px, py)
			local covered = false
			for _, b in list do
				local o = b.inv * ray.Origin
				local dvec = b.inv:VectorToWorldSpace(ray.Direction)
				local t0, t1 = 0, 50
				local ok = true
				for _, ax in { "X", "Y", "Z" } do
					local oo, dd, h = o[ax], dvec[ax], b.half[ax]
					if math.abs(dd) < 1e-9 then
						if math.abs(oo) > h then
							ok = false
							break
						end
					else
						local a1, a2 = (-h - oo) / dd, (h - oo) / dd
						if a1 > a2 then
							a1, a2 = a2, a1
						end
						t0, t1 = math.max(t0, a1), math.min(t1, a2)
						if t0 > t1 then
							ok = false
							break
						end
					end
				end
				if ok then
					covered = true
					break
				end
			end
			all += 1
			if covered then
				hit += 1
			end
			if math.abs(px - vs.X / 2) <= cw and math.abs(py - vs.Y / 2) <= cw then
				cAll += 1
				if covered then
					cHit += 1
				end
			end
		end
	end
	return { screen = hit / all, centre = if cAll > 0 then cHit / cAll else 0, viewport = vs }
end

-- Studio test readout: the proxy's current kick state (degrees / studs) and its sight centre in screen space
function VM.State()
	local sight
	if model and model.Parent then
		local cam = workspace.CurrentCamera
		-- sight centre = the layout origin (SMG / AR dot, LMG aperture centre); v1.2a: computed directly instead of
		-- from the LMG RearT bar, which is not at the aperture centre
		local any = next(parts)
		if any then
			local origin = any.CFrame * CFrame.new(-parts[any])
			local v = cam:WorldToViewportPoint(origin.Position)
			sight = { x = v.X - cam.ViewportSize.X / 2, y = v.Y - cam.ViewportSize.Y / 2 }
		end
	end
	return { z = s.z, x = s.x, p = s.p, r = s.r, sight = sight, weapon = current }
end

return VM
