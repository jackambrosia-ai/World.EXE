--!strict
-- DevPanel (Movement Foundation v1, client): one compact developer panel for the movement yard (F4 / D-pad down).
--   * class (Light / Medium / Heavy) and starter preset (A / B): sent to the server, which validates and publishes them
--   * comparison switches: camera 1P/3P (local), equal speed, fast sprint baseline, auto-sprint, air control, wall-run,
--     Power Slide Jump, auto-mantle (server-set Workspace tuning attributes, replicated to every client)
--   * a readout: class / preset / ability + ready time, speed, state, sprint, frame rate, and the input map
-- Left Alt frees the cursor to click it (Aim). Dev-only: the "mf_dev" request exists only in the movement yard.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CoreRound = ReplicatedStorage:WaitForChild("WORLD_EXE"):WaitForChild("CoreRound")
local CoreConfig = require(CoreRound:WaitForChild("CoreConfig"))
local MoveKits = require(CoreRound:WaitForChild("MoveKits"))

local DevPanel = {}

local player = Players.LocalPlayer
local gui: ScreenGui? = nil
local toastLabel: TextLabel? = nil
local toastUntil = 0

local function label(parent: Instance, text: string, size: UDim2, pos: UDim2): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.TextColor3 = Color3.fromRGB(230, 240, 255)
	l.Font = Enum.Font.GothamMedium
	l.TextSize = 13
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextYAlignment = Enum.TextYAlignment.Top
	l.TextWrapped = true
	l.Size = size
	l.Position = pos
	l.Text = text
	l.Parent = parent
	return l
end

local function button(parent: Instance, text: string, w: number, onClick: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.AutoButtonColor = true
	b.BackgroundColor3 = Color3.fromRGB(40, 48, 64)
	b.BorderSizePixel = 0
	b.TextColor3 = Color3.fromRGB(230, 240, 255)
	b.Font = Enum.Font.GothamMedium
	b.TextSize = 12
	b.Size = UDim2.fromOffset(w, 22)
	b.Text = text
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 4)
	corner.Parent = b
	b.Parent = parent
	b.Activated:Connect(onClick)
	return b
end

local function row(parent: Instance, order: number): Frame
	local f = Instance.new("Frame")
	f.BackgroundTransparency = 1
	f.Size = UDim2.new(1, 0, 0, 22)
	f.LayoutOrder = order
	local l = Instance.new("UIListLayout")
	l.FillDirection = Enum.FillDirection.Horizontal
	l.Padding = UDim.new(0, 4)
	l.SortOrder = Enum.SortOrder.LayoutOrder
	l.Parent = f
	f.Parent = parent
	return f
end

function DevPanel.Toast(text: string)
	if toastLabel then
		toastLabel.Text = text
		toastUntil = os.clock() + 2.5
	end
end

function DevPanel.Toggle()
	if gui then
		gui.Enabled = not gui.Enabled
	end
end

export type Deps = {
	send: (string, { [string]: any }) -> (),
	cameraToggle: () -> boolean,
	firstPerson: () -> boolean,
	readout: () -> string,
	inputMap: { { action: string, keys: string, pad: string, touch: string } },
}

local SWITCHES = {
	{ key = "Found_EqualSpeed", name = "Equal speed", group = "Found", k = "EqualSpeed", on = 1, off = 0 },
	{ key = "Found_FastSprint", name = "Fast sprint", group = "Found", k = "FastSprint", on = 1, off = 0 },
	{ key = "Found_AutoSprint", name = "Auto-sprint", group = "Found", k = "AutoSprint", on = 1, off = 0 },
	{ key = "Found_AirControl", name = "Air control", group = "Found", k = "AirControl", on = 1, off = 0 },
	{ key = "WallRun2_Mode", name = "Wall-run", group = "WallRun2", k = "Mode", on = 2, off = 0 },
	-- Movement Foundation v3: OFF = B, the revised jump + slide (default). ON = A, the previous movement (old slide burst
	-- + Power Slide Jump + old jump heights), for comparison only
	{ key = "Found_MoveModel", name = "A: old movement (compare)", group = "Found", k = "MoveModel", on = 1, off = 3 },
	{ key = "Vault_AutoMantle", name = "Auto-mantle", group = "Vault", k = "AutoMantle", on = 1, off = 0 },
}

