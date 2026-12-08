--!nonstrict
-- CombatHud (Combat Polish v1, client, 2026-12-07). The combat and objective HUD. Draws only; decides nothing.
--
--   Combat half (always on with a class kit): health + two teammate plates, weapon / ammo / reload, three ability tiles
--   (Q specialization, E / F gadgets) with ready / active / cooldown / blocked states, crosshair, hit marker, damage
--   numbers, damage direction, status banner, kill feed. Fed by CCClient through Update / Hit / Hurt / Feed / Banner.
--
--   Objective half (only when the scripted prototype feed ReplicatedStorage.CC_MatchProto exists): four team scores
--   ranked with the top-two EXTRACT line, simulation stability, objective tracker (vaults, cores, uplinks), world
--   markers, objective call-outs and the end-of-match result. Every number in that half comes from MatchProto's
--   TEMPORARY TEST VALUES and the HUD says so on screen.
--
-- No images or uploaded assets: frames and text only. Ability tiles use short text glyphs until icon art exists.
-- Player names are never shown (YOU / MATE n / TEAM n), so captures never contain an account name.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local H = {}

-- options (owner A/B from the test hook or the dev keys; presentation only)
H.Opt = {
	damageNumbers = true, -- numbers beside the hit marker
	worldMarkers = true,
	teamPlates = true,
}

local STUDS_PER_METRE = 3.4896
local COL = {
	bg = Color3.fromRGB(12, 15, 21),
	panel = Color3.fromRGB(20, 25, 34),
	text = Color3.fromRGB(240, 244, 250),
	dim = Color3.fromRGB(150, 162, 178),
	ready = Color3.fromRGB(240, 244, 250),
	active = Color3.fromRGB(255, 190, 70),
	cool = Color3.fromRGB(96, 108, 124),
	blocked = Color3.fromRGB(190, 120, 255),
	hp = Color3.fromRGB(236, 240, 246),
	hpLow = Color3.fromRGB(255, 86, 70),
	head = Color3.fromRGB(255, 210, 60),
	kill = Color3.fromRGB(255, 70, 60),
	warn = Color3.fromRGB(255, 170, 60),
	vault = Color3.fromRGB(255, 210, 90),
	uplink = Color3.fromRGB(110, 220, 255),
	core = Color3.fromRGB(120, 255, 190),
}
local GLYPH = {
	grapple = "HOOK", shockwave = "WAVE", rampage = "RAM",
	stun_gun = "STUN", remote_det = "DET", jump_pad = "PAD", tracking_grenade = "TRACK", explosive_mine = "MINE", rpg = "RPG",
}

local gui, scale, worldGui
local emit = function(_, _) end

local function mk(class, props, parent)
	local i = Instance.new(class)
	for k, v in props do
		i[k] = v
	end
	i.Parent = parent
	return i
end
local function frame(props, parent)
	props.BorderSizePixel = 0
	props.BackgroundColor3 = props.BackgroundColor3 or COL.bg
	return mk("Frame", props, parent)
end
local function label(props, parent)
	props.BackgroundTransparency = 1
	props.TextColor3 = props.TextColor3 or COL.text
	props.Font = props.Font or Enum.Font.GothamBold
	props.TextSize = props.TextSize or 14
	props.Text = props.Text or ""
	return mk("TextLabel", props, parent)
