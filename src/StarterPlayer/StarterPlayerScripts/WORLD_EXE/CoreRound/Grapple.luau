--!strict
-- Grapple (Movement Foundation v1, client): the Light-class grapple hook (equipped ability only).
--   aim      the camera crosshair (Aim.Ray), hitscan up to Grapple.Range from the chest
--   attach   only on an anchored, collidable surface that does not face down (no roof undersides), with a clear line
--            from the chest (never through geometry). A miss fails gracefully: short red tick, no cooldown spent
--            (MissCooldown only stops re-try spam)
--   pull     LinearVelocity (finite force) toward the anchor, ramping to PullSpeed; movement keys steer sideways
--   release  press the ability again (cancel), jump (release + small hop), arrive (ReleaseDistance; a pop up onto a
--            floor / roof top or ledge lip), cable cut by geometry, head-on obstacle, ceiling, MaxSeconds, death,
--            respawn, unequip (class change), server rejection. Momentum is kept on release (capped)
--   server   validates activation (eligibility from ITS class record, cooldown, range, line of sight, surface,
--            alive, stun) and publishes Character.MF_GrapplePt while it is active; every client draws the cable from
--            that (this client draws its own immediately - prediction)
-- Velocity ownership: MoveState "grapple" (forced claim: ends a slide / dash / wall-run / vault cleanly).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local CoreRound = ReplicatedStorage:WaitForChild("WORLD_EXE"):WaitForChild("CoreRound")
local CoreConfig = require(CoreRound:WaitForChild("CoreConfig"))
local CoreGeom = require(CoreRound:WaitForChild("CoreGeom"))
local MoveState = require(script.Parent:WaitForChild("MoveState"))
local Fx = require(script.Parent:WaitForChild("Fx"))

local Grapple = {}

local player = Players.LocalPlayer

local function tune(k: string): number
	return CoreConfig.Tune("Grapple", k)
end

type G = {
	n: number,
	point: Vector3,
	normal: Vector3,
	t0: number,
	att: Attachment,
	lv: LinearVelocity,
	speed: number,
	lastLos: number,
	startPos: Vector3,
	peak: number,
	part: BasePart,
}
local g: G? = nil
local seq = 0
local missUntil = 0
local predictedReady = 0 -- server time
local jumpQueued = false

local deps = {
	send = function(_op: string, _p: { [string]: any }) end,
	ability = function(): string
		return "none"
	end,
	stunned = function(): boolean
		return false
	end,
	setBoost = function(_v: number) end,
	rebase = function() end,
	aimRay = function(): Ray
		local cam = workspace.CurrentCamera
		return Ray.new(cam.CFrame.Position, cam.CFrame.LookVector)
	end,
}

Grapple.Log = {} :: { { [string]: any } }
local function note(e: { [string]: any })
	e.t = os.clock()
	table.insert(Grapple.Log, e)
	if #Grapple.Log > 200 then
		table.remove(Grapple.Log, 1)
	end
end

local function parts(): (Humanoid?, BasePart?)
	local c = player.Character
	if not c then
		return nil, nil
	end
	return c:FindFirstChildOfClass("Humanoid"), c:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
local function setFilter()
	local c = player.Character
	local list: { Instance } = {}
	if c then
		table.insert(list, c)
	end
	table.insert(list, Fx.Folder())
	local cables = workspace:FindFirstChild("MF_Cables")
	if cables then
		table.insert(list, cables)
	end
	params.FilterDescendantsInstances = list
end

function Grapple.Active(): boolean
	return g ~= nil
end

-- seconds until ready (server-published time, or the local prediction right after an activation)
function Grapple.ReadyIn(): number
	local srv = player:GetAttribute("MF_GrappleReadyAt")
	local at = math.max(if typeof(srv) == "number" then srv else 0, predictedReady)
	return math.max(0, at - workspace:GetServerTimeNow(), missUntil - os.clock())
end

---------------------------------------------------------------------------------------------------- cable visuals
-- one Beam per character: hand attachment -> an attachment on the Terrain at the anchor. Local character: drawn from
-- the local state at once; others: from the replicated MF_GrapplePt attribute.
local cableFolder: Folder? = nil
type Cable = { beam: Beam, a1: Attachment, a0: Attachment? }
local cables: { [Model]: Cable } = {}

local function folder(): Folder
	if cableFolder and cableFolder.Parent then
		return cableFolder
	end
	local f = Instance.new("Folder")
	f.Name = "MF_Cables"
	f.Parent = workspace
	cableFolder = f
	return f
