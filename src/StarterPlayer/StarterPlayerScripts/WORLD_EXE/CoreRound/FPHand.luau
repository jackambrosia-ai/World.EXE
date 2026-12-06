--!strict
-- FPHand (Grappling Hook v2, client, first person only): a minimal original throwing hand + forearm (native parts, local
-- to this client, parented to the camera) so the grapple visibly leaves the player's hand in first person (owner
-- reference footage: the gloved hand throws, then lowers). Not a weapon viewmodel and not arms for the whole game.
--   Throw()      raise and throw (THROW_SECONDS), then lower out of view
--   Launcher()   where the rope starts in first person: the hand while it is visible, otherwise a point at the lower
--                right of the view (the rope keeps coming from the hand side); nil in third person
-- Writes only its own parts' CFrames, after the camera update (no camera writes).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local FPHand = {}

local player = Players.LocalPlayer
local THROW_SECONDS = 0.55

local model: Model? = nil
local hand: BasePart? = nil
local forearm: BasePart? = nil
local cuff: BasePart? = nil
local handAtt: Attachment? = nil
local restAtt: Attachment? = nil
local restPart: BasePart? = nil
local throwT = -10
local holding = false

local function piece(m: Model, name: string, size: Vector3, color: Color3, mat: Enum.Material): BasePart
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = mat
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = m
	return p
end

local function ensure()
	if model and model.Parent then
		return
	end
	local m = Instance.new("Model")
	m.Name = "MF_FPHand"
	forearm = piece(m, "Forearm", Vector3.new(0.26, 0.26, 1.1), Color3.fromRGB(58, 62, 70), Enum.Material.SmoothPlastic)
	cuff = piece(m, "Cuff", Vector3.new(0.3, 0.3, 0.16), Color3.fromRGB(245, 200, 40), Enum.Material.SmoothPlastic)
	hand = piece(m, "Glove", Vector3.new(0.34, 0.16, 0.36), Color3.fromRGB(24, 24, 28), Enum.Material.Fabric)
	restPart = piece(m, "Rest", Vector3.new(0.05, 0.05, 0.05), Color3.new(), Enum.Material.SmoothPlastic)
	;(restPart :: BasePart).Transparency = 1
	local ha = Instance.new("Attachment")
	ha.Name = "MF_FPLauncher"
	ha.Position = Vector3.new(0, 0, -0.2)
	ha.Parent = hand
	handAtt = ha
	local ra = Instance.new("Attachment")
	ra.Name = "MF_FPRest"
	ra.Parent = restPart
	restAtt = ra
	m.Parent = workspace.CurrentCamera
	model = m
end

local function firstPerson(): boolean
	return player.CameraMode == Enum.CameraMode.LockFirstPerson
end

-- First-Person Animation Foundation v1: when the weapon view's left hand performs the throw, it reports the hand
-- frame here every frame (SetExternal); this module then hides its own parts and only carries the rope start.
FPHand.OnThrow = nil :: (() -> ())?
local extT = -10
function FPHand.SetExternal(cf: CFrame?)
	if cf then
		extT = os.clock()
		if hand then
			(hand :: BasePart).CFrame = cf
		end
	else
		extT = -10
	end
end
local function external(): boolean
	return os.clock() - extT < 0.2
end
function FPHand.Holding(): boolean
	return holding
end

function FPHand.Throw()
	throwT = os.clock()
	if FPHand.OnThrow then
		FPHand.OnThrow()
	end
end

-- while the hook is attached the hand stays up a little (holding the rope)
function FPHand.SetHolding(on: boolean)
	holding = on
end

function FPHand.Launcher(): Attachment?
	if not firstPerson() then
		return nil
	end
	ensure()
	local s = (os.clock() - throwT) / THROW_SECONDS
	if external() or s < 1 or holding then
		return handAtt
	end
	return restAtt
end

local function ease(x: number): number
	return x * x * (3 - 2 * x)
end

function FPHand.Start()
	RunService:BindToRenderStep("MF_FPHand", Enum.RenderPriority.Camera.Value + 3, function()
		local on = firstPerson()
		if not on then
			if model then
				for _, p in (model :: Model):GetChildren() do
					if p:IsA("BasePart") then
						p.LocalTransparencyModifier = 1
					end
				end
			end
			return
		end
		ensure()
		if external() then
			-- the weapon view's own left hand is throwing: keep this hand invisible (its CFrame is set by SetExternal)
			for _, p in (model :: Model):GetChildren() do
				if p:IsA("BasePart") then
					p.LocalTransparencyModifier = 1
				end
			end
			return
		end
		local cam = workspace.CurrentCamera.CFrame
		local s = (os.clock() - throwT) / THROW_SECONDS
		-- pose offsets in camera space: lowered (out of view), raised (throw), holding
		local low = Vector3.new(0.75, -1.6, -1.1)
		local up = Vector3.new(0.35, -0.55, -1.9)
		local hold = Vector3.new(0.6, -0.85, -1.5)
		local off: Vector3
		local visible = true
		if s < 1 then
			local k = if s < 0.35 then ease(s / 0.35) else 1 - ease((s - 0.35) / 0.65) * (if holding then 0.45 else 1)
			off = low:Lerp(up, k)
			if holding and s >= 0.35 then
				off = up:Lerp(hold, ease((s - 0.35) / 0.65))
			end
		elseif holding then
			off = hold
		else
			off = low
			visible = false
		end
		local handCF = cam * CFrame.new(off) * CFrame.Angles(math.rad(-12), math.rad(8), 0)
		;(hand :: BasePart).CFrame = handCF
		;(cuff :: BasePart).CFrame = handCF * CFrame.new(0, 0, 0.42)
		;(forearm :: BasePart).CFrame = handCF * CFrame.new(0, -0.02, 0.95)
		;(restPart :: BasePart).CFrame = cam * CFrame.new(Vector3.new(0.7, -0.9, -1.2))
		for _, p in (model :: Model):GetChildren() do
			if p:IsA("BasePart") and p.Name ~= "Rest" then
				p.LocalTransparencyModifier = if visible then 0 else 1
			end
		end
	end)
end

return FPHand