end
local function stroke(parent, color, thickness)
	return mk("UIStroke", { Color = color, Thickness = thickness or 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, parent)
end

---------------------------------------------------------------------------------------------------------- build: combat
local hpBar, hpGhost, hpNum, hpClass, hpFrame
local plates = {}
local wName, ammoNum, ammoMag, reloadBar, reloadText
local tiles = {}
local cross, crossTicks, hitBars, dmgNum, status, carry, feed, hurtFlash
local hurtArcs = {}

local function buildTile(parent, x: number, size: number, key: string)
	local f = frame({ Size = UDim2.fromOffset(size, size), Position = UDim2.new(0.5, x, 1, -size - 46), BackgroundColor3 = COL.panel, BackgroundTransparency = 0.15, ClipsDescendants = true }, parent)
	local st = stroke(f, COL.ready, 2)
	local glyph = label({ Size = UDim2.new(1, 0, 0, 26), Position = UDim2.new(0, 0, 0.5, -17), TextSize = if size > 84 then 22 else 18, Font = Enum.Font.GothamBlack }, f)
	local cover = frame({ Size = UDim2.fromScale(1, 0), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.45, ZIndex = 2 }, f)
	local num = label({ Size = UDim2.new(1, 0, 0, 30), Position = UDim2.new(0, 0, 0.5, -19), TextSize = if size > 84 then 28 else 24, Font = Enum.Font.GothamBlack, ZIndex = 3 }, f)
	local sub = label({ Size = UDim2.new(1, -6, 0, 14), Position = UDim2.new(0, 3, 1, -17), TextSize = 11, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 3 }, f)
	local keyBg = frame({ Size = UDim2.fromOffset(20, 18), Position = UDim2.fromOffset(4, 4), BackgroundColor3 = COL.text, ZIndex = 3 }, f)
	label({ Size = UDim2.fromScale(1, 1), TextSize = 12, TextColor3 = COL.bg, Text = key, Font = Enum.Font.GothamBlack, ZIndex = 4 }, keyBg)
	local pips = {}
	for i = 1, 2 do
		pips[i] = frame({ Size = UDim2.fromOffset(9, 9), Position = UDim2.new(1, -4 - i * 12, 0, 6), BackgroundColor3 = COL.ready, ZIndex = 3, Visible = false }, f)
	end
	local flash = frame({ Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, ZIndex = 5 }, f)
	local name = label({ Size = UDim2.fromOffset(size + 30, 14), Position = UDim2.new(0.5, x - 15, 1, -42), TextSize = 11, TextColor3 = COL.dim }, parent)
	return { frame = f, stroke = st, glyph = glyph, cover = cover, num = num, sub = sub, pips = pips, flash = flash, name = name, state = "", flashT = -10 }
end

local function buildCombat()
	-- health (bottom left)
	hpFrame = frame({ Size = UDim2.fromOffset(300, 14), Position = UDim2.new(0, 44, 1, -62), BackgroundTransparency = 0.3 }, gui)
	hpGhost = frame({ Size = UDim2.fromScale(1, 1), BackgroundColor3 = COL.kill, BackgroundTransparency = 0.2 }, hpFrame)
	hpBar = frame({ Size = UDim2.fromScale(1, 1), BackgroundColor3 = COL.hp }, hpFrame)
	hpNum = label({ Size = UDim2.fromOffset(120, 36), Position = UDim2.new(0, 44, 1, -102), TextSize = 34, Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Left }, gui)
	hpClass = label({ Size = UDim2.fromOffset(180, 16), Position = UDim2.new(0, 164, 1, -86), TextSize = 13, TextColor3 = COL.dim, TextXAlignment = Enum.TextXAlignment.Left }, gui)
	for i = 1, 2 do
		local f = frame({ Size = UDim2.fromOffset(220, 24), Position = UDim2.new(0, 44, 1, -108 - i * 30), BackgroundTransparency = 0.35, Visible = false }, gui)
		local tag = frame({ Size = UDim2.new(0, 4, 1, 0) }, f)
		local nm = label({ Size = UDim2.fromOffset(110, 12), Position = UDim2.fromOffset(10, 2), TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left }, f)
		local st = label({ Size = UDim2.fromOffset(96, 12), Position = UDim2.fromOffset(118, 2), TextSize = 11, TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = COL.dim }, f)
		local barBg = frame({ Size = UDim2.new(1, -16, 0, 4), Position = UDim2.fromOffset(10, 16), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.4 }, f)
		local bar = frame({ Size = UDim2.fromScale(1, 1), BackgroundColor3 = COL.hp }, barBg)
		plates[i] = { frame = f, tag = tag, name = nm, status = st, bar = bar }
	end
	-- weapon (bottom right)
	wName = label({ Size = UDim2.fromOffset(220, 16), Position = UDim2.new(1, -264, 1, -112), TextSize = 13, TextColor3 = COL.dim, TextXAlignment = Enum.TextXAlignment.Right }, gui)
	ammoNum = label({ Size = UDim2.fromOffset(150, 50), Position = UDim2.new(1, -250, 1, -98), TextSize = 48, Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Right }, gui)
	ammoMag = label({ Size = UDim2.fromOffset(52, 22), Position = UDim2.new(1, -96, 1, -74), TextSize = 18, TextColor3 = COL.dim, TextXAlignment = Enum.TextXAlignment.Left }, gui)
	local rb = frame({ Size = UDim2.fromOffset(206, 5), Position = UDim2.new(1, -250, 1, -44), BackgroundTransparency = 0.5 }, gui)
	reloadBar = frame({ Size = UDim2.fromScale(0, 1), BackgroundColor3 = COL.active }, rb)
	reloadText = label({ Size = UDim2.fromOffset(206, 14), Position = UDim2.new(1, -250, 1, -36), TextSize = 11, TextColor3 = COL.active, TextXAlignment = Enum.TextXAlignment.Right }, gui)
	-- ability tiles (bottom centre): Q larger, E, F
	tiles[1] = buildTile(gui, -150, 96, "Q")
	tiles[2] = buildTile(gui, -40, 84, "E")
	tiles[3] = buildTile(gui, 56, 84, "F")
	-- centre
	cross = frame({ Size = UDim2.fromOffset(3, 3), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), BackgroundColor3 = Color3.new(1, 1, 1) }, gui)
	crossTicks = {}
	for i, v in { Vector2.new(0, -1), Vector2.new(0, 1), Vector2.new(-1, 0), Vector2.new(1, 0) } do
		crossTicks[i] = { f = frame({ Size = if v.X == 0 then UDim2.fromOffset(2, 8) else UDim2.fromOffset(8, 2), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = Color3.new(1, 1, 1) }, cross), dir = v }
		stroke(crossTicks[i].f, Color3.new(0, 0, 0), 1).Transparency = 0.5
	end
	hitBars = {}
	for i, a in { 45, 135, 225, 315 } do
		local holder = frame({ Size = UDim2.fromOffset(0, 0), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), BackgroundTransparency = 1, Rotation = a }, gui)
		hitBars[i] = frame({ Size = UDim2.fromOffset(3, 12), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromOffset(0, -10), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1 }, holder)
	end
	dmgNum = label({ Size = UDim2.fromOffset(120, 26), Position = UDim2.new(0.5, 30, 0.5, -42), TextSize = 22, Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Left, TextTransparency = 1, TextStrokeTransparency = 1 }, gui)
	for i = 1, 4 do
		local holder = frame({ Size = UDim2.fromOffset(0, 0), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), BackgroundTransparency = 1 }, gui)
		local bar = frame({ Size = UDim2.fromOffset(120, 8), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(0, -150), BackgroundColor3 = COL.kill, BackgroundTransparency = 1 }, holder)
		hurtArcs[i] = { holder = holder, bar = bar, t = -10, from = nil }
	end
	status = label({ Size = UDim2.fromOffset(520, 30), Position = UDim2.new(0.5, -260, 0.62, 0), TextSize = 22, Font = Enum.Font.GothamBlack, TextStrokeTransparency = 0.4 }, gui)
	carry = label({ Size = UDim2.fromOffset(520, 22), Position = UDim2.new(0.5, -260, 0.69, 0), TextSize = 16, TextColor3 = COL.core, TextStrokeTransparency = 0.4 }, gui)
	feed = label({ Size = UDim2.fromOffset(360, 90), Position = UDim2.new(1, -404, 0, 300), TextSize = 13, Font = Enum.Font.Code, TextXAlignment = Enum.TextXAlignment.Right, TextYAlignment = Enum.TextYAlignment.Top }, gui)
	hurtFlash = frame({ Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(200, 20, 20), BackgroundTransparency = 1, ZIndex = 0 }, gui)
