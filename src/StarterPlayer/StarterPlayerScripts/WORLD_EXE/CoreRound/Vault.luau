--!strict
-- Vault (Movement Foundation v1, client): vault over low thin obstacles and mantle onto ledges.
--   trigger  jump in front of an obstacle (ground or air), or - Vault.AutoMantle - while airborne and pushing into a
--            reachable ledge (no press)
--   detect   forward rays find the face; a downward ray finds the top; height h = top - feet
--            h < MinHeight            -> nothing (the Humanoid steps up)
--            h <= VaultMax and the top ends within VaultDepth and the far side is clear -> VAULT over
--            h <= MantleMax x class MantleScale, headroom on top                         -> MANTLE onto it
--            otherwise (too tall, no headroom, ceiling in the way) -> nothing; a normal jump happens instead
--   motion   a scripted, continuous path (rise above the edge, then over / onto it) over 0.3-0.6 s: the root moves a
--            little every frame (no teleport), the camera simply follows the root (no camera snap), and the exit keeps
--            your forward speed. MoveState owner "vault" while it runs (no other velocity writer); the Humanoid is in
--            the Physics state so it does not fight the path.
-- Server: "mf_vault" report (logged; heights above the class maximum are flagged) + the bounded-speed monitor.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CoreRound = ReplicatedStorage:WaitForChild("WORLD_EXE"):WaitForChild("CoreRound")
local CoreConfig = require(CoreRound:WaitForChild("CoreConfig"))
local CoreGeom = require(CoreRound:WaitForChild("CoreGeom"))
local MoveState = require(script.Parent:WaitForChild("MoveState"))

local Vault = {}

local player = Players.LocalPlayer

local function tune(k: string): number
	return CoreConfig.Tune("Vault", k)
end

type Path = {
	kind: string,
	t0: number,
	dur: number,
	p0: Vector3,
	peakY: number,
	p2: Vector3,
	riseFrac: number,
	dir: Vector3,
	exit: number,
	h: number,
	last: Vector3,
}
local path: Path? = nil

-- During the scripted path the character's parts are in the MF_Traverse collision group (registered by the server:
-- it does not collide with Default). Measured: with normal collisions the legs met the obstacle's edge, physics pushed
-- the root back and the path pulled it forward again (a 1.8-stud single-frame step). The path itself is cleared in
-- advance (headroom on top, the body over the edge at the peak, the landing box), so nothing is passed through.
local TRAVERSE = "MF_Traverse"
local saved: { [BasePart]: string } = {}
local function setTraverse(on: boolean)
	if on then
		local ok, reg = pcall(function()
			return game:GetService("PhysicsService"):IsCollisionGroupRegistered(TRAVERSE)
		end)
		local c = player.Character
		if not (ok and reg) or not c then
			return
		end
		for _, d in c:GetDescendants() do
			if d:IsA("BasePart") then
				saved[d] = d.CollisionGroup
				d.CollisionGroup = TRAVERSE
			end
		end
	else
		for part, g in saved do
			if part.Parent then
				part.CollisionGroup = g
			end
		end
		table.clear(saved)
	end
end
local lastEnd = -10
local lastAuto = 0

local deps = {
	send = function(_op: string, _p: { [string]: any }) end,
	setBoost = function(_v: number) end,
	rebase = function() end,
	mantleScale = function(): number
		return 1
	end,
	sprintSpeed = function(): number
		return 33
	end,
	cancelSlide = function() end,
	onStart = function(_kind: string) end,
}

Vault.Log = {} :: { { [string]: any } }
local function note(e: { [string]: any })
	e.t = os.clock()
	table.insert(Vault.Log, e)
	if #Vault.Log > 200 then
		table.remove(Vault.Log, 1)
	end
end

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
local overlap = OverlapParams.new()
overlap.FilterType = Enum.RaycastFilterType.Exclude

local function parts(): (Humanoid?, BasePart?)
	local c = player.Character
	if not c then
		return nil, nil
	end
	return c:FindFirstChildOfClass("Humanoid"), c:FindFirstChild("HumanoidRootPart") :: BasePart?
end

function Vault.Active(): boolean
	return path ~= nil
end

local function solid(r: RaycastResult?): boolean
	return r ~= nil and (r :: RaycastResult).Instance.CanCollide
