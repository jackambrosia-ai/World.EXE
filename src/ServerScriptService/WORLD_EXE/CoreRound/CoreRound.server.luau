--!strict
-- Core Round Step 1 prototype (server entry): movement + Rebound Disc + holographic shield.
-- INERT unless Workspace.WORLD_EXE_CoreRound == true (set only by tools/studio/coreround/cr_20_build_yard.luau).
-- Does not change the character rig, avatar settings or any production system.
--
-- Request ops (client -> server, CoreNet.Request):
--   "dash"   { n }                       spend a charge (CoreMove)
--   "super"  { n }                       extend the last dash into a Super Dash (CoreMove)
--   "throw"  { n, origin: V3, dir: V3 }  throw the Rebound Disc (CoreDisc)
--   "shield" { up: bool, yaw: number }   raise / lower the holographic shield (CoreCombat)
--   "aim"    { yaw }                     shield facing while raised
--   "pong"   { s }                       echo of a server ping (latency measurement)
-- Event kinds (server -> clients, CoreNet.Event):
--   disc_launch / disc_bounce / disc_turn / disc_block / disc_end, hit, nudge, reject, ping
-- Studio-only test hooks: ServerStorage.CoreRoundTest (BindableFunction), see CoreTest.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local CoreRound = game:GetService("ReplicatedStorage"):WaitForChild("WORLD_EXE"):WaitForChild("CoreRound")
local CoreConfig = require(CoreRound:WaitForChild("CoreConfig"))

if not CoreConfig.Enabled() then
	return
end

local CoreNet = require(CoreRound:WaitForChild("CoreNet"))
local CoreCombat = require(script.Parent:WaitForChild("CoreCombat"))
local CoreDisc = require(script.Parent:WaitForChild("CoreDisc"))
local CoreMove = require(script.Parent:WaitForChild("CoreMove"))
local CoreDummies = require(script.Parent:WaitForChild("CoreDummies"))
-- Movement Foundation v1: the movement yard sets a second gate; then the mf_* requests, ability eligibility and the
-- grapple speed caps apply (the Core Round test yard is unchanged)
local FOUNDATION = CoreConfig.Foundation()
local MoveFoundation = require(script.Parent:WaitForChild("MoveFoundation"))
-- Three-Class Combat Prototype v1: weapons, specializations, gadgets, health, destruction (class combat yard only)
local ClassCombat = require(script.Parent:WaitForChild("ClassCombat"))

local Request = CoreNet.Request()
local Event = CoreNet.Event()

local function now(): number
	return workspace:GetServerTimeNow()
end

-- ---------- event log (bounded) ----------
local LOG_MAX = 4000
local log: { { [string]: any } } = {}
local logBase = 0
local function logEvent(entry: { [string]: any })
	entry.t = now()
	table.insert(log, entry)
	if #log > LOG_MAX then
		table.remove(log, 1)
		logBase += 1
	end
end

local function fire(kind: string, data: { [string]: any })
	if kind == "nudge" then
		local p = Players:GetPlayerByUserId(data.to)
		if p then
			Event:FireClient(p, kind, data)
		end
		return
	end
	Event:FireAllClients(kind, data)
end

CoreDisc.Init({ fire = fire, log = logEvent })

-- ---------- latency (server-measured round trip) ----------
type Net = { rtt: number, samples: number, pending: { [number]: number }, seq: number, bucket: number, bucketT: number, throwT: { number } }
local net: { [Player]: Net } = {}
local function netOf(p: Player): Net
	local n = net[p]
	if not n then
		n = { rtt = 0.05, samples = 0, pending = {}, seq = 0, bucket = 0, bucketT = 0, throwT = {} }
		net[p] = n
	end
	return n
end

-- Step 1 measurement: this Heartbeat-quantised round trip read ~25-30 ms above Studio's NetworkPing at 150 and 250 ms,
-- so RttBiasSeconds is removed before halving (rewind accuracy).
local function oneWay(p: Player): number
	return math.max(0, netOf(p).rtt - CoreConfig.Tune("Net", "RttBiasSeconds")) / 2
end