end

local function handAttachment(c: Model): Attachment?
	local hand = c:FindFirstChild("RightHand") or c:FindFirstChild("Right Arm") or c:FindFirstChild("HumanoidRootPart")
	if not hand or not hand:IsA("BasePart") then
		return nil
	end
	local a = hand:FindFirstChild("MF_CableA") :: Attachment?
	if not a then
		local na = Instance.new("Attachment")
		na.Name = "MF_CableA"
		na.Parent = hand
		a = na
	end
	return a
end

local function drawCable(c: Model, point: Vector3?, color: Color3)
	local cb = cables[c]
	if not point then
		if cb then
			cb.beam:Destroy()
			cb.a1:Destroy()
			cables[c] = nil
		end
		return
	end
	local a0 = handAttachment(c)
	if not a0 then
		return
	end
	if not cb then
		local a1 = Instance.new("Attachment")
		a1.Name = "MF_CableB"
		a1.Parent = workspace.Terrain
		local beam = Instance.new("Beam")
		beam.Name = "MF_Cable"
		beam.Width0, beam.Width1 = 0.16, 0.12
		beam.FaceCamera = true
		beam.LightEmission = 0.6
		beam.Transparency = NumberSequence.new(0.05)
		beam.Segments = 1
		beam.Parent = folder()
		cb = { beam = beam, a1 = a1 }
		cables[c] = cb
	end
	local cur = cb :: Cable
	cur.a1.WorldPosition = point :: Vector3
	cur.beam.Attachment0 = a0
	cur.beam.Attachment1 = cur.a1
	cur.beam.Color = ColorSequence.new(color)
end

local function missTick(from: Vector3, to: Vector3)
	if Fx.Reduced then
		return
	end
	local p = Instance.new("Part")
	p.Name = "MF_Miss"
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.Neon
	p.Color = Color3.fromRGB(255, 70, 70)
	local len = (to - from).Magnitude
	p.Size = Vector3.new(0.08, 0.08, len)
	p.CFrame = CFrame.lookAt((from + to) / 2, to)
	p.Parent = folder()
	task.delay(0.15, function()
		p:Destroy()
	end)
end

---------------------------------------------------------------------------------------------------- activation
local function grappleable(inst: Instance): boolean
	return inst:IsA("BasePart") and inst.Anchored and inst.CanCollide and inst:GetAttribute("MF_NoGrapple") ~= true
end

local function miss(why: string, from: Vector3, to: Vector3): string
	missUntil = os.clock() + tune("MissCooldown")
	Fx.Sound("deny")
	missTick(from, to)
	note({ kind = "grapple_miss", why = why })
	return why
end

local function cleanup(why: string, carry: boolean)
	local cur = g
	if not cur then
		return
	end
	g = nil
	local hum, hrp = parts()
	cur.lv:Destroy()
	cur.att:Destroy()
	MoveState.Release("grapple")
	if player.Character then
		drawCable(player.Character, nil, Color3.new())
	end
	if hrp and carry then
		local v = hrp.AssemblyLinearVelocity
		local mag = v.Magnitude
		if mag > tune("MaxSpeed") then
			v = v.Unit * tune("MaxSpeed")
		end
		local up = math.min(v.Y, tune("ReleaseUpCap"))
		if why == "arrive" or why == "blocked" then
			-- landing on a top surface or a ledge lip: pop up so the feet clear the edge (no launch: a set minimum)
			local onTop = cur.normal.Y > 0.6
			local lip = false
			if not onTop then
				setFilter()
				local q = cur.point - Vector3.new(cur.normal.X, 0, cur.normal.Z) * 1.0 + Vector3.new(0, 4.0, 0)
				local r = workspace:Raycast(q, Vector3.new(0, -4.5, 0), params)
				lip = r ~= nil and r.Normal.Y > 0.7
				-- remove the speed into the wall (no sticking / bounce)
				local n = CoreGeom.Flat(cur.normal)
				if n then
					local h = Vector3.new(v.X, 0, v.Z)
					local into = h:Dot(n)
					if into < 0 then
						v -= n * into
					end
				end
			end
			if onTop or lip then
				up = math.max(up, tune("ArrivePop"))
			end
		elseif why == "jump" then
			up = math.max(up, tune("JumpOffUp"))
		elseif why == "ceiling" then
			up = math.min(up, 0)
		end
		hrp.AssemblyLinearVelocity = Vector3.new(v.X, up, v.Z)
		deps.setBoost(Vector3.new(v.X, 0, v.Z).Magnitude)
	end
	if hum and hum.Health > 0 then
		hum:ChangeState(Enum.HumanoidStateType.Freefall)
	end
	deps.rebase()
	local dist = if hrp then (hrp.Position - cur.startPos).Magnitude else 0
	note({ kind = "grapple_end", why = why, secs = os.clock() - cur.t0, dist = dist, peak = cur.peak, endSpeed = if hrp then hrp.AssemblyLinearVelocity.Magnitude else 0 })
	deps.send("mf_grapple_end", { n = cur.n, why = why })
