--!nonstrict
-- DFX (client, Session 4 Destruction FX v1): material-specific destruction presentation, impacts and explosions.
-- PRESENTATION ONLY. Every instance made here lives in Fx.Folder().DFX (Workspace.CoreRoundFx.DFX), is anchored, CanCollide / CanQuery /
-- CanTouch = false and never replicates. Server state and collision belong to CCDestruct.
--
-- Styles:  physical   - material debris (stone, concrete, wood, glass, metal), dust, sparks, remnant edges
--          corruption - reality corruption: the part voxelises into glitching data cubes that evaporate; repairs reverse
--          simulation - simulation collapse: wireframe warning, sections "derez" into falling grid slabs
-- Quality: High / Medium / Low / Minimal (DFXProfiles.Quality) + distance LOD + a live-piece budget.
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local CoreRound = game:GetService("ReplicatedStorage"):WaitForChild("WORLD_EXE"):WaitForChild("CoreRound")
local P = require(CoreRound:WaitForChild("DFXProfiles"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))

local DFX = {}
DFX.QualityName = "High"
DFX.Q = P.Quality.High
-- v2 (S1 change 3): DFX never moves the camera. It REQUESTS shake; S1's single capped camera system decides.
local shakeFns: { (number, Vector3?) -> () } = {}
function DFX.OnShake(fn: (number, Vector3?) -> ()): () -> ()
	table.insert(shakeFns, fn)
	return function()
		local i = table.find(shakeFns, fn)
		if i then
			table.remove(shakeFns, i)
		end
	end
end
DFX.Shake = function(amt: number, pos: Vector3?)
	if amt <= 0 then
		return
	end
	amt = math.min(amt, P.ShakeCap)
	for _, fn in shakeFns do
		task.spawn(fn, amt, pos)
	end
end
-- v2 (S1 change 5): one quality source. DFX.Quality() / QualityTier() / QualityChanged + LocalPlayer attribute DFX_Quality
local qualityEvent = Instance.new("BindableEvent")
DFX.QualityChanged = qualityEvent.Event
function DFX.Quality(): string
	return DFX.QualityName
end
function DFX.QualityTier(): string
	return if DFX.QualityName == "High" or DFX.QualityName == "Medium" then "high" else "low"
end
local FxMod: any = nil
local function fxm(): any
	if FxMod == nil then
		local m = script.Parent.Parent:FindFirstChild("Fx")
		FxMod = if m then require(m :: ModuleScript) else false
	end
	return FxMod
end

local GRAV = 92 -- studs/s^2 for cosmetic debris (reads heavier than real scale at this stud size)
local folder: Folder
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Exclude

-- stats for tests
local stats = { spawned = 0, live = 0, remnants = 0, overlays = 0, emits = 0, events = 0, budgetCut = 0, handlerMs = 0, handlerMax = 0 }
DFX.Stats = stats

---------------------------------------------------------------------------------------------------------- pooled parts
local pool: { BasePart } = {}
local function newPart(shape: Enum.PartType?): Part
	local p = table.remove(pool) :: Part?
	if not p then
		p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
	end
	p.Shape = shape or Enum.PartType.Block
	p.Transparency = 0
	p.Reflectance = 0
	p.CastShadow = false
	p.LocalTransparencyModifier = 0
	return p
end
local function freePart(p: BasePart)
	p.Parent = nil
	if p:IsA("Part") and #pool < 600 then
		table.insert(pool, p)
	else
		p:Destroy()
	end
end
local function wedge(): WedgePart
	local w = Instance.new("WedgePart")
	w.Anchored = true
	w.CanCollide = false
	w.CanQuery = false
	w.CanTouch = false
	w.CastShadow = false
	return w
end

---------------------------------------------------------------------------------------------------------- debris
type Piece = { p: BasePart, pos: Vector3, rot: CFrame, vel: Vector3, axis: Vector3, rate: number, floor: number, half: number, t0: number, life: number, bounce: number, rest: boolean, s0: Vector3, landSnd: string?, tr0: number, drift: boolean? }
local pieces: { Piece } = {}
local landBudget = 0

local function floorBelow(pos: Vector3): number
	local hit = workspace:Raycast(pos + Vector3.new(0, 1, 0), Vector3.new(0, -250, 0), rp)
	return if hit then hit.Position.Y else pos.Y - 250
end

local function lodMul(pos: Vector3): number
	local cam = workspace.CurrentCamera
	if not cam then
		return 1
	end
	local d = (cam.CFrame.Position - pos).Magnitude
	if d <= DFX.Q.near then
		return 1
	elseif d <= DFX.Q.far then
		return 0.5
	end
	return 0.2
end

local function budget(n: number): number
	local room = DFX.Q.maxLive - #pieces
	if room <= 0 then
		-- recycle the oldest resting pieces first (keeps new, readable events visible)
		local cut = 0
		for _, pc in pieces do
			if pc.rest and cut < n then
				pc.life = math.min(pc.life, os.clock() - pc.t0)
				cut += 1
			end
		end
		stats.budgetCut += n
		return math.max(0, math.min(n, cut))
	end
	if n > room then
		stats.budgetCut += n - room
	end
	return math.min(n, room)
end

local function spawnPiece(p: BasePart, pos: Vector3, vel: Vector3, life: number, bounce: number, spin: number, floorY: number?, landSnd: string?)
	p.Position = pos
	p.Parent = folder
	local rot = CFrame.Angles(math.random() * 6.28, math.random() * 6.28, math.random() * 6.28)
	p.CFrame = CFrame.new(pos) * rot
	local half = math.min(p.Size.X, p.Size.Y, p.Size.Z) * 0.5
	table.insert(pieces, {
		p = p, pos = pos, rot = rot, vel = vel, axis = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5).Unit,
		rate = spin * (0.5 + math.random()), floor = floorY or floorBelow(pos), half = half, t0 = os.clock(), life = life * (0.8 + math.random() * 0.4),
		bounce = bounce, rest = false, s0 = p.Size, landSnd = landSnd, tr0 = p.Transparency,
	})
	stats.spawned += 1
end

local function stepPieces(dt: number)
	local now = os.clock()
	landBudget = math.min(3, landBudget + dt * 12)
	for i = #pieces, 1, -1 do
		local pc = pieces[i]
		local age = now - pc.t0
		if age >= pc.life + 0.5 then
			freePart(pc.p)
			table.remove(pieces, i)
		else
			if not pc.rest then
				if pc.drift then
					pc.vel *= (1 - math.min(1, dt * 2.5))
				else
					pc.vel += Vector3.new(0, -GRAV * dt, 0)
				end
				pc.pos += pc.vel * dt
				pc.rot = pc.rot * CFrame.fromAxisAngle(pc.axis, pc.rate * dt)
				if not pc.drift and pc.pos.Y - pc.half <= pc.floor then
					pc.pos = Vector3.new(pc.pos.X, pc.floor + pc.half, pc.pos.Z)
					if pc.landSnd and landBudget >= 1 and math.abs(pc.vel.Y) > 14 then
						landBudget -= 1
						Sfx.Play(pc.landSnd, pc.pos, { volume = 0.5 })
						pc.landSnd = nil
					end
					pc.vel = Vector3.new(pc.vel.X * 0.55, -pc.vel.Y * pc.bounce, pc.vel.Z * 0.55)
					pc.rate *= 0.45
					if math.abs(pc.vel.Y) < 4 then
						pc.rest = true
						-- settle flat-ish: keep yaw, drop most of the tilt so pieces lie on the floor
						local _, yaw, _ = pc.rot:ToEulerAnglesYXZ()
						pc.rot = CFrame.Angles(0, yaw, 0) * CFrame.Angles((math.random() - 0.5) * 0.3, 0, (math.random() - 0.5) * 0.3)
						pc.pos = Vector3.new(pc.pos.X, pc.floor + pc.half, pc.pos.Z)
					end
				end
				pc.p.CFrame = CFrame.new(pc.pos) * pc.rot
			end
			if age > pc.life then
				local k = (age - pc.life) / 0.5
				pc.p.Size = pc.s0 * (1 - 0.6 * k)
				pc.p.Transparency = pc.tr0 + (1 - pc.tr0) * k
				pc.p.CFrame = CFrame.new(pc.pos - Vector3.new(0, pc.half * k, 0)) * pc.rot
			end
		end
	end
	stats.live = #pieces
