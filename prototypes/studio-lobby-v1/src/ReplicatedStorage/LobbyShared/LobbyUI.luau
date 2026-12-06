--!nonstrict
-- Lobby ScreenGui (CLIENT): HOME | CUSTOMIZE | ITEM SHOP | BUILD / KIT, PLAY / ENTER MATCH, placeholder queue, match-found banner,
-- fade + loading state. Designed at 1600x900 and scaled with UIScale; a compact layout is used below 900 px width or on
-- touch devices (attribute ForceCompact / ForceViewport on the ScreenGui simulate a phone for tests).
-- Item shop / kit pages are navigable placeholders: NO purchases, NO Robux, NO inventory or loadout persistence.
-- The player is shown by callsign only - never the account name (project rule).
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Config = require(script.Parent:WaitForChild("LobbyConfig"))
local C = Config.Colors

local LobbyUI = {}
LobbyUI.__index = LobbyUI

local function new(class, props, children)
	local o = Instance.new(class)
	for k, v in pairs(props or {}) do o[k] = v end
	for _, c in ipairs(children or {}) do c.Parent = o end
	return o
end
local function stroke(color, thick, transp)
	return new("UIStroke", {Color = color, Thickness = thick or 1, Transparency = transp or 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Border})
end
local function corner(r) return new("UICorner", {CornerRadius = UDim.new(0, r or 2)}) end
local function pad(px) return new("UIPadding", {PaddingLeft = UDim.new(0, px), PaddingRight = UDim.new(0, px), PaddingTop = UDim.new(0, px), PaddingBottom = UDim.new(0, px)}) end
local function label(text, size, color, font, props)
	local l = new("TextLabel", {BackgroundTransparency = 1, Text = text, TextSize = size, TextColor3 = color or C.Text,
		Font = font or Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, 0, 0, size + 6)})
	for k, v in pairs(props or {}) do l[k] = v end
	return l
end
local function panel(props, children)
	local p = new("Frame", {BackgroundColor3 = C.Panel, BackgroundTransparency = 0.22, BorderSizePixel = 0})
	for k, v in pairs(props or {}) do p[k] = v end
	stroke(C.CyanDim, 1, 0.35).Parent = p
	corner(3).Parent = p
	for _, c in ipairs(children or {}) do c.Parent = p end
	return p
end
local function button(text, size, props)
	local b = new("TextButton", {BackgroundColor3 = C.Panel, BackgroundTransparency = 0.3, BorderSizePixel = 0, AutoButtonColor = false,
		Text = text, TextSize = size or 16, TextColor3 = C.Text, Font = Enum.Font.GothamBold})
	for k, v in pairs(props or {}) do b[k] = v end
	local s = stroke(C.CyanDim, 1, 0.2); s.Parent = b
	corner(2).Parent = b
	b.MouseEnter:Connect(function() s.Color = C.Cyan end)
	b.MouseLeave:Connect(function() if not b:GetAttribute("Selected") then s.Color = C.CyanDim end end)
	return b
end

-- shared widget helpers (the CUSTOMIZE page is built with the same kit)
LobbyUI.widgets = { new = new, stroke = stroke, corner = corner, pad = pad, label = label, panel = panel, button = button }

