--!strict
-- Slide (Movement Foundation v3, client): a grounded, momentum-based slide in the style of THE FINALS (owner directive
-- 2026-12-04). It replaces the Step 1B / 1D slide (now SlideLegacy) and has NO Power Slide Jump.
--
--   start   hold Crouch / Slide while grounded and moving at >= Slide3.MinStartFrac x the class sprint speed (i.e. while
--           sprinting). Slower: nothing starts here and Locomotion crouches instead (no burst of speed).
--   entry   speed = your current speed + EntryBoostFrac x sprint, never above EntryCapFrac x sprint, and only once per
--           BoostCooldown. Arriving faster than that (downhill, a grapple exit) keeps the arrival speed, no boost.
--   on it   Friction on level ground; + SlopeAccel x sin(slope) downhill, - uphill; hard cap MaxFrac x sprint;
--           steering limited to SteerRate; a short coyote time over bumps and ledges.
--   jump    ends the slide into the ORDINARY class jump (Locomotion): horizontal speed is kept exactly, nothing is
--           added and nothing is converted into height. Not possible without headroom.
--   ends    release, jump, too slow (-> crouch if still held), a wall head-on, airborne longer than the coyote time,
--           the time cap, a dash / vault / grapple taking over, stun.
--   low     the collider is lowered while sliding (Low). If the slide would end where there is no room to stand it
--           becomes a CRAWL: the slide state (pose, server hit volumes, camera) is kept and the character moves at the
--           crouch speed until there is headroom.
-- Chaining cannot build speed: the boost has a cap and a cooldown, and the speed carried out of a slide decays through
-- Movement's shared carry rules. Physics on this (owning) client; the server validates the start and its speed cap.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local CoreRound = ReplicatedStorage:WaitForChild("WORLD_EXE"):WaitForChild("CoreRound")
local CoreConfig = require(CoreRound:WaitForChild("CoreConfig"))
local CoreGeom = require(CoreRound:WaitForChild("CoreGeom"))
local MoveState = require(script.Parent:WaitForChild("MoveState"))
local MoveEvents = require(script.Parent:WaitForChild("MoveEvents"))
local Low = require(script.Parent:WaitForChild("Low"))
local Fx = require(script.Parent:WaitForChild("Fx"))

local Slide = {}

local player = Players.LocalPlayer
local function tune(k: string): number
	return CoreConfig.Tune("Slide3", k)
end

type S = {
	t0: number,
	dir: Vector3,
	speed: number,
	att: Attachment,
	lv: LinearVelocity,
	lastGround: number,
	startPos: Vector3,
	peak: number,
	maxSlope: number,
	crawl: boolean,
}
local s: S? = nil
local held = false
local lastEnd = -10
local lastBoost = -10
local jumpQueued = false
-- landing buffer: slide held in the air starts the slide on touchdown (if the landing speed is high enough)
local buffered = false
local sawAir = false

local deps = {
	send = function(_op: string, _p: { [string]: any }) end,
	stunned = function(): boolean
		return false
	end,
	setBoost = function(_v: number) end,
	onStart = function() end,
	onEnd = function(_how: string, _speed: number) end,
	teamColor = function(): Color3
		return CoreConfig.NeutralColor
	end,
	sprintSpeed = function(): number
		return 22
	end,
	crouchSpeed = function(): number
		return 8
	end,
}

Slide.Log = {} :: { { [string]: any } }
local function note(e: { [string]: any })
	e.t = os.clock()
	table.insert(Slide.Log, e)
	if #Slide.Log > 200 then
		table.remove(Slide.Log, 1)
	end
end

local function parts(): (Humanoid?, BasePart?)
	local c = player.Character
	if not c then
		return nil, nil
	end
	return c:FindFirstChildOfClass("Humanoid"), c:FindFirstChild("HumanoidRootPart") :: BasePart?
end

function Slide.Active(): boolean
	return s ~= nil
end

function Slide.Crawling(): boolean
	return s ~= nil and s.crawl
end

function Slide.Speed(): number
	return if s then s.speed else 0
end

local scrape: Sound? = nil

