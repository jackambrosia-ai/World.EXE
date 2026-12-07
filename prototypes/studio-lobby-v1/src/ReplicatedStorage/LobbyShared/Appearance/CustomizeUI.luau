--!nonstrict
-- CUSTOMIZE page of the lobby UI (CLIENT). Built into LobbyUI's page container; driven by AppearanceSession.
--   right:  category rail (from AppearanceSchema.Slots) + scrollable item grid + colourways + outfits + apply / cancel
--   left:   the bedroom and the standing character stay visible; drag there turns her, wheel / pinch zooms
--   bottom: camera focus (full body / upper / face / hands / reset) and the first-person arms fixture
-- Every enabled control changes something real. Categories without assets say so and offer no buttons.
-- No purchases, no ownership, no saving: everything is session-local.
local UIS = game:GetService("UserInputService")
local Schema = require(script.Parent:WaitForChild("AppearanceSchema"))
local Renderer = require(script.Parent:WaitForChild("CosmeticRenderer"))
local Adapter = require(script.Parent:WaitForChild("FirstPersonAdapter"))
local FPPreview = require(script.Parent:WaitForChild("FirstPersonPreview"))
local NetoRig = require(script.Parent.Parent:WaitForChild("NetoRig"))
local Config = require(script.Parent.Parent:WaitForChild("LobbyConfig"))
local C = Config.Colors

local CZ = {}
CZ.__index = CZ

local EMPTY_TEXT = {
	hair = "NO USABLE ASSETS YET\n\nThe reference display's hair is part of her head mesh. Separate hairstyles need production character work and a visual approval.",
	face = "NO USABLE ASSETS YET\n\nFaces are part of the reference display's baked texture. Face options need production character work and a visual approval.",
}
local BODY_NOTE = "The body is stored separately from cosmetics and from the gameplay class. Changing it keeps every piece that has a fitted version for the new body. Bodies marked in development are not selectable until their models are approved."
local SKIN_NOTE = "NO FURTHER ASSETS YET - the reference display has one baked texture. Skin tones need production bodies."

local TPOSE = NetoRig.solve(CFrame.identity, {})

