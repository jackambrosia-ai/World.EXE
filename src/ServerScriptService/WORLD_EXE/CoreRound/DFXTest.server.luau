--!nonstrict
-- DFXTest (Session 4 Destruction FX v1, server, STUDIO ONLY): test hook ServerStorage.DFXTest for the destruction
-- presentation prototype. Inert outside Studio and unless Workspace.WORLD_EXE_DFX is true.
--   Blast(pos, radius, amount, cat, kind)   CCDestruct.Area + presentation event "dfx_boom" to every client
--   Hit(part, amount, cat, origin)          CCDestruct.Damage on one part
--   Impact(pos, normal, part)               bullet-impact presentation event "dfx_impact"
--   Collapse(group, stagger)                CCDestruct.CollapseGroup
--   Reset() / Verify() / Stats()            exact-reset check: Verify returns every property that differs
--   ServerBenchStart() / ServerBenchStop()  server Heartbeat frame times
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local CoreRound = game:GetService("ReplicatedStorage"):WaitForChild("WORLD_EXE"):WaitForChild("CoreRound")

if not RunService:IsStudio() or workspace:GetAttribute("WORLD_EXE_DFX") ~= true then
	return
end

local CoreNet = require(CoreRound:WaitForChild("CoreNet"))
local D = require(ServerScriptService:WaitForChild("WORLD_EXE"):WaitForChild("CoreRound"):WaitForChild("CCDestruct"))
local ev = CoreNet.Event()

local bench = nil
RunService.Heartbeat:Connect(function(dt)
	if bench then
		table.insert(bench, dt)
	end
end)

local bf = Instance.new("BindableFunction")
bf.Name = "DFXTest"
bf.OnInvoke = function(op, a, b, c, d, e)
	if op == "Blast" then
		local t0 = os.clock()
		local n = D.Area(a, b, c, d or "explosive", "dfx_test")
		local ms = (os.clock() - t0) * 1000
		ev:FireAllClients("dfx_boom", { pos = a, radius = b, kind = e or "grenade" })
		return { broken_or_damaged = n, serverMs = ms }
	elseif op == "Hit" then
		return D.Damage(a, b, c or "explosive", "dfx_test", d)
	elseif op == "Impact" then
		ev:FireAllClients("dfx_impact", { pos = a, normal = b, part = c })
		return true
	elseif op == "Collapse" then
		return D.CollapseGroup(a, "collapse", b)
	elseif op == "Reset" then
		return D.Reset()
	elseif op == "Verify" then
		return D.Verify()
	elseif op == "Groups" then
		return D.Groups()
	elseif op == "Area" then
		return D.Area(a, b, c, d or "explosive", "test")
	elseif op == "Box" then
		return D.Box(a, b, c, d or "rampage", "test")
	elseif op == "Stats" then
		return D.Stats()
	elseif op == "ServerBenchStart" then
		bench = {}
		return true
	elseif op == "ServerBenchStop" then
		local x = bench or {}
		bench = nil
		table.sort(x)
		local sum = 0
		for _, v in x do
			sum += v
		end
		return { frames = #x, avgMs = if #x > 0 then sum / #x * 1000 else 0, maxMs = if #x > 0 then x[#x] * 1000 else 0 }
	end
	return nil
end
bf.Parent = ServerStorage
print("[DFX] server test hook ready")