function LobbyUI.new(playerGui: Instance)
	local self = setmetatable({}, LobbyUI)
	self.widgets = LobbyUI.widgets
	self.callbacks = {}
	local gui = new("ScreenGui", {Name = "WorldExeLobbyUI", ResetOnSpawn = false, IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 5})
	self.gui = gui
	-- root: whole screen, or a simulated device viewport for layout tests
	local root = new("Frame", {Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1)})
	root.Parent = gui
	self.root = root
	local scale = new("UIScale", {Scale = 1}); scale.Parent = root
	self.scale = scale

	-- TOP BAR -------------------------------------------------------------------------------------------------------
	local top = new("Frame", {Name = "TopBar", BackgroundColor3 = C.Panel, BackgroundTransparency = 0.25, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 64)})
	top.Parent = root
	new("Frame", {BackgroundColor3 = C.Cyan, BackgroundTransparency = 0.55, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 1), Position = UDim2.new(0, 0, 1, -1)}).Parent = top
	local logo = label("W O R L D . E X E _", 22, C.Text, Enum.Font.Code, {Name = "Logo", Position = UDim2.new(0, 32, 0.5, -14), Size = UDim2.new(0, 300, 0, 28)})
	logo.Parent = top
	local tabs = new("Frame", {Name = "Tabs", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0, 700, 0, 44)})
	tabs.Parent = top
	new("UIListLayout", {FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 18), SortOrder = Enum.SortOrder.LayoutOrder}).Parent = tabs
	self.tabButtons = {}
	for i, t in ipairs({{"HOME", "HOME"}, {"CUSTOMIZE", "CUSTOMIZE"}, {"SHOP", "ITEM SHOP"}, {"KIT", "BUILD / KIT"}}) do
		local b = button(t[2], 18, {Name = "Tab_" .. t[1], LayoutOrder = i, Size = UDim2.new(0, t[1] == "HOME" and 110 or 150, 0, 42), BackgroundTransparency = 1})
		b.Parent = tabs
		b.Activated:Connect(function() self:SetTab(t[1]) end)
		self.tabButtons[t[1]] = b
	end
	local who = new("Frame", {Name = "Player", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -28, 0.5, 0), Size = UDim2.new(0, 210, 0, 44)})
	who.Parent = top
	local av = new("Frame", {BackgroundColor3 = Color3.fromRGB(14, 30, 34), BorderSizePixel = 0, Size = UDim2.new(0, 40, 0, 40), Position = UDim2.new(0, 0, 0, 2)})
	stroke(C.Cyan, 1, 0.3).Parent = av
	av.Parent = who
	label(Config.Callsign, 17, C.Text, Enum.Font.GothamBold, {Name = "Callsign", Position = UDim2.new(0, 52, 0, 2), Size = UDim2.new(1, -52, 0, 20)}).Parent = who
	label("LV " .. Config.Level .. "  //  LINK STABLE", 12, C.TextDim, Enum.Font.Code, {Name = "Level", Position = UDim2.new(0, 52, 0, 24), Size = UDim2.new(1, -52, 0, 16)}).Parent = who
	self.top, self.who = top, who

	-- PAGES ---------------------------------------------------------------------------------------------------------
	local pages = new("Frame", {Name = "Pages", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, -64), Position = UDim2.new(0, 0, 0, 64)})
	pages.Parent = root
	self.pages = {}
	self.pagesFrame = pages

	-- HOME: bottom-right cluster (keeps the bed, the canopy screen, the desk and the headset clear)
	local home = new("Frame", {Name = "Home", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1)})
	home.Parent = pages
	self.pages.HOME = home
	local cluster = new("Frame", {Name = "PlayCluster", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -36, 1, -36), Size = UDim2.new(0, 400, 0, 250)})
	cluster.Parent = home
	self.cluster = cluster
	local chips = new("Frame", {Name = "Chips", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 34)})
	chips.Parent = cluster
	new("UIListLayout", {FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder}).Parent = chips
	local info = panel({Name = "InfoCard", Visible = false, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 0, -8), Size = UDim2.new(1, 0, 0, 110)}, {pad(12)})
	info.Parent = cluster
	local infoText = label("", 14, C.Text, Enum.Font.Gotham, {Name = "Body", Size = UDim2.fromScale(1, 1), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top})
	infoText.Parent = info
	local INFO = {
		CHALLENGES = "DAILY  //  Reach the uplink 3 times\nWEEKLY  //  Extract with your full squad\n(placeholder - not tracked)",
		PROGRESSION = "OPERATOR LV 27  >  LV 28\n[||||||||||........]  62%\n(placeholder - no progression data)",
		NEWS = "PATCH NOTES  //  Lobby prototype v1\nNew: ceiling VR rig, three-tab lobby\n(placeholder text)",
	}
	for i, k in ipairs({"CHALLENGES", "PROGRESSION", "NEWS"}) do
		local b = button(k, 13, {Name = "Chip_" .. k, LayoutOrder = i, Size = UDim2.new(0, k == "NEWS" and 80 or 128, 0, 30)})
		b.Parent = chips
		b.Activated:Connect(function()
			local show = not (info.Visible and infoText:GetAttribute("Key") == k)
			info.Visible = show
			infoText.Text = INFO[k]; infoText:SetAttribute("Key", k)
		end)
	end
	local squad = panel({Name = "Squad", Position = UDim2.new(0, 0, 0, 44), Size = UDim2.new(1, 0, 0, 40)}, {pad(10)})
	squad.Parent = cluster
	label("SQUAD  1 / 3", 15, C.Text, Enum.Font.GothamBold, {Size = UDim2.new(0.5, 0, 1, 0)}).Parent = squad
	local ready = label("READY", 15, C.Cyan, Enum.Font.GothamBold, {Name = "Ready", Size = UDim2.new(0.5, 0, 1, 0), Position = UDim2.new(0.5, 0, 0, 0), TextXAlignment = Enum.TextXAlignment.Right})
	ready.Parent = squad
	self.ready = ready
	local play = button("", 16, {Name = "PlayButton", Position = UDim2.new(0, 0, 0, 94), Size = UDim2.new(1, 0, 0, 132), BackgroundTransparency = 0.15})
	play.Parent = cluster
	play:FindFirstChildOfClass("UIStroke").Color = C.Cyan
	play:FindFirstChildOfClass("UIStroke").Thickness = 2
	label("PLAY", 46, C.Text, Enum.Font.GothamBlack, {Name = "Big", Position = UDim2.new(0, 26, 0, 22), Size = UDim2.new(1, -40, 0, 50)}).Parent = play
	label("ENTER MATCH", 16, C.TextDim, Enum.Font.Gotham, {Name = "Small", Position = UDim2.new(0, 28, 0, 80), Size = UDim2.new(1, -40, 0, 20)}).Parent = play
	label(">>", 26, C.Cyan, Enum.Font.Code, {Name = "Arrow", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -22, 0.5, 0), Size = UDim2.new(0, 40, 0, 30), TextXAlignment = Enum.TextXAlignment.Right}).Parent = play
	play.Activated:Connect(function() self:fire("play") end)
	self.play = play
	-- queue panel (replaces PLAY while searching)
	local queue = panel({Name = "Queue", Visible = false, Position = UDim2.new(0, 0, 0, 94), Size = UDim2.new(1, 0, 0, 132)}, {pad(16)})
	queue.Parent = cluster
	label("SEARCHING FOR MATCH", 20, C.Cyan, Enum.Font.GothamBold, {Name = "Title"}).Parent = queue
	local timer = label("0:00", 30, C.Text, Enum.Font.Code, {Name = "Timer", Position = UDim2.new(0, 0, 0, 30), Size = UDim2.new(0.5, 0, 0, 36)})
	timer.Parent = queue
	label("local placeholder - no matchmaking", 11, C.TextDim, Enum.Font.Gotham, {Position = UDim2.new(0, 0, 1, -16), Size = UDim2.new(0.45, 0, 0, 14)}).Parent = queue
	local cancel = button("CANCEL", 15, {Name = "Cancel", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 30), Size = UDim2.new(0, 120, 0, 36)})
	cancel.Parent = queue
	cancel.Activated:Connect(function() self:fire("cancel") end)
	local sim = new("TextButton", {Name = "Simulate", BackgroundTransparency = 1, Text = "SIMULATE MATCH FOUND (TEST)", TextSize = 12, TextColor3 = C.Amber, Font = Enum.Font.Code,
		AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, 0, 1, 0), Size = UDim2.new(0.52, 0, 0, 16), TextXAlignment = Enum.TextXAlignment.Right, TextScaled = false})
	sim.Parent = queue
	sim.Activated:Connect(function() self:fire("match_ready") end)
	self.queue, self.timer = queue, timer

	-- ITEM SHOP (placeholder)
	local shop = panel({Name = "Shop", Visible = false, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -36, 0.5, 0), Size = UDim2.new(0, 600, 0, 620)}, {pad(18)})
	shop.Parent = pages
	self.pages.SHOP = shop
	label("ITEM SHOP", 26, C.Text, Enum.Font.GothamBlack, {Size = UDim2.new(1, 0, 0, 30)}).Parent = shop
	label("PREVIEW  //  cosmetics are placeholders", 13, C.Amber, Enum.Font.Code, {Position = UDim2.new(0, 0, 0, 34), Size = UDim2.new(1, 0, 0, 16)}).Parent = shop
	local cats = new("Frame", {BackgroundTransparency = 1, Position = UDim2.new(0, 0, 0, 62), Size = UDim2.new(1, 0, 0, 32)})
	cats.Parent = shop
	new("UIListLayout", {FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8)}).Parent = cats
	local grid = new("ScrollingFrame", {Name = "Grid", BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.new(0, 0, 0, 106), Size = UDim2.new(1, 0, 1, -150),
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 4, ScrollBarImageColor3 = C.CyanDim})
	grid.Parent = shop
	new("UIGridLayout", {CellSize = UDim2.new(0.30, 0, 0, 200), CellPadding = UDim2.new(0.035, 0, 0, 14), SortOrder = Enum.SortOrder.LayoutOrder}).Parent = grid
	local selLabel = label("Select an item to preview it.", 13, C.TextDim, Enum.Font.Gotham, {Name = "Selected", Position = UDim2.new(0, 0, 1, -36), Size = UDim2.new(1, 0, 0, 16)})
	selLabel.Parent = shop
	label("Prototype: no purchases, no Robux, no inventory changes.", 12, C.TextDim, Enum.Font.Code, {Position = UDim2.new(0, 0, 1, -16), Size = UDim2.new(1, 0, 0, 14)}).Parent = shop
	local SHOP = {
		HEADSETS = {{"VISOR // GLASSLINE", "RARE", Color3.fromRGB(40, 210, 230)}, {"VISOR // EMBER", "EPIC", Color3.fromRGB(255, 140, 60)}, {"VISOR // NULL", "COMMON", Color3.fromRGB(120, 140, 150)},
			{"COIL // AMBERLOOP", "RARE", Color3.fromRGB(255, 180, 80)}, {"COIL // TELECOM", "COMMON", Color3.fromRGB(70, 80, 90)}, {"MOUNT // HALO RING", "EPIC", Color3.fromRGB(80, 230, 200)}},
		JACKETS = {{"JACKET // RAINLINE", "RARE", Color3.fromRGB(60, 90, 110)}, {"HOODIE // STATIC", "COMMON", Color3.fromRGB(90, 90, 100)}, {"COAT // NIGHTSHIFT", "EPIC", Color3.fromRGB(30, 50, 60)},
			{"VEST // UPLINK", "RARE", Color3.fromRGB(210, 150, 60)}, {"SLEEVES // FLARE", "COMMON", Color3.fromRGB(150, 140, 200)}, {"SCARF // SIGNAL", "RARE", Color3.fromRGB(50, 200, 190)}},
		TRAILS = {{"TRAIL // DATASTREAM", "EPIC", Color3.fromRGB(60, 240, 230)}, {"TRAIL // EMBERS", "RARE", Color3.fromRGB(255, 130, 50)}, {"TRAIL // GLITCH", "RARE", Color3.fromRGB(200, 90, 255)},
			{"TRAIL // RAIN", "COMMON", Color3.fromRGB(110, 150, 170)}, {"TRAIL // GRID", "COMMON", Color3.fromRGB(90, 200, 120)}, {"TRAIL // HALO", "EPIC", Color3.fromRGB(240, 220, 120)}},
	}
	local function fillShop(cat)
		for _, c in ipairs(grid:GetChildren()) do if c:IsA("GuiObject") then c:Destroy() end end
		for i, it in ipairs(SHOP[cat]) do
			local card = button("", 14, {Name = "Card" .. i, LayoutOrder = i, BackgroundTransparency = 0.35})
			card.Parent = grid
			new("Frame", {BackgroundColor3 = it[3], BorderSizePixel = 0, Position = UDim2.new(0, 10, 0, 10), Size = UDim2.new(1, -20, 0, 112)}, {corner(2)}).Parent = card
			label(it[1], 13, C.Text, Enum.Font.GothamBold, {Position = UDim2.new(0, 10, 0, 130), Size = UDim2.new(1, -20, 0, 16), TextTruncate = Enum.TextTruncate.AtEnd}).Parent = card
			label(it[2], 12, it[2] == "EPIC" and C.Amber or (it[2] == "RARE" and C.Cyan or C.TextDim), Enum.Font.Code, {Position = UDim2.new(0, 10, 0, 152), Size = UDim2.new(1, -20, 0, 14)}).Parent = card
			label("PREVIEW ONLY", 11, C.TextDim, Enum.Font.Code, {Position = UDim2.new(0, 10, 0, 172), Size = UDim2.new(1, -20, 0, 14)}).Parent = card
			card.Activated:Connect(function()
				for _, o in ipairs(grid:GetChildren()) do
					if o:IsA("TextButton") then o:SetAttribute("Selected", false); o:FindFirstChildOfClass("UIStroke").Color = C.CyanDim end
				end
				card:SetAttribute("Selected", true); card:FindFirstChildOfClass("UIStroke").Color = C.Cyan
				selLabel.Text = "Previewing " .. it[1] .. " (" .. it[2] .. ") - not purchasable in this prototype."
				self:fire("shop_select", it[1])
			end)
		end
	end
	self.catButtons = {}
	for _, cat in ipairs({"HEADSETS", "JACKETS", "TRAILS"}) do
		local b = button(cat, 13, {Name = "Cat_" .. cat, Size = UDim2.new(0, 120, 0, 30)})
		b.Parent = cats
		b.Activated:Connect(function()
			for k, o in pairs(self.catButtons) do o:SetAttribute("Selected", k == cat); o:FindFirstChildOfClass("UIStroke").Color = (k == cat) and C.Cyan or C.CyanDim end
			fillShop(cat)
		end)
		self.catButtons[cat] = b
	end
	fillShop("HEADSETS")
	self.catButtons.HEADSETS:SetAttribute("Selected", true)
	self.catButtons.HEADSETS:FindFirstChildOfClass("UIStroke").Color = C.Cyan

	-- BUILD / KIT (placeholder, local only)
	local kit = panel({Name = "Kit", Visible = false, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -36, 0.5, 0), Size = UDim2.new(0, 560, 0, 520)}, {pad(18)})
	kit.Parent = pages
	self.pages.KIT = kit
	label("BUILD / KIT", 26, C.Text, Enum.Font.GothamBlack, {Size = UDim2.new(1, 0, 0, 30)}).Parent = kit
	label("LOCAL DRAFT  //  not saved, not used by gameplay", 13, C.Amber, Enum.Font.Code, {Position = UDim2.new(0, 0, 0, 34), Size = UDim2.new(1, 0, 0, 16)}).Parent = kit
	local SLOTS = {
		{"PRIMARY", {"CARBINE", "SMG", "PISTOL"}}, {"SECONDARY", {"PISTOL", "NONE"}},
		{"GADGET", {"WRIST HACK", "DISC", "SHIELD"}}, {"HEADSET MOD", {"STOCK", "LOW-LATENCY", "WIDE-FOV"}},
	}
	self.kit = {}
	for i, s in ipairs(SLOTS) do
		local row = panel({Name = "Slot_" .. s[1], Position = UDim2.new(0, 0, 0, 70 + (i - 1) * 86), Size = UDim2.new(1, 0, 0, 74), BackgroundTransparency = 0.4}, {pad(12)})
		row.Parent = kit
		label(s[1], 12, C.TextDim, Enum.Font.Code, {Size = UDim2.new(1, 0, 0, 14)}).Parent = row
		local val = label(s[2][1], 22, C.Text, Enum.Font.GothamBold, {Name = "Value", Position = UDim2.new(0, 0, 0, 20), Size = UDim2.new(0.6, 0, 0, 28)})
		val.Parent = row
		local idx = 1
		local function step(d)
			idx = (idx - 1 + d) % #s[2] + 1
			val.Text = s[2][idx]
			self.kit[s[1]] = s[2][idx]
			self:fire("kit_change", s[1], s[2][idx])
		end
		self.kit[s[1]] = s[2][1]
		local prev = button("<", 18, {Name = "Prev", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -58, 0.5, 0), Size = UDim2.new(0, 44, 0, 44)})
		local nxt = button(">", 18, {Name = "Next", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.new(0, 44, 0, 44)})
		prev.Parent = row; nxt.Parent = row
		prev.Activated:Connect(function() step(-1) end)
		nxt.Activated:Connect(function() step(1) end)
	end
	label("Changes are local and reset when you leave the lobby.", 12, C.TextDim, Enum.Font.Code, {Position = UDim2.new(0, 0, 1, -16), Size = UDim2.new(1, 0, 0, 14)}).Parent = kit

	-- OVERLAYS ------------------------------------------------------------------------------------------------------
	local banner = panel({Name = "Banner", Visible = false, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 120), Size = UDim2.new(0, 520, 0, 92)}, {pad(14)})
	banner.Parent = root
	label("MATCH FOUND", 34, C.Cyan, Enum.Font.GothamBlack, {Name = "Title", TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 38)}).Parent = banner
	label("deploying headset  //  stand by", 14, C.TextDim, Enum.Font.Code, {Name = "Sub", TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.new(0, 0, 0, 44), Size = UDim2.new(1, 0, 0, 18)}).Parent = banner
	self.banner = banner
	local fade = new("Frame", {Name = "Fade", BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0, -- starts black: the client fades in once the room is ready
		 BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 20})
	fade.Parent = gui
	self.fade = fade
	local load = new("Frame", {Name = "Loading", Visible = false, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0, 560, 0, 200), ZIndex = 21})
	load.Parent = gui
	label("ENTERING  WORLD.EXE", 30, C.Text, Enum.Font.GothamBlack, {TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 36), ZIndex = 21}).Parent = load
	local bar = new("Frame", {BackgroundColor3 = Color3.fromRGB(20, 40, 44), BorderSizePixel = 0, Position = UDim2.new(0, 40, 0, 70), Size = UDim2.new(1, -80, 0, 6), ZIndex = 21})
	bar.Parent = load
	local fill = new("Frame", {Name = "Fill", BackgroundColor3 = C.Cyan, BorderSizePixel = 0, Size = UDim2.new(0, 0, 1, 0), ZIndex = 22})
	fill.Parent = bar
	local tip = label("SYNCING NEURAL LINK...", 13, C.TextDim, Enum.Font.Code, {Name = "Tip", TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.new(0, 0, 0, 90), Size = UDim2.new(1, 0, 0, 16), ZIndex = 21})
	tip.Parent = load
	local ret = button("RETURN TO LOBBY", 16, {Name = "Return", Visible = false, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 130), Size = UDim2.new(0, 240, 0, 44), ZIndex = 22})
	ret.Parent = load
	ret.Activated:Connect(function() self:fire("reset") end)
	self.loading, self.fill, self.tip, self.ret = load, fill, tip, ret

	if RunService:IsStudio() then
		label("TEST  //  F8: lobby <-> player camera", 11, C.TextDim, Enum.Font.Code, {Name = "DevHint", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 12, 1, -8), Size = UDim2.new(0, 300, 0, 14)}).Parent = root
	end

	gui.Parent = playerGui
	self:SetTab("HOME")
	self:layout()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() self:layout() end)
	gui:GetAttributeChangedSignal("ForceViewport"):Connect(function() self:layout() end)
	return self