end

function Grapple.Release(why: string)
	cleanup(why, true)
end

-- dir: optional aim direction (tests); default = the crosshair ray
function Grapple.Activate(dir: Vector3?): string
	if g then
		cleanup("cancel", true)
		return "cancel"
	end
	if deps.ability() ~= "grapple" then
		return "not_equipped"
	end
	local hum, hrp = parts()
	if not hum or not hrp or hum.Health <= 0 then
		return "nochar"
	end
	if deps.stunned() then
		Fx.Sound("deny")
		return "stunned"
	end
	if Grapple.ReadyIn() > 0 then
		Fx.Sound("deny")
		return "cooldown"
	end
	setFilter()
	local chest = hrp.Position + Vector3.new(0, 1.2, 0)
	local ray = deps.aimRay()
	local d = if dir then dir.Unit else ray.Direction.Unit
	local origin = if dir then chest else ray.Origin
	local camExtra = (origin - chest).Magnitude
	local hit = workspace:Raycast(origin, d * (tune("Range") + camExtra), params)
	if not hit then
		return miss("nohit", chest, origin + d * math.min(30, tune("Range")))
	end
	local point = hit.Position
	if (point - chest).Magnitude > tune("Range") then
		return miss("range", chest, point)
	end
	if hit.Normal.Y < tune("UndersideNormalY") then
		return miss("underside", chest, point)
	end
	if not grappleable(hit.Instance) then
		return miss("surface", chest, point)
	end
	-- the cable must not pass through geometry: a clear line from the chest to the anchor
	local toP = point - chest
	local los = workspace:Raycast(chest, toP.Unit * (toP.Magnitude + 0.5), params)
	if los and (los.Position - point).Magnitude > 1.0 then
		return miss("los", chest, los.Position)
	end
	if not MoveState.Claim("grapple", true) then
		return "busy"
	end
	seq += 1
	local att = Instance.new("Attachment")
	att.Name = "MF_GrappleAttachment"
	att.Parent = hrp
	local lv = Instance.new("LinearVelocity")
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	lv.MaxForce = hrp.AssemblyMass * tune("ForceScale")
	local v0 = hrp.AssemblyLinearVelocity
	local along = math.max(0, v0:Dot(toP.Unit))
	lv.VectorVelocity = toP.Unit * along
	lv.Parent = hrp
	g = {
		n = seq,
		point = point,
		normal = hit.Normal,
		t0 = os.clock(),
		att = att,
		lv = lv,
		speed = along,
		lastLos = os.clock(),
		startPos = hrp.Position,
		peak = 0,
		part = hit.Instance :: BasePart,
	}
	jumpQueued = false
	predictedReady = workspace:GetServerTimeNow() + tune("CooldownSeconds")
	if hum.FloorMaterial ~= Enum.Material.Air then
		hum:ChangeState(Enum.HumanoidStateType.Freefall)
	end
	drawCable(player.Character :: Model, point, Color3.fromRGB(120, 235, 255))
	Fx.Sound("dash")
	deps.send("mf_grapple", { n = seq, point = point, normal = hit.Normal })
	note({ kind = "grapple", n = seq, dist = toP.Magnitude, normalY = hit.Normal.Y, part = hit.Instance.Name })
	return "grapple"
end

-- the server refused: stop pulling (keep the current velocity - no snap), trust the server's cooldown
function Grapple.OnReject(why: string?)
	note({ kind = "grapple_reject", why = why })
	predictedReady = 0
	if g then
		cleanup("rejected", false)
	end
end