end

---------------------------------------------------------------------------------------------------------- particles
local emitters: { [string]: ParticleEmitter } = {}
local emitHost: Part
local TEX_SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local TEX_SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local TEX_FIRE = "rbxasset://textures/particles/fire_main.dds"
local TEX_SQUARE = "rbxasset://textures/particles/SquareParticle.png"

local function emitter(key: string, setup: (ParticleEmitter) -> ()): ParticleEmitter
	local e = emitters[key]
	if e then
		return e
	end
	local a = Instance.new("Attachment")
	a.Name = key
	a.Parent = emitHost
	e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.LockedToPart = false
	e.Parent = a
	setup(e)
	emitters[key] = e
	return e
end

local function emit(key: string, n: number, pos: Vector3, dir: Vector3?, setup: (ParticleEmitter) -> ())
	local count = math.floor(n * DFX.Q.particles * lodMul(pos) + 0.5)
	if count <= 0 then
		return
	end
	local e = emitter(key, setup)
	local a = e.Parent :: Attachment
	local d = dir or Vector3.new(0, 1, 0)
	-- EmissionDirection Top = attachment's +Y
	local up = if math.abs(d.Unit.Y) > 0.99 then Vector3.new(1, 0, 0) else Vector3.new(0, 1, 0)
	local right = d.Unit:Cross(up).Unit
	local cf = CFrame.fromMatrix(pos, right, d.Unit) -- UpVector = d
	a.WorldCFrame = cf
	e:Emit(count)
	stats.emits += count
end

local function dustSetup(color: Color3, size: number, life: number, alpha: number, drift: number)
	return function(e: ParticleEmitter)
		e.Texture = TEX_SMOKE
		e.Color = ColorSequence.new(color)
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.35), NumberSequenceKeypoint.new(1, size) })
		-- low, short-lived dust: readable puff that never becomes an obscuring cloud
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1 - alpha * 0.6), NumberSequenceKeypoint.new(0.25, 1 - alpha), NumberSequenceKeypoint.new(1, 1) })
		e.Lifetime = NumberRange.new(life * 0.6, life)
		e.Speed = NumberRange.new(drift * 0.5, drift * 1.6)
		e.SpreadAngle = Vector2.new(70, 70)
		e.Drag = 2.2
		e.Acceleration = Vector3.new(0, -1.5, 0)
		e.RotSpeed = NumberRange.new(-40, 40)
		e.Rotation = NumberRange.new(0, 360)
		e.LightEmission = 0
		e.LightInfluence = 1
	end
end

local function sparkSetup(color: Color3, life: number, speed: number)
	return function(e: ParticleEmitter)
		e.Texture = TEX_SPARK
		e.Color = ColorSequence.new(color)
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0.05) })
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
		e.Lifetime = NumberRange.new(life * 0.5, life)
		e.Speed = NumberRange.new(speed * 0.4, speed)
		e.SpreadAngle = Vector2.new(60, 60)
		e.Acceleration = Vector3.new(0, -60, 0)
		e.Drag = 1
		e.LightEmission = 1
		e.LightInfluence = 0
	end
end

local function pixelSetup(color: Color3)
	return function(e: ParticleEmitter)
		e.Texture = TEX_SQUARE
		e.Color = ColorSequence.new(color)
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0.1) })
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.7, 0.2), NumberSequenceKeypoint.new(1, 1) })
		e.Lifetime = NumberRange.new(0.4, 0.9)
		e.Speed = NumberRange.new(3, 10)
		e.SpreadAngle = Vector2.new(90, 90)
		e.Acceleration = Vector3.new(0, 6, 0)
		e.Drag = 3
		e.LightEmission = 1
		e.LightInfluence = 0
		e.Orientation = Enum.ParticleOrientation.FacingCamera
	end
end

---------------------------------------------------------------------------------------------------------- per-part state
type PartFx = { overlays: { BasePart }, remnants: { BasePart }, color0: Color3?, style: string?, broken: boolean, voxels: number? }
local parts: { [BasePart]: PartFx } = {}
local function pf(p: BasePart): PartFx
	local s = parts[p]
	if not s then
		s = { overlays = {}, remnants = {}, broken = false }
		parts[p] = s
	end
	return s
end

local function clearList(list: { BasePart }, statKey: string)
	for _, x in list do
		if x:IsA("Part") then
			freePart(x)
		else
			x:Destroy()
		end
		stats[statKey] -= 1
	end
	table.clear(list)
end

-- face frame of a box part: thin axis = normal; returns (faceCF at centre with LookVector = normal toward `toward`,
-- width, height, depth)
local function faceOf(cf: CFrame, size: Vector3, toward: Vector3?)
	local axes = { { size.X, cf.RightVector }, { size.Y, cf.UpVector }, { size.Z, cf.LookVector } }
	local thin = 1
	for i = 2, 3 do
		if axes[i][1] < axes[thin][1] then
			thin = i
		end
	end
	local n = axes[thin][2]
	if toward and (toward - cf.Position):Dot(n) < 0 then
		n = -n
	end
	local others = {}
	for i = 1, 3 do
		if i ~= thin then
			table.insert(others, axes[i])
		end
	end
	-- "up" of the face = the other axis closest to world up (walls), else the longer one (floors)
	local a1, a2 = others[1], others[2]
	if math.abs(a1[2].Y) < math.abs(a2[2].Y) then
		a1, a2 = a2, a1
	end
	if math.abs(a1[2].Y) < 0.3 and a2[1] > a1[1] then
		a1, a2 = a2, a1
	end
	local upV = a1[2]
	local rightV = n:Cross(upV)
	-- face frame: X = right, Y = up (a1), Z = -normal (so LookVector = normal)
	local fcf = CFrame.fromMatrix(cf.Position, rightV.Unit, upV.Unit, -n)
	return fcf, a2[1], a1[1], axes[thin][1]
end

---------------------------------------------------------------------------------------------------------- damaged state
local function crackLine(list, fcf: CFrame, depth: number, from: Vector2, to: Vector2, w: number, color: Color3, mat: Enum.Material, transp: number)
	if stats.overlays >= (DFX.Q.overlayMax or math.huge) then
		return -- facility v1: crack/dent overlays are capped per quality level (stress test reached 2,300 at High)
	end
	local a = fcf * Vector3.new(from.X, from.Y, -depth / 2 - 0.015)
	local b = fcf * Vector3.new(to.X, to.Y, -depth / 2 - 0.015)
	local len = (b - a).Magnitude
	if len < 0.05 then
		return
	end
	local p = newPart()
	p.Material = mat
	p.Color = color
	p.Transparency = transp
	p.Size = Vector3.new(w, 0.03, len)
	p.CFrame = CFrame.lookAt((a + b) / 2, b, fcf.LookVector)
	p.Parent = folder
	table.insert(list, p)
	stats.overlays += 1
end

