--!strict
-- Low (Movement Foundation v3, client): the lowered stance shared by crouch and slide.
--   * collision: measured 2026-12-04 on the test avatar: the Head does NOT collide (CanCollide false), so a standing
--     character's collider ended at the UpperTorso top (4.7 studs) and the head (top 5.7) passed through low ceilings.
--     This module adds an invisible, massless HEAD COLLIDER welded to the root (own character, this client only), so
--     standing height is the visible 5.7 studs. While low, that collider is off and the UpperTorso is in the
--     MF_Traverse collision group (does not collide with Default; registered by the server): the collider top is then
--     the root part's top (~4.4 studs above the feet). The camera drop (Aim) and the slide pose / server hit volumes
--     are lower than that.
--   * stand-up clearance: when nothing asks for the low stance any more but there is no headroom, the stance is HELD
--     (Low.Forced()) until there is room. Jumping is disabled while there is no headroom.
-- Writers: Slide and Locomotion call Low.Want(key, on). Nothing else changes the collision groups of those two parts
-- (Vault saves / restores whatever group it finds, so the two compose).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CoreRound = ReplicatedStorage:WaitForChild("WORLD_EXE"):WaitForChild("CoreRound")
local CoreConfig = require(CoreRound:WaitForChild("CoreConfig"))

local Low = {}

local player = Players.LocalPlayer
local GROUP = "MF_Traverse"
local PARTS = { "UpperTorso" }
local HEAD_COLLIDER = "MFHeadCollider"

local wants: { [string]: boolean } = {}
local active = false
local forced = false
local headroom = true
local saved: { [BasePart]: string } = {}
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.RespectCanCollide = true

Low.Stats = { forcedFrames = 0, blockedJumps = 0 }

local function parts(): (Humanoid?, BasePart?)
	local c = player.Character
	if not c then
		return nil, nil
	end
	return c:FindFirstChildOfClass("Humanoid"), c:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- the standing head volume (see the header). Rebuilt per character; never queried by rays or touched.
local function headCollider(): BasePart?
	local c = player.Character
	local hrp = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
	local head = c and c:FindFirstChild("Head") :: BasePart?
	if not c or not hrp or not head then
		return nil
	end
	local hc = hrp:FindFirstChild(HEAD_COLLIDER) :: BasePart?
	if hc then
		return hc
	end
	if head.CanCollide then
		return nil -- this rig's head already collides
	end
	local top = head.Position.Y + head.Size.Y / 2
	local bottom = hrp.Position.Y + hrp.Size.Y / 2 - 0.2
	if top - bottom < 0.3 then
		return nil
	end
	local p = Instance.new("Part")
	p.Name = HEAD_COLLIDER
	p.Shape = Enum.PartType.Block
	p.Size = Vector3.new(1.3, top - bottom, 0.9)
	p.Transparency = 1
	p.Massless = true
	p.CanCollide = true
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.CFrame = hrp.CFrame * CFrame.new(0, (top + bottom) / 2 - hrp.Position.Y, 0)
	local w = Instance.new("WeldConstraint")
	w.Part0 = hrp
	w.Part1 = p
	w.Parent = p
	p.Parent = hrp
	return p
end

local function wanted(): boolean
	for _, v in wants do
		if v then
			return true
		end
	end
	return false
end

-- is there room to stand up here? (a box the width of the body cast from the low collider top to standing height)
local function measure(): boolean
	local hum, hrp = parts()
	local c = player.Character
	if not hum or not hrp or not c then
		return true
	end
	local feet = hrp.Position.Y - hum.HipHeight - hrp.Size.Y / 2
	local from = hrp.Position.Y + hrp.Size.Y / 2 - 0.3
	local need = feet + CoreConfig.Tune("Slide3", "StandHeight") - from
	local ignore: { Instance } = { c }
	local fx = workspace:FindFirstChild("CoreRoundFx")
	if fx then
		table.insert(ignore, fx)
	end
	params.FilterDescendantsInstances = ignore
	local origin = CFrame.new(hrp.Position.X, from, hrp.Position.Z)
	local hit = workspace:Blockcast(origin, Vector3.new(1.7, 0.2, 1.0), Vector3.new(0, need, 0), params)
	return hit == nil
end

local function apply(on: boolean)
	local c = player.Character
	if on then
		local ok, reg = pcall(function()
			return game:GetService("PhysicsService"):IsCollisionGroupRegistered(GROUP)
		end)
		if not (ok and reg) or not c then
			return
		end
		for _, name in PARTS do
			local p = c:FindFirstChild(name)
			if p and p:IsA("BasePart") and saved[p] == nil then
				saved[p] = p.CollisionGroup
				p.CollisionGroup = GROUP
			end
		end
	else
		for p, g in saved do
			if p.Parent then
				p.CollisionGroup = g
			end
		end
		table.clear(saved)
	end
end

function Low.Want(key: string, on: boolean)
	wants[key] = on or nil
end

function Low.Active(): boolean
	return active
end

-- held low only because there is no room to stand
function Low.Forced(): boolean
	return forced
end

function Low.Headroom(): boolean
	return headroom
end

function Low.Start()
	player.CharacterAdded:Connect(function()
		table.clear(wants)
		table.clear(saved)
		active, forced, headroom = false, false, true
	end)
	RunService.Heartbeat:Connect(function()
		local hum = parts()
		if not hum then
			return
		end
		local hc = headCollider()
		local want = wanted()
		if want or active then
			headroom = measure()
		else
			headroom = true
		end
		local now = want or (active and not headroom)
		forced = now and not want
		if forced then
			Low.Stats.forcedFrames += 1
		end
		if now ~= active then
			active = now
			apply(now)
		elseif active then
			apply(true) -- a respawned / rebuilt part
		end
		if hc and hc.CanCollide ~= not active then
			hc.CanCollide = not active
		end
		-- no jump into a ceiling
		local canJump = not active or headroom
		if hum:GetStateEnabled(Enum.HumanoidStateType.Jumping) ~= canJump then
			hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, canJump)
		end
	end)
end

return Low
