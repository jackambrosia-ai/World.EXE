--!nonstrict
-- CCGunLab (Three-Class Combat v1.3, client, Studio test tool): the GUNPLAY LAB panel for owner A/B tuning of how the
-- SMG / AR / LMG HANDLE in first person. G toggles the panel; Left Alt frees the mouse to click it (as the F4 panel).
--
-- What it can change (live, this client only, reversible; the saved tables in ClassKit are never written):
--   camera recoil  climb / horizontal pattern scale, transient kick, first-shot kick, auto-recovery fraction, recovery
--                  speed + delay, kick return speed, ADS and hip recoil scales  (client-only: the server never reads them)
--   handling       ADS time (sent to the server too, through cc_dev "tune_ads", so ADS accuracy timing stays in step),
--                  ADS FOV, ADS mouse sensitivity (1:1 or FOV-matched)
--   weapon model   proxy kick / roll multipliers, proxy size and hip position (cosmetic)
-- What it can NOT change: damage, fire rate, magazine, reload, spread, falloff, abilities (balance stays as approved).
--
-- Objective readouts: shots, hits, accuracy, head hits, damage, eliminations, time-to-eliminate, and per spray the net
-- camera drift (pattern + recovery + the player's own mouse correction) measured from the first to the last shot.
-- Spray walls (parts under Workspace.CC_GunLab.SprayWalls) get local aim-point impact dots (camera centre line, so the
-- dots show recoil + the player's correction, not server spread).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")

local CoreRound = game:GetService("ReplicatedStorage"):WaitForChild("WORLD_EXE"):WaitForChild("CoreRound")
local ClassKit = require(CoreRound:WaitForChild("ClassKit"))

local Lab = {}
local player = Players.LocalPlayer
local cc, send, VM
local IDS = { "smg", "ar", "lmg" }

---------------------------------------------------------------------------------------------------------- tuning
local base = {} -- id -> deep copy of the shipped recoil table + ads fov
local mult = {} -- id -> current settings
local adsSensMatched = false
local userSens = 1

local function copy(t)
	if type(t) ~= "table" then
		return t
	end
	local o = {}
	for k, v in t do
		o[k] = copy(v)
	end
	return o
end

local function defaults(id)
	local b = base[id]
	return {
		climb = 1, horiz = 1, kick = 1, first = 1,
		recover = b.recoil.recover or 0.75, recoverRate = b.recoil.recoverRate, recoverDelay = b.recoil.recoverDelay,
		returnRate = b.recoil.returnRate, adsScale = b.recoil.adsScale, hipScale = b.recoil.hipScale,
		adsSeconds = b.adsSeconds, adsFov = b.adsFov,
		owedCap = b.recoil.owedCap or 6, compensate = false, recoverYaw = false, pattern = nil,
	}
end

-- (recoverDelay must exceed the shot interval, SMG 0.067 s / AR 0.12 s, or recovery eats the climb between shots)
-- preset D "reference": patterns rebuilt from the owner's uncontrolled-spray clip of THE FINALS (2026-12-03, docs/
-- prototypes/GUNPLAY_REFERENCE_FINALS_RECOIL_2026-12-03.md). Points are (round, cumulative ADS degrees) read off the
-- measured camera curves (round = time x rounds per second, about one round earlier than the clip timing, which matched the
-- measured Studio curves best); the per-shot steps are the differences of a linear
-- interpolation. Up = climb, right = yaw to the right.
local function curve(points, n)
	local function at(x)
		for i = 2, #points do
			local a, b = points[i - 1], points[i]
			if x <= b[1] then
				return a[2] + (b[2] - a[2]) * (x - a[1]) / (b[1] - a[1])
			end
		end
		return points[#points][2]
	end
	local out = {}
	for i = 1, n do
		out[i] = at(i) - at(i - 1)
	end
	return out
end
local function refPattern(up, right, n)
	local u, r = curve(up, n), curve(right, n)
	local p = {}
	for i = 1, n do
		p[i] = { u[i], r[i] }
	end
	return p
end
local REF = {
	-- XP-54 (15 rounds/s): steep to ~round 22, then flat; ~5 deg right by round 22
	smg = {
		pattern = refPattern({ { 0, 0 }, { 3, 2.8 }, { 7.5, 6.3 }, { 12, 8.6 }, { 16.5, 9.8 }, { 21, 10.6 }, { 34, 10.8 } },
			{ { 0, 0 }, { 3, 0.25 }, { 7.5, 1.5 }, { 12, 3.1 }, { 16.5, 4.4 }, { 21, 5.2 }, { 34, 5.4 } }, 34),
		recover = 1, recoverRate = 24, recoverDelay = 0.10, owedCap = 14, compensate = true, recoverYaw = true,
	},
	-- FCAR (8.3 rounds/s): steep to ~round 13, slow after; ~3 deg right
	ar = {
		pattern = refPattern({ { 0, 0 }, { 2, 2.4 }, { 4.5, 5.1 }, { 7, 7.6 }, { 9.5, 8.85 }, { 12, 9.7 }, { 14.5, 9.85 }, { 17, 10.5 }, { 20, 10.6 } },
			{ { 0, 0 }, { 2, 0 }, { 4.5, 1.1 }, { 7, 2.55 }, { 9.5, 2.75 }, { 12, 2.8 }, { 14.5, 3.05 }, { 17, 3.35 }, { 20, 3.4 } }, 20),
		recover = 1, recoverRate = 24, recoverDelay = 0.16, owedCap = 14, compensate = true, recoverYaw = true,
	},
	-- M60 (10 rounds/s): ~5 deg in the first ~10 rounds, slow creep to ~10 deg; early ~2.5 deg jump right; NO return
	lmg = {
		pattern = refPattern({ { 0, 0 }, { 2, 1.5 }, { 5, 4.0 }, { 8, 5.1 }, { 11, 5.7 }, { 14, 7.0 }, { 17, 7.7 }, { 23, 8.2 }, { 32, 8.9 }, { 44, 9.4 }, { 70, 10.2 } },
			{ { 0, 0 }, { 2, 2.4 }, { 5, 2.8 }, { 11, 3.4 }, { 70, 4.0 } }, 70),
		recover = 0, compensate = true, recoverYaw = false,
	},
}

-- comparison presets (STARTING POINTS for the owner's A/B, not recommendations; A = the shipped v1.2a values)
--   B "learnable": less automatic recovery and a lighter random jolt, so the fixed pattern is what moves the aim and the
--     player's own pull-down does the work (camera stays where the player leaves it, closer to a learnable-pattern
--     shooter); ADS mouse sensitivity FOV-matched.
--   C "snappy": the shipped pattern with faster, fuller automatic recovery and a slightly stronger kick (responsive
--     tap-fire, more forgiving sprays).
local PRESETS = {
	A = function(id)
		return defaults(id), false
	end,
	B = function(id)
		local s = defaults(id)
		s.kick, s.first, s.recover, s.recoverRate = 0.7, 0.8, 0.3, s.recoverRate * 0.8
		return s, true
	end,
	C = function(id)
		local s = defaults(id)
		s.kick, s.recover, s.recoverRate, s.recoverDelay = 1.1, 0.95, s.recoverRate * 1.6, math.max(0.06, s.recoverDelay * 0.7)
		return s, false
	end,
	D = function(id)
		local s = defaults(id)
		for k, v in REF[id] do
			s[k] = v
		end
		return s, false
	end,
}
local presetName = {}

local function apply(id)
	local def, b, s = ClassKit.Weapons[id], base[id], mult[id]
	local r = def.recoil
	r.kick = b.recoil.kick * s.kick
	r.yawKick = (b.recoil.yawKick or b.recoil.kick * 0.3) * s.kick
	r.firstShot = (b.recoil.firstShot or 1) * s.first
	r.recover = s.recover
	r.recoverRate = s.recoverRate
	r.recoverDelay = s.recoverDelay
	r.returnRate = s.returnRate
	r.adsScale = s.adsScale
	r.hipScale = s.hipScale
	r.owedCap = s.owedCap
	r.compensate = s.compensate or nil
	r.recoverYaw = s.recoverYaw or nil
	local pat = {}
	for i, step in s.pattern or b.recoil.pattern do
		pat[i] = { step[1] * s.climb, step[2] * s.horiz }
	end
	r.pattern = pat
	def.ads.fov = s.adsFov
	-- ADS time also changes the server's ADS-accuracy timing; only the Studio test host may set it (server-enforced)
	local wantAds = if math.abs(s.adsSeconds - b.adsSeconds) < 1e-4 then nil else s.adsSeconds
	if workspace:GetAttribute("CC_TuneAds_" .. id) ~= wantAds then
		send("cc_dev", { op = "tune_ads", weapon = id, seconds = wantAds })
	end
	if cc.RecoilClear then
		cc.RecoilClear()
	end
end

local function setPreset(id, name)
	local s, matched = PRESETS[name](id)
	mult[id] = s
	presetName[id] = name
	adsSensMatched = matched
	apply(id)
end

---------------------------------------------------------------------------------------------------------- stats
local stats = { shots = 0, hits = 0, head = 0, dmg = 0, kills = 0, ttk = nil }
local firstHit = {} -- target model -> os.clock() of the first hit since its last elimination
local spray = { n = 0, lastT = -10, p0 = 0, y0 = 0, p1 = 0, y1 = 0, done = nil }

local function camAngles()
	local x, y = workspace.CurrentCamera.CFrame:ToOrientation()
	return math.deg(x), math.deg(y)
end

---------------------------------------------------------------------------------------------------------- spray dots
local dotsOn = true
local dotFolder
local dots = {}
local function clearDots()
	for _, p in dots do
		p:Destroy()
	end
	table.clear(dots)
end
local function addDot(pos: Vector3, normal: Vector3, index: number)
	if not dotFolder or not dotFolder.Parent then
		dotFolder = Instance.new("Folder")
		dotFolder.Name = "CC_GunLabDots"
		dotFolder.Parent = workspace
	end
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Shape = Enum.PartType.Cylinder
	local r = if index == 1 then 0.32 else 0.2
	p.Size = Vector3.new(0.04, r, r)
	p.Material = Enum.Material.Neon
	-- first shot white, then yellow -> orange -> red along the spray
	local f = math.clamp((index - 1) / 30, 0, 1)
	p.Color = if index == 1 then Color3.new(1, 1, 1) else Color3.fromRGB(255, math.floor(230 - 190 * f), math.floor(60 - 40 * f))
	p.CFrame = CFrame.lookAt(pos + normal * 0.03, pos + normal) * CFrame.Angles(0, math.rad(90), 0)
	p.Parent = dotFolder
	table.insert(dots, p)
	while #dots > 240 do
		table.remove(dots, 1):Destroy()
	end
end

local function sprayWalls()
	local lab = workspace:FindFirstChild("CC_GunLab")
	return lab and lab:FindFirstChild("SprayWalls")
end

local function onLab(kind: string, e)
	if kind == "shot" then
		stats.shots += 1
		local t = os.clock()
		local p, y = camAngles()
		if t - spray.lastT > 0.35 then
			spray.n, spray.p0, spray.y0 = 0, p, y
		end
		spray.n += 1
		spray.lastT, spray.p1, spray.y1 = t, p, y
		if Lab.ShotLog then
			table.insert(Lab.ShotLog, { t = t, p = p, y = y, hit = e.hit and e.hit.Instance.Name, pos = e.to })
		end
		local walls = sprayWalls()
		if dotsOn and walls and e.hit and e.hit.Instance:IsDescendantOf(walls) then
			addDot(e.hit.Position, e.hit.Normal, spray.n)
		end
	elseif kind == "hit" then
		if e.stun or e.immune or not e.dmg then
			return
		end
		stats.hits += 1
		stats.dmg += e.dmg
		if e.head then
			stats.head += 1
		end
		if e.target and not firstHit[e.target] then
			firstHit[e.target] = os.clock()
		end
		if e.kill then
			stats.kills += 1
			if e.target and firstHit[e.target] then
				stats.ttk = os.clock() - firstHit[e.target]
			end
			if e.target then
				firstHit[e.target] = nil
			end
		end
	end
end

---------------------------------------------------------------------------------------------------------- panel
local gui, valueLabels, readout, presetButtons, sensB, dotsB, printBox, flagButtons
local ROWS = {
	{ "CAMERA RECOIL" },
	{ "climb", "Climb (vertical pattern) x", 0.1, 0, 3 },
	{ "horiz", "Horizontal pattern x", 0.1, 0, 4 },
	{ "kick", "Kick jolt x", 0.1, 0, 3 },
	{ "first", "First-shot kick x", 0.1, 0, 3 },
	{ "recover", "Auto-recovery (0 = none)", 0.05, 0, 1 },
	{ "recoverRate", "Recovery speed deg/s", 0.5, 0.5, 40 },
	{ "recoverDelay", "Recovery delay s", 0.02, 0, 1 },
	{ "owedCap", "Recovery cap deg", 1, 0, 20 },
	{ "returnRate", "Kick return speed", 2, 4, 60 },
	{ "adsScale", "ADS recoil x", 0.05, 0, 2 },
	{ "hipScale", "Hip recoil x", 0.05, 0, 3 },
	{ "HANDLING" },
	{ "adsSeconds", "ADS time s (server too)", 0.01, 0.05, 0.5 },
	{ "adsFov", "ADS FOV", 1, 30, 80 },
	{ "WEAPON MODEL (cosmetic)" },
	{ "vm.kick", "Model kick x", 0.1, 0, 3 },
	{ "vm.roll", "Model roll x", 0.1, 0, 3 },
	{ "vm.scale", "Model size", 0.02, 0.2, 0.8 },
	{ "vm.hipX", "Hip pose right", 0.02, -0.2, 0.8 },
	{ "vm.hipY", "Hip pose up", 0.02, -0.8, 0.2 },
	{ "vm.hipZ", "Hip pose depth", 0.02, -0.4, 0.6 },
}

local function curId()
	local s = cc.LabState()
	return s.def and s.def.id
end

local function getVal(id, key)
	if string.sub(key, 1, 3) == "vm." then
		return VM and VM.Tune[string.sub(key, 4)]
	end
	return mult[id] and mult[id][key]
end
local function setVal(id, key, v)
	if string.sub(key, 1, 3) == "vm." then
		if VM then
			VM.Tune[string.sub(key, 4)] = v
		end
		return
	end
	mult[id][key] = v
	presetName[id] = "custom"
	apply(id)
end

local function mk(class, props, parent)
	local i = Instance.new(class)
	for k, v in props do
		i[k] = v
	end
	i.Parent = parent
	return i
end
local function btn(parent, text, w, order, fn)
	local b = mk("TextButton", { Size = UDim2.fromOffset(w, 20), BackgroundColor3 = Color3.fromRGB(40, 48, 64), BorderSizePixel = 0, TextColor3 = Color3.fromRGB(230, 240, 255), Font = Enum.Font.GothamMedium, TextSize = 12, Text = text, LayoutOrder = order, AutoButtonColor = true }, parent)
	mk("UICorner", { CornerRadius = UDim.new(0, 4) }, b)
	b.Activated:Connect(fn)
	return b
end
local function hrow(parent, order)
	local f = mk("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 20), LayoutOrder = order }, parent)
	mk("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Center }, f)
	return f
end

local function fmt(v)
	if v == nil then
		return "-"
	end
	return string.format(if math.abs(v) >= 10 then "%.1f" else "%.2f", v)
end

local function printValues(id)
	local s, b = mult[id], base[id]
	local lines = { string.format("-- GUNPLAY LAB %s preset %s (%s)", string.upper(id), presetName[id] or "?", os.date("!%Y-%m-%d %H:%M UTC")) }
	for _, r in ROWS do
		if r[2] then
			table.insert(lines, string.format("%s = %s", r[1], fmt(getVal(id, r[1]))))
		end
	end
	table.insert(lines, "adsSens = " .. (if adsSensMatched then "fov-matched" else "1:1"))
	table.insert(lines, string.format("pattern = %s  pullDownCancels = %s  sidewaysReturns = %s", if s.pattern then "reference (D)" else "shipped", tostring(s.compensate == true), tostring(s.recoverYaw == true)))
	table.insert(lines, string.format("-- shipped: recover %.2f rate %.1f delay %.2f return %d ads %.2fs fov %d", b.recoil.recover or 0.75, b.recoil.recoverRate, b.recoil.recoverDelay, b.recoil.returnRate, b.adsSeconds, b.adsFov))
	local text = table.concat(lines, "\n")
	print(text)
	printBox.Text = text
	printBox.Visible = true
	return text
end

local function buildPanel()
	gui = mk("ScreenGui", { Name = "CC_GunLab", ResetOnSpawn = false, DisplayOrder = 21, Enabled = false }, player:WaitForChild("PlayerGui"))
	local frame = mk("Frame", { Name = "Panel", BackgroundColor3 = Color3.fromRGB(14, 18, 26), BackgroundTransparency = 0.15, BorderSizePixel = 0, Position = UDim2.fromOffset(12, 60), Size = UDim2.fromOffset(340, 0), AutomaticSize = Enum.AutomaticSize.Y }, gui)
	mk("UICorner", { CornerRadius = UDim.new(0, 6) }, frame)
	mk("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 8) }, frame)
	mk("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }, frame)
	local title = mk("TextLabel", { Name = "Title", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 0, Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = Color3.fromRGB(120, 235, 255), TextXAlignment = Enum.TextXAlignment.Left, Text = "GUNPLAY LAB (G)" }, frame)
	mk("TextLabel", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 13), LayoutOrder = 0, Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = Color3.fromRGB(255, 220, 140), TextXAlignment = Enum.TextXAlignment.Left, Text = "Left Alt frees the mouse to click. Changes are live and only for this test." }, frame)
	local pr = hrow(frame, 1)
	presetButtons = {}
	local PLABEL = { A = "A shipped", B = "B learn", C = "C snappy", D = "D ref" }
	for i, n in { "A", "B", "C", "D" } do
		presetButtons[n] = btn(pr, PLABEL[n], 64, i, function()
			local id = curId()
			if id then
				setPreset(id, n)
			end
		end)
	end
	btn(pr, "Print", 46, 9, function()
		local id = curId()
		if id then
			printValues(id)
		end
	end)
	valueLabels = {}
	for i, r in ROWS do
		if not r[2] then
			mk("TextLabel", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 15), LayoutOrder = 10 + i, Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = Color3.fromRGB(150, 200, 230), TextXAlignment = Enum.TextXAlignment.Left, Text = r[1] }, frame)
		else
			local h = hrow(frame, 10 + i)
			mk("TextLabel", { BackgroundTransparency = 1, Size = UDim2.fromOffset(170, 20), LayoutOrder = 1, Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = Color3.fromRGB(230, 240, 255), TextXAlignment = Enum.TextXAlignment.Left, Text = r[2] }, h)
			btn(h, "-", 26, 2, function()
				local id = curId()
				local v = id and getVal(id, r[1])
				if v then
					setVal(id, r[1], math.clamp(math.floor((v - r[3]) / r[3] + 0.5) * r[3], r[4], r[5]))
				end
			end)
			valueLabels[r[1]] = mk("TextLabel", { BackgroundTransparency = 1, Size = UDim2.fromOffset(56, 20), LayoutOrder = 3, Font = Enum.Font.Code, TextSize = 13, TextColor3 = Color3.new(1, 1, 1), Text = "" }, h)
			btn(h, "+", 26, 4, function()
				local id = curId()
				local v = id and getVal(id, r[1])
				if v then
					setVal(id, r[1], math.clamp(math.floor((v + r[3]) / r[3] + 0.5) * r[3], r[4], r[5]))
				end
			end)
		end
	end
	local tr = hrow(frame, 60)
	sensB = btn(tr, "ADS sens 1:1", 104, 1, function()
		adsSensMatched = not adsSensMatched
		local id = curId()
		if id then
			presetName[id] = "custom"
		end
	end)
	dotsB = btn(tr, "Dots on", 64, 2, function()
		dotsOn = not dotsOn
	end)
	btn(tr, "Clear dots", 74, 3, clearDots)
	btn(tr, "Stats 0", 60, 4, function()
		stats = { shots = 0, hits = 0, head = 0, dmg = 0, kills = 0, ttk = nil }
		table.clear(firstHit)
		spray.done = nil
	end)
	local tr2 = hrow(frame, 61)
	local function flagBtn(key, label, order)
		local b
		b = btn(tr2, label, 158, order, function()
			local id = curId()
			if id then
				mult[id][key] = not mult[id][key]
				presetName[id] = "custom"
				apply(id)
			end
		end)
		flagButtons[key] = { b, label }
	end
	flagButtons = {}
	flagBtn("compensate", "Pull-down cancels", 1)
	flagBtn("recoverYaw", "Sideways returns", 2)
	readout = mk("TextLabel", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 58), LayoutOrder = 70, Font = Enum.Font.Code, TextSize = 12, TextColor3 = Color3.fromRGB(230, 240, 255), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = "" }, frame)
	printBox = mk("TextBox", { Visible = false, ClearTextOnFocus = false, TextEditable = false, MultiLine = true, TextWrapped = true, BackgroundColor3 = Color3.fromRGB(8, 10, 14), BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 110), LayoutOrder = 80, Font = Enum.Font.Code, TextSize = 10, TextColor3 = Color3.fromRGB(200, 230, 200), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = "" }, frame)
	return title