local function presentDamaged(e)
	local p: BasePart = e.part
	if not p or not DFX.Q.cracks then
		return
	end
	local prof = P.Materials[e.mat] or P.Materials.stone
	local c = prof.crack
	local s = pf(p)
	if s.style == nil then
		s.style = e.style
	end
	if e.style == "corruption" then
		-- corruption damage: flickering data seams instead of cracks
		local fcf, w, h, depth = faceOf(e.cf, e.size, e.origin)
		for _ = 1, 4 do
			local y = (math.random() - 0.5) * h * 0.8
			crackLine(s.overlays, fcf, depth, Vector2.new(-w * 0.45, y), Vector2.new(w * (math.random() * 0.6 - 0.1), y), 0.12, if math.random() < 0.5 then P.Corrupt.a else P.Corrupt.b, Enum.Material.Neon, 0.1)
		end
		Sfx.Play("dfx_corrupt_break", e.pos, { volume = 0.35, pitch = 1.4 })
		return
	end
	if c.darken > 0 then
		s.color0 = s.color0 or e.color
		p.Color = e.color:Lerp(Color3.new(0.1, 0.09, 0.08), c.darken) -- local only (server colour untouched in DFX mode)
	end
	for side = 1, 2 do
		local toward = e.origin or (e.cf.Position + e.cf.LookVector)
		if side == 2 then
			toward = e.cf.Position - (toward - e.cf.Position)
		end
		local fcf, w, h, depth = faceOf(e.cf, e.size, toward)
		-- impact point = origin projected on the face (clamped), else a jittered centre
		local o = Vector2.new((math.random() - 0.5) * w * 0.3, (math.random() - 0.5) * h * 0.3)
		if e.origin then
			local lo = fcf:PointToObjectSpace(e.origin)
			o = Vector2.new(math.clamp(lo.X, -w * 0.35, w * 0.35), math.clamp(lo.Y, -h * 0.35, h * 0.35))
		end
		local lines = if side == 2 then math.ceil(c.lines * 0.6) else c.lines
		if c.star then
			for i = 1, lines do
				local ang = (i / lines) * math.pi * 2 + math.random() * 0.4
				local r = math.min(w, h) * (0.25 + math.random() * 0.3)
				local mid = o + Vector2.new(math.cos(ang), math.sin(ang)) * r * 0.5
				crackLine(s.overlays, fcf, depth, o, mid, 0.04, c.color, Enum.Material.Neon, 0.35)
				crackLine(s.overlays, fcf, depth, mid, o + Vector2.new(math.cos(ang + 0.15), math.sin(ang + 0.15)) * r, 0.03, c.color, Enum.Material.Neon, 0.45)
			end
			-- ring
			for i = 1, 6 do
				local a0, a1 = (i / 6) * math.pi * 2, ((i + 1) / 6) * math.pi * 2
				local r = math.min(w, h) * 0.14
				crackLine(s.overlays, fcf, depth, o + Vector2.new(math.cos(a0), math.sin(a0)) * r, o + Vector2.new(math.cos(a1), math.sin(a1)) * r, 0.03, c.color, Enum.Material.Neon, 0.4)
			end
		else
			for li = 1, lines do
				local pt = o
				local ang = math.random() * math.pi * 2
				local turn = 1.1
				local segLen = 0.12
				if c.grain then
					-- wood: straight splits along the planks, spread across the impact zone
					ang = (if li % 2 == 0 then 0 else math.pi) + (math.random() - 0.5) * 0.12
					pt = o + Vector2.new((math.random() - 0.5) * w * 0.15, (li - lines / 2) * h * 0.06 + (math.random() - 0.5) * 0.2)
					turn = 0.15
					segLen = 0.1
				elseif c.dents then
					-- metal: short straight scratches
					pt = o + Vector2.new((math.random() - 0.5) * w * 0.4, (math.random() - 0.5) * h * 0.4)
					turn = 0.05
					segLen = 0.06
				end
				for _seg = 1, 3 do
					local len = math.min(w, h) * (segLen + math.random() * 0.12)
					ang += (math.random() - 0.5) * turn
					local nxt = pt + Vector2.new(math.cos(ang), math.sin(ang)) * len
					nxt = Vector2.new(math.clamp(nxt.X, -w / 2 + 0.1, w / 2 - 0.1), math.clamp(nxt.Y, -h / 2 + 0.1, h / 2 - 0.1))
					crackLine(s.overlays, fcf, depth, pt, nxt, (c.w or 0.07) * (1 - (_seg - 1) * 0.25), c.color, if c.dents then Enum.Material.Metal else Enum.Material.SmoothPlastic, 0)
					pt = nxt
				end
			end
		end
		for _ = 1, if stats.overlays >= (DFX.Q.overlayMax or math.huge) then 0 else c.pits do
			local q = newPart(if c.dents then Enum.PartType.Cylinder else Enum.PartType.Block)
			local r = if c.dents then 0.35 + math.random() * 0.45 else 0.25 + math.random() * 0.35
			q.Material = e.material or Enum.Material.Slate
			q.Color = e.color:Lerp(Color3.new(0, 0, 0), if c.dents then 0.6 else 0.35)
			local at = o + Vector2.new((math.random() - 0.5) * w * 0.4, (math.random() - 0.5) * h * 0.4)
			local world = fcf * Vector3.new(at.X, at.Y, -depth / 2 + 0.02)
			if c.dents then
				-- dent = darker dish + a brighter rim just behind it (reads as a pressed-in highlight edge)
				q.Color = e.color:Lerp(Color3.new(0, 0, 0), 0.3)
				q.Size = Vector3.new(0.05, r * 2, r * 2)
				q.CFrame = CFrame.lookAt(world, world + fcf.LookVector) * CFrame.Angles(0, math.rad(90), 0)
				local rim = newPart(Enum.PartType.Cylinder)
				rim.Material = Enum.Material.Metal
				rim.Color = e.color:Lerp(Color3.new(1, 1, 1), 0.35)
				rim.Size = Vector3.new(0.035, r * 2.3, r * 2.3)
				rim.CFrame = CFrame.lookAt(world + fcf.LookVector * 0.006, world + fcf.LookVector * 2) * CFrame.Angles(0, math.rad(90), 0)
				rim.Parent = folder
				table.insert(s.overlays, rim)
				stats.overlays += 1
			else
				q.Size = Vector3.new(r, r * 0.8, 0.08)
				q.CFrame = CFrame.lookAt(world, world + fcf.LookVector) * CFrame.Angles(0, 0, math.random() * 3)
			end
			q.Parent = folder
			table.insert(s.overlays, q)
			stats.overlays += 1
		end
	end
	local ip = if e.origin then e.cf.Position + (e.origin - e.cf.Position).Unit * math.min(e.size.X, e.size.Z) * 0.5 else e.pos
	if prof.dust then
		local d = prof.dust
		emit("dust_" .. e.mat, d.n * 0.4, ip, e.origin and (e.origin - e.cf.Position).Unit, dustSetup(d.color, d.size * 0.7, d.life, d.alpha, d.drift))
	end
	if prof.sparks then
		emit("spark_" .. e.mat, prof.sparks.n * 0.3, ip, nil, sparkSetup(prof.sparks.color, prof.sparks.life, prof.sparks.speed))
	end
	if not e.quiet then
		Sfx.Play(prof.snd.damaged, e.pos, { volume = 0.8 })
	end
end

---------------------------------------------------------------------------------------------------------- broken: physical
local function remnant(s: PartFx, p: BasePart)
	p.Parent = folder
	table.insert(s.remnants, p)
	stats.remnants += 1
end

-- does solid geometry continue past this edge of the broken panel? (frames, walls, floors - not the panel itself)
local edgeParams = OverlapParams.new()
edgeParams.FilterType = Enum.RaycastFilterType.Exclude
local function edgeTouches(e, fcf: CFrame, mid: Vector2, along: Vector2, len: number, inward: Vector2, depth: number): boolean
	local outward = -inward
	local c = fcf * Vector3.new(mid.X + outward.X * 0.35, mid.Y + outward.Y * 0.35, 0)
	local size = if along.X ~= 0 then Vector3.new(len * 0.8, 0.5, depth * 0.8) else Vector3.new(0.5, len * 0.8, depth * 0.8)
	edgeParams.FilterDescendantsInstances = { folder, e.part }
	for _, hit in workspace:GetPartBoundsInBox(fcf - fcf.Position + c, size, edgeParams) do
		if hit.CanCollide and hit.Transparency < 0.9 then
			return true
		end
	end
	return false
end