function Grapple.Start(d: any)
	for k, v in d do
		(deps :: any)[k] = v
	end
	local lastJumpReq = 0
	UserInputService.JumpRequest:Connect(function()
		local t = os.clock()
		local fresh = t - lastJumpReq > 0.1
		lastJumpReq = t
		if g and fresh then
			jumpQueued = true
		end
	end)
	player.CharacterAdded:Connect(function()
		if g then
			local cur = g :: G
			g = nil
			MoveState.Release("grapple")
			pcall(function()
				cur.lv:Destroy()
				cur.att:Destroy()
			end)
			deps.send("mf_grapple_end", { n = cur.n, why = "respawn" })
		end
	end)
	-- unequip (class / preset change) releases at once
	player:GetAttributeChangedSignal("MF_Ability"):Connect(function()
		if g and deps.ability() ~= "grapple" then
			cleanup("unequip", true)
		end
	end)

	local lastDt = 1 / 60
	RunService.PreSimulation:Connect(function(dt)
		lastDt = dt
		local cur = g
		if not cur then
			return
		end
		local hum, hrp = parts()
		if not hum or not hrp or hum.Health <= 0 then
			return cleanup("died", false)
		end
		if MoveState.Owner() ~= "grapple" then
			-- another system took over (forced claim): stop our constraint, no carry
			g = nil
			cur.lv:Destroy()
			cur.att:Destroy()
			drawCable(player.Character :: Model, nil, Color3.new())
			deps.send("mf_grapple_end", { n = cur.n, why = "handover" })
			note({ kind = "grapple_end", why = "handover" })
			return
		end
		if deps.stunned() then
			return cleanup("stunned", true)
		end
		if jumpQueued then
			jumpQueued = false
			return cleanup("jump", true)
		end
		local t = os.clock()
		if t - cur.t0 > tune("MaxSeconds") then
			return cleanup("time", true)
		end
		if not cur.part.Parent then
			return cleanup("anchor_gone", true)
		end
		local to = cur.point - hrp.Position
		local dist = to.Magnitude
		if dist < tune("ReleaseDistance") then
			return cleanup("arrive", true)
		end
		setFilter()
		-- cable cut: something now between the chest and the anchor
		if t - cur.lastLos >= tune("LosEvery") then
			cur.lastLos = t
			local chest = hrp.Position + Vector3.new(0, 1.2, 0)
			local tc = cur.point - chest
			local r = workspace:Raycast(chest, tc.Unit * math.max(0, tc.Magnitude - 1.0), params)
			if r then
				return cleanup("cut", true)
			end
		end
		-- obstacle / ceiling guard ahead of the motion (no push into geometry, no launch off undersides)
		local v = hrp.AssemblyLinearVelocity
		if v.Magnitude > 1 then
			local reach = v.Magnitude * math.max(lastDt, 1 / 60) * 1.5 + 0.4
			local res = workspace:Blockcast(CFrame.lookAt(hrp.Position, hrp.Position + v.Unit), Vector3.new(1.8, 4.0, 1.0), v.Unit * reach, params)
			if res and res.Instance ~= cur.part then
				if res.Normal.Y < -0.7 then
					return cleanup("ceiling", true)
				elseif math.abs(res.Normal.Y) < 0.7 then
					local n = CoreGeom.Flat(res.Normal)
					if n and v.Unit:Dot(-n) > 0.6 then
						return cleanup("blocked", true)
					end
				end
			end
		end
		-- pull: ramp toward PullSpeed along the cable, steer sideways with the movement keys
		local dirToP = to.Unit
		cur.speed = math.min(tune("PullSpeed"), math.max(cur.speed, v:Dot(dirToP)) + tune("PullAccel") * dt)
		local steer = Vector3.zero
		local md = hum.MoveDirection
		if md.Magnitude > 0.1 then
			local side = md - dirToP * md:Dot(dirToP)
			steer = Vector3.new(side.X, 0, side.Z) * tune("Steer")
		end
		local want = dirToP * cur.speed + steer
		if want.Magnitude > tune("MaxSpeed") then
			want = want.Unit * tune("MaxSpeed")
		end
		cur.lv.VectorVelocity = want
		cur.peak = math.max(cur.peak, v.Magnitude)
	end)

	-- cables of everyone (local from state, others from the server attribute)
	RunService.RenderStepped:Connect(function()
		local me = player.Character
		for _, p in Players:GetPlayers() do
			local c = p.Character
			if c then
				if c == me then
					local cur = g
					drawCable(c, if cur then cur.point else nil, Color3.fromRGB(120, 235, 255))
				else
					local pt = c:GetAttribute("MF_GrapplePt")
					drawCable(c, if typeof(pt) == "Vector3" then pt else nil, Color3.fromRGB(255, 200, 90))
				end
			end
		end
		for c in cables do
			if not c.Parent then
				drawCable(c, nil, Color3.new())
			end
		end
	end)
end

return Grapple