end

---------------------------------------------------------------------------------------------------------- build: objectives
local proto -- ReplicatedStorage.CC_MatchProto
local extractText
local scoreStrip, chips, extractLine, stabBar, stabText, protoTag, tracker, trackRows, callout, endPanel, endRows, endTitle, endOwn
local markerPool = {}

local function buildObjectives()
	scoreStrip = frame({ Size = UDim2.fromOffset(640, 46), Position = UDim2.new(0.5, -320, 0, 58), BackgroundTransparency = 1, Visible = false }, gui)
	chips = {}
	for i = 1, 4 do
		local f = frame({ Size = UDim2.fromOffset(150, 40), Position = UDim2.fromOffset((i - 1) * 160, 0), BackgroundColor3 = COL.panel, BackgroundTransparency = 0.15 }, scoreStrip)
		local tag = frame({ Size = UDim2.new(1, 0, 0, 4) }, f)
		local rank = label({ Size = UDim2.fromOffset(22, 30), Position = UDim2.fromOffset(6, 7), TextSize = 22, Font = Enum.Font.GothamBlack, TextColor3 = COL.dim }, f)
		local nm = label({ Size = UDim2.fromOffset(70, 12), Position = UDim2.fromOffset(32, 8), TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left }, f)
		local sc = label({ Size = UDim2.fromOffset(112, 18), Position = UDim2.fromOffset(32, 19), TextSize = 17, Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Left }, f)
		local st = stroke(f, COL.text, 2)
		st.Enabled = false
		chips[i] = { frame = f, tag = tag, rank = rank, name = nm, score = sc, stroke = st, x = (i - 1) * 160 }
	end
	extractLine = frame({ Size = UDim2.fromOffset(310, 2), Position = UDim2.fromOffset(0, 44), BackgroundColor3 = COL.core }, scoreStrip)
	extractText = label({ Size = UDim2.fromOffset(310, 12), Position = UDim2.fromOffset(0, 4), TextSize = 10, TextColor3 = COL.core, Text = "TOP TWO EXTRACT" }, extractLine)
	local sb = frame({ Size = UDim2.fromOffset(310, 6), Position = UDim2.fromOffset(330, 50), BackgroundTransparency = 0.5 }, scoreStrip)
	stabBar = frame({ Size = UDim2.fromScale(1, 1), BackgroundColor3 = COL.uplink }, sb)
	stabText = label({ Size = UDim2.fromOffset(310, 12), Position = UDim2.fromOffset(330, 58), TextSize = 10, TextColor3 = COL.text, TextStrokeTransparency = 0.5 }, scoreStrip)
	protoTag = label({ Size = UDim2.fromOffset(640, 12), Position = UDim2.new(0.5, -320, 0, 44), TextSize = 10, TextColor3 = COL.warn, Text = "PROTOTYPE HUD FEED  ·  TEMPORARY TEST VALUES  ·  NO MATCH RULES", TextStrokeTransparency = 0.5, Visible = false }, gui)
	tracker = frame({ Size = UDim2.fromOffset(300, 10), Position = UDim2.new(1, -344, 0, 96), BackgroundTransparency = 1, Visible = false }, gui)
	trackRows = {}
	callout = label({ Size = UDim2.fromOffset(640, 24), Position = UDim2.new(0.5, -320, 0, 136), TextSize = 18, Font = Enum.Font.GothamBlack, TextStrokeTransparency = 0.4, TextTransparency = 1 }, gui)
	endPanel = frame({ Size = UDim2.fromOffset(460, 300), Position = UDim2.new(0.5, -230, 0.5, -190), BackgroundColor3 = COL.bg, BackgroundTransparency = 0.1, Visible = false, ZIndex = 10 }, gui)
	stroke(endPanel, COL.dim, 1)
	endTitle = label({ Size = UDim2.new(1, 0, 0, 30), Position = UDim2.fromOffset(0, 14), TextSize = 22, Font = Enum.Font.GothamBlack, Text = "SIMULATION COLLAPSED", ZIndex = 11 }, endPanel)
	endOwn = label({ Size = UDim2.new(1, 0, 0, 40), Position = UDim2.fromOffset(0, 46), TextSize = 34, Font = Enum.Font.GothamBlack, ZIndex = 11 }, endPanel)
	endRows = {}
	for i = 1, 4 do
		local r = frame({ Size = UDim2.new(1, -40, 0, 36), Position = UDim2.fromOffset(20, 100 + (i - 1) * 42), BackgroundColor3 = COL.panel, ZIndex = 11 }, endPanel)
		endRows[i] = {
			frame = r,
			tag = frame({ Size = UDim2.new(0, 5, 1, 0), ZIndex = 12 }, r),
			text = label({ Size = UDim2.new(1, -150, 1, 0), Position = UDim2.fromOffset(16, 0), TextSize = 16, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 12 }, r),
			result = label({ Size = UDim2.fromOffset(130, 36), Position = UDim2.new(1, -138, 0, 0), TextSize = 16, Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 12 }, r),
		}
	end
	label({ Size = UDim2.new(1, 0, 0, 14), Position = UDim2.new(0, 0, 1, -22), TextSize = 10, TextColor3 = COL.warn, Text = "PROTOTYPE RESULT SCREEN  ·  TEST VALUES", ZIndex = 11 }, endPanel)
end