-- Step 1E closeout: the latency used for REWIND. The script ping above needs the client to answer promptly, so a
-- client that delays its pongs could inflate it; the engine's own round trip (Player:GetNetworkPing, not scriptable
-- by the client) caps it.
local function rewindLatency(p: Player): (number, number)
	local engine = -1
	local ok, v = pcall(function()
		return p:GetNetworkPing()
	end)
	if ok and typeof(v) == "number" and v == v and v >= 0 then
		engine = v
	end
	local l = oneWay(p)
	if engine >= 0 then
		l = math.min(l, engine / 2 + CoreConfig.Tune("Net", "EnginePingMargin"))
	end
	return l, engine
end

-- token bucket: Net.RateLimitPerSecond requests per second per player
local function allow(p: Player): boolean
	local n = netOf(p)
	local t = os.clock()
	local rate = CoreConfig.Tune("Net", "RateLimitPerSecond")
	n.bucket = math.max(0, n.bucket - (t - n.bucketT) * rate)
	n.bucketT = t
	if n.bucket >= rate then
		return false
	end
	n.bucket += 1
	return true
end

-- ---------- characters ----------
local function onCharacter(p: Player, c: Model)
	-- CharacterAdded can fire before the character is parented to the workspace
	local waited = 0
	while not c:IsDescendantOf(workspace) and waited < 10 do
		waited += task.wait(0.05)
	end
	local hum = c:WaitForChild("Humanoid", 10) :: Humanoid?
	c:WaitForChild("HumanoidRootPart", 10)
	c:WaitForChild("Head", 10)
	if not hum or not c.Parent then
		return
	end
	hum.WalkSpeed = CoreConfig.Tune("Move", "RunSpeed")
	CoreCombat.Register(c, p)
	CoreMove.Get(p)
	if FOUNDATION then
		MoveFoundation.OnCharacter(p, c)
		ClassCombat.OnCharacter(p, c)
	end
	hum.Died:Connect(function()
		if FOUNDATION then
			MoveFoundation.OnDied(p)
			ClassCombat.OnDied(p)
		end
		CoreDisc.Clear(c)
		CoreCombat.Unregister(c)
		logEvent({ kind = "died", player = p.Name })
	end)
	logEvent({ kind = "spawn", player = p.Name })
end

-- deterministic teams for the two-player test: Cyan first, then whichever team has fewer players
local Teams = game:GetService("Teams")
local function assignTeam(p: Player)
	local cyan, orange = Teams:FindFirstChild("Cyan") :: Team?, Teams:FindFirstChild("Orange") :: Team?
	if not cyan or not orange then
		return
	end
	local nc, no = #cyan:GetPlayers(), #orange:GetPlayers()
	p.Team = if nc <= no then cyan else orange
end

local function onPlayer(p: Player)
	if FOUNDATION then
		MoveFoundation.OnPlayerAdded(p) -- Studio test host = the first player (dev switches)
		ClassCombat.OnPlayerAdded(p)
	end
	if not p.Team then
		assignTeam(p)
		if p.Character then
			p:LoadCharacter() -- respawn on the team pad
		end
	end
	if p.Character then
		task.spawn(onCharacter, p, p.Character)
	end
	p.CharacterAdded:Connect(function(c)
		onCharacter(p, c)
	end)
end
for _, p in Players:GetPlayers() do
	onPlayer(p)
end
Players.PlayerAdded:Connect(onPlayer)
Players.PlayerRemoving:Connect(function(p)
	if p.Character then
		CoreDisc.Clear(p.Character)
		CoreCombat.Unregister(p.Character)
	end
	net[p] = nil
	if FOUNDATION then
		MoveFoundation.OnLeave(p)
		ClassCombat.OnLeave(p)
	end
	logEvent({ kind = "left", player = p.Name })
end)

-- ---------- requests ----------
local function reject(p: Player, op: string, n: any, why: string?)
	Event:FireClient(p, "reject", { op = op, n = n, why = why })
	logEvent({ kind = "reject", player = p.Name, op = op, n = n, why = why })
end

