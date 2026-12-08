--!nonstrict
-- MatchProto (Combat Polish v1, server, 2026-12-07). A SCRIPTED FEED for the combat / objective HUD. It is NOT the match.
--
-- The owner's gameplay direction (2026-11-25) fixes the structure only: four teams of three, vaults -> energy cores ->
-- uplinks, rival teams contest and steal uplinks, uploads give team score, simulation collapse ends the match, the top
-- two teams by score extract. Every NUMBER (match length, vault count, upload time, score per upload, steal rules,
-- respawn, collapse timing) is still OPEN. So this script implements NO rule: it only plays back named "beats" that put
-- the replicated state below into the situations the HUD has to show. Every duration and amount here is a TEMPORARY
-- TEST VALUE, named TEMP_*, used by nothing else.
--
-- Runs only when Workspace.WORLD_EXE_MatchProto == true (isolated prototype places). Nothing here touches health,
-- damage, weapons, movement or ClassCombat.
--
-- Replicated state: ReplicatedStorage.CC_MatchProto (Folder)
--   attributes  Temp = true, Phase "stable"|"unstable"|"critical"|"collapse"|"ended", Stability 0..1,
--               CollapseAt (server time, only while a TEMP countdown is shown), Beat (last beat name)
--   Teams/T1..T4 (Configuration): Name, Color, Score; children M1..M3 (ObjectValue -> character / dummy model, may be nil)
--   Objectives/<id> (Configuration): Kind "vault"|"core"|"uplink", Label, State, Team (0 = none), Contest (0 = none),
--               Progress 0..1, Pos (Vector3), Carrier (ObjectValue child, core only)
--   States  vault: locked, opening, open, empty   core: in_vault, carried, dropped, plugged
--           uplink: idle, uploading, contested, complete
--   Event (RemoteEvent): server -> clients { event, id, team }   (HUD cue only)
--   Dev (RemoteEvent): Studio only, client -> server { op = "beat"|"run"|"stop"|"reset", name }
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

if workspace:GetAttribute("WORLD_EXE_MatchProto") ~= true then
	return
end

-- TEMPORARY TEST VALUES (not rules, not proposals)
local TEMP_VAULT_OPEN_SECONDS = 4
local TEMP_UPLOAD_SECONDS = 10
local TEMP_SCORE_PER_UPLOAD = 1000
local TEMP_COLLAPSE_COUNTDOWN = 20
local TEMP_BEAT_GAP = 3.5

local TEAM_DEFS = {
	{ "TEAM 1", Color3.fromRGB(90, 200, 255) },
	{ "TEAM 2", Color3.fromRGB(255, 170, 60) },
	{ "TEAM 3", Color3.fromRGB(235, 90, 200) },
	{ "TEAM 4", Color3.fromRGB(140, 230, 110) },
}

local root = Instance.new("Folder")
root.Name = "CC_MatchProto"
root:SetAttribute("Temp", true)
local teams = Instance.new("Folder")
teams.Name = "Teams"
teams.Parent = root
local objectives = Instance.new("Folder")
objectives.Name = "Objectives"
objectives.Parent = root
local event = Instance.new("RemoteEvent")
event.Name = "Event"
event.Parent = root
local dev = Instance.new("RemoteEvent")
dev.Name = "Dev"
dev.Parent = root

local markers = Instance.new("Folder")
markers.Name = "CC_MatchProtoMarkers"
markers.Parent = workspace

local function now(): number
	return workspace:GetServerTimeNow()
end

for i, def in TEAM_DEFS do
	local t = Instance.new("Configuration")
	t.Name = "T" .. i
	t:SetAttribute("Name", def[1])
	t:SetAttribute("Color", def[2])
	t:SetAttribute("Score", 0)
	for m = 1, 3 do
		local ov = Instance.new("ObjectValue")
		ov.Name = "M" .. m
		ov.Parent = t
	end
	t.Parent = teams
end

local function team(i: number)
	return teams:FindFirstChild("T" .. i)
end