local function buildRemnants(e, s: PartFx, prof)
	if not DFX.Q.remnants or stats.remnants >= DFX.Q.remnantMax then
		return
	end
	local fcf, w, h, depth = faceOf(e.cf, e.size, e.origin)
	local kind = prof.remnant
	local edges = {
		{ Vector2.new(0, h / 2), Vector2.new(1, 0), w, Vector2.new(0, -1) }, -- top: along X, inward = -Y
		{ Vector2.new(0, -h / 2), Vector2.new(1, 0), w, Vector2.new(0, 1) }, -- bottom
		{ Vector2.new(-w / 2, 0), Vector2.new(0, 1), h, Vector2.new(1, 0) }, -- left
		{ Vector2.new(w / 2, 0), Vector2.new(0, 1), h, Vector2.new(-1, 0) }, -- right
	}
	local maxIn = math.min(w, h) * 0.09
	for ei, ed in edges do
		local mid, along, len, inward = ed[1], ed[2], ed[3], ed[4]
		if not edgeTouches(e, fcf, mid, along, len, inward, depth) then
			continue -- free edge: nothing was attached here, so nothing is left behind
		end
		if kind == "jagged" or kind == "rebar" then
			local n = math.clamp(math.floor(len / 1.1), 2, 10)
			for i = 1, n do
				local t = ((i - 0.5) / n - 0.5) * len
				local inn = maxIn * (0.3 + math.random() * 0.7)
				local seg = len / n * (0.8 + math.random() * 0.5)
				local c = mid + along * t + inward * (inn / 2)
				local q = newPart()
				q.Material = e.material or prof.chunk.mat
				q.Color = e.color:Lerp(Color3.new(0.2, 0.19, 0.17), 0.12 + math.random() * 0.15)
				local sz = if along.X ~= 0 then Vector3.new(seg, inn, depth * (0.7 + math.random() * 0.3)) else Vector3.new(inn, seg, depth * (0.7 + math.random() * 0.3))
				q.Size = sz
				q.CFrame = fcf * CFrame.new(c.X, c.Y, 0) * CFrame.Angles(0, 0, (math.random() - 0.5) * 0.35)
				remnant(s, q)
			end
			if kind == "rebar" and ei <= 2 then
				for _ = 1, 2 do
					local t = (math.random() - 0.5) * len * 0.8
					local base = mid + along * t
					local l1 = 0.6 + math.random() * 0.9
					local bend = (math.random() - 0.5) * 1.2
					local z = (math.random() - 0.5) * depth * 0.4
					local a = fcf * Vector3.new(base.X, base.Y, z)
					local dirIn = fcf:VectorToWorldSpace(Vector3.new(inward.X, inward.Y, 0))
					local b = a + dirIn * l1
					local c2 = b + (dirIn + fcf:VectorToWorldSpace(Vector3.new(0, 0, bend))).Unit * (0.4 + math.random() * 0.6)
					for _, seg in { { a, b }, { b, c2 } } do
						local r = newPart(Enum.PartType.Cylinder)
						r.Material = Enum.Material.CorrodedMetal
						r.Color = Color3.fromRGB(92, 64, 48)
						local L = (seg[2] - seg[1]).Magnitude
						r.Size = Vector3.new(L, 0.12, 0.12)
						r.CFrame = CFrame.lookAt((seg[1] + seg[2]) / 2, seg[2]) * CFrame.Angles(0, math.rad(90), 0)
						remnant(s, r)
					end
				end
			end
		elseif kind == "splinter" then
			-- broken plank ends: stubs on the side edges, one per plank row, varied lengths, a splintered tip each
			if ei >= 3 then
				local rows = math.max(2, math.floor(len / 0.9))
				for i = 1, rows do
					if math.random() < 0.85 then
						local t = ((i - 0.5) / rows - 0.5) * len
						local stub = maxIn * (0.3 + math.random() * 1.6)
						local rowH = len / rows * 0.92
						local c = mid + along * t + inward * (stub / 2)
						local q = newPart()
						q.Material = Enum.Material.WoodPlanks
						q.Color = e.color:Lerp(Color3.new(0.1, 0.07, 0.05), math.random() * 0.15)
						q.Size = Vector3.new(stub, rowH, depth * (0.75 + math.random() * 0.2))
						q.CFrame = fcf * CFrame.new(c.X, c.Y, 0)
						remnant(s, q)
						-- splintered tip: a thin light wedge sticking out of the stub end
						local wd = wedge()
						wd.Material = Enum.Material.WoodPlanks
						wd.Color = Color3.fromRGB(214, 170, 118)
						local tipL = 0.25 + math.random() * 0.45
						wd.Size = Vector3.new(depth * 0.3, tipL, rowH * (0.3 + math.random() * 0.4))
						local inward3 = fcf:VectorToWorldSpace(Vector3.new(inward.X, inward.Y, 0))
						local tipAt = fcf * Vector3.new(c.X + inward.X * (stub / 2 + tipL / 2), c.Y + (math.random() - 0.5) * rowH * 0.4, (math.random() - 0.5) * depth * 0.4)
						wd.CFrame = CFrame.fromMatrix(tipAt, fcf.LookVector, inward3)
						remnant(s, wd)
					end
				end
			end
		elseif kind == "shards" then
			local n = math.clamp(math.floor(len / 0.9), 2, 9)
			for i = 1, n do
				local t = ((i - 0.5) / n - 0.5) * len
				local inn = maxIn * (0.8 + math.random() * 2.2)
				local wd = wedge()
				wd.Material = Enum.Material.Glass
				wd.Color = e.color
				wd.Transparency = 0.45
				wd.Reflectance = 0.15
				wd.Size = Vector3.new(0.05, inn, len / n * (0.6 + math.random() * 0.5))
				local c = mid + along * t
				local inward3 = fcf:VectorToWorldSpace(Vector3.new(inward.X, inward.Y, 0))
				local along3 = fcf:VectorToWorldSpace(Vector3.new(along.X, along.Y, 0))
				local centre = fcf * Vector3.new(c.X, c.Y, 0) + inward3 * (inn / 2)
				wd.CFrame = CFrame.fromMatrix(centre, fcf.LookVector, inward3) * CFrame.Angles(0, 0, (math.random() - 0.5) * 0.2)
				remnant(s, wd)
			end
		elseif kind == "bent" then
			if ei == 1 or ei == 3 or math.random() < 0.4 then
				-- a torn flap hinged on the edge, bent away from the blast
				local fl = newPart()
				fl.Material = e.material or Enum.Material.DiamondPlate
				fl.Color = e.color:Lerp(Color3.new(0.15, 0.15, 0.16), 0.2)
				local inn = maxIn * 2.2
				local seg = len * (0.3 + math.random() * 0.3)
				local t = (math.random() - 0.5) * (len - seg)
				local c = mid + along * t
				local hinge = fcf * Vector3.new(c.X, c.Y, 0)
				local inward3 = fcf:VectorToWorldSpace(Vector3.new(inward.X, inward.Y, 0))
				local along3 = fcf:VectorToWorldSpace(Vector3.new(along.X, along.Y, 0))
				local ang = math.rad(30 + math.random() * 45)
				local dir = (inward3 * math.cos(ang) - fcf.LookVector * math.sin(ang)).Unit -- bent away from the origin side
				fl.Size = Vector3.new(seg, inn, 0.1)
				local right = along3
				local up = dir
				fl.CFrame = CFrame.fromMatrix(hinge + dir * (inn / 2), right, up, right:Cross(up).Unit)
				remnant(s, fl)
				-- hot torn edge, fades
				local hot = newPart()
				hot.Material = Enum.Material.Neon
				hot.Color = Color3.fromRGB(255, 110, 40)
				hot.Size = Vector3.new(seg * 0.9, 0.04, 0.06)
				hot.Transparency = 0.35
				hot.CFrame = CFrame.fromMatrix(hinge + dir * 0.03, right, up, right:Cross(up).Unit) -- glowing tear line at the hinge
				remnant(s, hot)
				task.spawn(function()
					for k = 1, 8 do
						task.wait(0.12)
						if hot.Parent then
							hot.Transparency = 0.35 + 0.65 * k / 8
						end
					end
				end)
			end
		end
	end
end