local function trackRow(i: number)
	local r = trackRows[i]
	if r then
		return r
	end
	local f = frame({ Size = UDim2.fromOffset(300, 30), Position = UDim2.fromOffset(0, (i - 1) * 34), BackgroundColor3 = COL.panel, BackgroundTransparency = 0.2 }, tracker)
	r = {
		frame = f,
		tag = frame({ Size = UDim2.new(0, 4, 1, 0) }, f),
		name = label({ Size = UDim2.fromOffset(90, 16), Position = UDim2.fromOffset(12, 3), TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left }, f),
		state = label({ Size = UDim2.fromOffset(190, 16), Position = UDim2.fromOffset(104, 3), TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right }, f),
		bar = frame({ Size = UDim2.fromScale(0, 1), BackgroundColor3 = COL.text }, frame({ Size = UDim2.new(1, -18, 0, 4), Position = UDim2.fromOffset(12, 22), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.4 }, f)),
	}
	trackRows[i] = r
	return r
end

local function marker(i: number)
	local m = markerPool[i]
	if m then
		return m
	end
	local holder = frame({ Size = UDim2.fromOffset(0, 0), BackgroundTransparency = 1, Visible = false }, gui)
	local d = frame({ Size = UDim2.fromOffset(14, 14), AnchorPoint = Vector2.new(0.5, 0.5), Rotation = 45, BackgroundColor3 = COL.vault }, holder)
	stroke(d, Color3.new(0, 0, 0), 1)
	local t = label({ Size = UDim2.fromOffset(160, 14), Position = UDim2.fromOffset(-80, 12), TextSize = 11, TextStrokeTransparency = 0.5 }, holder)
	local s = label({ Size = UDim2.fromOffset(160, 12), Position = UDim2.fromOffset(-80, 25), TextSize = 10, TextColor3 = COL.dim, TextStrokeTransparency = 0.5 }, holder)
	m = { holder = holder, diamond = d, text = t, sub = s }
	markerPool[i] = m
	return m
end

---------------------------------------------------------------------------------------------------------- events in
local hitT, hitLife, hitColor, hitSize = -10, 0.25, Color3.new(1, 1, 1), 12
local dmgSum, dmgT, dmgColor = 0, -10, Color3.new(1, 1, 1)
local lastHitText = ""
local dmgTarget = nil

-- kind: "body" | "head" | "kill" | "stun" | "resist" | "immune". The number is the running total on ONE target (it
-- restarts on a new target, after an elimination, or after a second without a hit).
function H.Hit(kind: string, dmg: number?, target: any)
	local t = os.clock()
	hitT = t
	if kind == "kill" then
		hitColor, hitSize, hitLife = COL.kill, 18, 0.55
	elseif kind == "head" then
		hitColor, hitSize, hitLife = COL.head, 14, 0.3
	elseif kind == "stun" or kind == "resist" or kind == "immune" then
		hitColor, hitSize, hitLife = COL.blocked, 12, 0.4
	elseif kind == "struct" then -- own bullet damaged a breakable structure
		hitColor, hitSize, hitLife = Color3.fromRGB(190, 205, 220), 9, 0.2
	elseif kind == "struct_none" then -- the structure ignores bullets
		hitColor, hitSize, hitLife = COL.blocked, 8, 0.3
	else
		hitColor, hitSize, hitLife = Color3.new(1, 1, 1), 12, 0.25
	end
	if kind == "stun" then
		lastHitText = "DISRUPTED"
	elseif kind == "resist" then
		lastHitText = "RESISTED"
	elseif kind == "immune" then
		lastHitText = "IMMUNE"
	elseif kind == "struct_none" then
		lastHitText = "NO EFFECT"
	else
		if t - dmgT > 1.0 or target ~= dmgTarget then
			dmgSum = 0
		end
		dmgTarget = target
		dmgSum += dmg or 0
		lastHitText = (if kind == "kill" then "ELIMINATED " elseif kind == "head" then "HEAD " else "") .. tostring(math.floor(dmgSum + 0.5))
		if kind == "kill" then
			dmgSum, dmgTarget = 0, nil
		end
	end
	dmgT = t
	dmgColor = hitColor
end

function H.Hurt(dmg: number, from: Vector3?)
	hurtFlash.BackgroundTransparency = math.clamp(0.86 - dmg / 250, 0.6, 0.86)
	if not from then
		return
	end
	local oldest = hurtArcs[1]
	for _, a in hurtArcs do
		if a.t < oldest.t then
			oldest = a
		end
	end
	oldest.t = os.clock()
	oldest.from = from
end

local feedLines = {}
function H.Feed(by: string, cause: string, victim: string)
	table.insert(feedLines, 1, { text = string.format("%s  [%s]  %s", by, string.upper(cause), victim), t = os.clock() })
	while #feedLines > 5 do
		table.remove(feedLines)
	end
end

local bannerUntil = 0
function H.Banner(text: string, color: Color3, secs: number)
	status.Text = text
	status.TextColor3 = color
	bannerUntil = os.clock() + secs
end

local calloutT = -10
local function showCallout(text: string, color: Color3)
	callout.Text = text
	callout.TextColor3 = color
	calloutT = os.clock()
end

function H.WorldGui()
	return worldGui
end

---------------------------------------------------------------------------------------------------------- per frame: combat
local ghostFrac = 1
local lowAmmoArmed = true