local function mkObjective(id: string, kind: string, label: string, state: string)
	local o = Instance.new("Configuration")
	o.Name = id
	o:SetAttribute("Kind", kind)
	o:SetAttribute("Label", label)
	o:SetAttribute("State", state)
	o:SetAttribute("Team", 0)
	o:SetAttribute("Contest", 0)
	o:SetAttribute("Progress", 0)
	o:SetAttribute("Pos", Vector3.zero)
	if kind == "core" then
		local ov = Instance.new("ObjectValue")
		ov.Name = "Carrier"
		ov.Parent = o
	end
	o.Parent = objectives
	return o
end

local O = {
	vaultA = mkObjective("vaultA", "vault", "VAULT A", "locked"),
	vaultB = mkObjective("vaultB", "vault", "VAULT B", "locked"),
	coreA = mkObjective("coreA", "core", "CORE A", "in_vault"),
	coreB = mkObjective("coreB", "core", "CORE B", "in_vault"),
	uplink1 = mkObjective("uplink1", "uplink", "UPLINK 1", "idle"),
	uplink2 = mkObjective("uplink2", "uplink", "UPLINK 2", "idle"),
}
-- temporary marker offsets from the anchor (the first player's position when the feed is reset), studs
local OFFSET = {
	vaultA = Vector3.new(-40, 0, -70), vaultB = Vector3.new(70, 0, -40),
	uplink1 = Vector3.new(30, 0, -110), uplink2 = Vector3.new(-80, 0, -20),
}
local MARK_COLOR = { vault = Color3.fromRGB(255, 210, 90), uplink = Color3.fromRGB(110, 220, 255) }

local function placeMarkers(anchor: Vector3)
	markers:ClearAllChildren()
	for id, off in OFFSET do
		local o = O[id]
		local pos = anchor + off
		o:SetAttribute("Pos", pos + Vector3.new(0, 4, 0))
		local p = Instance.new("Part")
		p.Name = id
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Shape = Enum.PartType.Cylinder
		p.Size = Vector3.new(14, 3, 3)
		p.CFrame = CFrame.new(pos + Vector3.new(0, 7, 0)) * CFrame.Angles(0, 0, math.rad(90))
		p.Material = Enum.Material.Neon
		p.Color = MARK_COLOR[o:GetAttribute("Kind")]
		p.Transparency = 0.55
		p:SetAttribute("TempMarker", true)
		p.Parent = markers
	end
	O.coreA:SetAttribute("Pos", O.vaultA:GetAttribute("Pos"))
	O.coreB:SetAttribute("Pos", O.vaultB:GetAttribute("Pos"))
end

local function cue(name: string, id: string?, t: number?)
	event:FireAllClients({ event = name, id = id, team = t })
end

local function set(o, state: string, t: number?, progress: number?, contest: number?)
	o:SetAttribute("State", state)
	if t ~= nil then
		o:SetAttribute("Team", t)
	end
	if progress ~= nil then
		o:SetAttribute("Progress", progress)
	end
	o:SetAttribute("Contest", contest or 0)
end

-- progress ramps (TEMP durations). ramp[o] = { from, to, t0, secs }
local ramps = {}
local function ramp(o, from: number, to: number, secs: number)
	ramps[o] = { from = from, to = to, t0 = os.clock(), secs = secs }
	o:SetAttribute("Progress", from)
end

local function firstPlayerModel(): Model?
	for _, p in Players:GetPlayers() do
		if p.Character then
			return p.Character
		end
	end
	return nil
end

local function assignMembers()
	-- every player joins Team 1 (solo HUD evaluation); the other two plates are filled with yard dummies when present
	local t1 = team(1)
	local n = 0
	for _, p in Players:GetPlayers() do
		n += 1
		if n <= 3 then
			(t1:FindFirstChild("M" .. n) :: ObjectValue).Value = p.Character
			p:SetAttribute("CC_ProtoTeam", 1)
		end
	end
	local yard = workspace:FindFirstChild("CoreRoundYard")
	local dummies = yard and yard:FindFirstChild("Dummies")
	if dummies then
		for _, m in dummies:GetChildren() do
			if n >= 3 then
				break
			end
			-- not the firing-lane targets: a "teammate" plate should not drop while the player is shooting at the lane
			if m:IsA("Model") and m:GetAttribute("CC_Hp") ~= nil and not string.find(m.Name, "Lane", 1, true) then
				n += 1;
				(t1:FindFirstChild("M" .. n) :: ObjectValue).Value = m
			end
		end
	end
end

local function reset()
	ramps = {}
	root:SetAttribute("Phase", "stable")
	root:SetAttribute("Stability", 1)
	root:SetAttribute("CollapseAt", nil)
	root:SetAttribute("Beat", "reset")
	for i = 1, 4 do
		team(i):SetAttribute("Score", 0)
	end
	set(O.vaultA, "locked", 0, 0)
	set(O.vaultB, "locked", 0, 0)
	set(O.coreA, "in_vault", 0, 0)
	set(O.coreB, "in_vault", 0, 0)
	set(O.uplink1, "idle", 0, 0)
	set(O.uplink2, "idle", 0, 0);
	(O.coreA:FindFirstChild("Carrier") :: ObjectValue).Value = nil;
	(O.coreB:FindFirstChild("Carrier") :: ObjectValue).Value = nil
	local m = firstPlayerModel()
	local r = m and m:FindFirstChild("HumanoidRootPart")
	placeMarkers(if r then Vector3.new(r.Position.X, r.Position.Y - 3, r.Position.Z) else Vector3.zero)
	assignMembers()
end

local function addScore(i: number)
	local t = team(i)
	t:SetAttribute("Score", (t:GetAttribute("Score") or 0) + TEMP_SCORE_PER_UPLOAD)
end

-- the beats: each puts the state into one situation the HUD must show. Order = the demo run.
local BEATS = {
	{ "vault_opening", function()
		set(O.vaultA, "opening", 1)
		ramp(O.vaultA, 0, 1, TEMP_VAULT_OPEN_SECONDS)
		cue("vault_opening", "vaultA", 1)
	end },
	{ "vault_open", function()
		ramps[O.vaultA] = nil
		set(O.vaultA, "open", 1, 1)
		cue("vault_open", "vaultA", 1)
	end },
	{ "core_taken", function()
		set(O.vaultA, "empty", 1, 1)
		set(O.coreA, "carried", 1);
		(O.coreA:FindFirstChild("Carrier") :: ObjectValue).Value = firstPlayerModel()
		cue("core_taken", "coreA", 1)
	end },
	{ "upload_start", function()
		set(O.coreA, "plugged", 1);
		(O.coreA:FindFirstChild("Carrier") :: ObjectValue).Value = nil
		set(O.uplink1, "uploading", 1)
		ramp(O.uplink1, 0, 0.55, TEMP_UPLOAD_SECONDS * 0.55)
		cue("upload_start", "uplink1", 1)
	end },
	{ "upload_contested", function()
		ramps[O.uplink1] = nil
		set(O.uplink1, "contested", 1, nil, 3)
		cue("upload_contested", "uplink1", 3)
	end },
	{ "upload_stolen", function()
		set(O.uplink1, "uploading", 3)
		ramp(O.uplink1, O.uplink1:GetAttribute("Progress"), 1, TEMP_UPLOAD_SECONDS * 0.3)
		cue("upload_stolen", "uplink1", 3)
	end },
	{ "upload_done_rival", function()
		ramps[O.uplink1] = nil
		set(O.uplink1, "complete", 3, 1)
		addScore(3)
		cue("upload_done", "uplink1", 3)
	end },
	{ "rival_core", function()
		set(O.vaultB, "empty", 2, 1)
		set(O.coreB, "carried", 2)
		cue("core_taken", "coreB", 2)
	end },
	{ "core_dropped", function()
		set(O.coreB, "dropped", 0)
		local a = O.vaultB:GetAttribute("Pos")
		O.coreB:SetAttribute("Pos", a + Vector3.new(-25, 0, 20))
		cue("core_dropped", "coreB", 2)
	end },
	{ "own_core", function()
		set(O.coreB, "carried", 1);
		(O.coreB:FindFirstChild("Carrier") :: ObjectValue).Value = firstPlayerModel()
		cue("core_taken", "coreB", 1)
	end },
	{ "own_upload", function()
		set(O.coreB, "plugged", 1);
		(O.coreB:FindFirstChild("Carrier") :: ObjectValue).Value = nil
		set(O.uplink2, "uploading", 1)
		ramp(O.uplink2, 0, 1, TEMP_UPLOAD_SECONDS * 0.5)
		cue("upload_start", "uplink2", 1)
	end },
	{ "own_upload_done", function()
		ramps[O.uplink2] = nil
		set(O.uplink2, "complete", 1, 1)
		addScore(1)
		addScore(1)
		addScore(4)
		cue("upload_done", "uplink2", 1)
	end },
	{ "unstable", function()
		root:SetAttribute("Phase", "unstable")
		root:SetAttribute("Stability", 0.55)
		cue("collapse_phase", "unstable")
	end },
	{ "critical", function()
		root:SetAttribute("Phase", "critical")
		root:SetAttribute("Stability", 0.2)
		root:SetAttribute("CollapseAt", now() + TEMP_COLLAPSE_COUNTDOWN)
		cue("collapse_phase", "critical")
	end },
	{ "collapse", function()
		root:SetAttribute("Phase", "collapse")
		root:SetAttribute("Stability", 0)
		root:SetAttribute("CollapseAt", nil)
		cue("collapse_phase", "collapse")
	end },
	{ "ended", function()
		root:SetAttribute("Phase", "ended")
		cue("collapse_phase", "ended")
	end },
}
local beatByName = {}
for i, b in BEATS do
	beatByName[b[1]] = i
end

local runToken = 0
local function beat(name: string): boolean
	local i = beatByName[name]
	if not i then
		return false
	end
	BEATS[i][2]()
	root:SetAttribute("Beat", name)
	return true
end
local function stop()
	runToken += 1
end
local function run(gap: number?)
	stop()
	local token = runToken
	reset()
	task.spawn(function()
		for _, b in BEATS do
			task.wait(gap or TEMP_BEAT_GAP)
			if token ~= runToken then
				return
			end
			beat(b[1])
		end
	end)
end

RunService.Heartbeat:Connect(function()
	for o, r in ramps do
		local k = math.clamp((os.clock() - r.t0) / r.secs, 0, 1)
		o:SetAttribute("Progress", r.from + (r.to - r.from) * k)
		if k >= 1 then
			ramps[o] = nil
		end
	end
end)

local function handle(op: string, name: any)
	if op == "beat" and typeof(name) == "string" then
		return beat(name)
	elseif op == "next" then
		local i = (beatByName[root:GetAttribute("Beat")] or 0) + 1
		if BEATS[i] then
			return beat(BEATS[i][1])
		end
		return false
	elseif op == "run" then
		run(if typeof(name) == "number" then name else nil)
		return true
	elseif op == "stop" then
		stop()
		return true
	elseif op == "reset" then
		stop()
		reset()
		return true
	elseif op == "beats" then
		local out = {}
		for _, b in BEATS do
			table.insert(out, b[1])
		end
		return out
	end
	return false
end

-- Studio only: the dev keys on the client (F6 next beat, F7 run, F8 reset) and the test hook
dev.OnServerEvent:Connect(function(_, payload)
	if RunService:IsStudio() and typeof(payload) == "table" and typeof(payload.op) == "string" then
		handle(payload.op, payload.name)
	end
end)
if RunService:IsStudio() then
	local bf = Instance.new("BindableFunction")
	bf.Name = "MatchProtoTest"
	bf.OnInvoke = handle
	bf.Parent = ServerStorage
end

reset()
root.Parent = ReplicatedStorage
Players.PlayerAdded:Connect(function(p)
	p.CharacterAdded:Connect(function()
		task.defer(assignMembers)
	end)
end)
for _, p in Players:GetPlayers() do
	p.CharacterAdded:Connect(function()
		task.defer(assignMembers)
	end)
end
task.delay(2, function()
	if root:GetAttribute("Beat") == "reset" then
		reset() -- re-anchor the temporary markers once the first character exists
	end
end)
print("[MatchProto] scripted HUD feed running (TEMPORARY TEST VALUES, no match rules)")