local function finish(how: string, carry: boolean)
	local cur = s
	if not cur then
		return
	end
	s = nil
	lastEnd = os.clock()
	cur.lv:Destroy()
	cur.att:Destroy()
	MoveState.Release("slide")
	Low.Want("slide", false)
	if scrape then
		scrape:Stop()
	end
	local hum, hrp = parts()
	if hrp and carry then
		-- the horizontal speed is kept as it is: no bonus, nothing converted into height
		local v = hrp.AssemblyLinearVelocity
		hrp.AssemblyLinearVelocity = Vector3.new(cur.dir.X * cur.speed, v.Y, cur.dir.Z * cur.speed)
		deps.setBoost(cur.speed)
	end
	local dist = if hrp then (Vector3.new(hrp.Position.X, 0, hrp.Position.Z) - Vector3.new(cur.startPos.X, 0, cur.startPos.Z)).Magnitude else 0
	local secs = os.clock() - cur.t0
	note({ kind = "slide_end", how = how, secs = secs, dist = dist, endSpeed = cur.speed, peak = cur.peak, maxSlope = cur.maxSlope })
	-- still holding slide when you jump / leave a ledge -> slide again on landing (if still fast enough; no new boost
	-- inside the cooldown)
	if (how == "jump" or how == "air") and held then
		buffered = true
		sawAir = false
	end
	deps.send("move", { state = "run" })
	deps.onEnd(how, cur.speed)
	MoveEvents.Fire("slide_end", { how = how, speed = cur.speed, secs = secs, dist = dist })
	if how == "jump" and hum then
		-- the ordinary jump (Locomotion sets its launch speed and the jump gravity when the state changes)
		local st = hum:GetState()
		if st ~= Enum.HumanoidStateType.Jumping and st ~= Enum.HumanoidStateType.Freefall then
			hum:ChangeState(Enum.HumanoidStateType.Jumping)
		end
	end
end

function Slide.Cancel(how: string)
	finish(how, true)
end

local function tryStart(): string
	local hum, hrp = parts()
	if not hum or not hrp or hum.Health <= 0 then
		return "nochar"
	end
	if s then
		return "active"
	end
	local t = os.clock()
	if deps.stunned() then
		return "stunned"
	end
	if t - lastEnd < tune("ReentryDelay") then
		return "reentry"
	end
	if hum.FloorMaterial == Enum.Material.Air then
		return "air"
	end
	local owner = MoveState.Owner()
	if owner ~= nil and owner ~= "dash" and owner ~= "super" then
		return "busy"
	end
	local v = hrp.AssemblyLinearVelocity
	local hs = Vector3.new(v.X, 0, v.Z).Magnitude
	local sprint = deps.sprintSpeed()
	if hs < tune("MinStartFrac") * sprint then
		return "slow" -- Locomotion crouches
	end
	local dir = CoreGeom.Flat(v) or Vector3.new(0, 0, -1)
	local speed = hs
	local boosted = false
	if t - lastBoost >= tune("BoostCooldown") then
		local b = math.max(hs, math.min(hs + tune("EntryBoostFrac") * sprint, tune("EntryCapFrac") * sprint))
		if b > hs + 0.01 then
			speed = b
			lastBoost = t
			boosted = true
		end
	end
	speed = math.min(speed, tune("MaxFrac") * sprint)
	if not MoveState.Claim("slide", true) then
		return "claim"
	end
	local att = Instance.new("Attachment")
	att.Name = "CoreSlideAttachment"
	att.Parent = hrp
	local lv = Instance.new("LinearVelocity")
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	lv.PrimaryTangentAxis = Vector3.xAxis
	lv.SecondaryTangentAxis = Vector3.zAxis
	lv.MaxForce = hrp.AssemblyMass * 6000 -- finite (a blocked slide cannot turn an unlimited force into a launch)
	lv.PlaneVelocity = Vector2.new(dir.X, dir.Z) * speed
	lv.Parent = hrp
	s = { t0 = t, dir = dir, speed = speed, att = att, lv = lv, lastGround = t, startPos = hrp.Position, peak = speed, maxSlope = 0, crawl = false }
	jumpQueued = false
	Low.Want("slide", true)
	note({ kind = "slide", entry = speed, from = hs, boosted = boosted })
	deps.send("move", { state = "slide" })
	deps.onStart()
	MoveEvents.Fire("slide_start", { speed = speed, from = hs, boosted = boosted })
	if not scrape or not scrape.Parent then
		local sn = Instance.new("Sound")
		sn.Name = "CoreSlideScrape"
		sn.SoundId = "rbxasset://sounds/action_footsteps_plastic.mp3"
		sn.Looped = true
		sn.Volume = 0.35
		sn.PlaybackSpeed = 0.55
		sn.Parent = hrp
		scrape = sn
	end
	if scrape then
		scrape:Play()
	end
	return "slide"
