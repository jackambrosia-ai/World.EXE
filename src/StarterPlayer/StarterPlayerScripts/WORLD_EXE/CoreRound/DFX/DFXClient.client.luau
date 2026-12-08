--!nonstrict
-- DFXClient (Session 4 Destruction FX v1): starts the client destruction / VFX / SFX presentation.
-- Inert unless Workspace.WORLD_EXE_CoreRound and Workspace.WORLD_EXE_DFX are true.
-- Keys (prototype only): F6 = cycle effects quality, F7 = sound A/B (new bank vs original placeholders).
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local CoreRound = game:GetService("ReplicatedStorage"):WaitForChild("WORLD_EXE"):WaitForChild("CoreRound")

if workspace:GetAttribute("WORLD_EXE_CoreRound") ~= true or workspace:GetAttribute("WORLD_EXE_DFX") ~= true then
	return
end

local CoreNet = require(CoreRound:WaitForChild("CoreNet"))
local P = require(CoreRound:WaitForChild("DFXProfiles"))
local DFX = require(script.Parent:WaitForChild("DFX"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local player = Players.LocalPlayer

DFX.Start()

-- camera shake goes through the combat client's existing shake (one shake source, already capped there too)
local ccMod = script.Parent.Parent:FindFirstChild("CCClient")
local okC, C = false, nil
if ccMod then
	okC, C = pcall(require, ccMod)
end
-- TEST BRIDGE in Session 4's place only: at integration S1's CombatFx bridge owns this connection.
DFX.OnShake(function(a: number)
	if okC and C and C.Shake then
		C.Shake(math.min(a, P.ShakeCap))
	end
end)

-- status label (prototype: makes recordings self-describing)
local gui = Instance.new("ScreenGui")
gui.Name = "DFX_Status"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
local label = Instance.new("TextLabel")
label.BackgroundTransparency = 0.4
label.BackgroundColor3 = Color3.new(0, 0, 0)
label.TextColor3 = Color3.new(1, 1, 1)
label.Font = Enum.Font.Code
label.TextSize = 14
label.Size = UDim2.fromOffset(330, 22)
label.Position = UDim2.new(1, -340, 0, 8)
label.TextXAlignment = Enum.TextXAlignment.Left
label.Parent = gui
gui.Parent = player:WaitForChild("PlayerGui")
local function refreshLabel()
	label.Text = string.format(" DFX v1  FX: %s   SOUND: %s", DFX.QualityName, if Sfx.Mode == "new" then "NEW (A/B: F7)" else "OLD placeholders")
end
refreshLabel()

-- Presentation work is QUEUED and drained under a per-frame time budget (quality-dependent), so a burst of
-- simultaneous breaks costs a few frames of slightly delayed debris instead of one long hitch. Resets are applied
-- in order with everything else. Server state and collision are never delayed (they are not presentation).
local queue = {}
local qHead = 1
local function handle(kind: string, e)
	if kind == "dfx_state" then
		DFX.OnState(e)
	elseif kind == "dfx_reset" then
		DFX.OnReset(e and e.root)
	elseif kind == "dfx_collapse_warn" then
		DFX.CollapseWarn(e)
	elseif kind == "dfx_boom" then
		DFX.Explosion(e.pos, e.radius, e.kind)
	elseif kind == "dfx_impact" then
		DFX.Impact(e.pos, e.normal, e.part, e.weapon)
	end
end
local KINDS = { dfx_state = true, dfx_reset = true, dfx_collapse_warn = true, dfx_boom = true, dfx_impact = true }
CoreNet.Event().OnClientEvent:Connect(function(kind: string, e)
	if KINDS[kind] then
		table.insert(queue, { kind, e })
	end
end)
DFX.Stats.queueMax = 0
DFX.Stats.drainFrames = 0
RunService.RenderStepped:Connect(function()
	local n = #queue - qHead + 1
	if n <= 0 then
		return
	end
	DFX.Stats.queueMax = math.max(DFX.Stats.queueMax, n)
	DFX.Stats.drainFrames += 1
	local t0 = os.clock()
	local budget = DFX.Q.frameBudgetMs / 1000
	repeat
		local item = queue[qHead]
		queue[qHead] = nil
		qHead += 1
		handle(item[1], item[2])
	until qHead > #queue or os.clock() - t0 >= budget
	if qHead > #queue then
		table.clear(queue)
		qHead = 1
	end
end)

UserInputService.InputBegan:Connect(function(io, gp)
	if gp then
		return
	end
	if io.KeyCode == Enum.KeyCode.F6 then
		local i = table.find(P.QualityOrder, DFX.QualityName) or 1
		DFX.SetQuality(P.QualityOrder[i % #P.QualityOrder + 1])
		refreshLabel()
	elseif io.KeyCode == Enum.KeyCode.F7 then
		Sfx.SetMode(if Sfx.Mode == "new" then "old" else "new")
		refreshLabel()
	end
end)

-- Studio-only test hook (PlayerScripts.DFXClientTest)
if RunService:IsStudio() then
	local bf = Instance.new("BindableFunction")
	bf.Name = "DFXClientTest"
	local bench = nil
	RunService.RenderStepped:Connect(function(dt)
		if bench then
			table.insert(bench.dt, dt)
			bench.maxPieces = math.max(bench.maxPieces, DFX.Stats.live)
		end
	end)
	bf.OnInvoke = function(op, a, b, c)
		if op == "Quality" then
			local ok = DFX.SetQuality(a)
			refreshLabel()
			return ok
		elseif op == "SfxMode" then
			Sfx.SetMode(a)
			refreshLabel()
			return Sfx.Mode
		elseif op == "Counts" then
			return DFX.Counts()
		elseif op == "Stats" then
			local s = table.clone(DFX.Stats)
			s.sfxPlayed = Sfx.Played
			s.sfxCulled = Sfx.Culled
			return s
		elseif op == "ResetStats" then
			for k in DFX.Stats do
				if k ~= "overlays" and k ~= "remnants" and k ~= "live" then
					DFX.Stats[k] = 0
				end
			end
			return true
		elseif op == "BenchStart" then
			bench = { dt = {}, maxPieces = 0, t0 = os.clock() }
			return true
		elseif op == "BenchStop" then
			local b0 = bench
			bench = nil
			if not b0 then
				return nil
			end
			local d = b0.dt
			table.sort(d)
			local sum = 0
			for _, x in d do
				sum += x
			end
			local n = #d
			return {
				frames = n,
				avgMs = if n > 0 then sum / n * 1000 else 0,
				p95Ms = if n > 0 then d[math.max(1, math.floor(n * 0.95))] * 1000 else 0,
				maxMs = if n > 0 then d[n] * 1000 else 0,
				maxPieces = b0.maxPieces,
				secs = os.clock() - b0.t0,
			}
		elseif op == "Explosion" then
			DFX.Explosion(a, b, c)
			return true
		elseif op == "Impact" then
			DFX.Impact(a, b, c, nil)
			return true
		elseif op == "Sfx" then
			return Sfx.Play(a, b) ~= nil
		elseif op == "Label" then
			label.Visible = a
			return true
		end
		return nil
	end
	bf.Parent = player:WaitForChild("PlayerScripts")
	-- recordings: the server test sequence can switch quality / sound mode through Workspace attributes
	workspace:GetAttributeChangedSignal("DFX_TestQuality"):Connect(function()
		if DFX.SetQuality(workspace:GetAttribute("DFX_TestQuality")) then
			refreshLabel()
		end
	end)
	workspace:GetAttributeChangedSignal("DFX_TestSfxMode"):Connect(function()
		local m = workspace:GetAttribute("DFX_TestSfxMode")
		if m == "new" or m == "old" then
			Sfx.SetMode(m)
			refreshLabel()
		end
	end)
end

print("[DFX] Destruction FX v1 client running")