end

-- returns a plan or a reason string
local function plan(hum: Humanoid, hrp: BasePart, dir: Vector3, reachExtra: number?): (Path?, string)
	local c = player.Character :: Model
	local fx = workspace:FindFirstChild("CoreRoundFx")
	params.FilterDescendantsInstances = if fx then { c, fx } else { c }
	overlap.FilterDescendantsInstances = params.FilterDescendantsInstances
	local rootH = hum.HipHeight + hrp.Size.Y / 2
	local feetY = hrp.Position.Y - rootH
	local maxH = tune("MantleMax") * deps.mantleScale()
	local reach = tune("Reach") + (reachExtra or 0) -- grapple hand-over: the cable holds you a little off the face
	-- 1. the face: lowest wall-like hit straight ahead
	local face: RaycastResult? = nil
	local y = 0.7
	while y <= maxH - 0.2 do
		local o = Vector3.new(hrp.Position.X, feetY + y, hrp.Position.Z)
		local r = workspace:Raycast(o, dir * reach, params)
		if r and math.abs(r.Normal.Y) < 0.35 and r.Normal:Dot(dir) < -0.3 and solid(r) then
			face = r
			break
		end
		y += 0.9
	end
	if not face then
		return nil, "no_face"
	end
	local f = face :: RaycastResult
	local n = CoreGeom.Flat(f.Normal) or -dir
	local inward = -n
	-- 2. the top, found from above (the probe must start in open air: inside a part = taller than reachable)
	local probe = f.Position + inward * 0.6
	local startY = feetY + maxH + 1.5
	local origin = Vector3.new(probe.X, startY, probe.Z)
	if #workspace:GetPartBoundsInRadius(origin, 0.25, overlap) > 0 then
		return nil, "too_tall"
	end
	local top = workspace:Raycast(origin, Vector3.new(0, -(maxH + 1.5), 0), params)
	if not top or top.Normal.Y < 0.7 then
		return nil, "no_top"
	end
	local topY = top.Position.Y
	local h = topY - feetY
	if h < tune("MinHeight") then
		return nil, "step"
	end
	if h > maxH then
		return nil, "too_tall"
	end
	-- 3. ceiling over the current position up to the path's peak
	local peakY = topY + rootH + tune("Clearance")
	local up = workspace:Raycast(hrp.Position, Vector3.new(0, math.max(0.1, peakY - hrp.Position.Y + 2.6), 0), params)
	if up then
		return nil, "ceiling"
	end
	local edge = Vector3.new(f.Position.X, topY, f.Position.Z)
	-- the body must fit over the edge at the path's peak (e.g. a window lintel above a sill)
	local mid = edge + inward * 0.3
	local midRoot = Vector3.new(mid.X, peakY, mid.Z)
	if #workspace:GetPartBoundsInBox(CFrame.new(midRoot + Vector3.new(0, 0.2, 0)), Vector3.new(1.6, rootH * 2 - 1.0, 1.0), overlap) > 0 then
		return nil, "no_clearance"
	end
	-- 4. vault over (thin + low) or mantle onto
	if h <= tune("VaultMax") then
		local d = 0.8
		local far: number? = nil
		while d <= tune("VaultDepth") do
			local q = edge + inward * d
			local r = workspace:Raycast(Vector3.new(q.X, topY + 0.6, q.Z), Vector3.new(0, -1.6, 0), params)
			if not r or r.Position.Y < topY - 0.8 then
				far = d
				break
			end
			d += 0.4
		end
		if far then
			local landXZ = edge + inward * ((far :: number) + 1.8)
			local floor = workspace:Raycast(Vector3.new(landXZ.X, topY + 0.5, landXZ.Z), Vector3.new(0, -(h + 12), 0), params)
			local floorY = if floor then floor.Position.Y else feetY
			local p2 = Vector3.new(landXZ.X, floorY + rootH, landXZ.Z)
			local clear = #workspace:GetPartBoundsInBox(CFrame.new(p2 + Vector3.new(0, 0.3, 0)), Vector3.new(1.8, rootH * 2 - 0.8, 1.2), overlap) == 0
			if clear then
				local hs = Vector3.new(hrp.AssemblyLinearVelocity.X, 0, hrp.AssemblyLinearVelocity.Z).Magnitude
				return {
					kind = "vault",
					t0 = 0,
					dur = tune("VaultSeconds"),
					p0 = hrp.Position,
					peakY = peakY,
					p2 = p2,
					riseFrac = 0.42,
					dir = inward,
					exit = math.clamp(hs, tune("ExitSpeedMin"), math.max(tune("ExitSpeedMin"), deps.sprintSpeed())),
					h = h,
					last = hrp.Position,
				},
					"vault"
			end
		end
	end
	-- mantle: stand on the top just past the edge (headroom checked)
	local standXZ = edge + inward * 1.3
	local p2 = Vector3.new(standXZ.X, topY + rootH + 0.05, standXZ.Z)
	local room = #workspace:GetPartBoundsInBox(CFrame.new(p2 + Vector3.new(0, 0.4, 0)), Vector3.new(1.8, rootH * 2 - 0.6, 1.2), overlap) == 0
	if not room then
		return nil, "no_headroom"
	end
	-- something to stand on (a thin wall's top is not a ledge)
	local support = workspace:Raycast(p2, Vector3.new(0, -(rootH + 0.6), 0), params)
	if not support or math.abs(support.Position.Y - topY) > 0.6 then
		return nil, "no_floor"
	end
	return {
		kind = "mantle",
		t0 = 0,
		dur = tune("MantleBaseSeconds") + tune("MantlePerStud") * math.max(0, h),
		p0 = hrp.Position,
		peakY = peakY,
		p2 = p2,
		riseFrac = 0.62,
		dir = inward,
		exit = tune("MantleExitSpeed"),
		h = h,
		last = hrp.Position,
	},
		"mantle"
end

local function finish(how: string, carry: boolean)
	local p = path
	if not p then
		return
	end
	path = nil
	setTraverse(false)
	lastEnd = os.clock()
	MoveState.Release("vault")
	local hum, hrp = parts()
	if hum and hum.Health > 0 then
		hum:ChangeState(Enum.HumanoidStateType.Freefall)
	end
	if hrp and carry then
		hrp.AssemblyLinearVelocity = Vector3.new(p.dir.X * p.exit, 0, p.dir.Z * p.exit)
		deps.setBoost(p.exit)
	end
	deps.rebase()
	note({ kind = p.kind .. "_end", how = how, h = p.h, secs = os.clock() - p.t0 })
end

-- try to start a vault / mantle now. source "jump" (pressed) or "auto" (airborne, pushing into a ledge)
-- source "jump" (pressed), "auto" (airborne, pushing into a ledge) or "grapple" (Grapple v2 arriving at a ledge, with
-- its own direction: the reference ends a grapple in a ledge grab)
function Vault.Try(source: string, dirOverride: Vector3?): boolean
	if tune("Enabled") < 0.5 or path then
		return false
	end
	local hum, hrp = parts()
	if not hum or not hrp or hum.Health <= 0 then
		return false
	end
	local t = os.clock()
	if t - lastEnd < tune("Cooldown") then
		return false
	end
	local st = hum:GetState()
	if st == Enum.HumanoidStateType.Climbing or st == Enum.HumanoidStateType.Seated or st == Enum.HumanoidStateType.Swimming then
		return false
	end
	local owner = MoveState.Owner()
	-- Grapple v2: a mantle may take over from an attached grapple (arriving at a ledge); the grapple hands over
	if owner ~= nil and owner ~= "slide" and owner ~= "dash" and owner ~= "grapple" then
		return false
	end
	local md = hum.MoveDirection
	local dir = if dirOverride then CoreGeom.Flat(dirOverride) else CoreGeom.Flat(md)
	if not dirOverride and (not dir or md.Magnitude < 0.1) then
		if source ~= "jump" then
			return false
		end
		dir = CoreGeom.Flat(workspace.CurrentCamera.CFrame.LookVector)
	end
	if not dir then
		return false
	end
	local pl, why = plan(hum, hrp, dir :: Vector3, if source == "grapple" then 2.5 else 0)
	if not pl then
		if (source == "jump" or source == "grapple") and why ~= "no_face" then
			note({ kind = "vault_fail", why = why })
		end
		return false
	end
	if source == "auto" and pl.kind == "vault" and hum.FloorMaterial ~= Enum.Material.Air then
		return false
	end
	if owner == "slide" then
		deps.cancelSlide()
	end
	if not MoveState.Claim("vault", true) then
		return false
	end
	pl.t0 = t
	path = pl
	setTraverse(true)
	hum:ChangeState(Enum.HumanoidStateType.Physics)
	hrp.AssemblyLinearVelocity = Vector3.zero
	deps.onStart(pl.kind)
	deps.send("mf_vault", { kind = pl.kind, h = math.floor(pl.h * 100 + 0.5) / 100 })
	note({ kind = pl.kind, h = pl.h, source = source, dur = pl.dur, exit = pl.exit })
	return true
end

local function ease(x: number): number
	return x * x * (3 - 2 * x)
end

local function pos(p: Path, s: number): Vector3
	-- XZ: eased from start to end, but held back until the body has risen part of the way (no corner clipping)
	local xz0 = Vector3.new(p.p0.X, 0, p.p0.Z)
	local xz2 = Vector3.new(p.p2.X, 0, p.p2.Z)
	local hold = if p.kind == "mantle" then p.riseFrac * 0.55 else p.riseFrac * 0.35
	local xs = math.clamp((s - hold) / (1 - hold), 0, 1)
	local xz = xz0:Lerp(xz2, ease(xs))
	local y
	if s < p.riseFrac then
		-- ease in AND out (measured: an ease-out-only rise moved the root ~1.9 studs in the first frame)
		local k = s / p.riseFrac
		y = p.p0.Y + (p.peakY - p.p0.Y) * ease(k)
	else
		local k = (s - p.riseFrac) / (1 - p.riseFrac)
		y = p.peakY + (p.p2.Y - p.peakY) * (k * k)
	end
	return Vector3.new(xz.X, y, xz.Z)
end

function Vault.Start(d: any)
	for k, v in d do
		(deps :: any)[k] = v
	end
	player.CharacterAdded:Connect(function()
		if path then
			path = nil
			MoveState.Release("vault")
		end
		table.clear(saved)
	end)
	RunService.PreSimulation:Connect(function(dt)
		local hum, hrp = parts()
		local p = path
		if p then
			if not hum or not hrp or hum.Health <= 0 then
				path = nil
				setTraverse(false)
				MoveState.Release("vault")
				return
			end
			if MoveState.Owner() ~= "vault" then
				-- another system forced a hand-over (e.g. grapple): stop without carry
				path = nil
				setTraverse(false)
				lastEnd = os.clock()
				hum:ChangeState(Enum.HumanoidStateType.Freefall)
				note({ kind = p.kind .. "_end", how = "handover" })
				return
			end
			local s = math.clamp((os.clock() - p.t0) / p.dur, 0, 1)
			local q = pos(p, s)
			local yaw = CFrame.lookAt(Vector3.zero, p.dir)
			hrp.CFrame = CFrame.new(q) * yaw.Rotation
			-- velocity = where the path goes next (smooth interpolation for other clients, no overshoot)
			local s2 = math.clamp(s + dt / p.dur, 0, 1)
			hrp.AssemblyLinearVelocity = (pos(p, s2) - q) / math.max(dt, 1 / 240)
			hrp.AssemblyAngularVelocity = Vector3.zero
			p.last = q
			if s >= 1 then
				finish("done", true)
			end
			return
		end
		-- auto-mantle: airborne, nothing else owns the velocity, pushing forward into a wall
		if not hum or not hrp or tune("AutoMantle") < 0.5 then
			return
		end
		-- every frame (measured: with a 0.05 s throttle and a vy < 20 gate the Humanoid's own step-up caught a 9-stud
		-- ledge first and snapped the root up ~2.3 studs; the mantle must claim the ledge before that)
		lastAuto = os.clock()
		if hum.FloorMaterial == Enum.Material.Air and (MoveState.Owner() == nil or MoveState.Owner() == "grapple") and hum.MoveDirection.Magnitude > 0.5 and hrp.AssemblyLinearVelocity.Y < 32 then
			Vault.Try("auto")
		end
	end)
end

function Vault.Cancel()
	finish("cancel", false)
end

return Vault