local function setTile(i: number, s)
	local t = tiles[i]
	t.name.Text = s.name or ""
	t.glyph.Text = GLYPH[s.id] or string.upper(string.sub(s.id or "", 1, 4))
	local state = s.state
	local col = if state == "ready" then COL.ready elseif state == "active" then COL.active elseif state == "blocked" then COL.blocked else COL.cool
	if state == "active" then
		local k = 0.5 + 0.5 * math.sin(os.clock() * 9)
		t.stroke.Thickness = 2 + k
	else
		t.stroke.Thickness = 2
	end
	t.stroke.Color = col
	t.glyph.TextColor3 = col
	t.glyph.TextTransparency = if state == "cooldown" or state == "empty" then 0.75 else 0
	t.cover.Size = UDim2.fromScale(1, if state == "cooldown" or state == "empty" then math.clamp(1 - (s.frac or 0), 0, 1) else 0)
	t.num.Text = if (state == "cooldown" or state == "empty") and s.seconds then (if s.seconds >= 10 then string.format("%d", math.ceil(s.seconds)) else string.format("%.1f", s.seconds)) else ""
	t.sub.Text = s.text or ""
	t.sub.TextColor3 = col
	for p = 1, 2 do
		local pip = t.pips[p]
		pip.Visible = s.maxStock ~= nil
		if s.maxStock then
			pip.BackgroundTransparency = if p <= (s.stock or 0) then 0 else 0.75
		end
	end
	-- ready cue: once, when a slot comes back (not on spawn / class change)
	if t.state ~= state then
		if state == "ready" and (t.state == "cooldown" or t.state == "empty") and t.id == s.id then
			t.flashT = os.clock()
			emit("ability_ready", { slot = if i == 1 then "spec" else "g" .. (i - 1), id = s.id })
		end
		t.state = state
	end
	t.id = s.id
	local fk = math.clamp((os.clock() - t.flashT) / 0.45, 0, 1)
	t.flash.BackgroundTransparency = 0.25 + 0.75 * fk
end

local function memberInfo(m: Instance?)
	if not m or not m.Parent then
		return nil
	end
	local hum = m:FindFirstChildOfClass("Humanoid")
	local hp = m:GetAttribute("CC_Hp") or (hum and hum.Health) or 0
	local max = m:GetAttribute("CC_MaxHp") or (hum and hum.MaxHealth) or 100
	return hp, max, m:GetAttribute("CC_Class")
end

local function updateCombat(S, dt: number)
	-- health
	local frac = math.clamp(S.hp / math.max(1, S.max), 0, 1)
	hpBar.Size = UDim2.fromScale(frac, 1)
	hpBar.BackgroundColor3 = if frac <= 0.3 then COL.hpLow else COL.hp
	ghostFrac = if frac >= ghostFrac then frac else math.max(frac, ghostFrac - dt * 0.6)
	hpGhost.Size = UDim2.fromScale(ghostFrac, 1)
	hpNum.Text = tostring(math.floor(S.hp + 0.5))
	hpNum.TextColor3 = if frac <= 0.3 then COL.hpLow else COL.text
	hpClass.Text = string.format("%s  /  %d", string.upper(S.class or ""), S.max)
	-- weapon
	wName.Text = S.weaponName or ""
	local lowFrac = if S.mag and S.mag > 0 then S.ammo / S.mag else 1
	ammoNum.Text = tostring(S.ammo or 0)
	ammoMag.Text = "/ " .. tostring(S.mag or 0)
	ammoNum.TextColor3 = if S.reloadFrac then COL.dim elseif lowFrac <= 0.1 then COL.kill elseif lowFrac <= 0.25 then COL.warn else COL.text
	if S.reloadFrac then
		reloadBar.Size = UDim2.fromScale(math.clamp(S.reloadFrac, 0, 1), 1)
		reloadText.Text = "RELOADING"
	else
		reloadBar.Size = UDim2.fromScale(0, 1)
		reloadText.Text = if lowFrac <= 0.25 and (S.ammo or 0) > 0 then "LOW AMMO  ·  R" elseif (S.ammo or 0) <= 0 then "EMPTY  ·  R" else ""
		reloadText.TextColor3 = if lowFrac <= 0.1 then COL.kill else COL.warn
	end
	if lowFrac > 0.25 then
		lowAmmoArmed = true
	elseif lowAmmoArmed and not S.reloadFrac and (S.ammo or 0) > 0 then
		lowAmmoArmed = false
		emit("ui_low_ammo", { weapon = S.weaponId, frac = lowFrac })
	end
	-- tiles
	for i = 1, 3 do
		if S.slots[i] then
			setTile(i, S.slots[i])
		end
	end
	-- banner
	if os.clock() > bannerUntil then
		status.Text = S.statusText or ""
		status.TextColor3 = S.statusColor or COL.blocked
	end
	-- crosshair
	cross.Visible = S.crossVisible ~= false
	local gap = math.clamp(S.crossGap or 8, 3, 80)
	for _, tk in crossTicks do
		tk.f.Position = UDim2.new(0.5, tk.dir.X * (gap + 5), 0.5, tk.dir.Y * (gap + 5))
	end
	-- hit marker
	local hk = math.clamp((os.clock() - hitT) / hitLife, 0, 1)
	for _, b in hitBars do
		b.BackgroundTransparency = hk
		b.BackgroundColor3 = hitColor
		b.Size = UDim2.fromOffset(3, hitSize)
		b.Position = UDim2.fromOffset(0, -8 - 6 * (1 - hk))
	end
	local dk = math.clamp((os.clock() - dmgT - 0.5) / 0.5, 0, 1)
	local showNum = H.Opt.damageNumbers or lastHitText == "DISRUPTED" or lastHitText == "RESISTED" or lastHitText == "IMMUNE"
	dmgNum.Text = lastHitText
	dmgNum.TextColor3 = dmgColor
	dmgNum.TextTransparency = if showNum then dk else 1
	dmgNum.TextStrokeTransparency = if showNum then 0.4 + 0.6 * dk else 1
	-- damage direction
	local cam = workspace.CurrentCamera
	for _, a in hurtArcs do
		local k = math.clamp((os.clock() - a.t) / 1.1, 0, 1)
		a.bar.BackgroundTransparency = 0.15 + 0.85 * k
		if k < 1 and a.from and cam then
			local rel = cam.CFrame:PointToObjectSpace(a.from)
			a.holder.Rotation = math.deg(math.atan2(rel.X, -rel.Z))
		end
	end
	hurtFlash.BackgroundTransparency = math.min(1, hurtFlash.BackgroundTransparency + dt * 1.5)
	-- kill feed (lines fade after 6 s)
	local out = {}
	for _, l in feedLines do
		if os.clock() - l.t < 6 then
			table.insert(out, l.text)
		end
	end
	feed.Text = table.concat(out, "\n")