local function presentBrokenPhysical(e, s: PartFx, noRemnants: boolean?)
	local prof = P.Materials[e.mat] or P.Materials.stone
	local ch = prof.chunk
	local lod = lodMul(e.pos)
	local dir = if e.origin then (e.cf.Position - e.origin) else e.cf.LookVector
	if dir.Magnitude < 0.01 then
		dir = e.cf.LookVector
	end
	dir = dir.Unit
	local fl = floorBelow(e.cf.Position)
	local vol = e.size.X * e.size.Y * e.size.Z
	local sizeK = math.clamp(vol / 120, 0.5, 2.0) -- bigger panels give more pieces
	local n = budget(math.max(1, math.floor(ch.n * sizeK * DFX.Q.debris * lod + 0.5)))
	for _ = 1, n do
		local q = newPart()
		q.Material = e.material or ch.mat
		q.Color = e.color:Lerp(Color3.new(0.2, 0.19, 0.17), math.random() * 0.25)
		local r = ch.min + math.random() * (ch.max - ch.min)
		if ch.long then -- wood: boards / planks
			q.Size = Vector3.new(r, r * 0.5, ch.long * (0.5 + math.random() * 0.7))
		elseif ch.thin then -- glass panes
			q.Size = Vector3.new(r, r * (0.6 + math.random() * 0.8), ch.thin)
			q.Transparency = ch.transp or 0.3
			q.Reflectance = 0.2
		elseif ch.panel then -- metal: detached panels
			q.Size = Vector3.new(math.max(e.size.X, e.size.Z) * (0.2 + math.random() * 0.15), e.size.Y * (0.18 + math.random() * 0.12), 0.1)
		else
			q.Size = Vector3.new(r, r * (ch.flat or 0.8) * (0.6 + math.random() * 0.6), r * (0.5 + math.random() * 0.6))
		end
		local off = e.cf * Vector3.new((math.random() - 0.5) * e.size.X * 0.8, (math.random() - 0.5) * e.size.Y * 0.8, (math.random() - 0.5) * e.size.Z * 0.8)
		local spread = Vector3.new(math.random() - 0.5, math.random() * 0.6, math.random() - 0.5)
		local vel = (dir * (0.5 + math.random()) + spread) * ch.speed * (0.4 + math.random() * 0.6) + Vector3.new(0, ch.up * math.random(), 0)
		spawnPiece(q, off, vel, ch.life, ch.bounce, ch.spin, fl, if math.random() < 0.3 and DFX.Q.landSounds then prof.snd.land else nil)
	end
	-- fine fragments
	local f = prof.fine
	local nf = budget(math.floor(f.n * DFX.Q.fine * lod * sizeK + 0.5))
	for _ = 1, nf do
		local q = newPart()
		local r = f.min + math.random() * (f.max - f.min)
		if f.splinter then
			q.Material = Enum.Material.WoodPlanks
			q.Color = e.color:Lerp(Color3.fromRGB(215, 170, 120), 0.4)
			q.Size = Vector3.new(r * 0.5, r * 0.5, r * 6)
		elseif f.glint then
			q.Material = Enum.Material.Glass
			q.Color = Color3.fromRGB(220, 240, 255)
			q.Transparency = 0.2
			q.Reflectance = 0.4
			q.Size = Vector3.new(r, r, 0.04)
		else
			q.Material = e.material or ch.mat
			q.Color = e.color:Lerp(Color3.new(0.25, 0.24, 0.22), 0.2)
			q.Size = Vector3.one * r
		end
		local off = e.cf * Vector3.new((math.random() - 0.5) * e.size.X * 0.6, (math.random() - 0.5) * e.size.Y * 0.6, (math.random() - 0.5) * e.size.Z * 0.6)
		local vel = (dir + Vector3.new(math.random() - 0.5, math.random() * 0.7, math.random() - 0.5)).Unit * f.speed * (0.5 + math.random() * 0.7)
		spawnPiece(q, off, vel, 1.6, 0.2, 12, fl, nil)
	end
	-- dust / sparks
	if prof.dust then
		local d = prof.dust
		emit("dust_" .. e.mat, d.n * sizeK, e.cf.Position, dir, dustSetup(d.color, d.size, d.life, d.alpha, d.drift))
		-- low settle puff at the floor
		emit("dust_" .. e.mat, d.n * 0.4 * sizeK, Vector3.new(e.cf.Position.X, fl + 0.5, e.cf.Position.Z), Vector3.new(0, 1, 0), dustSetup(d.color, d.size, d.life, d.alpha, d.drift))
	end
	if prof.sparks then
		local sp = prof.sparks
		emit("spark_" .. e.mat, sp.n, e.cf.Position, dir, sparkSetup(sp.color, sp.life, sp.speed))
	end
	if not noRemnants then
		buildRemnants(e, s, prof)
	end
	if not e.quiet then
		Sfx.Play(prof.snd.broken, e.pos)
	end
end

---------------------------------------------------------------------------------------------------------- broken: corruption
local function voxelGrid(e, maxN: number)
	local v = P.Corrupt.voxel
	local nx = math.max(1, math.floor(e.size.X / v + 0.5))
	local ny = math.max(1, math.floor(e.size.Y / v + 0.5))
	local nz = math.max(1, math.floor(e.size.Z / v + 0.5))
	while nx * ny * nz > maxN do
		if nx >= ny and nx >= nz then
			nx = math.max(1, math.floor(nx * 0.75))
		elseif ny >= nz then
			ny = math.max(1, math.floor(ny * 0.75))
		else
			nz = math.max(1, math.floor(nz * 0.75))
		end
	end
	return nx, ny, nz
end

local function corruptionCubes(e, reverse: boolean, onDone: (() -> ())?)
	local maxN = DFX.Q.voxelMax
	local nx, ny, nz = voxelGrid(e, maxN)
	local cs = Vector3.new(e.size.X / nx, e.size.Y / ny, e.size.Z / nz)
	local cubes = {}
	local sweep = if e.origin then (e.cf.Position - e.origin).Unit else e.cf.RightVector
	local span = e.size.Magnitude
	for ix = 1, nx do
		for iy = 1, ny do
			for iz = 1, nz do
				local lp = Vector3.new((ix - 0.5) * cs.X - e.size.X / 2, (iy - 0.5) * cs.Y - e.size.Y / 2, (iz - 0.5) * cs.Z - e.size.Z / 2)
				local home = e.cf * CFrame.new(lp)
				local q = newPart()
				q.Material = e.material or Enum.Material.SmoothPlastic
				q.Color = e.color
				q.Size = cs * 0.98
				q.CFrame = home
				q.Parent = folder
				local along = (home.Position - e.cf.Position):Dot(sweep) / span + 0.5
				table.insert(cubes, { q = q, home = home, t = math.clamp(along, 0, 1) * 0.55 + math.random() * 0.15, j = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5), up = 4 + math.random() * 10 })
				stats.overlays += 1
			end
		end
	end
	local life = if reverse then P.Corrupt.repair else P.Corrupt.life
	local t0 = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local k = (os.clock() - t0) / life
		for _, c in cubes do
			local local_t = math.clamp((k - c.t * (if reverse then 0.6 else 1)) / 0.45, 0, 1)
			if reverse then
				local_t = 1 - local_t -- cubes fly IN and settle
			end
			if local_t <= 0 then
				c.q.CFrame = c.home
				c.q.Color = e.color
				c.q.Material = e.material or Enum.Material.SmoothPlastic
				c.q.Transparency = 0
				c.q.Size = cs * 0.98
			else
				local flick = (math.floor(os.clock() * 30 + c.t * 97) % 3)
				-- only part of the cubes glow at any moment (less bloom, still clearly "digital")
				c.q.Material = if flick == 2 then (e.material or Enum.Material.SmoothPlastic) else Enum.Material.Neon
				c.q.Color = if flick == 0 then P.Corrupt.a elseif flick == 1 then P.Corrupt.b else e.color:Lerp(P.Corrupt.a, 0.3)
				local jit = if local_t < 0.35 then c.j * 0.35 else c.j * 0.35 + Vector3.new(0, c.up * (local_t - 0.35) ^ 1.5, 0)
				-- pixel snap: quantise the offset so it reads as digital, not physical
				jit = Vector3.new(math.floor(jit.X / 0.25) * 0.25, math.floor(jit.Y / 0.25) * 0.25, math.floor(jit.Z / 0.25) * 0.25)
				c.q.CFrame = c.home + jit
				c.q.Size = cs * 0.98 * (1 - local_t * 0.8)
				c.q.Transparency = math.clamp((local_t - 0.5) * 2, 0, 1)
			end
		end
		if k >= 1 + 0.6 then
			conn:Disconnect()
			for _, c in cubes do
				freePart(c.q)
				stats.overlays -= 1
			end
			if onDone then
				onDone()
			end
		end
	end)
	emit("pix_a", 14, e.cf.Position, Vector3.new(0, 1, 0), pixelSetup(P.Corrupt.a))
	emit("pix_b", 10, e.cf.Position, Vector3.new(0, 1, 0), pixelSetup(P.Corrupt.b))