function DevPanel.Start(d: Deps)
	local sg = Instance.new("ScreenGui")
	sg.Name = "MoveFoundationDev"
	sg.ResetOnSpawn = false
	sg.IgnoreGuiInset = false
	sg.DisplayOrder = 20
	gui = sg

	local frame = Instance.new("Frame")
	frame.Name = "Panel"
	frame.BackgroundColor3 = Color3.fromRGB(14, 18, 26)
	frame.BackgroundTransparency = 0.18
	frame.BorderSizePixel = 0
	frame.Position = UDim2.new(1, -384, 0, 12) -- top right: the top left holds Roblox's menu and chat
	frame.Size = UDim2.fromOffset(372, 0)
	frame.AutomaticSize = Enum.AutomaticSize.Y
	frame.Parent = sg
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = frame
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight, pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8), UDim.new(0, 6), UDim.new(0, 8)
	pad.Parent = frame
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 4)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = frame

	local title = label(frame, "MOVEMENT FOUNDATION v1 - dev panel (F4)", UDim2.new(1, 0, 0, 16), UDim2.new())
	title.LayoutOrder = 1
	title.TextColor3 = Color3.fromRGB(120, 235, 255)
	local hint = label(frame, "Press Left Alt to free the mouse and click; Left Alt again to aim.", UDim2.new(1, 0, 0, 14), UDim2.new())
	hint.LayoutOrder = 1
	hint.TextSize = 11
	hint.TextColor3 = Color3.fromRGB(255, 220, 140)

	-- class + preset
	local r1 = row(frame, 2)
	local classButtons: { [string]: TextButton } = {}
	for i, c in MoveKits.Classes do
		local b = button(r1, c, 64, function()
			d.send("mf_class", { class = c, preset = player:GetAttribute("MF_Preset") or "A" })
		end)
		b.LayoutOrder = i
		classButtons[c] = b
	end
	local presetButtons: { [string]: TextButton } = {}
	for i, p in (if CoreConfig.ClassCombat() then { "K", "A", "B" } else { "A", "B" }) do
		local b = button(r1, "Preset " .. p, 64, function()
			d.send("mf_class", { class = player:GetAttribute("MF_Class") or "Light", preset = p })
		end)
		b.LayoutOrder = 10 + i
		presetButtons[p] = b
	end

	-- switches
	local swButtons: { [string]: TextButton } = {}
	local r2 = row(frame, 3)
	local camB = button(r2, "Camera 3P", 84, function()
		d.cameraToggle()
	end)
	camB.LayoutOrder = 0
	-- v2.4: grapple exit-momentum comparison A -> B -> C -> A (shared switch, test host only)
	local carryB = button(r2, "Grapple exit A", 112, function()
		local cur = math.floor(CoreConfig.Tune("Grapple", "ExitCarry") + 0.5)
		d.send("mf_dev", { key = "Grapple_ExitCarry", value = (cur + 1) % 3 })
	end)
	carryB.LayoutOrder = 50
	local rows = { r2, row(frame, 4), row(frame, 5) }
	for i, s in SWITCHES do
		local parent = rows[math.min(3, math.floor(i / 3) + 1)]
		local b = button(parent, s.name, 112, function()
			local cur = CoreConfig.Tune(s.group, s.k)
			local nv = if cur == s.on then s.off else s.on
			d.send("mf_dev", { key = s.key, value = nv })
		end)
		b.LayoutOrder = i
		swButtons[s.key] = b
	end

	-- Three-Class Combat v1: yard reset (dummies + breakables, dev-authorized on the server) and Reduced Effects
	if CoreConfig.ClassCombat() then
		local r6 = row(frame, 5)
		local resetB = button(r6, "Reset yard", 112, function()
			d.send("cc_dev", { op = "reset" })
		end)
		resetB.LayoutOrder = 90
		local fxB
		fxB = button(r6, "Reduced FX off", 112, function()
			local Fx = require(script.Parent:WaitForChild("Fx"))
			Fx.Reduced = not Fx.Reduced
			fxB.Text = if Fx.Reduced then "Reduced FX on" else "Reduced FX off"
		end)
		fxB.LayoutOrder = 91
		-- Killstreak & Overclock v1: Studio-only streak controls (the server checks dev authorization on cc_dev)
		local r7 = row(frame, 5)
		button(r7, "Streak +1", 78, function()
			d.send("cc_dev", { op = "oc_add" })
		end).LayoutOrder = 1
		button(r7, "Overclock", 78, function()
			d.send("cc_dev", { op = "oc_full" })
		end).LayoutOrder = 2
		button(r7, "Clear streak", 84, function()
			d.send("cc_dev", { op = "oc_clear" })
		end).LayoutOrder = 3
		local dumB
		local function dumOn(): boolean
			return workspace:GetAttribute("OC_StudioDummiesCount") == true
		end
		dumB = button(r7, "Dummies count: off", 116, function()
			d.send("cc_dev", { op = "oc_dummies", on = not dumOn() })
		end)
		dumB.LayoutOrder = 4
		workspace:GetAttributeChangedSignal("OC_StudioDummiesCount"):Connect(function()
			dumB.Text = if dumOn() then "Dummies count: on" else "Dummies count: off"
		end)
	end
	local readout = label(frame, "", UDim2.new(1, 0, 0, 64), UDim2.new())
	readout.LayoutOrder = 6
	readout.Font = Enum.Font.Code
	readout.TextSize = 13

	local lines = {}
	for _, m in d.inputMap do
		table.insert(lines, string.format("%-22s %s | %s", m.action, m.keys, m.pad))
	end
	local help = label(frame, table.concat(lines, "\n"), UDim2.new(1, 0, 0, #lines * 13 + 2), UDim2.new())
	help.LayoutOrder = 7
	help.Font = Enum.Font.Code
	help.TextSize = 11
	help.TextColor3 = Color3.fromRGB(170, 185, 210)

	local toast = label(frame, "", UDim2.new(1, 0, 0, 16), UDim2.new())
	toast.LayoutOrder = 8
	toast.TextColor3 = Color3.fromRGB(255, 200, 120)
	toastLabel = toast

	sg.Parent = player:WaitForChild("PlayerGui")

	local on = Color3.fromRGB(30, 120, 150)
	local off = Color3.fromRGB(40, 48, 64)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.1 or not sg.Enabled then
			return
		end
		acc = 0
		local cls = player:GetAttribute("MF_Class")
		local pre = player:GetAttribute("MF_Preset")
		for c, b in classButtons do
			b.BackgroundColor3 = if cls == c then on else off
		end
		for p, b in presetButtons do
			b.BackgroundColor3 = if pre == p then on else off
		end
		-- shared switches: only the Studio test host may change them (server-enforced); others see them greyed out
		local host = player:GetAttribute("MF_DevAuthorized") == true
		for _, s in SWITCHES do
			local b = swButtons[s.key]
			b.BackgroundColor3 = if CoreConfig.Tune(s.group, s.k) == s.on then on else off
			b.TextTransparency = if host then 0 else 0.6
		end
		hint.Text = if host then "Press Left Alt to free the mouse and click; Left Alt again to aim." else "Left Alt frees the mouse. Shared switches: test host only."
		camB.Text = if d.firstPerson() then "Camera 1P" else "Camera 3P"
		local cv = math.floor(CoreConfig.Tune("Grapple", "ExitCarry") + 0.5)
		carryB.Text = "Grapple exit " .. (if cv == 1 then "B" elseif cv == 2 then "C" else "A")
		carryB.BackgroundColor3 = if cv > 0 then on else off
		carryB.TextTransparency = if host then 0 else 0.6
		readout.Text = d.readout()
		if os.clock() > toastUntil then
			toast.Text = ""
		end
	end)
end

return DevPanel