function CZ.new(ui, session, catalog, view)
	local K = ui.widgets
	local new, stroke, corner, pad, label, panel, button = K.new, K.stroke, K.corner, K.pad, K.label, K.panel, K.button
	local self = setmetatable({ ui = ui, session = session, catalog = catalog, view = view }, CZ)
	self.category = "headwear"
	self.cards = {}
	self.thumbParts = 0
	self.saveMode = false
	self.showFP = false

	local page = new("Frame", { Name = "Customize", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false })
	page.Parent = ui.pagesFrame
	self.page = page

	-- STAGE: the free part of the screen. Drag turns the character, wheel zooms. One temporary connection while dragging.
	local stage = new("TextButton", { Name = "Stage", BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), ZIndex = 0 })
	stage.Parent = page
	self.stage = stage
	local dragConn, endConn
	local function stopDrag()
		if dragConn then dragConn:Disconnect(); dragConn = nil end
		if endConn then endConn:Disconnect(); endConn = nil end
		page:SetAttribute("Dragging", false)
	end
	self.stopDrag = stopDrag
	stage.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then return end
		stopDrag()
		local last = input.Position.X
		local touch = input.UserInputType == Enum.UserInputType.Touch
		page:SetAttribute("Dragging", true)
		dragConn = UIS.InputChanged:Connect(function(i)
			if (touch and i == input) or (not touch and i.UserInputType == Enum.UserInputType.MouseMovement) then
				view:Rotate((i.Position.X - last) * 0.45)
				last = i.Position.X
			end
		end)
		endConn = UIS.InputEnded:Connect(function(i)
			if i == input or (not touch and i.UserInputType == Enum.UserInputType.MouseButton1) then stopDrag() end
		end)
	end)
	stage.MouseWheelForward:Connect(function() view:Zoom(0.14) end)
	stage.MouseWheelBackward:Connect(function() view:Zoom(-0.14) end)

	-- HEADER
	local head = new("Frame", { Name = "Header", BackgroundTransparency = 1, Position = UDim2.new(0, 36, 0, 18), Size = UDim2.new(0, 520, 0, 64) })
	head.Parent = page
	label("CUSTOMIZE", 28, C.Text, Enum.Font.GothamBlack, { Name = "Title", Size = UDim2.new(1, 0, 0, 32) }).Parent = head
	local status = label("", 13, C.TextDim, Enum.Font.Code, { Name = "Status", Position = UDim2.new(0, 0, 0, 36), Size = UDim2.new(1, 0, 0, 16) })
	status.Parent = head
	self.head, self.status = head, status

	-- RIGHT PANEL
	local side = panel({ Name = "Panel", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -36, 0, 18), Size = UDim2.new(0, 620, 1, -36), BackgroundTransparency = 0.12, Active = true })
	side.Parent = page
	self.side = side
	local rail = new("ScrollingFrame", { Name = "Rail", BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.new(0, 10, 0, 10), Size = UDim2.new(0, 176, 1, -20),
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 3, ScrollBarImageColor3 = C.CyanDim })
	rail.Parent = side
	new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }).Parent = rail
	self.rail = rail
	self.railButtons = {}
	for i, def in ipairs(Schema.Slots) do
		local b = button("", 13, { Name = "Cat_" .. def.id, LayoutOrder = i, Size = UDim2.new(1, -6, 0, 38), BackgroundTransparency = 0.5 })
		b.Parent = rail
		label(def.label, 13, C.Text, Enum.Font.GothamBold, { Name = "Label", Position = UDim2.new(0, 22, 0, 0), Size = UDim2.new(1, -52, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd }).Parent = b
		new("Frame", { Name = "Dot", BackgroundColor3 = C.Cyan, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 8, 0.5, 0), Size = UDim2.new(0, 6, 0, 6), Visible = false }).Parent = b
		label("", 11, C.TextDim, Enum.Font.Code, { Name = "Count", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 0), Size = UDim2.new(0, 30, 1, 0), TextXAlignment = Enum.TextXAlignment.Right }).Parent = b
		b.Activated:Connect(function() self:SetCategory(def.id) end)
		self.railButtons[def.id] = b
	end
	new("Frame", { Name = "RailLine", BackgroundColor3 = C.CyanDim, BackgroundTransparency = 0.6, BorderSizePixel = 0, Position = UDim2.new(0, 192, 0, 12), Size = UDim2.new(0, 1, 1, -24) }).Parent = side

	local content = new("Frame", { Name = "Content", BackgroundTransparency = 1, Position = UDim2.new(0, 204, 0, 12), Size = UDim2.new(1, -216, 1, -24) })
	content.Parent = side
	self.content = content
	local catTitle = label("", 20, C.Text, Enum.Font.GothamBlack, { Name = "CatTitle", Size = UDim2.new(1, 0, 0, 24) })
	catTitle.Parent = content
	local equipped = label("", 12, C.Cyan, Enum.Font.Code, { Name = "Equipped", Position = UDim2.new(0, 0, 0, 26), Size = UDim2.new(1, 0, 0, 14), TextTruncate = Enum.TextTruncate.AtEnd })
	equipped.Parent = content
	label("TEMPORARY LOCAL TEST PIECES  //  not production art", 11, C.Amber, Enum.Font.Code, { Name = "Temp", Position = UDim2.new(0, 0, 0, 42), Size = UDim2.new(1, 0, 0, 14) }).Parent = content
	local grid = new("ScrollingFrame", { Name = "Grid", BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.new(0, 0, 0, 64), Size = UDim2.new(1, 0, 1, -64 - 214),
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 4, ScrollBarImageColor3 = C.CyanDim })
	grid.Parent = content
	local gridLayout = new("UIGridLayout", { CellSize = UDim2.new(0.5, -8, 0, 158), CellPadding = UDim2.new(0, 10, 0, 10), SortOrder = Enum.SortOrder.LayoutOrder })
	gridLayout.Parent = grid
	local empty = label("", 14, C.TextDim, Enum.Font.Gotham, { Name = "Empty", Visible = false, Position = UDim2.new(0, 0, 0, 70), Size = UDim2.new(1, -8, 0, 160), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
	empty.Parent = content
	self.catTitle, self.equipped, self.grid, self.gridLayout, self.empty = catTitle, equipped, grid, gridLayout, empty

	-- bottom block of the panel: colourways, outfits, notice, actions
	local foot = new("Frame", { Name = "Foot", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 206) })
	foot.Parent = content
	self.foot = foot
	local waysRow = new("Frame", { Name = "Colourways", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 34) })
	waysRow.Parent = foot
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }).Parent = waysRow
	self.waysRow = waysRow
	new("Frame", { BackgroundColor3 = C.CyanDim, BackgroundTransparency = 0.6, BorderSizePixel = 0, Position = UDim2.new(0, 0, 0, 40), Size = UDim2.new(1, 0, 0, 1) }).Parent = foot
	label("OUTFITS  //  this session only", 11, C.TextDim, Enum.Font.Code, { Position = UDim2.new(0, 0, 0, 46), Size = UDim2.new(1, 0, 0, 14) }).Parent = foot
	local outfits = new("Frame", { Name = "Outfits", BackgroundTransparency = 1, Position = UDim2.new(0, 0, 0, 62), Size = UDim2.new(1, 0, 0, 32) })
	outfits.Parent = foot
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }).Parent = outfits
	self.presetButtons = {}
	for i = 1, 3 do
		local b = button(tostring(i), 14, { Name = "Preset" .. i, LayoutOrder = i, Size = UDim2.new(0, 40, 1, 0) })
		b.Parent = outfits
		b.Activated:Connect(function()
			if self.saveMode then
				self.saveMode = false
				session:savePreset(i)
			else
				session:loadPreset(i)
			end
		end)
		self.presetButtons[i] = b
	end
	local save = button("SAVE", 12, { Name = "Save", LayoutOrder = 4, Size = UDim2.new(0, 62, 1, 0) })
	save.Parent = outfits
	save.Activated:Connect(function()
		self.saveMode = not self.saveMode
		self:Refresh(if self.saveMode then "Pick slot 1, 2 or 3 to store the current outfit" else nil)
	end)
	self.saveButton = save
	local samples = new("Frame", { Name = "Samples", BackgroundTransparency = 1, Position = UDim2.new(0, 0, 0, 100), Size = UDim2.new(1, 0, 0, 28) })
	samples.Parent = foot
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }).Parent = samples
	for i, s in ipairs(catalog.Samples) do
		local b = button(s.name, 11, { Name = "Sample" .. i, LayoutOrder = i, Size = UDim2.new(0, 122, 1, 0) })
		b.Parent = samples
		b.Activated:Connect(function() session:load(s.text, "Sample " .. s.name) end)
	end
	local notice = label("", 12, C.Amber, Enum.Font.Gotham, { Name = "Notice", Position = UDim2.new(0, 0, 0, 132), Size = UDim2.new(1, 0, 0, 30), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
	notice.Parent = foot
	self.notice = notice
	local actions = new("Frame", { Name = "Actions", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 40) })
	actions.Parent = foot
	local reset = button("RESET", 13, { Name = "Reset", Size = UDim2.new(0.26, -6, 1, 0) })
	local cancel = button("CANCEL", 13, { Name = "Cancel", Position = UDim2.new(0.26, 0, 0, 0), Size = UDim2.new(0.3, -6, 1, 0) })
	local apply = button("APPLY", 15, { Name = "Apply", Position = UDim2.new(0.56, 0, 0, 0), Size = UDim2.new(0.44, 0, 1, 0), BackgroundTransparency = 0.1 })
	reset.Parent, cancel.Parent, apply.Parent = actions, actions, actions
	reset.Activated:Connect(function() session:reset() end)
	cancel.Activated:Connect(function() session:cancel() end)
	apply.Activated:Connect(function() if session:dirty() > 0 then session:apply() end end)
	self.applyButton, self.cancelButton = apply, cancel

	-- CAMERA FOCUS BAR
	local focus = new("Frame", { Name = "Focus", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 36, 1, -22), Size = UDim2.new(0, 640, 0, 54) })
	focus.Parent = page
	self.focus = focus
	local chips = new("Frame", { Name = "Chips", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 32) })
	chips.Parent = focus
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }).Parent = chips
	self.focusButtons = {}
	for i, f in ipairs({ { "FULL", "FULL BODY", 104 }, { "UPPER", "UPPER BODY", 108 }, { "FACE", "FACE", 64 }, { "HANDS", "ARMS / WRISTS", 118 } }) do
		local b = button(f[2], 12, { Name = "Focus_" .. f[1], LayoutOrder = i, Size = UDim2.new(0, f[3], 1, 0) })
		b.Parent = chips
		b.Activated:Connect(function() view:SetFocus(f[1]) end)
		self.focusButtons[f[1]] = b
	end
	local rv = button("RESET VIEW", 12, { Name = "ResetView", LayoutOrder = 5, Size = UDim2.new(0, 106, 1, 0) })
	rv.Parent = chips
	rv.Activated:Connect(function() view:Reset() end)
	local fpToggle = button("FP ARMS", 12, { Name = "FPToggle", LayoutOrder = 6, Size = UDim2.new(0, 84, 1, 0) })
	fpToggle.Parent = chips
	fpToggle.Activated:Connect(function()
		self.showFP = not self.showFP
		self.fpUser = true
		self:layout()
	end)
	self.fpToggle = fpToggle
	local hint = label("drag to turn  //  scroll or pinch to zoom", 11, C.TextDim, Enum.Font.Code, { Name = "Hint", Position = UDim2.new(0, 0, 0, 38), Size = UDim2.new(1, 0, 0, 14) })
	hint.Parent = focus
	self.hint = hint

	-- FIRST-PERSON FIXTURE CARD
	local fp = panel({ Name = "FPCard", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 36, 1, -90), Size = UDim2.new(0, 300, 0, 214), BackgroundTransparency = 0.12, Active = true })
	fp.Parent = page
	label("FIRST-PERSON ARMS", 13, C.Text, Enum.Font.GothamBold, { Position = UDim2.new(0, 10, 0, 6), Size = UDim2.new(1, -20, 0, 16) }).Parent = fp
	label("adapter test fixture  //  not the combat rig", 10, C.Amber, Enum.Font.Code, { Position = UDim2.new(0, 10, 0, 22), Size = UDim2.new(1, -20, 0, 12) }).Parent = fp
	local hole = new("Frame", { Name = "View", BackgroundTransparency = 1, Position = UDim2.new(0, 8, 0, 38), Size = UDim2.new(1, -16, 1, -92), ClipsDescendants = true })
	hole.Parent = fp
	self.fpPreview = FPPreview.new(hole)
	local fpIds = label("", 10, C.Cyan, Enum.Font.Code, { Name = "Ids", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 10, 1, -27), Size = UDim2.new(1, -20, 0, 22), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
	fpIds.Parent = fp
	local fpNote = label("", 10, C.TextDim, Enum.Font.Gotham, { Name = "Note", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 10, 1, -4), Size = UDim2.new(1, -20, 0, 22), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextTruncate = Enum.TextTruncate.AtEnd })
	fpNote.Parent = fp
	self.fpCard, self.fpIds, self.fpNote = fp, fpIds, fpNote

	view.onFocus = function(name)
		for k, b in pairs(self.focusButtons) do
			local sel = (k == name)
			b:SetAttribute("Selected", sel)
			b.TextColor3 = sel and C.Cyan or C.Text
			b:FindFirstChildOfClass("UIStroke").Color = sel and C.Cyan or C.CyanDim
		end
		page:SetAttribute("Focus", name)
	end
	session:on(function(what, text) self:Refresh(text) end)
	self:SetCategory(self.category)
	return self
