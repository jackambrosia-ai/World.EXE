--!nonstrict
-- FacilityClient (Session 4, Destruction and Class Kit Test Facility v1, client, STUDIO ONLY).
-- Developer test panel (own ScreenGui "FAC_DevPanel", separate from the gameplay HUD). F8 opens / closes it.
-- Inert unless Workspace.FAC_Facility == true. Every change is a request to FacilityServer (server-authoritative),
-- except class selection (S1's mf_class, preset "K" = the owner-selected kit) and effects quality (local).
--   Class  Light / Medium / Heavy          Travel  hub + six areas (server teleport pads stay the in-world route)
--   Reset  this area / all                 Inspect aimed breakable: kind, material, state, HP, group, preset
--   Durability  per-part baseline | group pool (proposed)  x  HP x0.5 / x1 / x2   (test presets, not rules)
--   Presentation  DFX full | DFX reduced (forces Low quality) | legacy placeholders
--   Tuning  S1 CombatTuning presets; release-sync toggle    Collapse  physical / corruption / simulation (manual)
--   Quality  High / Medium / Low / Minimal   Stats line: fps, DFX client stats, Sfx voices / pool
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

if not RunService:IsStudio() or workspace:GetAttribute("FAC_Facility") ~= true then
	return
end

local player = Players.LocalPlayer
local CoreRound = ReplicatedStorage:WaitForChild("WORLD_EXE"):WaitForChild("CoreRound")
local CoreNet = require(CoreRound:WaitForChild("CoreNet"))
local CombatTuning = require(CoreRound:WaitForChild("CombatTuning"))
local P = require(CoreRound:WaitForChild("DFXProfiles"))
local DFX = require(script.Parent:WaitForChild("DFX"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local net = CoreRound:WaitForChild("FacilityNet") :: RemoteEvent

local function req(op: string, arg: any)
	net:FireServer(op, arg)
end

local Facility = {}
function Facility.SetClass(class: string)
	CoreNet.Request():FireServer("mf_class", { class = class, preset = "K" })
end

local areasF = workspace:WaitForChild("Facility"):WaitForChild("Areas")
local AREAS = {}
for _, f in areasF:GetChildren() do
	table.insert(AREAS, { id = f:GetAttribute("FAC_Area"), name = f:GetAttribute("FAC_Name"), c = f:GetAttribute("FAC_Center"), f = f })
end
table.sort(AREAS, function(a, b)
	return a.id < b.id
end)

local function currentArea()
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root then
		return nil
	end
	local best, bd = nil, 140
	for _, a in AREAS do
		local d = (Vector3.new(root.Position.X, 0, root.Position.Z) - a.c).Magnitude
		if d < bd then
			best, bd = a, d
		end
	end
	return best
end

---------------------------------------------------------------------------------------------------- UI
local gui = Instance.new("ScreenGui")
gui.Name = "FAC_DevPanel"
gui.ResetOnSpawn = false
gui.DisplayOrder = 30
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

-- left side (the Movement Foundation dev panel and DFX label sit on the right); scrolls on short screens
local frame = Instance.new("ScrollingFrame")
frame.Size = UDim2.new(0, 330, 1, -150)
frame.Position = UDim2.fromOffset(12, 50)
frame.CanvasSize = UDim2.new()
frame.AutomaticCanvasSize = Enum.AutomaticSize.Y
frame.ScrollBarThickness = 6
frame.BackgroundColor3 = Color3.fromRGB(16, 18, 22)
frame.BackgroundTransparency = 0.12
frame.BorderSizePixel = 0
frame.Parent = gui
-- a visible Modal button frees the mouse from first-person lock while the panel is open
local modal = Instance.new("TextButton")
modal.Modal = true
modal.Size = UDim2.fromOffset(0, 0)
modal.BackgroundTransparency = 1
modal.Text = ""
modal.Parent = frame
local list = Instance.new("UIListLayout")
list.Padding = UDim.new(0, 4)
list.SortOrder = Enum.SortOrder.LayoutOrder
list.Parent = frame
local pad = Instance.new("UIPadding")
pad.PaddingLeft, pad.PaddingRight, pad.PaddingTop = UDim.new(0, 8), UDim.new(0, 8), UDim.new(0, 6)
pad.Parent = frame

local order = 0
local function label(text: string, h: number?, bold: boolean?)
	order += 1
	local t = Instance.new("TextLabel")
	t.LayoutOrder = order
	t.Size = UDim2.new(1, -8, 0, h or 16)
	t.BackgroundTransparency = 1
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.TextYAlignment = Enum.TextYAlignment.Top
	t.TextWrapped = true
	t.Font = bold and Enum.Font.GothamBold or Enum.Font.Gotham
	t.TextSize = bold and 13 or 12
	t.TextColor3 = bold and Color3.fromRGB(240, 190, 80) or Color3.fromRGB(215, 222, 230)
	t.Text = text
	t.Parent = frame
	return t
end

local active: { [string]: { TextButton } } = {}
local function row(key: string, items: { { string } }, onClick)
	order += 1
	local r = Instance.new("Frame")
	r.LayoutOrder = order
	r.Size = UDim2.new(1, -8, 0, 24)
	r.BackgroundTransparency = 1
	r.Parent = frame
	local l = Instance.new("UIListLayout")
	l.FillDirection = Enum.FillDirection.Horizontal
	l.Padding = UDim.new(0, 4)
	l.Parent = r
	active[key] = {}
	for _, it in items do
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(1 / #items, -4, 1, 0)
		b.BackgroundColor3 = Color3.fromRGB(44, 48, 58)
		b.BorderSizePixel = 0
		b.Font = Enum.Font.GothamMedium
		b.TextSize = 12
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Text = it[2] or it[1]
		b:SetAttribute("Value", it[1])
		b.Parent = r
		b.MouseButton1Click:Connect(function()
			onClick(it[1])
		end)
		table.insert(active[key], b)
	end
end
local function mark(key: string, value: any)
	for _, b in active[key] or {} do
		b.BackgroundColor3 = if b:GetAttribute("Value") == tostring(value) then Color3.fromRGB(40, 120, 150) else Color3.fromRGB(44, 48, 58)
	end
end

label("FACILITY TEST PANEL (F8)", 16, true)
label("Presets are for testing only; none is an approved rule.", 14)
label("Class (equips the owner-selected kit)")
row("class", { { "Light" }, { "Medium" }, { "Heavy" } }, function(v)
	Facility.SetClass(v)
end)
label("Travel")
local travel = {}
for _, a in AREAS do
	table.insert(travel, { a.id })
end
table.insert(travel, 1, { "Hub" })
row("travel", travel, function(v)
	req("travel", v) -- the server moves the character (same destinations as the hub pads)
end)
label("Reset")
row("reset", { { "area", "Reset this area" }, { "all", "Reset all" } }, function(v)
	if v == "all" then
		req("reset_all")
	else
		local a = currentArea()
		if a then
			req("reset_area", a.id)
		end
	end
end)
label("Durability (applies with a full reset)")
row("groups", { { "false", "Per-part (baseline)" }, { "true", "Group pool (proposed)" } }, function(v)
	req("durability", { groups = v == "true", hpScale = workspace:GetAttribute("FAC_HpScale") or 1 })
end)
row("scale", { { "0.5", "HP x0.5" }, { "1", "HP x1" }, { "2", "HP x2" } }, function(v)
	req("durability", { groups = workspace:GetAttribute("FAC_Groups") == true, hpScale = tonumber(v) })
end)
label("Presentation")
row("pres", { { "dfx_full", "DFX full" }, { "dfx_reduced", "DFX reduced" }, { "legacy", "Legacy" } }, function(v)
	req("presentation", v)
end)
label("Combat tuning (Session 1)")
local tunes = {}
for _, p in CombatTuning.List() do
	table.insert(tunes, { p.id, p.label or p.id })
end
row("tune", tunes, function(v)
	req("tune", v)
end)
row("sync", { { "false", "Release sync off" }, { "true", "Release sync on" } }, function(v)
	req("release_sync", v == "true")
end)
label("Collapse (manual only)")
row("collapse", { { "fac_collapse_physical", "Physical" }, { "fac_collapse_corruption", "Corruption" }, { "fac_collapse_simulation", "Simulation" } }, function(v)
	req("collapse", v)
end)
label("Effects quality (local)")
local qs = {}
for _, q in P.QualityOrder do
	table.insert(qs, { q })
end
row("quality", qs, function(v)
	DFX.SetQuality(v)
end)
label("Inspect (aim at a breakable)", 16, true)
local inspect = label("-", 74)
local stats = label("-", 46)
local lastAct = label("-", 16)

---------------------------------------------------------------------------------------------------- state
local presetQuality: string? = nil
local function onPresentation()
	local p = workspace:GetAttribute("FAC_PresentationPreset")
	if p == "dfx_reduced" then
		if presetQuality == nil then
			presetQuality = DFX.Quality()
		end
		DFX.SetQuality("Low")
	elseif presetQuality then
		DFX.SetQuality(presetQuality)
		presetQuality = nil
	end
end
workspace:GetAttributeChangedSignal("FAC_PresentationPreset"):Connect(onPresentation)
onPresentation()

local function refresh()
	mark("class", player:GetAttribute("MF_Class"))
	mark("groups", tostring(workspace:GetAttribute("FAC_Groups") == true))
	mark("scale", tostring(workspace:GetAttribute("FAC_HpScale") or 1))
	mark("pres", workspace:GetAttribute("FAC_PresentationPreset"))
	mark("tune", workspace:GetAttribute("CC_TunePreset") or "baseline")
	mark("sync", tostring(workspace:GetAttribute("CC_FpReleaseSync") == true))
	mark("quality", DFX.Quality())
	lastAct.Text = tostring(workspace:GetAttribute("FAC_LastAction") or "-")
end

local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Exclude
local function inspectAim()
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	rp.FilterDescendantsInstances = { player.Character, workspace:FindFirstChild("CoreRoundFx") }
	local vp = cam.ViewportSize
	local ray = cam:ViewportPointToRay(vp.X / 2, vp.Y / 2)
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 300, rp)
	local p = hit and hit.Instance
	if not p then
		inspect.Text = "-"
		return
	end
	local kind = p:GetAttribute("CC_Kind")
	if kind == nil then
		inspect.Text = string.format("%s\nnot breakable  (material %s)", p.Name, tostring(p:GetAttribute("DFX_Material") or P.FromEnum(p.Material)))
		return
	end
	local gid = p:GetAttribute("DFX_Group")
	local pooled = workspace:GetAttribute("FAC_Groups") == true and gid ~= nil
	inspect.Text = string.format("%s  [%s]\nkind %s   material %s   state %s\nHP %s / %s   %s\n%.0f studs",
		p.Name, p.Parent and p.Parent.Name or "", tostring(kind), tostring(p:GetAttribute("DFX_Material")), tostring(p:GetAttribute("CC_State")),
		tostring(math.floor((p:GetAttribute("CC_HpNow") or 0) + 0.5)), tostring(p:GetAttribute("CC_Hp")),
		if pooled then "group pool " .. gid elseif gid then "per-part (group " .. gid .. ")" else "per-part", hit.Distance)
end

local frames, acc = 0, 0
RunService.Heartbeat:Connect(function(dt)
	frames += 1
	acc += dt
	if acc < 0.25 or not gui.Enabled then
		return
	end
	local fps = frames / acc
	frames, acc = 0, 0
	inspectAim()
	local s = DFX.Stats
	stats.Text = string.format("fps %.0f   quality %s\nDFX live %d  remnants %d  events %d  handler max %.2f ms\nSfx voices %d / pool %d  (created %d, reused %d)",
		fps, DFX.Quality(), s.live or 0, s.remnants or 0, s.events or 0, s.handlerMax or 0, Sfx.Live(), Sfx.PoolSize(), Sfx.Created or 0, Sfx.Reused or 0)
	refresh()
end)

UserInputService.InputBegan:Connect(function(io, gp)
	if not gp and io.KeyCode == Enum.KeyCode.F8 then
		gui.Enabled = not gui.Enabled
		if gui.Enabled then
			refresh()
		end
	end
end)

print("[Facility] client panel ready (F8)")