end

-- the CUSTOMIZE page lives in Appearance/CustomizeUI; it is attached once by the client
function LobbyUI:AttachCustomize(cz)
	self.customize = cz
	self:layout()
end

function LobbyUI:on(name, fn) self.callbacks[name] = fn end
function LobbyUI:fire(name, ...)
	local fn = self.callbacks[name]
	if fn then fn(...) end
end

-- responsive layout: UIScale from the design size 1600x900; compact rules for phones / narrow windows
function LobbyUI:layout()
	local force = self.gui:GetAttribute("ForceViewport") -- e.g. Vector2.new(844, 390) to simulate a phone
	local abs = self.gui.AbsoluteSize
	local w, h = abs.X, abs.Y
	if typeof(force) == "Vector2" then
		w, h = force.X, force.Y
		self.root.AnchorPoint = Vector2.new(0.5, 0.5); self.root.Position = UDim2.fromScale(0.5, 0.5); self.root.Size = UDim2.fromOffset(w, h)
		if not self.root:FindFirstChild("SimFrame") then
			local sf = stroke(Config.Colors.Amber, 2, 0); sf.Name = "SimFrame"; sf.Parent = self.root
		end
	else
		self.root.AnchorPoint = Vector2.zero; self.root.Position = UDim2.new(); self.root.Size = UDim2.fromScale(1, 1)
		local sf = self.root:FindFirstChild("SimFrame"); if sf then sf:Destroy() end
	end
	local compact = (w < 900) or UIS.TouchEnabled or self.gui:GetAttribute("ForceCompact") == true
	local s = math.clamp(math.min(w / 1600, h / 900), 0.5, 1.2)
	if compact then s = math.clamp(math.min(w / 1100, h / 560), 0.5, 1.0) end
	self.scale.Scale = s
	-- UIScale also scales the root's own size: size it 1/s so it still covers exactly the (simulated) screen
	if typeof(force) == "Vector2" then
		self.root.Size = UDim2.fromOffset(w / s, h / s)
	else
		self.root.Size = UDim2.fromScale(1 / s, 1 / s)
	end
	-- UIScale shrinks offsets, so size frames in "design pixels" = screen / s
	local dw = w / s
	self.compact = compact
	self.who.Visible = not compact or dw > 1250
	self.top.Tabs.Position = compact and UDim2.new(0.5, 50, 0.5, 0) or UDim2.fromScale(0.5, 0.5)
	self.top.Tabs.UIListLayout.Padding = UDim.new(0, (compact and dw < 1000) and 4 or 18)
	self.top.Logo.Text = compact and "W.EXE_" or "W O R L D . E X E _"
	self.cluster.Chips.Visible = not compact
	local panelW = compact and math.min(dw - 40, 640) or nil
	if panelW then
		self.pages.SHOP.Size = UDim2.new(0, panelW, 1, -24); self.pages.SHOP.AnchorPoint = Vector2.new(0.5, 0.5); self.pages.SHOP.Position = UDim2.fromScale(0.5, 0.5)
		self.pages.KIT.Size = UDim2.new(0, panelW, 1, -24); self.pages.KIT.AnchorPoint = Vector2.new(0.5, 0.5); self.pages.KIT.Position = UDim2.fromScale(0.5, 0.5)
	else
		self.pages.SHOP.Size = UDim2.new(0, 600, 0, 620); self.pages.SHOP.AnchorPoint = Vector2.new(1, 0.5); self.pages.SHOP.Position = UDim2.new(1, -36, 0.5, 0)
		self.pages.KIT.Size = UDim2.new(0, 560, 0, 520); self.pages.KIT.AnchorPoint = Vector2.new(1, 0.5); self.pages.KIT.Position = UDim2.new(1, -36, 0.5, 0)
	end
	if self.customize then self.customize:layout(compact, dw, h / s) end
	self.gui:SetAttribute("Compact", compact)
	self.gui:SetAttribute("UIScale", s)