local function vec(v: any): Vector3?
	if typeof(v) == "Vector3" and v.X == v.X and v.Y == v.Y and v.Z == v.Z and v.Magnitude < 1e5 then
		return v
	end
	return nil
end

-- Step 1D: slide starts waiting for a delayed plausibility re-check (see the "move" op)
local pendingSlide: { [Player]: {} } = setmetatable({}, { __mode = "k" }) :: any

if FOUNDATION then
	MoveFoundation.Init({
		reject = reject,
		log = logEvent,
		latency = oneWay,
		stunned = function(p: Player): boolean
			local c = p.Character
			-- Three-Class Combat: a disrupted player (Stun Gun / Shockwave Glitch) cannot use the grapple either
			return c ~= nil and (CoreCombat.IsStunned(c) or ClassCombat.DisruptedPlayer(p))
		end,
	})
	ClassCombat.Init({
		log = logEvent,
		latency = function(p: Player): number
			return (rewindLatency(p))
		end,
		fireAll = function(kind: string, data: any)
			Event:FireAllClients(kind, data)
		end,
		fireTo = function(p: Player, kind: string, data: any)
			Event:FireClient(p, kind, data)
		end,
	})
	if RunService:IsStudio() then
		-- Studio-only: per-player Movement Foundation stats for the scripted tests
		local bf = Instance.new("BindableFunction")
		bf.Name = "MoveFoundationTest"
		bf.OnInvoke = function(op: string, name: string?)
			if op == "Stats" then
				local p = if name then Players:FindFirstChild(name) else Players:GetPlayers()[1]
				return if p and p:IsA("Player") then MoveFoundation.Stats(p) else nil
			end
			return "unknown"
		end
		bf.Parent = ServerStorage
		if ClassCombat.Enabled() then
			local cbf = Instance.new("BindableFunction")
			cbf.Name = "ClassCombatTest"
			cbf.OnInvoke = function(op: string, a1: any, a2: any, a3: any)
				return ClassCombat.Test(op, a1, a2, a3)
			end
			cbf.Parent = ServerStorage
		end
	end
end

