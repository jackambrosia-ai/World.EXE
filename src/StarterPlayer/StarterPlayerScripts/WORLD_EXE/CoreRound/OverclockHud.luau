--!nonstrict
-- OverclockHud (KILLSTREAK & OVERCLOCK v1, client, presentation only). A compact segmented killstreak bar above the
-- ability tiles (bottom centre: clear of the crosshair and the ADS picture), a short "OVERCLOCK" activation banner in
-- the upper third, and one state line for the enhanced ability. Everything shown is read from server-published
-- attributes by OCClient; nothing here decides anything. Temporary local presentation (no uploaded assets).
local Players = game:GetService("Players")

local H = {}
local player = Players.LocalPlayer

local gui: ScreenGui
local row: Frame
local segs: { Frame } = {}
local grads: { UIGradient } = {}
local count: TextLabel
local line: TextLabel
local banner: TextLabel
local bannerGrad: UIGradient
local bannerUntil = 0
local built = 0
local flashT = -10
local lastStreak = 0

local W, SEG_H, GAP = 216, 7, 4
local DIM = Color3.fromRGB(46, 52, 62)
local LIT = Color3.fromRGB(226, 236, 248)

-- restrained prismatic ramp (soft cyan -> violet -> rose -> amber -> mint), used animated, never as a full rainbow
local function prism(): ColorSequence
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(120, 230, 255)),
		ColorSequenceKeypoint.new(0.25, Color3.fromRGB(170, 150, 255)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 150, 215)),
		ColorSequenceKeypoint.new(0.75, Color3.fromRGB(255, 214, 140)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(120, 230, 255)),
	})
end
H.Prism = prism

function H.Color(k: number?): Color3
	return Color3.fromHSV((os.clock() * 0.22 + (k or 0)) % 1, 0.42, 1)
end

local function build(n: number)
	for _, s in segs do
		s:Destroy()
	end
	table.clear(segs)
	table.clear(grads)
	local w = (W - GAP * (n - 1)) / n
	for i = 1, n do
		local f = Instance.new("Frame")
		f.Name = "Seg" .. i
		f.Size = UDim2.fromOffset(math.floor(w), SEG_H)
		f.Position = UDim2.fromOffset(math.floor((i - 1) * (w + GAP)), 0)
		f.BorderSizePixel = 0
		f.BackgroundColor3 = DIM
		f.BackgroundTransparency = 0.25
		f.Parent = row
		local g = Instance.new("UIGradient")
		g.Color = prism()
		g.Enabled = false
		g.Parent = f
		segs[i] = f
		grads[i] = g
	end
	built = n
end

function H.Start()
	gui = Instance.new("ScreenGui")
	gui.Name = "OverclockHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 6
	gui.Parent = player:WaitForChild("PlayerGui")

	row = Instance.new("Frame")
	row.Name = "Killstreak"
	row.Size = UDim2.fromOffset(W, SEG_H)
	row.Position = UDim2.new(0.5, -W / 2, 1, -172)
	row.BackgroundTransparency = 1
	row.Parent = gui

	count = Instance.new("TextLabel")
	count.Name = "Count"
	count.Size = UDim2.fromOffset(92, 14)
	count.Position = UDim2.new(0.5, W / 2 + 8, 1, -176)
	count.BackgroundTransparency = 1
	count.Font = Enum.Font.GothamBold
	count.TextSize = 12
	count.TextXAlignment = Enum.TextXAlignment.Left
	count.TextColor3 = LIT
	count.TextStrokeTransparency = 0.6
	count.Parent = gui

	line = Instance.new("TextLabel")
	line.Name = "State"
	line.Size = UDim2.fromOffset(420, 14)
	line.Position = UDim2.new(0.5, -210, 1, -192)
	line.BackgroundTransparency = 1
	line.Font = Enum.Font.GothamBold
	line.TextSize = 12
	line.TextColor3 = LIT
	line.TextStrokeTransparency = 0.5
	line.Text = ""
	line.Parent = gui

	banner = Instance.new("TextLabel")
	banner.Name = "Banner"
	banner.Size = UDim2.fromOffset(520, 44)
	banner.Position = UDim2.new(0.5, -260, 0.27, 0)
	banner.BackgroundTransparency = 1
	banner.Font = Enum.Font.GothamBlack
	banner.TextSize = 38
	banner.Text = "OVERCLOCK"
	banner.TextColor3 = Color3.new(1, 1, 1)
	banner.TextStrokeTransparency = 0.5
	banner.TextTransparency = 1
	banner.Visible = false
	banner.Parent = gui
	bannerGrad = Instance.new("UIGradient")
	bannerGrad.Color = prism()
	bannerGrad.Parent = banner
	build(6)
end

-- the activation moment: the banner shows briefly, the bar flashes
function H.Activate()
	bannerUntil = os.clock() + 1.7
	flashT = os.clock()
end

-- s: { on, streak, need, active, line }
function H.Update(s)
	if not gui then
		return
	end
	gui.Enabled = s.on == true
	if not s.on then
		return
	end
	local n = math.clamp(s.need or 6, 1, 12)
	if n ~= built then
		build(n)
	end
	local t = os.clock()
	if s.streak > lastStreak and not s.active then
		flashT = t -- a new credited elimination: short pulse
	end
	lastStreak = s.streak
	local pulse = math.clamp(1 - (t - flashT) / 0.35, 0, 1)
	for i = 1, built do
		local f, g = segs[i], grads[i]
		local lit = s.active or i <= s.streak
		if s.active then
			f.BackgroundColor3 = Color3.new(1, 1, 1)
			f.BackgroundTransparency = 0
			g.Enabled = true
			g.Offset = Vector2.new(((t * 0.35 + i * 0.13) % 1) * 2 - 1, 0) -- the ramp drifts across the segments
		else
			g.Enabled = false
			f.BackgroundColor3 = if lit then LIT else DIM
			f.BackgroundTransparency = if lit then 0.05 else 0.35
		end
		f.Size = UDim2.fromOffset(f.Size.X.Offset, SEG_H + (if lit then math.floor(pulse * 3) else 0))
	end
	count.Text = if s.active then "OVERCLOCK" else string.format("%d/%d", s.streak, n)
	count.TextColor3 = if s.active then H.Color(0) else LIT
	line.Text = s.line or ""
	line.TextColor3 = if s.active then H.Color(0.2) else LIT
	local left = bannerUntil - t
	banner.Visible = left > 0
	if left > 0 then
		local a = if left > 1.4 then (1.7 - left) / 0.3 elseif left < 0.5 then left / 0.5 else 1
		banner.TextTransparency = 1 - a
		banner.TextStrokeTransparency = 1 - a * 0.5
		bannerGrad.Offset = Vector2.new(((t * 0.6) % 1) * 2 - 1, 0)
	end
end

-- test / capture read-out
function H.State()
	return { enabled = gui and gui.Enabled, built = built, count = count and count.Text, line = line and line.Text, banner = banner and banner.Visible, rowPos = row and row.AbsolutePosition, rowSize = row and row.AbsoluteSize }
end

return H
