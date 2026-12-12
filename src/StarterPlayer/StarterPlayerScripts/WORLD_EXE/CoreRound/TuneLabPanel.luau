--!nonstrict
-- TuneLabPanel (Combat Tuning Lab, client, 2026-12-12): F6 panel of the isolated tuning place. Switch class, then tune
-- any number of any class's movement, ability, gadgets, weapon and health, one value at a time, live.
--   * tabs Light / Medium / Heavy (that class's own kit) + Movement (shared jump / slide / vault / wall-run) + Shared
--   * each row: - / value box (type + Enter) / + / reset. Changed values show yellow. Search filters by name.
--   * Export lists every changed value (also printed to Output) so it can be sent back and made the new default.
-- Values are set by the server (cc_dev "tune", test host only) as replicated Workspace attributes, so server and
-- clients agree. Stopping Play forgets them (nothing is saved). Left Alt frees the mouse, as for the other panels.
local Players = game:GetService("Players")
local ContextActionService = game:GetService("ContextActionService")

local CoreRound = game:GetService("ReplicatedStorage"):WaitForChild("WORLD_EXE"):WaitForChild("CoreRound")
local TuneLab = require(CoreRound:WaitForChild("TuneLab"))

local Panel = {}
local player = Players.LocalPlayer

local TEXT = Color3.fromRGB(230, 240, 255)
local DIM = Color3.fromRGB(150, 165, 190)
local ACCENT = Color3.fromRGB(120, 235, 255)
local CHANGED = Color3.fromRGB(255, 215, 90)
local BTN = Color3.fromRGB(40, 48, 64)
local BTN_ON = Color3.fromRGB(30, 110, 140)

local function corner(o, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r or 4)
	c.Parent = o
end

local function mkLabel(parent, text, w, h, color, size, bold)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.TextColor3 = color or TEXT
	l.Font = if bold then Enum.Font.GothamBold else Enum.Font.GothamMedium
	l.TextSize = size or 12
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextTruncate = Enum.TextTruncate.AtEnd
	l.Size = if typeof(w) == "UDim2" then w else UDim2.fromOffset(w, h or 20)
	l.Text = text
	l.Parent = parent
	return l
end

local function mkButton(parent, text, w, onClick)
	local b = Instance.new("TextButton")
	b.AutoButtonColor = true
	b.BackgroundColor3 = BTN
	b.BorderSizePixel = 0
	b.TextColor3 = TEXT
	b.Font = Enum.Font.GothamMedium
	b.TextSize = 12
	b.Size = UDim2.fromOffset(w, 20)
	b.Text = text
	corner(b)
	b.Parent = parent
	b.Activated:Connect(onClick)
	return b
end

local function mkRow(parent, order, h)
	local f = Instance.new("Frame")
	f.BackgroundTransparency = 1
	f.Size = UDim2.new(1, 0, 0, h or 20)
	f.LayoutOrder = order
	local l = Instance.new("UIListLayout")
	l.FillDirection = Enum.FillDirection.Horizontal
	l.Padding = UDim.new(0, 4)
	l.SortOrder = Enum.SortOrder.LayoutOrder
	l.VerticalAlignment = Enum.VerticalAlignment.Center
	l.Parent = f
	f.Parent = parent
	return f
end

local function fmt(v: number): string
	if v == math.floor(v) then
		return string.format("%d", v)
	end
	local s = string.format("%.4f", v):gsub("0+$", ""):gsub("%.$", "")
	return s
end

-- step for - / +: about 5 % of the default, rounded to one significant digit; integers and switches step by 1
local function stepOf(r): number
	local d = math.abs(r.default)
	if r.kind == "kit" and TuneLab.IntegerKeys[r.path[#r.path]] then
		return 1
	end
	if d == 0 or (d == 1 and r.default == math.floor(r.default)) then
		return if r.kind == "core" and r.default <= 1 and r.default == math.floor(r.default) then 1 else 0.1
	end
	local raw = d * 0.05
	local mag = 10 ^ math.floor(math.log10(raw))
	local s = math.floor(raw / mag + 0.5) * mag
	if d >= 2 and d == math.floor(d) and s < 1 then
		s = if d >= 10 then 1 else 0.5
	end
	return math.max(s, 0.001)
end

function Panel.Start(d: { send: (string, { [string]: any }) -> (), toast: ((string) -> ())? })
	local send = function(attr: string, value: number?)
		d.send("cc_dev", { op = "tune", attr = attr, value = value })
	end

	local sg = Instance.new("ScreenGui")
	sg.Name = "CombatTuningLab"
	sg.ResetOnSpawn = false
	sg.DisplayOrder = 22
	sg.Enabled = true
	sg.Parent = player:WaitForChild("PlayerGui")

	local frame = Instance.new("Frame")
	frame.BackgroundColor3 = Color3.fromRGB(14, 18, 26)
	frame.BackgroundTransparency = 0.12
	frame.BorderSizePixel = 0
	frame.Position = UDim2.new(0, 12, 0, 56)
	frame.Size = UDim2.new(0, 440, 1, -120)
	frame.Parent = sg
	corner(frame, 6)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight, pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8), UDim.new(0, 6), UDim.new(0, 8)
	pad.Parent = frame
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 4)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = frame

	local title = mkLabel(frame, "COMBAT TUNING LAB (F6)", UDim2.new(1, 0, 0, 16), nil, ACCENT, 13, true)
	title.LayoutOrder = 1
	local hint = mkLabel(frame, "Left Alt frees the mouse. Type a value + Enter, or - / +. Live for everyone; forgotten on Stop.", UDim2.new(1, 0, 0, 14), nil, CHANGED, 10)
	hint.LayoutOrder = 2

	-- class switch
	local rClass = mkRow(frame, 3)
	mkLabel(rClass, "Play as", 52, 20, DIM).LayoutOrder = 0
	local classB = {}
	for i, c in { "Light", "Medium", "Heavy" } do
		local b = mkButton(rClass, c, 70, function()
			d.send("mf_class", { class = c, preset = player:GetAttribute("MF_Preset") or "K" })
		end)
		b.LayoutOrder = i
		classB[c] = b
	end

	-- tabs
	local rTabs = mkRow(frame, 4)
	local tabB = {}
	local current = 1
	local search = ""
	local changedOnly = false
	local rebuild

	for i, tab in TuneLab.Tabs do
		local b = mkButton(rTabs, tab.name, 78, function()
			current = i
			rebuild()
		end)
		b.LayoutOrder = i
		tabB[i] = b
	end

	-- tools
	local rTools = mkRow(frame, 5)
	local box = Instance.new("TextBox")
	box.BackgroundColor3 = Color3.fromRGB(28, 34, 46)
	box.BorderSizePixel = 0
	box.TextColor3 = TEXT
	box.PlaceholderText = "search..."
	box.PlaceholderColor3 = DIM
	box.Font = Enum.Font.GothamMedium
	box.TextSize = 12
	box.Text = ""
	box.ClearTextOnFocus = false
	box.Size = UDim2.fromOffset(120, 20)
	box.LayoutOrder = 1
	corner(box)
	box.Parent = rTools
	box:GetPropertyChangedSignal("Text"):Connect(function()
		search = string.lower(box.Text)
		rebuild()
	end)
	local chB
	chB = mkButton(rTools, "Changed only", 92, function()
		changedOnly = not changedOnly
		chB.BackgroundColor3 = if changedOnly then BTN_ON else BTN
		rebuild()
	end)
	chB.LayoutOrder = 2
	local resetTab = mkButton(rTools, "Reset tab", 66, function()
		for _, sec in TuneLab.Tabs[current].sections do
			for _, r in TuneLab.Rows(sec) do
				if workspace:GetAttribute(r.attr) ~= nil then
					send(r.attr, nil)
				end
			end
		end
	end)
	resetTab.LayoutOrder = 3
	local resetAll = mkButton(rTools, "Reset all", 62, function()
		d.send("cc_dev", { op = "tune_reset_all" })
	end)
	resetAll.LayoutOrder = 4
	local exportB = mkButton(rTools, "Export", 52, function() end)
	exportB.LayoutOrder = 5

	-- rows
	local scroll = Instance.new("ScrollingFrame")
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.Size = UDim2.new(1, 0, 1, -112)
	scroll.CanvasSize = UDim2.new()
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollBarThickness = 6
	scroll.LayoutOrder = 6
	scroll.Parent = frame
	local sl = Instance.new("UIListLayout")
	sl.Padding = UDim.new(0, 2)
	sl.SortOrder = Enum.SortOrder.LayoutOrder
	sl.Parent = scroll

	-- export box (hidden until Export)
	local out = Instance.new("TextBox")
	out.BackgroundColor3 = Color3.fromRGB(8, 10, 14)
	out.BorderSizePixel = 0
	out.TextColor3 = TEXT
	out.Font = Enum.Font.Code
	out.TextSize = 11
	out.TextXAlignment = Enum.TextXAlignment.Left
	out.TextYAlignment = Enum.TextYAlignment.Top
	out.MultiLine = true
	out.ClearTextOnFocus = false
	out.TextEditable = false
	out.TextWrapped = true
	out.Size = UDim2.new(1, 0, 0, 0)
	out.Visible = false
	out.LayoutOrder = 7
	corner(out)
	out.Parent = frame

	local live: { [string]: { r: any, box: TextBox, name: TextLabel } } = {}

	local function paint(e)
		local v = TuneLab.Current(e.r)
		local changed = workspace:GetAttribute(e.r.attr) ~= nil
		if not e.box:IsFocused() then
			e.box.Text = fmt(v)
		end
		e.box.TextColor3 = if changed then CHANGED else TEXT
		e.name.TextColor3 = if changed then CHANGED else TEXT
	end

	local function addRow(r, order)
		local f = mkRow(scroll, order, 20)
		local name = mkLabel(f, r.label, 190, 20)
		name.LayoutOrder = 1
		local step = stepOf(r)
		local minus = mkButton(f, "-", 22, function()
			send(r.attr, TuneLab.Current(r) - step)
		end)
		minus.LayoutOrder = 2
		local vb = Instance.new("TextBox")
		vb.BackgroundColor3 = Color3.fromRGB(28, 34, 46)
		vb.BorderSizePixel = 0
		vb.Font = Enum.Font.Code
		vb.TextSize = 12
		vb.ClearTextOnFocus = false
		vb.Size = UDim2.fromOffset(72, 20)
		vb.LayoutOrder = 3
		corner(vb)
		vb.Parent = f
		local plus = mkButton(f, "+", 22, function()
			send(r.attr, TuneLab.Current(r) + step)
		end)
		plus.LayoutOrder = 4
		local rs = mkButton(f, "reset", 44, function()
			send(r.attr, nil)
		end)
		rs.LayoutOrder = 5
		local e = { r = r, box = vb, name = name }
		vb.FocusLost:Connect(function(enter)
			local n = tonumber(vb.Text)
			if enter and n then
				send(r.attr, n)
			end
			paint(e)
		end)
		live[r.attr] = e
		paint(e)
	end

	rebuild = function()
		for _, c in scroll:GetChildren() do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
		table.clear(live)
		for i, b in tabB do
			b.BackgroundColor3 = if i == current then BTN_ON else BTN
		end
		local order = 0
		-- with a search term every tab is searched (so "Cooldown" finds every cooldown)
		local tabs = if search ~= "" then TuneLab.Tabs else { TuneLab.Tabs[current] }
		for _, tab in tabs do
			for _, sec in tab.sections do
				local rows = {}
				for _, r in TuneLab.Rows(sec) do
					local hit = search == "" or string.find(string.lower(r.label), search, 1, true) or string.find(string.lower(sec.title), search, 1, true)
					if hit and (not changedOnly or workspace:GetAttribute(r.attr) ~= nil) then
						table.insert(rows, r)
					end
				end
				if #rows > 0 then
					order += 1
					local h = mkLabel(scroll, (if search ~= "" then tab.name .. " / " else "") .. sec.title, UDim2.new(1, -8, 0, 22), nil, ACCENT, 13, true)
					h.TextYAlignment = Enum.TextYAlignment.Bottom
					h.LayoutOrder = order
					for _, r in rows do
						order += 1
						addRow(r, order)
					end
				end
			end
		end
		if order == 0 then
			mkLabel(scroll, "(nothing matches)", UDim2.new(1, 0, 0, 20), nil, DIM).LayoutOrder = 1
		end
	end

	local function exportText(): string
		local lines = {}
		for _, tab in TuneLab.Tabs do
			for _, sec in tab.sections do
				for _, r in TuneLab.Rows(sec) do
					if workspace:GetAttribute(r.attr) ~= nil then
						table.insert(lines, string.format("%s / %s: %s = %s (default %s)", tab.name, sec.title, r.label, fmt(TuneLab.Current(r)), fmt(r.default)))
					end
				end
			end
		end
		if #lines == 0 then
			return "No values changed."
		end
		return "COMBAT TUNING LAB export (" .. #lines .. " changed)\n" .. table.concat(lines, "\n")
	end
	exportB.Activated:Connect(function()
		if out.Visible then
			out.Visible = false
			out.Size = UDim2.new(1, 0, 0, 0)
			scroll.Size = UDim2.new(1, 0, 1, -112)
			return
		end
		local text = exportText()
		print(text)
		out.Text = text
		out.Visible = true
		out.Size = UDim2.new(1, 0, 0, 150)
		scroll.Size = UDim2.new(1, 0, 1, -266)
		if d.toast then
			d.toast("Export printed to Output (and shown in the panel)")
		end
	end)

	workspace.AttributeChanged:Connect(function(attr)
		local e = live[attr]
		if e then
			paint(e)
		end
		if changedOnly and (attr:sub(1, 8) == "CKTune__" or attr:sub(1, 9) == "CoreTune_") then
			rebuild()
		end
	end)

	local function paintClass()
		local c = player:GetAttribute("MF_Class")
		for k, b in classB do
			b.BackgroundColor3 = if k == c then BTN_ON else BTN
		end
		for i, tab in TuneLab.Tabs do
			if tab.class == c and search == "" then
				current = i
			end
		end
		rebuild()
	end
	player:GetAttributeChangedSignal("MF_Class"):Connect(paintClass)
	paintClass()

	ContextActionService:BindAction("CC_TuneLabPanel", function(_, state)
		if state == Enum.UserInputState.Begin then
			sg.Enabled = not sg.Enabled
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.F6)
end

return Panel