end

-------------------------------------------------------------------------------------------------------------- thumbs
local function clearThumb(self, vp)
	local w = vp:FindFirstChildOfClass("WorldModel")
	if w then
		self.thumbParts -= #w:GetChildren()
		w:ClearAllChildren()
	end
	return w
end
local function fillThumb(self, vp, item, colorIndex)
	local w = clearThumb(self, vp)
	local list = Renderer.buildItem(item, colorIndex)
	local lo, hi = Vector3.one * 1e9, Vector3.one * -1e9
	for _, e in ipairs(list) do
		local f = TPOSE[e.attach] or CFrame.identity
		e.part.CFrame = f * e.cf
		e.part.Parent = w
		local r = e.part.Size.Magnitude / 2
		lo = lo:Min(e.part.Position - Vector3.one * r * 0.6)
		hi = hi:Max(e.part.Position + Vector3.one * r * 0.6)
	end
	self.thumbParts += #list
	local centre, radius = (lo + hi) / 2, math.max((hi - lo).Magnitude / 2, 0.2)
	local dir = if item.slot == "back" then Vector3.new(-0.55, 0.35, 1) else Vector3.new(-0.55, 0.35, -1)
	local cam = vp.CurrentCamera
	cam.CFrame = CFrame.lookAt(centre + dir.Unit * radius / math.tan(math.rad(cam.FieldOfView / 2)) * 1.08, centre)