end

---------------------------------------------------------------------------------------------------------- per frame: objectives
local STATE_TEXT = {
	locked = "LOCKED", opening = "OPENING", open = "OPEN", empty = "EMPTY",
	in_vault = "IN VAULT", carried = "CARRIED", dropped = "DROPPED", plugged = "PLUGGED IN",
	idle = "IDLE", uploading = "UPLOADING", contested = "CONTESTED", complete = "COMPLETE",
}
local ownTeam = 1
local lastPhase = ""

local function teamOf(i: number)
	local t = proto and proto:FindFirstChild("Teams") and proto.Teams:FindFirstChild("T" .. i)
	if not t then
		return "TEAM " .. i, COL.dim, 0, nil
	end
	return t:GetAttribute("Name") or ("TEAM " .. i), t:GetAttribute("Color") or COL.dim, t:GetAttribute("Score") or 0, t
end

local function ranking()
	local order = {}
	for i = 1, 4 do
		local _, _, score = teamOf(i)
		table.insert(order, { i = i, score = score })
	end
	table.sort(order, function(a, b)
		if a.score ~= b.score then
			return a.score > b.score
		end
		return a.i < b.i
	end)
	return order
end

local function fmtScore(n: number): string
	local s = tostring(math.floor(n + 0.5))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (out:gsub("^,", ""))
end