Request.OnServerEvent:Connect(function(p: Player, op: any, payload: any)
	if typeof(op) ~= "string" or typeof(payload) ~= "table" then
		return
	end
	if op == "pong" then
		local n = netOf(p)
		local s = payload.s
		local sent = typeof(s) == "number" and n.pending[s]
		if sent then
			n.pending[s] = nil
			local rtt = os.clock() - sent
			n.rtt = if n.samples == 0 then rtt else n.rtt * 0.8 + rtt * 0.2
			n.samples += 1
			p:SetAttribute("CR_RTT", math.floor(n.rtt * 1000 + 0.5))
		end
		return
	end
	-- Three-Class Combat: cc_* requests have their own rate limits (weapon cadence would drain the generic bucket)
	if FOUNDATION and string.sub(op, 1, 3) == "cc_" then
		ClassCombat.Handle(p, op, payload)
		return
	end
	if not allow(p) then
		return
	end
	local c = p.Character
	local e = c and CoreCombat.Get(c)
	if not c or not e then
		return
	end
	local stunned = CoreCombat.IsStunned(c)
	if FOUNDATION and string.sub(op, 1, 3) == "mf_" then
		MoveFoundation.Handle(p, op, payload)
		return
	end
	if FOUNDATION and (op == "throw" or op == "charge" or op == "shield") then
		return reject(p, op, payload.n, "no_combat") -- the movement yard has no combat
	end
	if op == "dash" or op == "super" then
		-- Movement Foundation v1: dash / Super Dash only with the matching equipped ability (server record)
		if FOUNDATION and not MoveFoundation.DashAllowed(p, op) then
			return reject(p, op, payload.n, "ineligible")
		end
		-- Step 1B comparison switches (server-side: a disabled move cannot be requested)
		if CoreConfig.Tune("Move", "DashEnabled") < 0.5 or (op == "super" and CoreConfig.Tune("Move", "SuperEnabled") < 0.5) then
			return reject(p, op, payload.n, "disabled")
		end
		local ok, why = CoreMove.Request(p, op, stunned, oneWay(p))
		if ok then
			if e.shieldUp then
				CoreCombat.SetShield(e, false, nil) -- dashing lowers the shield
			end
			logEvent({ kind = op, player = p.Name, n = payload.n, charges = CoreMove.Get(p).charges })
		else
			reject(p, op, payload.n, why)
		end
	elseif op == "throw" then
		local origin, dir = vec(payload.origin), vec(payload.dir)
		local root = c:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not origin or not dir or dir.Magnitude < 0.5 or not root then
			return reject(p, op, payload.n, "bad")
		end
		if stunned then
			return reject(p, op, payload.n, "stunned")
		end
		if e.shieldUp then
			return reject(p, op, payload.n, "shield")
		end
		local ok, why = CoreDisc.Ready(c)
		if not ok then
			return reject(p, op, payload.n, why)
		end
		-- fire-rate guard (also covered by readiness)
		local n = netOf(p)
		local t = os.clock()
		while #n.throwT > 0 and t - n.throwT[1] > 1 do
			table.remove(n.throwT, 1)
		end
		if #n.throwT >= CoreConfig.Tune("Disc", "FireRateLimit") then
			return reject(p, op, payload.n, "rate")
		end
		table.insert(n.throwT, t)
		-- origin must be near the server's view of the character (moving fast + latency allowed)
		local speed = root.AssemblyLinearVelocity.Magnitude
		local tol = CoreConfig.Tune("Disc", "OriginTolerance") + speed * math.min(0.3, oneWay(p) * 2 + 0.05)
		if (origin - root.Position).Magnitude > tol then
			logEvent({ kind = "origin_clamp", player = p.Name, off = (origin - root.Position).Magnitude, tol = tol })
			origin = root.Position + Vector3.new(0, 1, 0)
		end
		-- Step 1B: charge is timed on the SERVER (press -> release receive times; latency cancels out). The client's
		-- claim may only lower it, or exceed it by ChargeSlack (jitter); no charge start recorded -> a tap throw.
		local charge = 0
		local cs = e.chargeStart
		if cs then
			local held = now() - cs
			local serverCharge = math.clamp((held - CoreConfig.Tune("Disc", "TapSeconds")) / math.max(0.05, CoreConfig.Tune("Disc", "ChargeSeconds")), 0, 1)
			local claimed = if typeof(payload.charge) == "number" and payload.charge == payload.charge then math.clamp(payload.charge, 0, 1) else 0
			charge = math.min(claimed, serverCharge + CoreConfig.Tune("Disc", "ChargeSlack"), 1)
			if held > CoreConfig.Tune("Disc", "MaxHoldSeconds") then
				charge = math.min(claimed, 1)
			end
			logEvent({ kind = "charge_release", player = p.Name, held = held, server = serverCharge, claimed = claimed, used = charge })
		end
		e.chargeStart = nil
		c:SetAttribute("CR_ChargeStart", nil)
		-- Step 1E closeout: the authoritative rewind is a SERVER policy (CoreDisc: rewind latency + RewindPlayerOffset).
		-- payload.t0 is ignored; payload.view (where this screen drew each enemy) is measured against server history for
		-- the agreement log only and cannot change any hit outcome or any stored server state.
		local latency, enginePing = rewindLatency(p)
		local tRef = now() - latency
		local studioDummies = RunService:IsStudio() and workspace:GetAttribute("CR_ViewTestDummies") == true
		local vinfo = CoreCombat.ResolveView(payload.view, tRef, latency, function(te)
			return te.model ~= c and (te.player ~= nil or studioDummies)
		end, {
			ViewDiagMaxBack = CoreConfig.Tune("Disc", "ViewDiagMaxBack"),
			ViewMatchTolerance = CoreConfig.Tune("Disc", "ViewMatchTolerance"),
		})
		local rewindPlayers = math.min(CoreConfig.Tune("Disc", "RewindMax"), latency + CoreConfig.Tune("Disc", "RewindPlayerOffset"))
		logEvent({ kind = "throw_view", player = p.Name, latency = latency, scriptOneWay = oneWay(p), enginePing = enginePing, rewindPlayers = rewindPlayers, info = vinfo })
		CoreDisc.Throw(c, p.Name, if typeof(payload.n) == "number" then payload.n else 0, origin, dir.Unit, latency, charge)
	elseif op == "charge" then
		-- start charging: only when a throw would be allowed right now
		local ok = not stunned and not e.shieldUp and (CoreDisc.Ready(c))
		if ok then
			e.chargeStart = now()
			c:SetAttribute("CR_ChargeStart", e.chargeStart) -- other clients draw the charge build-up
		else
			reject(p, op, payload.n, if stunned then "stunned" elseif e.shieldUp then "shield" else "not_ready")
		end
	elseif op == "charge_cancel" then
		e.chargeStart = nil
		c:SetAttribute("CR_ChargeStart", nil)
	elseif op == "move" then
		-- Step 1B: validated movement-state transitions (published as CR_MoveState for poses, hit volumes and the
		-- speed monitor). A slide must start from a plausible ground speed as the server sees it.
		local state = payload.state
		local root = c:FindFirstChild("HumanoidRootPart") :: BasePart?
		if state == "run" then
			pendingSlide[p] = nil
			CoreCombat.SetMoveState(e, "run")
		elseif state == "slide" and root then
			local function hsNow(): number
				local v = root.AssemblyLinearVelocity
				return Vector3.new(v.X, 0, v.Z).Magnitude
			end
			local need = CoreConfig.Tune("Slide", "MinStartSpeed") * 0.5
			if FOUNDATION and CoreConfig.Tune("Found", "MoveModel") >= 2 then
				-- Movement Foundation v3: a slide needs Slide3.MinStartFrac x the class sprint speed (same margin as before
				-- for the server's delayed copy)
				local cls = MoveFoundation.Get(p).class
				need = 0.5 * CoreConfig.Tune("Slide3", "MinStartFrac") * CoreConfig.Tune("Class" .. cls, "Sprint")
			end
			local hs = hsNow()
			-- the server's copy lags; allow a generous margin below the client's start speed
			if stunned then
				logEvent({ kind = "move_reject", player = p.Name, state = state, hs = hs })
				reject(p, op, payload.n, "slide_implausible")
			elseif hs >= need then
				CoreCombat.SetMoveState(e, "slide")
				logEvent({ kind = "move", player = p.Name, state = state, hs = hs })
			else
				-- Step 1D: measured - right after a spawn / teleport the server's copy can still read 0 speed when a
				-- quick slide arrives. Re-check once after 0.2 s instead of rejecting at once (the slide only becomes
				-- server-valid, with lowered hit volumes, if the speed is then plausible).
				local token = {}
				pendingSlide[p] = token
				local n = payload.n
				task.delay(0.2, function()
					if pendingSlide[p] ~= token then
						return -- the slide already ended (run) or a newer request replaced it
					end
					pendingSlide[p] = nil
					local hs2 = if root.Parent then hsNow() else 0
					if hs2 >= need and not CoreCombat.IsStunned(c) then
						CoreCombat.SetMoveState(e, "slide")
						logEvent({ kind = "move", player = p.Name, state = state, hs = hs2, delayed = true })
					else
						logEvent({ kind = "move_reject", player = p.Name, state = state, hs = hs2 })
						reject(p, op, n, "slide_implausible")
					end
				end)
			end
		elseif state == "wallrun" and root then
			CoreCombat.SetMoveState(e, "wallrun")
			logEvent({ kind = "move", player = p.Name, state = state })
		end
	elseif op == "shield" then
		local yaw = if typeof(payload.yaw) == "number" then payload.yaw else nil
		local ok, why = CoreCombat.SetShield(e, payload.up == true, yaw)
		if not ok then
			reject(p, op, payload.n, why)
		end
		logEvent({ kind = "shield", player = p.Name, up = payload.up == true, ok = ok, why = why })
	elseif op == "aim" then
		if typeof(payload.yaw) == "number" then
			CoreCombat.SetYaw(e, payload.yaw)
		end
	end
end)

-- ---------- Step 1B: bounded-speed / teleport monitor (detection only in the prototype) ----------
-- Character physics are client-owned (Roblox default), so the server cannot simply set velocity (L-0019). It watches
-- horizontal speed against a cap per validated movement state (+ dash / Super Dash windows from CoreMove) and single-
-- frame position jumps, and logs violations ("speed_violation", "teleport"). Enforcement (rubber-band / kick) is a
-- later competitive-integration task.
type Mon = { over: number, last: Vector3?, lastT: number?, root: BasePart?, flagged: number, vflagged: number? }
local mon: { [Player]: Mon } = {}
local function monitorMovement(dt: number)
	for _, p in Players:GetPlayers() do
		local c = p.Character
		local e = c and CoreCombat.Get(c)
		local root = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
		if e and root then
			local m = mon[p]
			if not m then
				m = { over = 0, last = nil, flagged = 0 }
				mon[p] = m
			end
			local v = root.AssemblyLinearVelocity
			local hs = Vector3.new(v.X, 0, v.Z).Magnitude
			local st = CoreMove.Get(p)
			local t = now()
			-- Movement Foundation v3 (yard + class combat, Found.MoveModel = 3): the revised slide / jump envelopes. The
			-- Power Slide Jump allowance below exists only for the Core Round yard and the Studio A/B comparison.
			local v3 = FOUNDATION and CoreConfig.Tune("Found", "MoveModel") >= 2
			local slideCap = CoreConfig.Tune("Net", if v3 then "SpeedCapSlide3" else "SpeedCapSlide")
			local cap
			if t - st.lastDash < 1.4 then
				cap = CoreConfig.Tune("Net", "SpeedCapBurst") -- dash 0.25 s, Super Dash 1.0 s + slip
			elseif e.moveState == "slide" then
				cap = slideCap
			elseif e.moveState == "wallrun" then
				cap = CoreConfig.Tune("Net", "SpeedCapWall")
			else
				cap = CoreConfig.Tune("Net", if v3 then "SpeedCapRun3" else "SpeedCapRun")
				-- Step 1D: speed carried out of a slide / wall-run (Power Slide Jump, wall jump) keeps that state's cap
				-- for Net.CarrySeconds; after that the run cap applies again
				local carry = CoreConfig.Tune("Net", "CarrySeconds")
				if e.slideEndT and t - e.slideEndT < carry then
					cap = math.max(cap, slideCap)
				end
				if e.wallEndT and t - e.wallEndT < carry then
					cap = math.max(cap, CoreConfig.Tune("Net", "SpeedCapWall"))
				end
			end
			-- Step 1D: upward speed check. Only a Power Slide Jump (within PowerJumpWindow after a server-validated slide
			-- ended) may launch faster than a normal jump; anything else above VerticalCapNormal is logged
			local vcap = CoreConfig.Tune("Net", "VerticalCapNormal")
			if v3 then
				-- ordinary jump only; a wall-run and its wall jump (up to 48) keep the old normal cap for the carry window
				vcap = CoreConfig.Tune("Net", "VerticalCapJump3")
				if e.moveState == "wallrun" or (e.wallEndT and t - e.wallEndT < CoreConfig.Tune("Net", "CarrySeconds")) then
					vcap = CoreConfig.Tune("Net", "VerticalCapNormal")
				end
				if MoveFoundation.VaultWindow(p) then
					vcap = math.max(vcap, CoreConfig.Tune("Net", "VerticalCapVault3"))
				end
			elseif e.slideEndT and t - e.slideEndT < CoreConfig.Tune("Net", "PowerJumpWindow") then
				vcap = CoreConfig.Tune("Net", "VerticalCapPower") -- LEGACY: Power Slide Jump
			end
			-- Movement Foundation v1: a server-validated grapple (and Net.CarrySeconds after it) uses the grapple caps
			if FOUNDATION and MoveFoundation.GrappleWindow(p) then
				cap = math.max(cap, CoreConfig.Tune("Net", "SpeedCapGrapple"))
				vcap = math.max(vcap, CoreConfig.Tune("Net", "VerticalCapGrapple"))
			end
			-- Three-Class Combat: server-opened windows (jump pad launch, knockback, Rampage charge / slam)
			if FOUNDATION then
				local hc, vc = ClassCombat.SpeedWindow(p)
				if hc then
					cap = math.max(cap, hc)
				end
				if vc then
					vcap = math.max(vcap, vc)
				end
			end
			if v.Y > vcap and t - (m.vflagged or 0) > 1 then
				m.vflagged = t
				logEvent({ kind = "vertical_violation", player = p.Name, vy = v.Y, cap = vcap, state = e.moveState })
			end
			if hs > cap then
				m.over += dt
				if m.over >= CoreConfig.Tune("Net", "SpeedGraceSeconds") and t - m.flagged > 1 then
					m.flagged = t
					logEvent({ kind = "speed_violation", player = p.Name, hs = hs, cap = cap, state = e.moveState })
				end
			else
				m.over = 0
			end
			-- teleport check over a 0.25 s window: the server receives a client-side jump smoothed over several
			-- frames (measured: a 60-stud client teleport was never a single-frame jump > 30 studs on the server)
			local pos = Vector3.new(root.Position.X, 0, root.Position.Z)
			if m.last == nil or m.root ~= root then
				m.root, m.last, m.lastT = root, pos, t
			elseif t - (m.lastT or t) >= 0.25 then
				local win = t - (m.lastT or t)
				local moved = (pos - (m.last :: Vector3)).Magnitude
				local allowed = math.max(cap, hs) * win + CoreConfig.Tune("Net", "TeleportStuds")
				if moved > allowed then
					logEvent({ kind = "teleport", player = p.Name, studs = moved, window = win, allowed = allowed })
				end
				m.last, m.lastT = pos, t
			end
			-- slide state safety: a slide cannot outlast its time cap on the server
			-- (v3: a slide can continue as a crawl under a low obstacle, so the bound is generous there)
			if e.moveState == "slide" and t - e.moveStateT > (if v3 then 30 else CoreConfig.Tune("Slide", "MaxSeconds") + 1) then
				CoreCombat.SetMoveState(e, "run")
			end
		end
	end
	for p in mon do
		if not p.Parent then
			mon[p] = nil
		end
	end
end

-- ---------- loop ----------
CoreDummies.Init()
local pingT = 0
RunService.Heartbeat:Connect(function(dt)
	CoreCombat.Record()
	CoreMove.Update()
	if FOUNDATION then
		MoveFoundation.Update()
		ClassCombat.Update(dt)
	end
	CoreCombat.Update(dt)
	CoreDisc.Step(dt)
	CoreDummies.Update(dt)
	-- stun: hold the humanoid still on the server too (the owning client also enforces it)
	for m, e in CoreCombat.All() do
		if e.player then
			local hum = m:FindFirstChildOfClass("Humanoid")
			if hum then
				local stunned = now() < e.stunUntil
				local want = if stunned then 0 else CoreConfig.Tune("Move", "RunSpeed")
				if hum.WalkSpeed ~= want and (stunned or hum.WalkSpeed == 0) then
					hum.WalkSpeed = want
				end
			end
		end
	end
	monitorMovement(dt)
	pingT += dt
	if pingT >= 1 then
		pingT = 0
		for _, p in Players:GetPlayers() do
			local n = netOf(p)
			n.seq += 1
			n.pending[n.seq] = os.clock()
			for s in n.pending do
				if s < n.seq - 10 then
					n.pending[s] = nil
				end
			end
			Event:FireClient(p, "ping", { s = n.seq })
		end
	end
end)

-- ---------- Studio-only test hooks ----------
if RunService:IsStudio() then
	local CoreTest = require(script.Parent:WaitForChild("CoreTest"))
	local bf = Instance.new("BindableFunction")
	bf.Name = "CoreRoundTest"
	bf.OnInvoke = function(op: string, ...)
		return CoreTest.Handle(op, {
			log = log,
			logBase = function()
				return logBase
			end,
			net = net,
			fire = fire,
			logEvent = logEvent,
		}, ...)
	end
	bf.Parent = ServerStorage
end

logEvent({ kind = "boot" })
print("[CoreRound] Step 1E server running")