end

function CZ:makeCard(order, name, sub, item)
	local K = self.ui.widgets
	local card = K.button("", 12, { Name = "Card_" .. (item and item.id or name), LayoutOrder = order, BackgroundTransparency = 0.4 })
	local vp = K.new("ViewportFrame", { Name = "Thumb", BackgroundColor3 = Color3.fromRGB(12, 26, 32), BackgroundTransparency = 0.25, BorderSizePixel = 0,
		Position = UDim2.new(0, 8, 0, 8), Size = UDim2.new(1, -16, 1, -62), Ambient = Color3.fromRGB(170, 180, 185), LightColor = Color3.fromRGB(255, 250, 240), LightDirection = Vector3.new(0.5, -1, 0.6) })
	K.corner(2).Parent = vp
	local cam = Instance.new("Camera")
	cam.FieldOfView = 30
	cam.Parent = vp
	vp.CurrentCamera = cam
	Instance.new("WorldModel").Parent = vp
	vp.Parent = card
	K.label(name, 12, C.Text, Enum.Font.GothamBold, { Name = "Title", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 10, 1, -28), Size = UDim2.new(1, -20, 0, 16), TextTruncate = Enum.TextTruncate.AtEnd }).Parent = card
	K.label(sub or "", 10, C.TextDim, Enum.Font.Code, { Name = "Sub", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 10, 1, -10), Size = UDim2.new(1, -20, 0, 14), TextTruncate = Enum.TextTruncate.AtEnd }).Parent = card
	local tag = K.label("EQUIPPED", 10, C.Panel, Enum.Font.GothamBold, { Name = "Tag", Visible = false, BackgroundTransparency = 0, BackgroundColor3 = C.Cyan, AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 8), Size = UDim2.new(0, 70, 0, 16), TextXAlignment = Enum.TextXAlignment.Center })
	tag.Parent = card
	card.Parent = self.grid
	return card, vp
