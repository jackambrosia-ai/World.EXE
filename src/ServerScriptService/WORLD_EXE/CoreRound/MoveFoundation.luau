--!strict
-- MoveFoundation (Movement Foundation v1, server). Active only when CoreConfig.Foundation() (the movement yard).
-- The server is the judge of: class + preset (published as attributes), ability eligibility (grapple / dash /
-- Super Dash), grapple activation (range, line of sight, surface, cooldown, stun, alive) and grapple lifetime.
-- Character physics stay client-owned (Roblox default); the speed monitor in CoreRound.server bounds them and uses
-- GrappleWindow() for the grapple caps.
--
-- Requests (client -> server, CoreNet.Request):
--   "mf_class"       { class, preset }          change class / starter preset (dev panel)
--   "mf_grapple_fire" { n, origin: V3, dir: V3 }  Grapple v2: the hook is fired (recorded; no full cooldown yet)
--   "mf_grapple"     { n, point: V3, normal: V3 } attach, validated against the recorded fire line (cooldown starts)
--   "mf_grapple_end" { n, why }                 released
--   "mf_gadget"      { slot }                    placeholder gadget use (eligibility check only)
--   "mf_vault"       { kind, h }                 vault / mantle report (logged, bounded)
--   "mf_dev"         { key, value }              comparison switches (yard only, whitelisted)
-- Published: Player MF_Class, MF_Preset, MF_Ability, MF_GrappleReadyAt (server time); Character MF_GrapplePt (Vector3,
-- present while the server has an active grapple: every client draws the cable from it).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local CoreRound = game:GetService("ReplicatedStorage"):WaitForChild("WORLD_EXE"):WaitForChild("CoreRound")
local CoreConfig = require(CoreRound:WaitForChild("CoreConfig"))
local MoveKits = require(CoreRound:WaitForChild("MoveKits"))

local MoveFoundation = {}