end

---------------------------------------------------------------------------------------------------------- broken: collapse
local function fallingSlab(e, simulation: boolean)
	-- the whole section falls as one cosmetic copy, then breaks into its material debris where it lands
	local q = newPart()
	q.Material = if simulation then Enum.Material.SmoothPlastic else (e.material or Enum.Material.Slate)
	q.Color = if simulation then e.color:Lerp(Color3.new(0.5, 0.55, 0.6), 0.6) else e.color
	q.Size = e.size
	q.CFrame = e.cf
	q.Parent = folder
	stats.overlays += 1
	local box
	if simulation then
		box = Instance.new("SelectionBox")
		box.Adornee = q
		box.Color3 = P.Collapse.grid
		box.LineThickness = 0.06
		box.SurfaceTransparency = 0.85
		box.SurfaceColor3 = P.Collapse.grid
		box.Parent = q
	end
	local fl = floorBelow(e.cf.Position)
	local axis = Vector3.new(math.random() - 0.5, 0, math.random() - 0.5).Unit
	local t0 = os.clock()
	local v = 0
	local pos = e.cf.Position
	local rot = e.cf - e.cf.Position
	local tilt = 0
	local conn
	if simulation then
		-- simulation collapse: the section derezzes - lifts and drifts apart with its wire box flickering, horizontal
		-- scan slices sweeping through it, then evaporates into pixels. Never "lands" (it is not physical).
		local slices = {}
		local nS = if DFX.Q.voxelMax >= 36 then 4 else 2
		for i = 1, nS do
			local sl = newPart()
			sl.Material = Enum.Material.Neon
			sl.Color = P.Collapse.grid
			sl.Transparency = 0.55
			sl.Size = Vector3.new(e.size.X * 1.02, 0.06, e.size.Z * 1.02)
			sl.Parent = folder
			slices[i] = sl
		end
		conn = RunService.RenderStepped:Connect(function(dt)
			local age = os.clock() - t0
			local k = age / 1.6
			-- lifts off and drifts apart (reads as "unloaded from the simulation", never hidden inside the structure)
			pos += Vector3.new(0, (3.5 + 6 * k) * dt, 0) + axis * 2.2 * dt
			local shift = Vector3.new(math.floor(math.sin(age * 37) * 2) * 0.12, 0, 0) -- quantised jitter
			q.CFrame = CFrame.new(pos + shift) * rot
			q.Transparency = math.clamp(k * 1.1, 0, 1)
			if box then
				box.Transparency = if math.floor(age * 20) % 4 == 0 then 0.7 else 0.1
			end
			for i, sl in slices do
				local y = pos.Y + e.size.Y * (0.5 - ((age * 1.6 + i / nS) % 1))
				sl.CFrame = CFrame.new(pos.X, y, pos.Z) * rot
				sl.Transparency = 0.55 + 0.45 * k
			end
			if k >= 1 then
				conn:Disconnect()
				if box then
					box:Destroy()
				end
				for _, sl in slices do
					freePart(sl)
				end
				freePart(q)
				stats.overlays -= 1
				emit("pix_a", 16, pos, Vector3.new(0, 1, 0), pixelSetup(P.Corrupt.a))
				emit("pix_b", 8, pos, Vector3.new(0, 1, 0), pixelSetup(P.Collapse.grid))
			end
		end)
		return
	end
	conn = RunService.RenderStepped:Connect(function(dt)
		local age = os.clock() - t0
		v += (if simulation then GRAV * 0.35 else GRAV * 0.8) * dt
		pos -= Vector3.new(0, v * dt, 0)
		tilt += dt * (if simulation then 0.25 else 0.9)
		q.CFrame = CFrame.new(pos) * CFrame.fromAxisAngle(axis, tilt) * rot
		if simulation then
			-- derez: slices fade bottom-up, wire box flickers
			q.Transparency = math.clamp(age / 1.2, 0, 1)
			if box then
				box.Transparency = if math.floor(age * 20) % 4 == 0 then 0.6 else 0
			end
		end
		local bottom = pos.Y - e.size.Y / 2
		if bottom <= fl or age > 3 then
			conn:Disconnect()
			if box then
				box:Destroy()
			end
			freePart(q)
			stats.overlays -= 1
			local land = table.clone(e)
			land.cf = CFrame.new(Vector3.new(pos.X, fl + e.size.Y * 0.25, pos.Z)) * rot
			land.size = Vector3.new(e.size.X, e.size.Y * 0.5, e.size.Z)
			land.origin = land.cf.Position + Vector3.new(0, 4, 0)
			land.pos = land.cf.Position
			if simulation then
				corruptionCubes(land, false, nil)
				Sfx.Play("dfx_corrupt_break", land.pos, { volume = 0.6, pitch = 0.8 })
			else
				presentBrokenPhysical(land, { overlays = {}, remnants = {}, broken = true }, true)
				DFX.Shake(0.25)
			end
		end
	end)
end

local warnBoxes: { Instance } = {}
local function presentCollapseWarn(e)
	local sim = e.style == "simulation"
	if sim then
		Sfx.Play(P.Collapse.snd.warn, e.parts[1] and e.parts[1].Position)
	else
		Sfx.Play(P.Collapse.snd.physwarn, e.parts[1] and e.parts[1].Position)
	end
	for _, p in e.parts do
		if typeof(p) == "Instance" and p:IsA("BasePart") then
			if sim then
				local b = Instance.new("SelectionBox")
				b.Adornee = p
				b.Color3 = P.Collapse.warn
				b.LineThickness = 0.05
				b.Parent = folder
				table.insert(warnBoxes, b)
				task.spawn(function()
					local t0 = os.clock()
					while b.Parent and os.clock() - t0 < (e.warn or 0.45) + (e.lead or 1) do
						b.Color3 = if math.floor((os.clock() - t0) * 12) % 2 == 0 then P.Collapse.warn else P.Collapse.grid
						task.wait(0.04)
					end
					b:Destroy()
				end)
			else
				-- physical: dust trickles from under each section + a short creak
				local prof = P.Materials[p:GetAttribute("DFX_Material") or "stone"] or P.Materials.stone
				if prof.dust then
					local d = prof.dust
					emit("dust_" .. (p:GetAttribute("DFX_Material") or "stone"), 4, p.Position - Vector3.new(0, p.Size.Y / 2, 0), Vector3.new(0, -1, 0), dustSetup(d.color, d.size * 0.6, d.life, d.alpha * 0.8, d.drift))
				end
			end
		end
	end
	if not sim then
		DFX.Shake(0.12)
	end
end

DFX.CollapseWarn = function(e)
	presentCollapseWarn(e)
end

