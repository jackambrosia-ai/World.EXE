--!nonstrict
-- ThirdPersonWeapon (Weapon Stage C, client, visual only): each player's class weapon on their character in third person.
-- The prototype's third-person rig (Poses) has no weapon-hold arm pose, so the weapon is slung across the back
-- (UpperTorso, muzzle up over the left shoulder) instead of floating in a hanging hand. Uses Equipment.Resolve, so it
-- shows the real Stage C model (or the stand-in). Hidden for the local player while the camera is in first person.
-- Touches no gameplay: no collision, no queries, massless, client-side only.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CR = RS:WaitForChild("WORLD_EXE"):WaitForChild("CoreRound")
local ClassKit = require(CR:WaitForChild("ClassKit"))
local Equipment = require(CR:WaitForChild("Equipment"))
local folder = RS:WaitForChild("WeaponModels")
local LocalPlayer = Players.LocalPlayer

-- torso space (+Z = behind the back): slung flat against the back, diagonal; weapon -Z (muzzle) up and to the left,
-- weapon +X (its side) facing out, so the gun's width is the depth. Set out from the back by the torso depth + width.
local SLING_ROT = CFrame.Angles(0, 0, math.rad(35)) * CFrame.fromMatrix(Vector3.zero, Vector3.new(0, 0, 1), Vector3.new(-1, 0, 0), Vector3.new(0, -1, 0))
local state = {} -- [character] = { key, model }

local function attach(ch: Model, plr: Player)
	local torso = ch:FindFirstChild("UpperTorso")
	local cls = plr:GetAttribute("MF_Class")
	local kit = cls and ClassKit.Kits[cls]
	local key = torso and kit and kit.weapon
	local st = state[ch]
	if st and st.key == key and st.model.Parent then
		return st
	end
	if st then
		st.model:Destroy()
		state[ch] = nil
	end
	local res = key and Equipment.Resolve(key, nil, folder)
	if not res then
		return nil
	end
	local m = folder[res.modelName]:Clone()
	m.Name = "WX_3P_Weapon"
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch, d.Massless, d.CastShadow = false, false, false, false, true, true
		end
	end
	local pv = m:GetPivot()
	local c = pv:PointToObjectSpace((m:GetBoundingBox()).Position)
	local depth = torso.Size.Z / 2 + m:GetExtentsSize().X / 2 + 0.03
	m:PivotTo(torso.CFrame * CFrame.new(0, 0.05, depth) * SLING_ROT * CFrame.new(-c))
	local w = Instance.new("WeldConstraint")
	w.Part0, w.Part1 = torso, m.PrimaryPart
	w.Parent = m.PrimaryPart
	m.Parent = ch
	st = { key = key, model = m }
	state[ch] = st
	return st
end

local acc = 0
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc >= 0.25 then
		acc = 0
		for ch, st in state do
			if not ch.Parent then
				st.model:Destroy()
				state[ch] = nil
			end
		end
		for _, plr in Players:GetPlayers() do
			if plr.Character then
				attach(plr.Character, plr)
			end
		end
	end
	-- local player: hide while the camera is in the head (first person)
	local ch = LocalPlayer.Character
	local st = ch and state[ch]
	local head = ch and ch:FindFirstChild("Head")
	if st and head then
		local fp = (workspace.CurrentCamera.CFrame.Position - head.Position).Magnitude < 1.5
		for _, d in st.model:GetDescendants() do
			if d:IsA("BasePart") then
				d.LocalTransparencyModifier = if fp then 1 else 0
			end
		end
	end
end)