end

-- hold semantics (desktop / gamepad); returns the start result on press
function Slide.Press(down: boolean): string
	held = down
	if down then
		local r = tryStart()
		buffered = (r == "air")
		return if buffered then "buffered" else r
	end
	buffered = false
	return "released" -- the frame loop ends the slide (or turns it into a crawl when there is no headroom)
end

-- touch: tap starts / tap again ends
function Slide.Toggle(): string
	if s then
		held = false
		return "released"
	end
	held = true
	local r = tryStart()
	buffered = (r == "air")
	if r ~= "slide" and not buffered then
		-- nothing started: the toggle becomes a crouch toggle (Locomotion), stays "held" until tapped again
		return r
	end
	return if buffered then "buffered" else r
end

-- a jump press (the JumpRequest path; also the scripted tests)
function Slide.QueueJump()
	if s then
		jumpQueued = true
	end
end

function Slide.Held(): boolean
	return held
end

-- the server refused the slide (implausible start): stop it, no carry
function Slide.OnReject()
	if s then
		finish("rejected", false)
	end
end

function Slide.Start(d: typeof(deps))
	deps = d
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	UserInputService.JumpRequest:Connect(function()
		if s then
			jumpQueued = true
		end
	end)
	player.CharacterAdded:Connect(function()
		if s then
			s = nil
			MoveState.Release("slide")
		end
		Low.Want("slide", false)
		held = false
		buffered = false
		scrape = nil
	end)
	RunService.Heartbeat:Connect(function(dt)
		local cur = s
		if not cur then
			-- landing buffer: still holding slide from the air -> slide on touchdown (once)
			if buffered and held then
				local hum = parts()
				if hum and hum.FloorMaterial == Enum.Material.Air then
					sawAir = true
				end
				if hum and sawAir and hum.FloorMaterial ~= Enum.Material.Air then
					sawAir = false
					buffered = false
					local r = tryStart()
					note({ kind = "slide_buffer", result = r })
				end
			end
			return
		end
		local hum, hrp = parts()
		if not hum or not hrp then
			s = nil
			MoveState.Release("slide")
			Low.Want("slide", false)
			return
		end
		local t = os.clock()
		if MoveState.Owner() ~= "slide" then
			-- a dash / wall-run / vault / grapple took the velocity: hand over without carry
			s = nil
			cur.lv:Destroy()
			cur.att:Destroy()
			Low.Want("slide", false)
			if scrape then
				scrape:Stop()
			end
			lastEnd = t
			note({ kind = "slide_end", how = "handover", secs = t - cur.t0 })
			deps.send("move", { state = "run" })
			deps.onEnd("handover", cur.speed)
			MoveEvents.Fire("slide_end", { how = "handover", speed = cur.speed, secs = t - cur.t0, dist = 0 })
			return
		end
		if deps.stunned() then
			return finish("stunned", false)
		end
		local room = Low.Headroom()
		if jumpQueued then
			jumpQueued = false
			if room then
				return finish("jump", true)
			end
			Low.Stats.blockedJumps += 1
		end
		-- ground + slope
		local c = player.Character :: Model
		params.FilterDescendantsInstances = { c, Fx.Folder() }
		local hit = workspace:Raycast(hrp.Position, Vector3.new(0, -6, 0), params)
		local grounded = hum.FloorMaterial ~= Enum.Material.Air
		if grounded then
			cur.lastGround = t
		elseif t - cur.lastGround > tune("CoyoteSeconds") then
			return finish("air", true)
		end
		local md = hum.MoveDirection
		local want = CoreGeom.Flat(md)
		local moving = want ~= nil and md.Magnitude > 0.1
		local sprint = deps.sprintSpeed()
		if cur.crawl then
			-- no room to stand: move at the crouch speed toward the input until there is headroom
			if room then
				return finish(if held then "slow" else "release", true)
			end
			local target = if moving then deps.crouchSpeed() else 0
			if cur.speed < target then
				cur.speed = math.min(target, cur.speed + 60 * dt)
			else
				cur.speed = math.max(target, cur.speed - 60 * dt)
			end
			if moving and want then
				cur.dir = want
			end
		else
			local accel = -tune("Friction")
			if hit and grounded then
				local n = hit.Normal
				-- gravity component along the surface, projected on the slide direction (= sin(slope) downhill)
				local g = Vector3.new(0, -1, 0)
				local gp = g - n * g:Dot(n)
				accel += tune("SlopeAccel") * gp:Dot(cur.dir)
				cur.maxSlope = math.max(cur.maxSlope, math.deg(math.acos(math.clamp(n.Y, -1, 1))))
			end
			cur.speed = math.clamp(cur.speed + accel * dt, 0, tune("MaxFrac") * sprint)
			cur.peak = math.max(cur.peak, cur.speed)
			-- limited steering toward the move input
			if moving and want then
				local ang = math.acos(math.clamp(cur.dir:Dot(want), -1, 1))
				if ang > 1e-3 and ang < math.rad(150) then
					local k = math.min(1, tune("SteerRate") * dt / ang)
					cur.dir = CoreGeom.Flat(cur.dir:Lerp(want, k)) or cur.dir
				end
			end
		end
		-- obstacles: look ahead at shin and waist height (the lowered collider). A glancing hit follows the face (speed
		-- kept along it), a head-on hit ends the slide at the obstacle. Ramps (normal.Y >= 0.6) are not obstacles.
		local look = 1.0 + cur.speed * dt * 2
		local blockN: Vector3? = nil
		for _, dy in { -1.6, 0.2 } do
			local hitF = workspace:Spherecast(hrp.Position + Vector3.new(0, dy, 0), 0.7, cur.dir * look, params)
			if hitF and hitF.Normal.Y < 0.6 and hitF.Instance.CanCollide then
				local hn = CoreGeom.Flat(hitF.Normal)
				if hn and hn:Dot(cur.dir) < -0.05 then
					blockN = hn
					break
				end
			end
		end
		if blockN then
			local tangent = cur.dir - blockN * cur.dir:Dot(blockN)
			if tangent.Magnitude < 0.5 then
				local v = hrp.AssemblyLinearVelocity
				hrp.AssemblyLinearVelocity = v - blockN * math.min(0, v:Dot(blockN))
				if cur.crawl or not room then
					cur.speed = 0
					cur.crawl = true
				else
					return finish("blocked", false)
				end
			else
				cur.dir = tangent.Unit
				cur.speed *= tangent.Magnitude
			end
		end
		cur.lv.PlaneVelocity = Vector2.new(cur.dir.X, cur.dir.Z) * cur.speed
		-- the body follows the slide direction (yaw only; the velocity is world-relative)
		local faceRate = tune("FaceRate")
		if faceRate > 0 and cur.speed > 1 then
			local face = CoreGeom.Flat(hrp.CFrame.LookVector)
			if face then
				local ang = math.acos(math.clamp(face:Dot(cur.dir), -1, 1))
				if ang > 1e-3 then
					local k = math.min(1, faceRate * dt / ang)
					local nd = if ang > math.rad(170) then CoreGeom.Flat(face + Vector3.new(-face.Z, 0, face.X) * 0.2) else CoreGeom.Flat(face:Lerp(cur.dir, k))
					if nd then
						hrp.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + nd)
					end
				end
			end
		end
		if scrape then
			scrape.PlaybackSpeed = 0.45 + cur.speed / 80
			scrape.Volume = if cur.crawl then 0 else 0.35
		end
		if cur.crawl then
			return
		end
		local ending: string? = nil
		if t - cur.t0 > tune("MaxSeconds") then
			ending = "time"
		elseif cur.speed < tune("MinSpeed") then
			ending = "slow"
		elseif not held then
			ending = "release"
		end
		if ending then
			if room then
				return finish(ending, true)
			end
			cur.crawl = true
			note({ kind = "slide_crawl", why = ending })
			return
		end
		if not Fx.Reduced and math.random() < 0.08 then
			Fx.Burst(hrp.Position - Vector3.new(0, 2.6, 0) - cur.dir * 0.8, deps.teamColor(), 0.5)
		end
	end)
end

return Slide