---------------------------------------------------------------------------------------------------------- state events
function DFX.OnState(e)
	local t0 = os.clock()
	stats.events += 1
	local p: BasePart = e.part
	if e.state == "damaged" then
		if p then
			pf(p).damaged = true
		end
		if e.replaced then
			-- the map's DFX_Damaged stage replaced this member: no crack overlays on a hidden part, just the burst
			local prof = P.Materials[e.mat] or P.Materials.stone
			if prof.dust then
				local d = prof.dust
				emit("dust_" .. e.mat, 6, e.pos, nil, dustSetup(d.color, d.size, d.life, d.alpha, d.drift))
			end
			if not e.quiet then
				Sfx.Play(prof.snd.damaged, e.pos, { volume = 0.8 })
			end
		else
			presentDamaged(e)
		end
	elseif e.state == "broken" and p then
		local s = pf(p)
		s.broken = true
		s.style = e.style
		clearList(s.overlays, "overlays")
		if s.color0 then
			p.Color = s.color0
		end
		if e.cat == "collapse" and (e.style == "simulation" or e.style == "physical") then
			fallingSlab(e, e.style == "simulation")
			if e.style ~= "simulation" then
				Sfx.Play(P.Collapse.snd.rumble, e.pos, { volume = 0.7 })
			else
				Sfx.Play(P.Collapse.snd.rumble, e.pos, { volume = 0.5, pitch = 0.8 })
			end
		elseif e.style == "corruption" then
			corruptionCubes(e, false, nil)
			Sfx.Play(P.Corrupt.snd.broken, e.pos)
		else
			presentBrokenPhysical(e, s)
		end
	end
	local ms = (os.clock() - t0) * 1000
	stats.handlerMs += ms
	stats.handlerMax = math.max(stats.handlerMax, ms)
end

-- root (facility v1): reset only parts under that instance (area reset); nil = everything
function DFX.OnReset(root: Instance?)
	for p, s in parts do
		if root and not p:IsDescendantOf(root) then
			continue
		end
		parts[p] = nil
		clearList(s.overlays, "overlays")
		clearList(s.remnants, "remnants")
		if s.color0 and p.Parent then
			p.Color = s.color0
		end
		if s.broken and p.Parent then
			if s.style == "corruption" then
				-- repair: data cubes fly back in, then the real part shows
				p.LocalTransparencyModifier = 1
				corruptionCubes({ cf = p.CFrame, size = p.Size, color = s.color0 or p.Color, material = p.Material, pos = p.Position }, true, function()
					if p.Parent then
						p.LocalTransparencyModifier = 0
					end
				end)
				Sfx.Play(P.Corrupt.snd.repair, p.Position, { volume = 0.5 })
			else
				-- physical repair: short fade-in so a restored wall never pops
				p.LocalTransparencyModifier = 1
				task.spawn(function()
					for k = 1, 8 do
						task.wait(0.03)
						if p.Parent then
							p.LocalTransparencyModifier = 1 - k / 8
						end
					end
				end)
			end
		end
	end
	for _, b in warnBoxes do
		b:Destroy()
	end
	table.clear(warnBoxes)
end

---------------------------------------------------------------------------------------------------------- impacts / explosions
local holes: { BasePart } = {}
-- v2 (S1 change 2): opts = { own: boolean?, kind: "world"|"body"|"head"|"muzzle_blocked", material: string? }
function DFX.Impact(pos: Vector3, normal: Vector3?, hitPart: BasePart?, _weapon: string?, opts: any?)
	local o = opts or {}
	local kind = o.kind or "world"
	if kind == "body" or kind == "head" then
		return -- characters: no surface mark or chips; hit sounds belong to hit_confirm
	end
	local cam = workspace.CurrentCamera
	if not normal then
		local back = if cam then (cam.CFrame.Position - pos) else Vector3.new(0, 1, 0)
		normal = if back.Magnitude > 1e-3 then back.Unit else Vector3.new(0, 1, 0)
	end
	local n: Vector3 = normal :: Vector3
	if not hitPart and not o.material then
		local hit = workspace:Raycast(pos + n * 0.5, -n * 1.5, rp)
		if hit then
			hitPart = hit.Instance :: BasePart
			n = hit.Normal
			pos = hit.Position
		end
	end
	local mat = "stone"
	if typeof(o.material) == "string" and P.Materials[o.material] then
		mat = o.material
	elseif hitPart then
		mat = hitPart:GetAttribute("DFX_Material") or P.FromEnum(hitPart.Material)
		mat = string.split(mat, "+")[1]
	end
	local prof = P.Materials[mat] or P.Materials.stone
	local vol = if o.own == false then 0.45 else 0.7
	if kind == "muzzle_blocked" then
		if prof.dust then
			local d = prof.dust
			emit("dust_" .. mat, 2, pos, n, dustSetup(d.color, d.size * 0.25, d.life * 0.4, d.alpha, d.drift))
		end
		Sfx.Play(prof.snd.hit, pos, { volume = vol * 0.6 })
		return
	end
	normal = n
	-- bullet mark (pooled, max 40)
	if DFX.Q.cracks then
		local h = newPart(Enum.PartType.Cylinder)
		h.Material = Enum.Material.SmoothPlastic
		h.Color = if mat == "metal" then Color3.fromRGB(70, 65, 60) elseif mat == "glass" then Color3.fromRGB(230, 240, 255) else Color3.fromRGB(30, 27, 24)
		h.Transparency = if mat == "glass" then 0.3 else 0.1
		h.Size = Vector3.new(0.03, 0.22, 0.22)
		h.CFrame = CFrame.lookAt(pos + normal * 0.012, pos + normal * 2) * CFrame.Angles(0, math.rad(90), 0)
		h.Parent = folder
		table.insert(holes, h)
		if #holes > 40 then
			freePart(table.remove(holes, 1) :: BasePart)
		end
	end
	if prof.dust then
		local d = prof.dust
		emit("dust_" .. mat, 3, pos, normal, dustSetup(d.color, d.size * 0.35, d.life * 0.6, d.alpha, d.drift))
	end
	if prof.sparks then
		emit("spark_" .. mat, if mat == "metal" then 8 else 3, pos, normal, sparkSetup(prof.sparks.color, prof.sparks.life * 0.6, prof.sparks.speed))
	end
	local nchips = budget(math.floor(3 * DFX.Q.fine * lodMul(pos) + 0.5))
	for _ = 1, nchips do
		local q = newPart()
		local r = prof.fine.min + math.random() * (prof.fine.max - prof.fine.min)
		q.Material = if prof.fine.splinter then Enum.Material.WoodPlanks else prof.chunk.mat
		q.Color = if hitPart then hitPart.Color else Color3.fromRGB(150, 145, 140)
		q.Size = if prof.fine.splinter then Vector3.new(r * 0.5, r * 0.5, r * 4) else Vector3.one * r
		spawnPiece(q, pos + normal * 0.1, (normal + Vector3.new(math.random() - 0.5, math.random(), math.random() - 0.5)).Unit * 18, 0.8, 0.2, 14, nil, nil)
	end
	Sfx.Play(prof.snd.hit, pos, { volume = vol })
end

-- v2 (S1 change 4): entry points for S1's destruct_break / destruct_crack hooks.
-- info = { part, pos, cf, size, color, kind (CC_Kind), cat, material (Enum.Material or name) }. Idempotent: if the server
-- already sent dfx_state for this part, the call does nothing.
local function fromInfo(info: any, state: string)
	local p: BasePart? = info.part
	local matName = (p and p:GetAttribute("DFX_Material")) or nil
	if typeof(matName) ~= "string" then
		local m = info.material
		matName = if typeof(m) == "EnumItem" then P.FromEnum(m) elseif typeof(m) == "string" and P.Materials[m] then m else "concrete"
	end
	matName = string.split(matName, "+")[1]
	return {
		part = p,
		state = state,
		pos = info.pos or (p and p.Position),
		cf = info.cf or (p and p.CFrame),
		size = info.size or (p and p.Size),
		color = info.color or (p and p.Color),
		material = if typeof(info.material) == "EnumItem" then info.material elseif p then p.Material else Enum.Material.Concrete,
		mat = matName,
		style = (p and p:GetAttribute("DFX_Style")) or "physical",
		kind = info.kind,
		cat = info.cat,
		quiet = info.quiet,
	}
end
function DFX.Break(info: any)
	local p = info and info.part
	if not p or (parts[p] and parts[p].broken) then
		return
	end
	DFX.OnState(fromInfo(info, "broken"))