local function updateObjectives(dt: number)
	proto = proto or ReplicatedStorage:FindFirstChild("CC_MatchProto")
	local on = proto ~= nil
	scoreStrip.Visible = on
	protoTag.Visible = on
	tracker.Visible = on
	if not on then
		carry.Text = ""
		for _, m in markerPool do
			m.holder.Visible = false
		end
		for i = 1, 2 do
			plates[i].frame.Visible = false
		end
		return
	end
	ownTeam = player:GetAttribute("CC_ProtoTeam") or 1
	-- scores, ranked; chips slide to their rank. A tie across the extract line is SHOWN, not resolved: the tie-break
	-- rule is an open owner decision (the order drawn inside a tie is only the team number).
	local order = ranking()
	local tieAtCut = order[2].score == order[3].score and order[2].score > 0
	extractText.Text = if tieAtCut then "TOP TWO EXTRACT  ·  TIE AT THE LINE (RULE OPEN)" else "TOP TWO EXTRACT"
	extractText.TextColor3 = if tieAtCut then COL.warn else COL.core
	for rank, e in order do
		local c = chips[e.i]
		local name, color, score = teamOf(e.i)
		local targetX = (rank - 1) * 160 + (if rank >= 3 then 20 else 0)
		c.x += (targetX - c.x) * math.clamp(dt * 10, 0, 1)
		c.frame.Position = UDim2.fromOffset(math.floor(c.x + 0.5), 0)
		c.tag.BackgroundColor3 = color
		c.rank.Text = tostring(rank)
		c.rank.TextColor3 = if rank <= 2 then COL.core else COL.dim
		c.name.Text = if e.i == ownTeam then name .. "  ·  YOU" else name
		c.name.TextColor3 = color
		c.score.Text = fmtScore(score)
		c.stroke.Enabled = e.i == ownTeam
		c.frame.BackgroundTransparency = if rank <= 2 then 0.1 else 0.4
	end
	-- stability
	local phase = proto:GetAttribute("Phase") or "stable"
	local stab = proto:GetAttribute("Stability") or 1
	stabBar.Size = UDim2.fromScale(math.clamp(stab, 0, 1), 1)
	local pc = if phase == "stable" then COL.uplink elseif phase == "unstable" then COL.warn else COL.kill
	stabBar.BackgroundColor3 = pc
	local at = proto:GetAttribute("CollapseAt")
	local left = if typeof(at) == "number" then math.max(0, at - workspace:GetServerTimeNow()) else nil
	stabText.Text = "SIMULATION  ·  " .. string.upper(phase) .. (if left then string.format("  ·  COLLAPSE IN %d s (test)", math.ceil(left)) else "")
	stabText.TextColor3 = if phase == "stable" then COL.text else pc
	if phase ~= lastPhase then
		if lastPhase ~= "" and phase ~= "stable" then
			showCallout(if phase == "unstable" then "SIMULATION UNSTABLE" elseif phase == "critical" then "COLLAPSE IMMINENT" elseif phase == "collapse" then "SIMULATION COLLAPSING" else "MATCH OVER", pc)
			emit("ui_collapse", { phase = phase })
		end
		lastPhase = phase
	end
	-- tracker + world markers
	local cam = workspace.CurrentCamera
	local vp = cam.ViewportSize
	local s = scale.Scale
	local rows, marks = 0, 0
	local carrying = false
	local objs = proto:FindFirstChild("Objectives")
	local list = objs and objs:GetChildren() or {}
	table.sort(list, function(a, b)
		return a.Name < b.Name
	end)
	local myChar = player.Character
	local root = myChar and myChar:FindFirstChild("HumanoidRootPart")
	for _, o in list do
		local kind = o:GetAttribute("Kind")
		local state = o:GetAttribute("State") or ""
		local t = o:GetAttribute("Team") or 0
		local contest = o:GetAttribute("Contest") or 0
		local prog = o:GetAttribute("Progress") or 0
		local base = COL[kind] or COL.text
		local tName, tCol = teamOf(t)
		local show = not (kind == "core" and (state == "in_vault" or state == "plugged"))
		local carrier = kind == "core" and o:FindFirstChild("Carrier") and o.Carrier.Value or nil
		if kind == "core" and state == "carried" and carrier ~= nil and carrier == myChar then
			carrying = true
		end
		if show then
			rows += 1
			local r = trackRow(rows)
			r.frame.Visible = true
			r.tag.BackgroundColor3 = base
			r.name.Text = o:GetAttribute("Label") or o.Name
			r.name.TextColor3 = base
			local txt = STATE_TEXT[state] or string.upper(state)
			if t > 0 and (state == "opening" or state == "uploading" or state == "carried" or state == "complete" or state == "contested") then
				txt = txt .. "  ·  " .. (if t == ownTeam then "YOUR TEAM" else tName)
			end
			if state == "contested" and contest > 0 then
				txt = "CONTESTED BY " .. (if contest == ownTeam then "YOUR TEAM" else (teamOf(contest)))
			end
			r.state.Text = txt
			r.state.TextColor3 = if state == "contested" then COL.kill elseif t > 0 then tCol else COL.dim
			local showBar = state == "opening" or state == "uploading" or state == "contested"
			r.bar.Parent.Visible = showBar
			r.bar.Size = UDim2.fromScale(math.clamp(prog, 0, 1), 1)
			r.bar.BackgroundColor3 = if state == "contested" and math.floor(os.clock() * 4) % 2 == 0 then COL.kill elseif t > 0 then tCol else base
		end
		-- world marker
		local pos = o:GetAttribute("Pos")
		if kind == "core" and state == "carried" and typeof(carrier) == "Instance" and carrier:FindFirstChild("HumanoidRootPart") then
			pos = carrier.HumanoidRootPart.Position + Vector3.new(0, 4, 0)
		end
		local wantMarker = H.Opt.worldMarkers and typeof(pos) == "Vector3" and show and not (kind == "core" and carrier == myChar) and not (kind == "vault" and state == "empty") and state ~= "complete"
		if wantMarker then
			marks += 1
			local m = marker(marks)
			local rel = cam.CFrame:PointToObjectSpace(pos)
			local sp = cam:WorldToViewportPoint(pos)
			local x, y = sp.X, sp.Y
			local margin = 60
			if rel.Z > 0 then -- behind the camera: push to the nearest side edge
				x = if rel.X >= 0 then vp.X - margin else margin
				y = vp.Y * 0.5
			end
			local clamped = x < margin or x > vp.X - margin or y < margin + 60 or y > vp.Y - margin - 120 or rel.Z > 0
			x = math.clamp(x, margin, math.max(margin, vp.X - margin))
			y = math.clamp(y, margin + 60, math.max(margin + 60, vp.Y - margin - 120))
			m.holder.Visible = true
			m.holder.Position = UDim2.fromOffset(x / s, y / s)
			m.diamond.BackgroundColor3 = if t > 0 and (state == "uploading" or state == "contested" or state == "carried") then tCol else base
			m.diamond.BackgroundTransparency = if clamped then 0.35 else 0
			m.diamond.Size = if state == "contested" then UDim2.fromOffset(18, 18) else UDim2.fromOffset(14, 14)
			local dist = root and (root.Position - pos).Magnitude / STUDS_PER_METRE or 0
			m.text.Text = string.format("%s  %d m", o:GetAttribute("Label") or o.Name, math.floor(dist + 0.5))
			m.text.TextColor3 = base
			m.sub.Text = if state == "uploading" or state == "opening" then string.format("%s %d%%", STATE_TEXT[state], math.floor(prog * 100 + 0.5)) elseif state == "locked" or state == "idle" then "" else (STATE_TEXT[state] or "")
			m.sub.TextColor3 = if state == "contested" then COL.kill else COL.dim
		end
	end
	for i = rows + 1, #trackRows do
		trackRows[i].frame.Visible = false
	end
	for i = marks + 1, #markerPool do
		markerPool[i].holder.Visible = false
	end
	carry.Text = if carrying then "YOU CARRY A CORE  ·  DELIVER IT TO AN UPLINK" else ""
	-- teammate plates
	local _, myCol, _, myTeam = teamOf(ownTeam)
	local n = 0
	if myTeam and H.Opt.teamPlates then
		for mi = 1, 3 do
			local ov = myTeam:FindFirstChild("M" .. mi)
			local m = ov and ov.Value
			if m and m ~= myChar then
				local hp, max, class = memberInfo(m)
				if hp and n < 2 then
					n += 1
					local p = plates[n]
					p.frame.Visible = true
					p.tag.BackgroundColor3 = myCol
					p.name.Text = string.format("MATE %d  ·  %s", n + 1, string.upper(tostring(class or "?")))
					local f = math.clamp(hp / math.max(1, max), 0, 1)
					p.bar.Size = UDim2.fromScale(f, 1)
					p.bar.BackgroundColor3 = if f <= 0.3 then COL.hpLow else COL.hp
					local du = m:GetAttribute("CC_DisruptUntil")
					p.status.Text = if hp <= 0 then "DOWN" elseif typeof(du) == "number" and workspace:GetServerTimeNow() < du then "DISRUPTED" else string.format("%d", hp)
					p.status.TextColor3 = if hp <= 0 then COL.kill else COL.dim
				end
			end
		end
	end
	for i = n + 1, 2 do
		plates[i].frame.Visible = false
	end
	-- call-out fade
	local ck = math.clamp((os.clock() - calloutT - 2.2) / 0.6, 0, 1)
	callout.TextTransparency = ck
	callout.TextStrokeTransparency = 0.4 + 0.6 * ck
	-- result
	endPanel.Visible = phase == "ended"
	if phase == "ended" then
		for rank, e in order do
			local name, color, score = teamOf(e.i)
			local r = endRows[rank]
			r.tag.BackgroundColor3 = color
			r.text.Text = string.format("%d   %s%s    %s", rank, name, if e.i == ownTeam then " (YOU)" else "", fmtScore(score))
			r.text.TextColor3 = if e.i == ownTeam then COL.text else COL.dim
			local tied = tieAtCut and e.score == order[2].score
			r.result.Text = if tied then "TIE (RULE OPEN)" elseif rank <= 2 then "EXTRACTED" else "LOST"
			r.result.TextColor3 = if tied then COL.warn elseif rank <= 2 then COL.core else COL.kill
			if e.i == ownTeam then
				endOwn.Text = if tied then "TIED AT THE LINE" elseif rank <= 2 then "EXTRACTED" else "LOST IN THE COLLAPSE"
				endOwn.TextColor3 = if tied then COL.warn elseif rank <= 2 then COL.core else COL.kill
			end
		end
	end