end

---------------------------------------------------------------------------------------------------------- start
function Lab.Start(deps)
	cc, send = deps.cc, deps.send
	VM = cc.LabState().vm
	for _, id in IDS do
		local def = ClassKit.Weapons[id]
		base[id] = { recoil = copy(def.recoil), adsSeconds = def.ads.seconds, adsFov = def.ads.fov }
		mult[id] = defaults(id)
		presetName[id] = "A"
	end
	pcall(function()
		userSens = UserInputService.MouseDeltaSensitivity
	end)
	cc.LabHook = onLab
	local title = buildPanel()
	ContextActionService:BindAction("CC_GunLabPanel", function(_, state)
		if state == Enum.UserInputState.Begin then
			gui.Enabled = not gui.Enabled
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.G)

	local fpsAvg, acc = 60, 0
	local hipFov = 70
	RunService.RenderStepped:Connect(function(dt)
		if dt > 0 then
			fpsAvg += (1 / dt - fpsAvg) * math.min(1, dt * 4)
		end
		local s = cc.LabState()
		local cam = workspace.CurrentCamera
		if s.adsW < 0.02 then
			hipFov = cam.FieldOfView
		end
		-- ADS mouse sensitivity: FOV-matched keeps the same screen-space mouse speed when zoomed (zoom ratio of tan(fov/2))
		local sens = userSens
		if adsSensMatched and s.def and s.adsW > 0 then
			local ratio = math.tan(math.rad(s.def.ads.fov) / 2) / math.tan(math.rad(hipFov) / 2)
			sens = userSens * (1 + (ratio - 1) * s.adsW)
		end
		pcall(function()
			if math.abs(UserInputService.MouseDeltaSensitivity - sens) > 1e-3 then
				UserInputService.MouseDeltaSensitivity = sens
			end
		end)
		-- close a finished spray
		if spray.n > 0 and os.clock() - spray.lastT > 0.35 and spray.lastT > 0 then
			spray.done = { n = spray.n, up = spray.p1 - spray.p0, right = -(spray.y1 - spray.y0) }
			spray.lastT = -10
			spray.n = 0
		end
		acc += dt
		if acc < 0.1 or not gui.Enabled then
			return
		end
		acc = 0
		local id = s.def and s.def.id
		title.Text = string.format("GUNPLAY LAB (G)  %s  preset %s", if id then string.upper(id) else "no weapon", if id then presetName[id] else "-")
		for key, l in valueLabels do
			l.Text = if id then fmt(getVal(id, key)) else "-"
		end
		for n, b in presetButtons do
			b.BackgroundColor3 = if id and presetName[id] == n then Color3.fromRGB(30, 120, 150) else Color3.fromRGB(40, 48, 64)
		end
		sensB.Text = if adsSensMatched then "ADS sens FOV" else "ADS sens 1:1"
		for key, fb in flagButtons do
			local on = id and mult[id][key]
			fb[1].Text = fb[2] .. (if on then ": on" else ": off")
			fb[1].BackgroundColor3 = if on then Color3.fromRGB(30, 120, 150) else Color3.fromRGB(40, 48, 64)
		end
		dotsB.Text = if dotsOn then "Dots on" else "Dots off"
		local accPct = if stats.shots > 0 then 100 * stats.hits / stats.shots else 0
		local sp = spray.done
		readout.Text = string.format(
			"shots %d  hits %d  acc %.0f%%  head %d  dmg %d\nelims %d  last TTK %s   fps %d\nlast spray %s",
			stats.shots, stats.hits, accPct, stats.head, stats.dmg, stats.kills,
			if stats.ttk then string.format("%.2fs", stats.ttk) else "-",
			math.floor(fpsAvg + 0.5),
			if sp then string.format("%d shots, net drift up %.2f deg, right %.2f deg", sp.n, sp.up, sp.right) else "-"
		)
	end)