end
function DFX.Crack(info: any)
	local p = info and info.part
	if not p or (parts[p] and (parts[p].damaged or parts[p].broken)) then
		return
	end
	DFX.OnState(fromInfo(info, "damaged"))
end

local scorches: { BasePart } = {}
function DFX.Explosion(pos: Vector3, radius: number, kind: string?)
	local t0 = os.clock()
	local lod = lodMul(pos)
	-- core flash (very short: readable, not blinding)
	local core = newPart(Enum.PartType.Ball)
	core.Material = Enum.Material.Neon
	core.Color = Color3.fromRGB(255, 214, 150)
	core.Size = Vector3.one * radius * 0.4
	core.CFrame = CFrame.new(pos)
	core.Parent = folder
	stats.overlays += 1
	local light
	if DFX.Q.lights then
		light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 170, 90)
		light.Range = radius * 2.2
		light.Brightness = 4
		light.Shadows = false
		light.Parent = core
	end
	task.spawn(function()
		local life = 0.16
		local st = os.clock()
		while os.clock() - st < life do
			local k = (os.clock() - st) / life
			core.Size = Vector3.one * radius * (0.4 + 0.9 * k)
			core.Transparency = 0.1 + 0.9 * k
			if light then
				light.Brightness = 4 * (1 - k)
			end
			RunService.RenderStepped:Wait()
		end
		if light then
			light:Destroy()
		end
		freePart(core)
		stats.overlays -= 1
	end)
	-- ground ring + scorch
	local hit = workspace:Raycast(pos + Vector3.new(0, 0.5, 0), Vector3.new(0, -radius, 0), rp)
	if hit then
		local ring = newPart(Enum.PartType.Cylinder)
		ring.Material = Enum.Material.Neon
		ring.Color = Color3.fromRGB(255, 230, 200)
		ring.Transparency = 0.6
		ring.CFrame = CFrame.new(hit.Position + Vector3.new(0, 0.08, 0)) * CFrame.Angles(0, 0, math.rad(90))
		ring.Size = Vector3.new(0.05, radius * 0.5, radius * 0.5)
		ring.Parent = folder
		task.spawn(function()
			local st = os.clock()
			while os.clock() - st < 0.25 do
				local k = (os.clock() - st) / 0.25
				ring.Size = Vector3.new(0.05, radius * (0.5 + 1.8 * k), radius * (0.5 + 1.8 * k))
				ring.Transparency = 0.6 + 0.4 * k
				RunService.RenderStepped:Wait()
			end
			freePart(ring)
		end)
		if DFX.Q.cracks then
			local sc = newPart(Enum.PartType.Cylinder)
			sc.Material = Enum.Material.SmoothPlastic
			sc.Color = Color3.fromRGB(34, 28, 24)
			sc.Transparency = 0.45
			sc.Size = Vector3.new(0.04, radius * 0.5, radius * 0.5)
			sc.CFrame = CFrame.new(hit.Position + Vector3.new(0, 0.03, 0)) * CFrame.Angles(0, 0, math.rad(90))
			sc.Parent = folder
			table.insert(scorches, sc)
			task.delay(8, function()
				for k = 1, 10 do
					task.wait(0.1)
					sc.Transparency = 0.45 + 0.055 * k
				end
				local i = table.find(scorches, sc)
				if i then
					table.remove(scorches, i)
				end
				freePart(sc)
			end)
			while #scorches > 12 do
				freePart(table.remove(scorches, 1) :: BasePart)
			end
		end
	end
	emit("boom_fire", 10 * lod, pos, Vector3.new(0, 1, 0), function(e)
		e.Texture = TEX_FIRE
		e.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 240, 200)), ColorSequenceKeypoint.new(0.4, Color3.fromRGB(255, 140, 50)), ColorSequenceKeypoint.new(1, Color3.fromRGB(80, 40, 30)) })
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3), NumberSequenceKeypoint.new(1, 6) })
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
		e.Lifetime = NumberRange.new(0.18, 0.35)
		e.Speed = NumberRange.new(10, 26)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Drag = 6
		e.LightEmission = 1
	end)
	emit("boom_smoke", 8 * lod, pos, Vector3.new(0, 1, 0), dustSetup(Color3.fromRGB(70, 66, 62), radius * 0.55, 1.5, 0.45, 8))
	emit("boom_spark", 22 * lod, pos, Vector3.new(0, 1, 0), sparkSetup(Color3.fromRGB(255, 200, 110), 0.7, 48))
	-- shake: by distance, hard-capped (never blurs aim)
	local cam = workspace.CurrentCamera
	if cam then
		local d = (cam.CFrame.Position - pos).Magnitude
		local k = math.clamp(1 - d / (radius * 3), 0, 1)
		if k > 0 then
			DFX.Shake(math.min(P.ShakeCap, 0.5 * k) * DFX.Q.shake, pos) -- a request only (OnShake listeners)
		end
		local id = if kind == "rpg" then "exp_rpg" elseif kind == "mine" then "exp_mine" else "exp_grenade"
		if d > 160 then
			Sfx.Play("exp_far", pos, { maxDist = 600 })
		else
			Sfx.Play(id, pos, { maxDist = 400 })
		end
	end
	local ms = (os.clock() - t0) * 1000
	stats.handlerMs += ms
	stats.handlerMax = math.max(stats.handlerMax, ms)
end

---------------------------------------------------------------------------------------------------------- quality
function DFX.SetQuality(name: string)
	local q = P.Quality[name]
	if not q then
		return false
	end
	DFX.QualityName = name
	DFX.Q = q
	Sfx.MaxVoices = if name == "High" then 40 elseif name == "Medium" then 28 elseif name == "Low" then 18 else 10
	local lp = Players.LocalPlayer
	if lp then
		lp:SetAttribute("DFX_Quality", name)
	end
	local F = fxm()
	if F then
		F.Reduced = (name == "Low" or name == "Minimal") -- the old Reduced Effects switch follows the one source
	end
	qualityEvent:Fire(name)
	return true
end

function DFX.Counts()
	return { pieces = #pieces, remnants = stats.remnants, overlays = stats.overlays, folderChildren = #folder:GetChildren(), sounds = Sfx.Live(), quality = DFX.QualityName }
end

function DFX.Start()
	-- v2 (S1 change 6): every DFX part lives under Fx.Folder() (workspace.CoreRoundFx), which S1's raycasts exclude
	local F = fxm()
	local root: Instance? = F and F.Folder and F.Folder()
	if not root then
		root = workspace:FindFirstChild("CoreRoundFx")
		if not root then
			local f = Instance.new("Folder")
			f.Name = "CoreRoundFx" -- Fx.Start() adopts this folder by name
			f.Parent = workspace
			root = f
		end
	end
	folder = (root :: Instance):FindFirstChild("DFX") :: Folder?
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "DFX"
		folder.Parent = root
	end
	emitHost = Instance.new("Part")
	emitHost.Name = "DFX_EmitHost"
	emitHost.Anchored = true
	emitHost.CanCollide = false
	emitHost.CanQuery = false
	emitHost.CanTouch = false
	emitHost.Transparency = 1
	emitHost.Size = Vector3.one * 0.2
	emitHost.CFrame = CFrame.new(0, -500, 0)
	emitHost.Parent = folder
	local ex = { folder }
	local lp = Players.LocalPlayer
	local function refresh()
		local list = { folder }
		for _, pl in Players:GetPlayers() do
			if pl.Character then
				table.insert(list, pl.Character)
			end
		end
		local fx = workspace:FindFirstChild("CoreRoundFx")
		if fx then
			table.insert(list, fx)
		end
		rp.FilterDescendantsInstances = list
	end
	rp.FilterDescendantsInstances = ex
	refresh()
	if lp then
		lp.CharacterAdded:Connect(function()
			task.defer(refresh)
		end)
	end
	Players.PlayerAdded:Connect(function(pl)
		pl.CharacterAdded:Connect(function()
			task.defer(refresh)
		end)
	end)
	RunService.RenderStepped:Connect(stepPieces)
end

return DFX
