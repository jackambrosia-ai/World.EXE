--!nonstrict
-- FacilityServer (Session 4, Destruction and Class Kit Test Facility v1, server, STUDIO ONLY).
-- Inert unless RunService:IsStudio() and Workspace.FAC_Facility == true (set by tools/studio/coreround/fac_10_build_facility).
-- Owner test controls; nothing here is a gameplay rule. Server-authoritative: every change goes through CCDestruct.
--   Remote ReplicatedStorage.WORLD_EXE.CoreRound.FacilityNet (RemoteEvent, client -> server ops):
--     reset_area(areaId) | reset_all | durability{groups: bool, hpScale: 0.5|1|2} | presentation("dfx_full"|"dfx_reduced"|"legacy")
--     tune(presetId)  (S1 CombatTuning; full reset) | release_sync(bool) | collapse(groupId)
--   Workspace attributes the panel reads: FAC_Groups, FAC_HpScale, FAC_PresentationPreset, CC_TunePreset, CC_FpReleaseSync
--   In-world consoles: parts with FAC_Action ("reset_area" | "collapse") + FAC_Arg and a ProximityPrompt.
--   ServerStorage.FacilityTest (BindableFunction): same ops for scripted tests, plus "Areas" and "Verify".
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local CoreRound = game:GetService("ReplicatedStorage"):WaitForChild("WORLD_EXE"):WaitForChild("CoreRound")

if not RunService:IsStudio() or workspace:GetAttribute("FAC_Facility") ~= true then
	return
end

local D = require(ServerScriptService:WaitForChild("WORLD_EXE"):WaitForChild("CoreRound"):WaitForChild("CCDestruct"))
local CombatTuning = require(CoreRound:WaitForChild("CombatTuning"))

local fac = workspace:WaitForChild("Facility")
local areas = {}
for _, f in fac:WaitForChild("Areas"):GetChildren() do
	local id = f:GetAttribute("FAC_Area")
	if id then
		areas[id] = f
	end
end

local PRESENTATION = { dfx_full = true, dfx_reduced = true, legacy = true }
local SCALES = { [0.5] = true, [1] = true, [2] = true }
local COLLAPSE = { fac_collapse_physical = true, fac_collapse_corruption = true, fac_collapse_simulation = true }

local function say(msg: string)
	print("[Facility] " .. msg)
	workspace:SetAttribute("FAC_LastAction", msg .. " @" .. string.format("%.1f", workspace.DistributedGameTime))
end

-- whole-facility reset: S1's yard reset (breakables + kit objects + actors) when ClassCombat runs, else CCDestruct only
local function resetAll(): number
	local cc = ServerStorage:FindFirstChild("ClassCombatTest")
	if cc then
		return cc:Invoke("Reset")
	end
	return D.Reset()
end

local function durability(groups: boolean, scale: number)
	D.Configure({ groups = groups, hpScale = scale })
	workspace:SetAttribute("FAC_Groups", groups)
	workspace:SetAttribute("FAC_HpScale", scale)
end

local ops = {}
function ops.reset_area(id)
	local f = areas[id]
	if not f then
		return false
	end
	local n = D.ResetIn(f)
	say("reset " .. id .. " (" .. n .. " parts)")
	return n
end
function ops.reset_all()
	local n = resetAll()
	say("reset all (" .. tostring(n) .. " parts)")
	return n
end
function ops.durability(a)
	if typeof(a) ~= "table" or typeof(a.groups) ~= "boolean" or not SCALES[a.hpScale] then
		return false
	end
	durability(a.groups, a.hpScale)
	resetAll()
	say(string.format("durability: %s, HP x%s", a.groups and "group pool (proposed)" or "per-part (baseline)", tostring(a.hpScale)))
	return true
end
function ops.presentation(id)
	if not PRESENTATION[id] then
		return false
	end
	resetAll() -- leave no half-presented state from the previous preset
	workspace:SetAttribute("FAC_PresentationPreset", id)
	say("presentation: " .. id)
	return true
end
function ops.tune(id)
	local ok = false
	for _, p in CombatTuning.List() do
		if p.id == id then
			ok = true
		end
	end
	if not ok then
		return false
	end
	workspace:SetAttribute("CC_TunePreset", id)
	resetAll() -- S1: a tuning change starts from a clean facility
	say("tuning: " .. id)
	return true
end
function ops.release_sync(on)
	if typeof(on) ~= "boolean" then
		return false
	end
	workspace:SetAttribute("CC_FpReleaseSync", on)
	say("release sync: " .. tostring(on))
	return true
end
function ops.collapse(gid)
	if not COLLAPSE[gid] then
		return false
	end
	local n = D.CollapseGroup(gid, "collapse", 0.12)
	say("collapse " .. gid .. " (" .. n .. " pieces)")
	return n
end

function ops.travel(id, p)
	local dest = id == "Hub" and (fac.Hub.FAC_Spawn.Position + Vector3.new(0, 4, 0)) or (areas[id] and areas[id]:GetAttribute("FAC_Spawn"))
	local root = p and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
	if typeof(dest) ~= "Vector3" or not root then
		return false
	end
	root.AssemblyLinearVelocity = Vector3.zero
	p.Character:PivotTo(CFrame.new(dest) * (root.CFrame - root.CFrame.Position))
	return true
end

-- remote
local net = CoreRound:FindFirstChild("FacilityNet") or Instance.new("RemoteEvent")
net.Name = "FacilityNet"
net.Parent = CoreRound
local last: { [Player]: number } = {}
net.OnServerEvent:Connect(function(p: Player, op: any, arg: any)
	if typeof(op) ~= "string" or not ops[op] then
		return
	end
	local t = os.clock()
	if t - (last[p] or 0) < 0.25 then
		return
	end
	last[p] = t
	ops[op](arg, p)
end)
Players.PlayerRemoving:Connect(function(p)
	last[p] = nil
end)

-- in-world consoles
for _, d in fac:GetDescendants() do
	if d:IsA("ProximityPrompt") and d.Parent and d.Parent:GetAttribute("FAC_Action") then
		local act, arg = d.Parent:GetAttribute("FAC_Action"), d.Parent:GetAttribute("FAC_Arg")
		d.Triggered:Connect(function()
			if ops[act] and act ~= "travel" then
				ops[act](arg)
			end
		end)
	end
end

-- test hook
local bf = Instance.new("BindableFunction")
bf.Name = "FacilityTest"
bf.OnInvoke = function(op, arg)
	if op == "Areas" then
		local out = {}
		for id, f in areas do
			out[id] = f:GetAttribute("FAC_Name")
		end
		return out
	elseif op == "Verify" then
		return D.Verify()
	elseif op == "Config" then
		return D.Config()
	elseif ops[op] then
		return ops[op](arg)
	end
	return nil
end
bf.Parent = ServerStorage

-- defaults: per-part baseline (the group pool is a proposed rule, not approved), full presentation, tuning baseline
workspace:SetAttribute("FAC_PresentationPreset", workspace:GetAttribute("FAC_PresentationPreset") or "dfx_full")
if workspace:GetAttribute("CC_TunePreset") == nil then
	workspace:SetAttribute("CC_TunePreset", "baseline")
end
task.spawn(function()
	-- after ClassCombat has run CCDestruct.Init (its test hook appears right after)
	ServerStorage:WaitForChild("ClassCombatTest", 15)
	durability(false, 1)
	say("facility ready (per-part baseline, HP x1)")
end)