end

local CALLOUT = {
	vault_opening = "%s IS OPENING %s", vault_open = "%s OPENED %s", core_taken = "%s TOOK %s", core_dropped = "%s DROPPED %s",
	upload_start = "%s STARTED AN UPLOAD AT %s", upload_contested = "%s IS CONTESTING %s", upload_stolen = "%s STOLE %s",
	upload_done = "%s COMPLETED THE UPLOAD AT %s",
}
local function onProtoEvent(e)
	if typeof(e) ~= "table" or e.event == "collapse_phase" then
		return
	end
	local fmt = CALLOUT[e.event]
	if not fmt then
		return
	end
	local t = e.team or 0
	local name, col = teamOf(t)
	local o = proto and proto:FindFirstChild("Objectives") and proto.Objectives:FindFirstChild(e.id or "")
	local label_ = o and o:GetAttribute("Label") or string.upper(tostring(e.id))
	local own = t == ownTeam
	showCallout(string.format(fmt, if own then "YOUR TEAM" else name, label_), if e.event == "upload_stolen" or e.event == "upload_contested" then (if own then COL.core else COL.kill) else col)
	emit("ui_objective", { event = e.event, id = e.id, team = t, own = own })
end

---------------------------------------------------------------------------------------------------------- public
function H.Start(deps)
	emit = deps.emit or emit
	local pg = player:WaitForChild("PlayerGui")
	gui = mk("ScreenGui", { Name = "CC_Hud", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 5 }, pg)
	-- highlights live in their own always-enabled ScreenGui so hiding the HUD never hides a reveal
	worldGui = mk("ScreenGui", { Name = "CC_World", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 4 }, pg)
	scale = mk("UIScale", { Scale = 1 }, gui)
	buildCombat()
	buildObjectives()
	local function bindProto(f: Instance)
		proto = f
		local ev = f:WaitForChild("Event", 5)
		if ev and ev:IsA("RemoteEvent") then
			ev.OnClientEvent:Connect(onProtoEvent)
		end
	end
	local existing = ReplicatedStorage:FindFirstChild("CC_MatchProto")
	if existing then
		task.spawn(bindProto, existing)
	end
	ReplicatedStorage.ChildAdded:Connect(function(c)
		if c.Name == "CC_MatchProto" then
			bindProto(c)
		end
	end)
	-- Studio dev keys for the scripted feed: [ next beat, ] run the demo, \ reset
	if RunService:IsStudio() then
		UserInputService.InputBegan:Connect(function(input, processed)
			if processed or not proto then
				return
			end
			local devEv = proto:FindFirstChild("Dev")
			if not devEv then
				return
			end
			if input.KeyCode == Enum.KeyCode.LeftBracket then
				devEv:FireServer({ op = "next" })
			elseif input.KeyCode == Enum.KeyCode.RightBracket then
				devEv:FireServer({ op = "run" })
			elseif input.KeyCode == Enum.KeyCode.BackSlash then
				devEv:FireServer({ op = "reset" })
			end
		end)
	end
end

-- S: see CCClient.updateHud. on = false hides everything.
function H.Update(S, dt: number)
	gui.Enabled = S.on == true
	if not S.on then
		return
	end
	local cam = workspace.CurrentCamera
	scale.Scale = math.clamp(cam.ViewportSize.Y / 900, 0.7, 1.3)
	updateCombat(S, dt)
	updateObjectives(dt)
end

-- test hook: what the HUD currently shows (text only)
function H.Snapshot()
	local out = {
		hp = hpNum.Text, class = hpClass.Text, ammo = ammoNum.Text .. " " .. ammoMag.Text, reload = reloadText.Text,
		status = status.Text, hit = lastHitText, carry = carry.Text, callout = callout.Text, feed = feed.Text,
		spec = tiles[1].state, g1 = tiles[2].state, g2 = tiles[3].state,
		specText = tiles[1].num.Text .. "|" .. tiles[1].sub.Text, g1Text = tiles[2].num.Text .. "|" .. tiles[2].sub.Text, g2Text = tiles[3].num.Text .. "|" .. tiles[3].sub.Text,
		scale = scale.Scale, proto = proto ~= nil,
	}
	if proto then
		out.phase = stabText.Text
		out.scores = {}
		for rank, e in ranking() do
			out.scores[rank] = chips[e.i].name.Text .. " " .. chips[e.i].score.Text
		end
		out.tracker = {}
		for _, r in trackRows do
			if r.frame.Visible then
				table.insert(out.tracker, r.name.Text .. ": " .. r.state.Text)
			end
		end
		out.markers = 0
		for _, m in markerPool do
			if m.holder.Visible then
				out.markers += 1
			end
		end
		out.plates = {}
		for _, p in plates do
			if p.frame.Visible then
				table.insert(out.plates, p.name.Text .. " " .. p.status.Text)
			end
		end
		out.ended = endPanel.Visible and endOwn.Text or nil
	end
	return out
end

return H