end

-- MODELLED AIM for objective A/B comparisons (NOT a human, NOT a feel judgement): a delayed proportional tracker that
-- turns the camera toward a target point the way a mouse would (it rotates the camera before the camera update, like
-- mouse input), seeing the aim error `reaction` seconds late, with a turn-rate limit. With fire = true it holds the
-- trigger. Returns per-frame aim error stats while firing. target: Vector3 or a Model (aims at its Torso / Head).
local function targetPoint(target, head)
	if typeof(target) == "Vector3" then
		return target
	end
	local p = target and target.Parent and (target:FindFirstChild(if head then "Head" else "Torso") or target.PrimaryPart)
	return p and p.Position
end
local function angErr(cam: CFrame, point: Vector3)
	local rel = cam:PointToObjectSpace(point)
	-- yaw error (deg, + = target to the right), pitch error (deg, + = target above)
	return math.deg(math.atan2(rel.X, -rel.Z)), math.deg(math.atan2(rel.Y, math.sqrt(rel.X * rel.X + rel.Z * rel.Z)))
end
function Lab.Track(opts)
	local secs = opts.secs or 2
	local reaction = opts.reaction or 0.15
	local gain = opts.gain or 6
	local maxRate = opts.maxRate or 240
	local fire = opts.fire == true
	local hist = {}
	local errs = {}
	local t0 = os.clock()
	local done = false
	local s0 = { shots = stats.shots, hits = stats.hits, head = stats.head, dmg = stats.dmg, kills = stats.kills }
	Lab.ShotLog = {}
	RunService:BindToRenderStep("CC_GunLabTrack", Enum.RenderPriority.Camera.Value - 2, function(dt)
		local cam = workspace.CurrentCamera
		local pt = targetPoint(opts.target, opts.head)
		local now = os.clock()
		if not pt or now - t0 > secs then
			done = true
			return
		end
		local ey, ep = angErr(cam.CFrame, pt)
		table.insert(hist, { t = now, ey = ey, ep = ep })
		if fire then
			table.insert(errs, math.sqrt(ey * ey + ep * ep))
		end
		-- the error as seen `reaction` seconds ago
		local seen
		for i = #hist, 1, -1 do
			if now - hist[i].t >= reaction then
				seen = hist[i]
				break
			end
		end
		if seen and gain > 0 then
			local ry = math.clamp(seen.ey * gain, -maxRate, maxRate) * dt
			local rp = math.clamp(seen.ep * gain, -maxRate, maxRate) * dt
			-- never turn further than the CURRENT error (a mouse hand stops when it is on target)
			if math.sign(ry) == math.sign(ey) then
				ry = math.sign(ry) * math.min(math.abs(ry), math.abs(ey))
			end
			if math.sign(rp) == math.sign(ep) then
				rp = math.sign(rp) * math.min(math.abs(rp), math.abs(ep))
			end
			local pos = cam.CFrame.Position
			cam.CFrame = CFrame.Angles(0, math.rad(-ry), 0) * (cam.CFrame - pos) * CFrame.Angles(math.rad(rp), 0, 0) + pos
		end
	end)
	if fire and cc.Test then
		cc.Test("Trigger", true)
	end
	while not done do
		task.wait()
	end
	if fire and cc.Test then
		cc.Test("Trigger", false)
	end
	RunService:UnbindFromRenderStep("CC_GunLabTrack")
	local sum, sq, mx = 0, 0, 0
	for _, e in errs do
		sum += e
		sq += e * e
		mx = math.max(mx, e)
	end
	local n = math.max(1, #errs)
	return {
		frames = #errs, meanErr = sum / n, rmsErr = math.sqrt(sq / n), maxErr = mx,
		shots = stats.shots - s0.shots, hits = stats.hits - s0.hits, head = stats.head - s0.head, dmg = stats.dmg - s0.dmg, kills = stats.kills - s0.kills,
	}
end

-- camera angle samples (deg) for `secs` (first-shot kick / recovery curves); returns { t, p, y } per frame
function Lab.Sample(secs)
	local out = {}
	local t0 = os.clock()
	local conn = RunService.RenderStepped:Connect(function()
		local p, y = camAngles()
		table.insert(out, { t = os.clock() - t0, p = p, y = y })
	end)
	task.wait(secs)
	conn:Disconnect()
	return out
end

-- Studio test hooks (scripted checks only)
function Lab.Test(op: string, a, b)
	if op == "Preset" then
		setPreset(a, b)
		return presetName[a]
	elseif op == "Set" then
		local id = curId()
		setVal(id, a, b)
		return getVal(id, a)
	elseif op == "Get" then
		local id = curId()
		local out = {}
		for _, r in ROWS do
			if r[2] then
				out[r[1]] = getVal(id, r[1])
			end
		end
		out.adsSens = adsSensMatched
		out.compensate = mult[id].compensate
		out.recoverYaw = mult[id].recoverYaw
		out.refPattern = mult[id].pattern ~= nil
		out.preset = presetName[id]
		return out
	elseif op == "Stats" then
		return { stats = stats, spray = spray.done }
	elseif op == "StatsReset" then
		stats = { shots = 0, hits = 0, head = 0, dmg = 0, kills = 0, ttk = nil }
		table.clear(firstHit)
		spray.done = nil
		return true
	elseif op == "Coverage" then
		return VM and VM.Coverage(a, b)
	elseif op == "Panel" then
		gui.Enabled = a == true
		return gui.Enabled
	elseif op == "Sens" then
		adsSensMatched = a == true
		return adsSensMatched
	elseif op == "ClearDots" then
		clearDots()
		return true
	elseif op == "Print" then
		return printValues(curId())
	elseif op == "Track" then
		return Lab.Track(a)
	elseif op == "Sample" then
		return Lab.Sample(a)
	elseif op == "ShotLog" then
		return Lab.ShotLog
	elseif op == "ShotLogStart" then
		Lab.ShotLog = {}
		return true
	end
	return "unknown"
end

return Lab