-- v2.2: the anchor is the SERVER-confirmed part (from the server's own ray) + the point / normal in that part's space
type G = { n: number, point: Vector3, t0: number, part: BasePart, localPt: Vector3, localN: Vector3 }
type Shot = { n: number, origin: Vector3, dir: Vector3, t0: number }
type S = {
	class: string,
	preset: string,
	readyAt: number, -- grapple ready (server time)
	missUntil: number,
	lastN: number, -- v2.2: highest accepted fire sequence number (fire n must be a larger integer)
	grapple: G?,
	shot: Shot?, -- Grappling Hook v2: a fired hook that has not attached yet
	shots: number,
	grappleEndT: number,
	lastClass: number,
	grapples: number,
	rejects: number,
	vaults: number,
	mantles: number,
	gadgets: number,
}
local states: { [Player]: S } = {}

-- Review follow-up (2026-12-02): shared tuning ("mf_dev") may only be changed by the Studio test host - the FIRST player
-- of a Studio play session (solo Play: you; Server + Clients: Player1). Never in a live server (RunService:IsStudio()).
-- If the host leaves, nobody inherits it. Published as Player.MF_DevAuthorized for the dev panel.
local devHost: Player? = nil

function MoveFoundation.OnPlayerAdded(p: Player)
	if devHost == nil and RunService:IsStudio() then
		devHost = p
	end
	p:SetAttribute("MF_DevAuthorized", MoveFoundation.DevAuthorized(p))
end

function MoveFoundation.DevAuthorized(p: Player): boolean
	return RunService:IsStudio() and devHost ~= nil and devHost == p and p.Parent ~= nil
end

local ctx = {
	reject = function(_p: Player, _op: string, _n: any, _why: string?) end,
	log = function(_e: { [string]: any }) end,
	latency = function(_p: Player): number
		return 0
	end,
	stunned = function(_p: Player): boolean
		return false
	end,
}

local function tune(g: string, k: string): number
	return CoreConfig.Tune(g, k)
end

local function now(): number
	return workspace:GetServerTimeNow()
end

local function publish(p: Player, s: S)
	p:SetAttribute("MF_Class", s.class)
	p:SetAttribute("MF_Preset", s.preset)
	p:SetAttribute("MF_Ability", MoveKits.Ability(s.class, s.preset) or "none")
	p:SetAttribute("MF_GrappleReadyAt", s.readyAt)
end

function MoveFoundation.Get(p: Player): S
	local s = states[p]
	if not s then
		s = {
			class = MoveKits.DefaultClass,
			-- Three-Class Combat Prototype v1: the class combat yard starts everyone on the owner-selected base kit
			preset = if CoreConfig.ClassCombat() then "K" else MoveKits.DefaultPreset,
			readyAt = 0,
			missUntil = 0,
			lastN = 0,
			grapple = nil,
			shot = nil,
			shots = 0,
			grappleEndT = -100,
			lastClass = -100,
			grapples = 0,
			rejects = 0,
			vaults = 0,
			mantles = 0,
			gadgets = 0,
		}
		states[p] = s
		publish(p, s)
	end
	return s
end

function MoveFoundation.Init(c: typeof(ctx))
	ctx = c
	-- vault / mantle path collision group (the client puts its character in it only while a cleared path runs)
	pcall(function()
		local PS = game:GetService("PhysicsService")
		if not PS:IsCollisionGroupRegistered("MF_Traverse") then
			PS:RegisterCollisionGroup("MF_Traverse")
		end
		PS:CollisionGroupSetCollidable("MF_Traverse", "Default", false)
	end)
end

-- server-side eligibility: the SERVER's record of class + preset, never a client claim
function MoveFoundation.Eligible(p: Player, ability: string): boolean
	local s = MoveFoundation.Get(p)
	return MoveKits.Eligible(s.class, s.preset, ability)
end

-- dash / super requests (CoreMove) are only allowed with the matching equipped ability
function MoveFoundation.DashAllowed(p: Player, op: string): boolean
	if op == "super" then
		return MoveFoundation.Eligible(p, "superdash")
	end
	return MoveFoundation.Eligible(p, "dash") or MoveFoundation.Eligible(p, "superdash")
end

-- Grappling Hook v2: the hook state every client draws from (Character attributes): MF_HookState extending / attached /
-- retracting, MF_HookOrigin + MF_HookDir + MF_HookT0 while extending, MF_GrapplePt + MF_HookNormal while attached
local function setHook(p: Player, st: string?, origin: Vector3?, dir: Vector3?, t0: number?)
	local c = p.Character
	if not c then
		return
	end
	c:SetAttribute("MF_HookState", st)
	if st == "extending" then
		c:SetAttribute("MF_HookOrigin", origin)
		c:SetAttribute("MF_HookDir", dir)
		c:SetAttribute("MF_HookT0", t0)
	end
	if st ~= "attached" then
		c:SetAttribute("MF_GrapplePt", nil)
		c:SetAttribute("MF_HookNormal", nil)
		c:SetAttribute("MF_HookLocalPt", nil)
		c:SetAttribute("MF_HookLocalN", nil)
		local ov = c:FindFirstChild("MF_HookPart")
		if ov then
			ov:Destroy()
		end
	end
end

-- v2.2 moving anchors: the anchor part is replicated as an ObjectValue (an instance reference, not an attribute) plus
-- the point / normal in the part's local space, so every client can follow a moving / rotating prop without remotes.
-- MF_GrapplePt / MF_HookNormal stay as the world-space fallback (part not streamed in / not replicated yet).
local function setAnchor(c: Model, part: BasePart, localPt: Vector3, localN: Vector3)
	local ov = c:FindFirstChild("MF_HookPart") :: ObjectValue?
	if not ov then
		local nv = Instance.new("ObjectValue")
		nv.Name = "MF_HookPart"
		ov = nv
	end
	(ov :: ObjectValue).Value = part
	c:SetAttribute("MF_HookLocalPt", localPt)
	c:SetAttribute("MF_HookLocalN", localN)
	;(ov :: ObjectValue).Parent = c
end

-- v2.2 sequence numbers: a positive integer below 2^31 (the client counter)
local function seqOk(n: any): boolean
	return typeof(n) == "number" and n == n and n >= 1 and n < 2 ^ 31 and n % 1 == 0
end

local function clearGrapple(p: Player, s: S, why: string)
	local g = s.grapple
	if not g then
		return
	end
	s.grapple = nil
	s.grappleEndT = now()
	-- real-match cooldown: 4 s .. 7.5 s by attached time, counted from detach
	local k = math.clamp((now() - g.t0) / math.max(0.1, tune("Grapple", "MaxSeconds")), 0, 1)
	s.readyAt = now() + tune("Grapple", "CooldownMin") + (tune("Grapple", "CooldownMax") - tune("Grapple", "CooldownMin")) * k
	p:SetAttribute("MF_GrappleReadyAt", s.readyAt)
	setHook(p, "retracting")
	ctx.log({ kind = "grapple_end", player = p.Name, n = g.n, why = why, secs = now() - g.t0 })
end

-- Movement Foundation v3: a reported, plausible vault / mantle within Net.VaultWindowSeconds (vertical cap window)
local vaultT: { [Player]: number } = setmetatable({}, { __mode = "k" }) :: any
function MoveFoundation.VaultWindow(p: Player): boolean
	local t = vaultT[p]
	return t ~= nil and now() - t < tune("Net", "VaultWindowSeconds")
end

-- Overclock Dual Grapple (CCOverclock): the standard grapple's hook latched an ENEMY instead of a surface. The
-- in-flight shot (already accepted: eligibility, cooldown, origin) is taken over; true if there was one.
function MoveFoundation.TakeShot(p: Player): boolean
	local s = states[p]
	if not s or not s.shot or s.grapple then
		return false
	end
	s.shot = nil
	setHook(p, "retracting")
	return true
end
-- ... and the slot's cooldown is then owned by the tether (busy while latched, the real cooldown on release)
function MoveFoundation.SetGrappleReady(p: Player, t: number)
	local s = states[p]
	if s then
		s.readyAt = t
		p:SetAttribute("MF_GrappleReadyAt", t)
	end
end

-- active grapple, or ended within Net.CarrySeconds (the speed monitor's grapple caps)
function MoveFoundation.GrappleWindow(p: Player): boolean
	local s = states[p]
	if not s then
		return false
	end
	return s.grapple ~= nil or now() - s.grappleEndT < tune("Net", "CarrySeconds")
end

local function vec(v: any): Vector3?
	if typeof(v) == "Vector3" and v.X == v.X and v.Y == v.Y and v.Z == v.Z and v.Magnitude < 1e5 then
		return v
	end
	return nil
end

local castParams = RaycastParams.new()
castParams.FilterType = Enum.RaycastFilterType.Exclude

local function grappleable(inst: Instance): boolean
	if not inst:IsA("BasePart") then
		return false
	end
	if inst:GetAttribute("MF_NoGrapple") == true or not inst.CanCollide then
		return false
	end
	-- never a character ("the hook flies through contestants"); unanchored props only when allowed
	local model = inst:FindFirstAncestorOfClass("Model")
	if model and model:FindFirstChildOfClass("Humanoid") then
		return false
	end
	return inst.Anchored or CoreConfig.Tune("Grapple", "AllowLooseParts") >= 0.5
end

local DEV_KEYS: { [string]: { any } } = {
	Found_EqualSpeed = { 0, 1 },
	Found_FastSprint = { 0, 1 },
	Found_AutoSprint = { 0, 1 },
	Found_AirControl = { 0, 1 },
	Vault_Enabled = { 0, 1 },
	Vault_AutoMantle = { 0, 1 },
	WallRun2_Mode = { 0, 2 },
	-- Movement Foundation v3: 3 = revised jump + slide (default), 1 = the previous movement for comparison (Studio test
	-- host only, like every key here). The numeric keys let the host tune the v3 estimates live ({ min, max, fractional }).
	Found_MoveModel = { 1, 3 },
	Jump3_Height = { 2, 8, true },
	Jump3_HeightLight = { 2, 8, true },
	Jump3_HeightHeavy = { 2, 8, true },
	Jump3_Airtime = { 0.4, 1.4, true },
	Slide3_MinStartFrac = { 0.5, 1, true },
	Slide3_EntryBoostFrac = { 0, 0.5, true },
	Slide3_EntryCapFrac = { 1, 1.6, true },
	Slide3_BoostCooldown = { 0, 5, true },
	Slide3_Friction = { 3, 40, true },
	Slide3_SlopeAccel = { 0, 150, true },
	Slide3_MaxFrac = { 1, 1.6, true },
	Slide3_JumpCarryDecay = { 0, 12, true },
	Grapple_ExitCarry = { 0, 2 }, -- v2.4 A / B / C exit-momentum comparison
	Grapple_ReleaseKeep = { 0, 1 }, -- 2026-12-12 release momentum kept (1) vs previous (0)
	Grapple_FeetToAnchor = { 0, 1 }, -- 2026-12-12 aim point raised by this fraction of the root height (1 feet, 0 waist)
	Grapple_ArriveCarry = { 0, 1 }, -- 2026-12-12 no braking before a plain anchor (1) vs previous easing to a stop (0)
	Grapple_ReleaseFloorClass = { 0, 1 }, -- 2026-12-12 release carry falls to the class sprint speed (1) / old 36 (0)
	Grapple_Range = { 50, 200 }, -- 2026-12-12 grapple range in studs (87.2 = 25 m; previous 200)
	Grapple_ArriveUpCap = { 0, 60 }, -- 2026-12-12 ledge arrival: upward speed cap at the let-go
	Grapple_HangSeconds = { 0, 4 }, -- 2026-12-12 hang at a plain anchor this long, then drop (0 = until MaxSeconds)
	Grapple_BackLift = { 0, 20 }, -- 2026-12-12 S raises the aim point up to this many studs
	Grapple_GroundLift = { 0, 10 }, -- 2026-12-12 ground grapple: feet aim this far above the point
	Grapple_ReleaseGroundDecay = { 0, 100 }, -- 2026-12-12 keyless landing after a grapple: speed decay (0 = stop at once)
	Grapple_GroundPop = { 0, 40 }, -- 2026-12-12 ground grapple: upward pop on attach from the floor (0 = off)
}

function MoveFoundation.Handle(p: Player, op: string, payload: { [string]: any }): boolean
	local s = MoveFoundation.Get(p)
	local t = now()
	local c = p.Character
	local hum = c and c:FindFirstChildOfClass("Humanoid")
	local root = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
	if op == "mf_class" then
		local class, preset = payload.class, payload.preset
		if t - s.lastClass < 0.5 then
			s.rejects += 1
			ctx.reject(p, op, payload.n, "rate")
			return true
		end
		local pr = if MoveKits.IsClass(class) and typeof(preset) == "string" then MoveKits.Preset(class, preset) else nil
		if not pr or not (MoveKits.Validate(class, pr)) then
			s.rejects += 1
			ctx.reject(p, op, payload.n, "invalid_loadout")
			return true
		end
		s.lastClass = t
		clearGrapple(p, s, "class_change") -- unequip cleans up
		if s.shot then
			s.shot = nil
			setHook(p, "retracting")
		end
		s.class, s.preset = class, preset
		-- Review follow-up: cooldowns belong to the PLAYER, not to the class or preset - a class / preset change keeps the
		-- grapple cooldown (s.readyAt) and the Dash / Super Dash charges (CoreMove). Switching itself stays instant in the
		-- yard; a match implementation must additionally limit loadout changes to spawn / respawn (see the report).
		publish(p, s)
		ctx.log({ kind = "class", player = p.Name, class = class, preset = preset })
		return true
	elseif op == "mf_grapple_fire" then
		-- Grappling Hook v2: the hook is fired. Recorded (origin, direction, server time) and published for every
		-- client's hook drawing. The full cooldown is NOT spent here (only on a successful attach).
		local n = payload.n
		local function no(why: string): boolean
			s.rejects += 1
			ctx.reject(p, op, n, why)
			ctx.log({ kind = "grapple_fire_reject", player = p.Name, n = n, why = why })
			return true
		end
		-- v2.2: a positive integer, larger than every fire accepted before (a replayed / reordered fire is refused)
		if not seqOk(n) then
			return no("bad_seq")
		end
		if n <= s.lastN then
			return no("stale_seq")
		end
		if not MoveFoundation.Eligible(p, "grapple") then
			return no("ineligible")
		end
		if not c or not hum or not root or hum.Health <= 0 then
			return no("dead")
		end
		if ctx.stunned(p) then
			return no("stunned")
		end
		if s.grapple or s.shot then
			return no("active")
		end
		if t < s.readyAt - 0.1 or t < s.missUntil - 0.1 then
			return no("cooldown")
		end
		local origin, dir = vec(payload.origin), vec(payload.dir)
		if not origin or not dir or dir.Magnitude < 0.5 then
			return no("bad")
		end
		-- the fire origin must be near the server's view of the character (latency + speed slack)
		local lat = ctx.latency(p)
		local speed = root.AssemblyLinearVelocity.Magnitude
		local tol = tune("Grapple", "OriginTolerance") + speed * math.min(0.3, lat * 2 + 0.05)
		if (origin - root.Position).Magnitude > tol then
			return no("origin")
		end
		s.shot = { n = n, origin = origin, dir = dir.Unit, t0 = t }
		s.lastN = n
		s.shots += 1
		setHook(p, "extending", origin, dir.Unit, t)
		ctx.log({ kind = "grapple_fire", player = p.Name, n = n })
		return true
	elseif op == "mf_grapple" then
		-- Grappling Hook v2: the hook hit a surface. Validated against the RECORDED fire origin and direction (not the
		-- server's current, latency-delayed view of a fast-moving character - the earlier vault / mantle rejection).
		local n = payload.n
		-- v2.2 sequence rules: only an attach for the CURRENT shot can change state. A duplicate for the active grapple is
		-- ignored silently; an old / mismatched / malformed n is refused WITHOUT touching the newer shot or grapple.
		if not seqOk(n) then
			s.rejects += 1
			ctx.log({ kind = "grapple_reject", player = p.Name, why = "bad_seq" })
			return true
		end
		if s.grapple and s.grapple.n == n then
			ctx.log({ kind = "grapple_dup", player = p.Name, n = n })
			return true
		end
		local cur = s.shot
		if not cur or cur.n ~= n then
			s.rejects += 1
			ctx.reject(p, op, n, "no_shot")
			ctx.log({ kind = "grapple_reject", player = p.Name, n = n, why = "no_shot" })
			return true
		end
		-- from here on n is the current shot: a refusal ends that shot (a miss)
		local function no(why: string): boolean
			s.rejects += 1
			ctx.reject(p, op, n, why)
			ctx.log({ kind = "grapple_reject", player = p.Name, n = n, why = why })
			s.shot = nil
			s.missUntil = t + tune("Grapple", "MissCooldown")
			setHook(p, "retracting")
			return true
		end
		if not MoveFoundation.Eligible(p, "grapple") then
			return no("ineligible")
		end
		if not c or not hum or not root or hum.Health <= 0 then
			return no("dead")
		end
		if ctx.stunned(p) then
			return no("stunned")
		end
		if s.grapple then
			return no("active")
		end
		local sh = cur :: Shot
		local point, normal = vec(payload.point), vec(payload.normal)
		if not point or not normal or normal.Magnitude < 0.5 then
			return no("bad")
		end
		local lat = ctx.latency(p)
		local tolP = tune("Grapple", "ServerPointTolerance")
		local d = point - sh.origin
		local along = d:Dot(sh.dir)
		-- range from the fire origin
		if along < 0 or d.Magnitude > tune("Grapple", "Range") + tune("Grapple", "ServerRangeSlack") then
			return no("range")
		end
		-- on the fired line
		if (d - sh.dir * along).Magnitude > tolP then
			return no("off_line")
		end
		-- not sooner than the hook could have travelled there
		if along / tune("Grapple", "ExtendSpeed") > (t - sh.t0) + lat * 2 + tune("Grapple", "ServerTravelSlack") then
			return no("too_soon")
		end
		-- line of sight + surface from the SERVER's own ray along the fired line (no attaching through geometry)
		castParams.FilterDescendantsInstances = { c, workspace:FindFirstChild("CoreRoundFx") :: Instance }
		local hit = workspace:Raycast(sh.origin, sh.dir * (along + tolP), castParams)
		if not hit or (hit.Position - point).Magnitude > tolP then
			-- a MOVING loose prop (owner reference: a hanging cube) can have moved off the fired line by now: accept it if
			-- the named part is a grappleable loose prop, the point is within its current reach (size + speed slack), and
			-- the server can see the part from the fire origin
			-- v2.2: the client's part is only a HINT. Bounded slack: the point must lie within (capped speed x latency +
			-- tolerance) of the part's actual box (not its centre + half its size, which was unbounded for big parts), the
			-- part must be in range, and the SERVER's own ray from the fire origin must hit that same part.
			local lp = payload.part
			local okLoose = false
			if typeof(lp) == "Instance" and lp:IsA("BasePart") and not lp.Anchored and grappleable(lp) and lp:IsDescendantOf(workspace) then
				local half = lp.Size / 2
				local lo = lp.CFrame:PointToObjectSpace(point)
				local onBox = Vector3.new(math.clamp(lo.X, -half.X, half.X), math.clamp(lo.Y, -half.Y, half.Y), math.clamp(lo.Z, -half.Z, half.Z))
				local speed = math.min(lp.AssemblyLinearVelocity.Magnitude, tune("Grapple", "LooseMaxSpeed"))
				local slack = speed * math.min(0.5, lat * 2 + 0.2) + tolP
				local toPart = lp.Position - sh.origin
				-- and the prop must have been ON the fired line: since the fire it can have moved at most (capped speed x
				-- elapsed time + latency), so the clamped point may be at most that far off the line (no claiming any prop)
				local wp = lp.CFrame:PointToWorldSpace(onBox)
				local dw = wp - sh.origin
				local off = (dw - sh.dir * dw:Dot(sh.dir)).Magnitude
				local drift = speed * ((t - sh.t0) + lat * 2 + 0.1) + tolP
				if (lo - onBox).Magnitude <= slack and off <= drift and dw:Dot(sh.dir) > 0 and toPart.Magnitude <= tune("Grapple", "Range") + tune("Grapple", "ServerRangeSlack") + half.Magnitude then
					local h2 = workspace:Raycast(sh.origin, toPart.Unit * (toPart.Magnitude + lp.Size.Magnitude), castParams)
					if h2 and h2.Instance == lp then
						hit = h2
						-- the anchor: the client's point clamped onto the part's box (bounded; never off the part)
						point = lp.CFrame:PointToWorldSpace(onBox)
						okLoose = true
					end
				end
			end
			if not okLoose then
				return no("los")
			end
		end
		if hit.Normal.Y < tune("Grapple", "UndersideNormalY") and tune("Grapple", "AllowUndersides") < 0.5 then
			return no("underside")
		end
		if not grappleable(hit.Instance) then
			return no("surface")
		end
		local part = hit.Instance :: BasePart -- server-confirmed (the server's own ray hit it)
		local localPt = part.CFrame:PointToObjectSpace(point :: Vector3)
		local localN = part.CFrame:VectorToObjectSpace(hit.Normal)
		-- a moving / rotating prop: use the owner's own part-local contact (measured: re-deriving it from the world point at
		-- the server's later CFrame put observers' anchor up to 1.9 studs off on a spinning cube). Clamped into the
		-- validated part's box, so it can only ever move the anchor around ON that part.
		local cl, cn = vec(payload.localPt), vec(payload.localN)
		if not part.Anchored and cl and cn and cn.Magnitude > 0.5 then
			local half = part.Size / 2
			localPt = Vector3.new(math.clamp(cl.X, -half.X, half.X), math.clamp(cl.Y, -half.Y, half.Y), math.clamp(cl.Z, -half.Z, half.Z))
			localN = cn.Unit
		end
		s.shot = nil
		s.grapple = { n = sh.n, point = point :: Vector3, t0 = t, part = part, localPt = localPt, localN = localN }
		s.readyAt = t + 600 -- blocked while attached; the real cooldown is set at detach (clearGrapple)
		s.grapples += 1
		c:SetAttribute("MF_GrapplePt", point)
		c:SetAttribute("MF_HookNormal", hit.Normal)
		setAnchor(c, part, localPt, localN)
		setHook(p, "attached")
		publish(p, s)
		ctx.log({ kind = "grapple", player = p.Name, n = n, dist = d.Magnitude, normalY = hit.Normal.Y, part = part.Name, loose = not part.Anchored, flight = t - sh.t0 })
		return true
	elseif op == "mf_grapple_end" then
		-- v2.2: an end request affects ONLY its own shot / attachment (matching n). A late end for an earlier grapple, a
		-- duplicate end, or a malformed n changes nothing (logged, no reply).
		local n = payload.n
		local why = if typeof(payload.why) == "string" then string.sub(payload.why, 1, 24) else "client"
		if seqOk(n) and s.shot and s.shot.n == n then
			-- miss / cancel / invalid surface: only the short miss cooldown
			s.shot = nil
			s.missUntil = t + tune("Grapple", "MissCooldown")
			setHook(p, "retracting")
			ctx.log({ kind = "grapple_miss", player = p.Name, n = n, why = why })
		elseif seqOk(n) and s.grapple and s.grapple.n == n then
			clearGrapple(p, s, why)
		else
			ctx.log({ kind = "grapple_end_ignored", player = p.Name, n = if typeof(n) == "number" then n else tostring(n), why = why })
		end
		return true
	elseif op == "mf_gadget" then
		local slot = payload.slot
		local pr = MoveKits.Preset(s.class, s.preset)
		if not pr or (slot ~= 1 and slot ~= 2) then
			s.rejects += 1
			ctx.reject(p, op, payload.n, "slot")
			return true
		end
		local id = pr.gadgets[slot :: number]
		if not MoveKits.ItemAllowed(s.class, id, "gadget") then
			s.rejects += 1
			ctx.reject(p, op, payload.n, "ineligible")
			return true
		end
		s.gadgets += 1
		ctx.log({ kind = "gadget_placeholder", player = p.Name, slot = slot, id = id })
		return true
	elseif op == "mf_vault" then
		local h = payload.h
		local kind = payload.kind
		if typeof(h) ~= "number" or h ~= h or (kind ~= "vault" and kind ~= "mantle") then
			return true
		end
		local group = MoveKits.ProfileGroup(s.class, tune("Found", "EqualSpeed") >= 0.5)
		local maxH = tune("Vault", "MantleMax") * tune(group, "MantleScale") + 1.0
		if h > maxH then
			s.rejects += 1
			ctx.log({ kind = "vault_implausible", player = p.Name, h = h, max = maxH })
			return true
		end
		if kind == "vault" then
			s.vaults += 1
		else
			s.mantles += 1
		end
		vaultT[p] = now() -- Movement Foundation v3: the speed monitor allows the scripted climb its upward speed
		ctx.log({ kind = kind, player = p.Name, h = h })
		return true
	elseif op == "mf_dev" then
		if not MoveFoundation.DevAuthorized(p) then
			s.rejects += 1
			ctx.reject(p, op, payload.n, "not_authorized")
			ctx.log({ kind = "dev_denied", player = p.Name, key = tostring(payload.key) })
			return true
		end
		local key, value = payload.key, payload.value
		local range = typeof(key) == "string" and DEV_KEYS[key] or nil
		if not range or typeof(value) ~= "number" or value ~= value or value < range[1] or value > range[2] then
			ctx.reject(p, op, payload.n, "dev_key")
			return true
		end
		workspace:SetAttribute("CoreTune_" .. key, if range[3] then value else math.floor(value + 0.5))
		ctx.log({ kind = "dev", player = p.Name, key = key, value = value })
		return true
	end
	return false
end

function MoveFoundation.OnCharacter(p: Player, c: Model)
	local s = MoveFoundation.Get(p)
	clearGrapple(p, s, "respawn")
	s.shot = nil
	for _, k in { "MF_GrapplePt", "MF_HookNormal", "MF_HookState", "MF_HookOrigin", "MF_HookDir", "MF_HookT0", "MF_HookLocalPt", "MF_HookLocalN" } do
		c:SetAttribute(k, nil)
	end
end

function MoveFoundation.OnDied(p: Player)
	local s = states[p]
	if s then
		clearGrapple(p, s, "died")
		s.shot = nil
		setHook(p, nil)
	end
end

function MoveFoundation.OnLeave(p: Player)
	local s = states[p]
	if s then
		clearGrapple(p, s, "left")
	end
	states[p] = nil
end

-- grapple lifetime safety (the client normally ends it): MaxSeconds + slack
function MoveFoundation.Update()
	local t = now()
	for p, s in states do
		local g = s.grapple
		if g then
			-- v2.2 server-side lifecycle: the server ends an attachment by itself (the client may never send its end)
			local c = p.Character
			local hum = c and c:FindFirstChildOfClass("Humanoid")
			local root = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
			if t - g.t0 > tune("Grapple", "MaxSeconds") + 0.75 then
				clearGrapple(p, s, "timeout")
			elseif not g.part:IsDescendantOf(workspace) then
				clearGrapple(p, s, "anchor_gone")
			elseif not hum or not root or hum.Health <= 0 then
				clearGrapple(p, s, "dead")
			elseif ctx.stunned(p) then
				clearGrapple(p, s, "stunned")
			elseif not MoveFoundation.Eligible(p, "grapple") then
				clearGrapple(p, s, "ineligible")
			else
				-- the anchor follows its part; a character far beyond the cable from it is not on this grapple
				local anchor = g.part.CFrame:PointToWorldSpace(g.localPt)
				if (root.Position - anchor).Magnitude > tune("Grapple", "Range") + tune("Grapple", "ServerLeashSlack") then
					clearGrapple(p, s, "leash")
				end
			end
		end
		-- a fired hook that never reported an attach / miss: treat as a miss after its full flight + slack
		local sh = s.shot
		if sh and t - sh.t0 > tune("Grapple", "Range") / tune("Grapple", "ExtendSpeed") + 0.6 + ctx.latency(p) * 2 then
			s.shot = nil
			s.missUntil = t + tune("Grapple", "MissCooldown")
			setHook(p, "retracting")
			ctx.log({ kind = "grapple_miss", player = p.Name, why = "server_timeout" })
		end
		if not p.Parent then
			states[p] = nil
		end
	end
end

function MoveFoundation.Stats(p: Player): { [string]: any }
	local s = MoveFoundation.Get(p)
	return {
		class = s.class,
		preset = s.preset,
		ability = MoveKits.Ability(s.class, s.preset),
		grapples = s.grapples,
		shots = s.shots,
		shotActive = s.shot ~= nil,
		rejects = s.rejects,
		vaults = s.vaults,
		mantles = s.mantles,
		gadgets = s.gadgets,
		grappleActive = s.grapple ~= nil,
		readyIn = math.max(0, s.readyAt - now()),
	}
end

return MoveFoundation