end

function CZ:SetCategory(slot: string)
	if not Schema.SlotById[slot] then return end
	self.category = slot
	local def = Schema.SlotById[slot]
	for _, c in ipairs(self.cards) do
		clearThumb(self, c.vp)
		c.card:Destroy()
	end
	table.clear(self.cards)
	local s, cat = self.session, self.catalog
	local items = cat.BySlot[slot] or {}
	self.empty.Visible = false
	if def.kind == "body" then
		for id, b in pairs(cat.Bodies) do
			local card, vp = self:makeCard(1, b.name, "reference display  //  credited", nil)
			table.insert(self.cards, { card = card, vp = vp, body = id })
			if b.pending then
				card.Active = false
				card.Sub.Text = "in development  //  not available yet"
			else
				card.Activated:Connect(function() s:setBody(id) end)
			end
		end
	elseif def.kind == "skin" then
		for id, k in pairs(cat.Skins) do
			local card, vp = self:makeCard(1, k.name, "baked texture", nil)
			table.insert(self.cards, { card = card, vp = vp, skin = id })
			card.Active = false
		end
	elseif #items == 0 then
		self.empty.Text = EMPTY_TEXT[slot] or "NO USABLE ASSETS YET"
		self.empty.Visible = true
	else
		local none, nvp = self:makeCard(0, "NONE", "nothing in this slot", nil)
		self.ui.widgets.label("--", 30, C.CyanDim, Enum.Font.Code, { Name = "Glyph", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0, 60, 0, 36), TextXAlignment = Enum.TextXAlignment.Center }).Parent = nvp
		table.insert(self.cards, { card = none, vp = nvp, none = true })
		none.Activated:Connect(function() s:unequip(slot) end)
		for i, item in ipairs(items) do
			local fpTxt = ""
			if def.fp then fpTxt = if (item.fp and item.fp[def.fp] and item.fp[def.fp] ~= "none") then "  //  FP " .. def.fp else "  //  FP: not shown" end
			local card, vp = self:makeCard(i, item.name, "TEMP  //  " .. #item.colorways .. " colour" .. (if #item.colorways > 1 then "s" else "") .. fpTxt, item)
			local rec = { card = card, vp = vp, item = item, color = 0 }
			table.insert(self.cards, rec)
			card.Activated:Connect(function()
				if s.draft.slots[slot] == item.id then s:unequip(slot) else s:select(item.id) end
			end)
		end
	end
	self.grid.CanvasPosition = Vector2.zero
	self.page:SetAttribute("Category", slot)
	self:Refresh()
end

function CZ:Refresh(noticeText: string?)
	local s, cat = self.session, self.catalog
	local K = self.ui.widgets
	local draft = s.draft
	local def = Schema.SlotById[self.category]
	-- rail
	for _, d in ipairs(Schema.Slots) do
		local b = self.railButtons[d.id]
		local sel = d.id == self.category
		local n = if d.kind == "cosmetic" then #(cat.BySlot[d.id] or {}) else 1
		local usable = d.kind == "cosmetic" and n > 0
		b:SetAttribute("Selected", sel)
		b:FindFirstChildOfClass("UIStroke").Color = sel and C.Cyan or C.CyanDim
		b:FindFirstChildOfClass("UIStroke").Transparency = sel and 0 or 0.6
		b.Label.TextColor3 = if sel then C.Cyan elseif usable then C.Text else C.TextDim
		b.Count.Text = if usable then tostring(n) elseif d.kind == "cosmetic" then "--" else "1"
		-- cyan dot = worn and applied; amber dot = this slot differs from the applied outfit (preview only)
		local applied = s.applied
		local changed = draft.slots[d.id] ~= applied.slots[d.id] or (draft.slots[d.id] ~= nil and Schema.colorOf(draft, d.id) ~= Schema.colorOf(applied, d.id))
		b.Dot.Visible = draft.slots[d.id] ~= nil or changed
		b.Dot.BackgroundColor3 = if changed then C.Amber else C.Cyan
		b:SetAttribute("Changed", changed)
	end
	-- category head
	self.catTitle.Text = def.label
	local eqId = draft.slots[self.category]
	local eq = eqId and cat.Items[eqId]
	self.equipped.TextColor3 = C.Cyan
	if def.kind == "body" then
		self.equipped.Text = "ACTIVE  //  " .. cat.Bodies[draft.body].name
	elseif def.kind == "skin" then
		self.equipped.Text = "ACTIVE  //  " .. cat.Skins[draft.skin].name
	elseif #(cat.BySlot[self.category] or {}) == 0 then
		self.equipped.Text = "NOT AVAILABLE"
	else
		-- header names the state as well: EQUIPPED = applied outfit, PREVIEW = shown on the character but not applied yet
		local pending = self.railButtons[self.category] and self.railButtons[self.category]:GetAttribute("Changed") == true
		local word = if pending then "PREVIEW" else "EQUIPPED"
		self.equipped.Text = (if eq then word .. "  //  " .. eq.name .. "  //  " .. eq.colorways[Schema.colorOf(draft, self.category)].name else word .. "  //  NONE") .. (if pending then "  //  not applied" else "")
		self.equipped.TextColor3 = if pending then C.Amber else C.Cyan
	end
	self.content.Temp.Visible = def.kind == "cosmetic" and #(cat.BySlot[self.category] or {}) > 0
	-- cards
	for _, c in ipairs(self.cards) do
		local sel
		if c.item then
			sel = eqId == c.item.id
			local want = if sel then Schema.colorOf(draft, self.category) else 1
			if c.color ~= want then
				c.color = want
				fillThumb(self, c.vp, c.item, want)
			end
			local blocked = Schema.blockedBy(draft, c.item, cat)
			c.card.Sub.TextColor3 = if #blocked > 0 and not sel then C.Amber else C.TextDim
			if #blocked > 0 and not sel then c.card.Sub.Text = "replaces " .. blocked[1].name end
		elseif c.none then
			sel = eqId == nil
		elseif c.body then
			sel = draft.body == c.body
		else
			sel = true
		end
		c.card:SetAttribute("Selected", sel)
		local st = c.card:FindFirstChildOfClass("UIStroke")
		st.Color = sel and C.Cyan or C.CyanDim
		st.Thickness = sel and 2 or 1
		c.card.Tag.Visible = sel
		-- EQUIPPED = part of the applied outfit; PREVIEW = selected but not applied yet
		local slotChanged = (c.item or c.none) and self.railButtons[self.category]:GetAttribute("Changed") == true
		c.card.Tag.Text = if slotChanged then "PREVIEW" elseif c.item then "EQUIPPED" elseif c.none then "EMPTY" else "ACTIVE"
		c.card.Tag.BackgroundColor3 = if slotChanged then C.Amber else C.Cyan
		if sel and slotChanged then st.Color = C.Amber end
	end
	-- colourways of the equipped item
	for _, ch in ipairs(self.waysRow:GetChildren()) do
		if ch:IsA("GuiObject") then ch:Destroy() end
	end
	if def.kind == "body" then
		K.label(BODY_NOTE, 11, C.TextDim, Enum.Font.Gotham, { Size = UDim2.new(1, 0, 1, 0), TextWrapped = true }).Parent = self.waysRow
	elseif def.kind == "skin" then
		K.label(SKIN_NOTE, 11, C.TextDim, Enum.Font.Gotham, { Size = UDim2.new(1, 0, 1, 0), TextWrapped = true }).Parent = self.waysRow
	elseif eq then
		for i, w in ipairs(eq.colorways) do
			local sel = Schema.colorOf(draft, self.category) == i
			local b = K.button("", 11, { Name = "Way" .. i, LayoutOrder = i, Size = UDim2.new(0, if sel then 48 + math.ceil(#w.name * 7.2) else 42, 0, 30) })
			b:FindFirstChildOfClass("UIStroke").Color = sel and C.Cyan or C.CyanDim
			b:SetAttribute("Selected", sel)
			K.new("Frame", { BackgroundColor3 = w.primary, BorderSizePixel = 0, Position = UDim2.new(0, 6, 0.5, -8), Size = UDim2.new(0, 16, 0, 16) }).Parent = b
			K.new("Frame", { BackgroundColor3 = w.accent, BorderSizePixel = 0, Position = UDim2.new(0, 22, 0.5, -8), Size = UDim2.new(0, 8, 0, 16) }).Parent = b
			if sel then K.label(w.name, 11, C.Cyan, Enum.Font.GothamBold, { Position = UDim2.new(0, 36, 0, 0), Size = UDim2.new(1, -40, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd }).Parent = b end
			b:SetAttribute("WayName", w.name)
			b.Parent = self.waysRow
			b.Activated:Connect(function() self.session:setColor(self.category, i) end)
		end
	elseif def.kind == "cosmetic" and #(cat.BySlot[self.category] or {}) > 0 then
		K.label("Select a piece to see its colours.", 11, C.TextDim, Enum.Font.Gotham, { Size = UDim2.new(1, 0, 1, 0) }).Parent = self.waysRow
	end
	-- outfits
	for i, b in ipairs(self.presetButtons) do
		local filled = s.presets[i] ~= nil
		b.TextColor3 = if self.saveMode then C.Amber elseif filled then C.Cyan else C.TextDim
		b:FindFirstChildOfClass("UIStroke").Color = if self.saveMode then C.Amber elseif filled then C.Cyan else C.CyanDim
		b:SetAttribute("Filled", filled)
	end
	self.saveButton.TextColor3 = if self.saveMode then C.Amber else C.Text
	-- status / actions
	local n = s:dirty()
	self.status.Text = if n > 0 then "DRAFT  //  " .. n .. " unapplied change" .. (if n > 1 then "s" else "") else "APPLIED  //  matches the lobby character"
	self.status.TextColor3 = if n > 0 then C.Amber else C.TextDim
	local ast = self.applyButton:FindFirstChildOfClass("UIStroke")
	ast.Color = if n > 0 then C.Cyan else C.CyanDim
	ast.Thickness = if n > 0 then 2 else 1
	self.applyButton.TextColor3 = if n > 0 then C.Cyan else C.TextDim
	self.applyButton.Text = if n > 0 then "APPLY  (" .. n .. ")" else "APPLIED"
	self.cancelButton.TextColor3 = if n > 0 then C.Text else C.TextDim
	self.notice.Text = noticeText or ""
	-- first-person fixture
	local fp, notes, issues = Adapter.toFirstPerson(draft, cat)
	self.fpPreview:Set(fp)
	self.fpIds.Text = string.format("body %s  //  gloves %s\nsleeve %s  //  arm %s", fp.body, fp.gloves, fp.sleeve, fp.arm)
	self.fpNote.Text = if #issues > 0 then issues[1] elseif #notes > 0 then notes[1] else "Mapped with FirstPersonAdapter (PR #30 slot ids)."
	self.page:SetAttribute("FP", Adapter.describe(fp))
	self.page:SetAttribute("Dirty", n)
	self.page:SetAttribute("ThumbParts", self.thumbParts)
end

-- called by LobbyUI:layout (dw, dh = design-pixel size of the whole root; compact = phone / narrow rules)
function CZ:layout(compact: boolean?, dw: number?, dh: number?)
	if dw then self.lay = { compact = compact, dw = dw, dh = dh } end
	local L = self.lay
	if not L then return end
	compact, dw, dh = L.compact, L.dw, L.dh
	local pagesH = dh - 64
	local portrait = dw < dh * 0.9
	self.portrait = portrait
	self.compactNow = compact
	local side, head, focus, fp = self.side, self.head, self.focus, self.fpCard
	local railW = if compact then 150 else 176
	if portrait then
		local h = math.floor(pagesH * 0.52)
		side.AnchorPoint = Vector2.new(0.5, 1); side.Position = UDim2.new(0.5, 0, 1, -10); side.Size = UDim2.new(1, -20, 0, h)
		focus.Position = UDim2.new(0, 12, 1, -(h + 18)); focus.Size = UDim2.new(1, -24, 0, 34)
		head.Position = UDim2.new(0, 14, 0, 8)
	else
		local w = if compact then math.clamp(math.floor(dw * 0.46), 470, 620) else 620
		side.AnchorPoint = Vector2.new(1, 0)
		side.Position = if compact then UDim2.new(1, -12, 0, 8) else UDim2.new(1, -36, 0, 18)
		side.Size = if compact then UDim2.new(0, w, 1, -16) else UDim2.new(0, w, 1, -36)
		focus.Position = if compact then UDim2.new(0, 14, 1, -8) else UDim2.new(0, 36, 1, -22)
		focus.Size = UDim2.new(0, 640, 0, if compact then 34 else 54)
		head.Position = if compact then UDim2.new(0, 14, 0, 6) else UDim2.new(0, 36, 0, 18)
	end
	self.hint.Visible = not compact
	self.rail.Size = UDim2.new(0, railW, 1, -20)
	side.RailLine.Position = UDim2.new(0, railW + 16, 0, 12)
	self.content.Position = UDim2.new(0, railW + 28, 0, 12)
	self.content.Size = UDim2.new(1, -(railW + 40), 1, -24)
	local short = compact or portrait
	self.gridLayout.CellSize = UDim2.new(0.5, -8, 0, if short then 132 else 158)
	local footH = if short then 180 else 206
	self.foot.Size = UDim2.new(1, 0, 0, footH)
	self.foot.Samples.Visible = not short
	self.notice.Position = UDim2.new(0, 0, 0, if short then 98 else 132)
	self.foot.Actions.Size = UDim2.new(1, 0, 0, if short then 44 else 40)
	self.grid.Size = UDim2.new(1, 0, 1, -64 - footH - 8)
	for _, b in pairs(self.railButtons) do b.Size = UDim2.new(1, -6, 0, if short then 42 else 38) end
	-- first-person card: always on desktop, on request on small screens
	if self.fpUser == nil then self.showFP = false end -- until the player uses the FP ARMS toggle
	self.fpToggle.Visible = true
	self.fpToggle.TextColor3 = if self.showFP then C.Cyan else C.Text
	fp.Visible = self.showFP
	if portrait then
		fp.AnchorPoint = Vector2.new(1, 0); fp.Position = UDim2.new(1, -12, 0, 8); fp.Size = UDim2.new(0, 250, 0, 190)
	elseif compact then
		fp.AnchorPoint = Vector2.new(0, 1); fp.Position = UDim2.new(0, 14, 1, -50); fp.Size = UDim2.new(0, 250, 0, 190)
	else
		fp.AnchorPoint = Vector2.new(0, 1); fp.Position = UDim2.new(0, 36, 1, -90); fp.Size = UDim2.new(0, 300, 0, 214)
	end
	task.defer(function() self:frame() end)
end

-- tell the view where the free part of the screen is (real pixels), so the character stands in its middle
function CZ:frame()
	local gui = self.ui.gui
	local abs = gui.AbsoluteSize
	if abs.X < 1 or abs.Y < 1 then return end
	-- the page fills the area under the top bar (children report true screen pixels; the scaled root itself does not)
	-- AbsolutePosition is measured from the ScreenGui origin, which sits below the top inset when IgnoreGuiInset is on
	local inset = -gui.AbsolutePosition
	local pagePos, pageSize = self.page.AbsolutePosition + inset, self.page.AbsoluteSize
	local sidePos = self.side.AbsolutePosition + inset
	local x0, x1 = pagePos.X, pagePos.X + pageSize.X
	local y0, y1 = pagePos.Y, pagePos.Y + pageSize.Y
	if not self.portrait then x1 = sidePos.X end
	y1 = self.focus.AbsolutePosition.Y + inset.Y -- keep the feet above the view buttons
	self.view:SetRect(x0, y0, x1, y1, abs.X, abs.Y)
	self.page:SetAttribute("FreeRect", string.format("%d,%d,%d,%d", x0, y0, x1, y1))
end

function CZ:SetVisible(on: boolean)
	self.page.Visible = on
	if not on then
		self.stopDrag()
		self.saveMode = false
	else
		self:Refresh()
		task.defer(function() self:frame() end)
	end
end

return CZ