end

function LobbyUI:SetTab(name)
	self.tab = name
	for k, p in pairs(self.pages) do p.Visible = (k == name) end
	local dev = self.gui:FindFirstChild("DevHint", true)
	if dev then dev.Visible = name ~= "CUSTOMIZE" end -- the Studio test hint stays off the customization screen
	-- the CUSTOMIZE page is shown / hidden by the client together with the character view (LobbyClient setCustomize)
	for k, b in pairs(self.tabButtons) do
		local sel = (k == name)
		b:SetAttribute("Selected", sel)
		b.TextColor3 = sel and Config.Colors.Cyan or Config.Colors.TextDim
		b:FindFirstChildOfClass("UIStroke").Color = sel and Config.Colors.Cyan or Config.Colors.CyanDim
		b:FindFirstChildOfClass("UIStroke").Transparency = sel and 0 or 1
	end
	self:fire("tab", name)
end

-- state: HOME | QUEUE | MATCH_FOUND | DEPLOYING | LOADING | ENDED
function LobbyUI:SetState(state, t)
	self.state = state
	local home = (state == "HOME")
	self.top.Visible = (state == "HOME" or state == "QUEUE")
	self.play.Visible = home
	self.queue.Visible = (state == "QUEUE")
	self.cluster.Squad.Ready.Text = (state == "QUEUE") and "IN QUEUE" or "READY"
	self.banner.Visible = (state == "MATCH_FOUND" or state == "DEPLOYING")
	if state ~= "HOME" and state ~= "QUEUE" then self:SetTab("HOME") end
	self.pages.HOME.Visible = home or state == "QUEUE"
	if state == "MATCH_FOUND" then
		self.banner.Title.Text = "MATCH FOUND"; self.banner.Sub.Text = "waking workstation  //  stand by"
	elseif state == "DEPLOYING" then
		self.banner.Title.Text = "LINKING"; self.banner.Sub.Text = "headset deploying  //  hold still"
	end
	self.loading.Visible = (state == "LOADING" or state == "ENDED")
	self.ret.Visible = (state == "ENDED")
	if state == "ENDED" then self.tip.Text = "PROTOTYPE ENDS HERE  //  the match would load now" end
	if state == "LOADING" then self.tip.Text = "SYNCING NEURAL LINK..."; self.fill.Size = UDim2.new(0, 0, 1, 0) end
end

function LobbyUI:SetQueueTime(sec)
	self.timer.Text = string.format("%d:%02d", sec // 60, sec % 60)
end

function LobbyUI:Fade(to, dur)
	local tw = TweenService:Create(self.fade, TweenInfo.new(dur or 0.6, Enum.EasingStyle.Sine), {BackgroundTransparency = to})
	tw:Play()
	return tw
end

function LobbyUI:SetLoading(f)
	self.fill.Size = UDim2.new(math.clamp(f, 0, 1), 0, 1, 0)
end

return LobbyUI
