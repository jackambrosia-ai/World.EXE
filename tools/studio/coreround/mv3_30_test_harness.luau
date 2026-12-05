--!nonstrict
-- Movement Foundation v3: scripted measurement harness for the MOVEMENT COURSE (client side, Studio Play only).
-- Injected as ReplicatedStorage.MV3_TestHarness for a test session and removed before the place is saved; it is never
-- part of the place. Usage (Studio MCP, Client datamodel):  local H = require(game.ReplicatedStorage.MV3_TestHarness)
-- Input is SCRIPTED (Humanoid:Move + the MoveFoundationClientTest hooks): these are objective measurements, not a
-- statement about how the movement feels.
local RS = game:GetService("RunService")
local plr = game.Players.LocalPlayer
local bf = plr.PlayerScripts:WaitForChild("MoveFoundationClientTest", 10)
local function T(...)
	return bf:Invoke(...)
end
pcall(function()
	game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
end)

local H = { T = T }
local L = Vector3.new(-250, 0, 700)
H.L = L
local X = Vector3.xAxis

local function ch()
	local c = plr.Character
	return c, c.Humanoid, c.HumanoidRootPart
end
H.ch = ch

local moveDir = nil
RS:BindToRenderStep("MV3TestMove", Enum.RenderPriority.Input.Value + 5, function()
	if moveDir then
		local _, hum = ch()
		hum:Move(moveDir, false)
	end
end)
RS.PreSimulation:Connect(function()
	if moveDir then
		local _, hum = ch()
		hum:Move(moveDir, false)
	end
end)
function H.move(d)
	moveDir = d
	if not d then
		local _, hum = ch()
		hum:Move(Vector3.zero, false)
	end
end
function H.face(dir)
	local cam = workspace.CurrentCamera
	for _ = 1, 4 do
		cam.CFrame = CFrame.lookAt(cam.CFrame.Position, cam.CFrame.Position + dir)
		RS.RenderStepped:Wait()
	end
end
function H.tp(pos, dir)
	local _, _, hrp = ch()
	H.move(nil)
	T("Sprint", false)
	T("Crouch", false)
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.CFrame = CFrame.lookAt(pos, pos + (dir or X))
	task.wait(0.5)
	hrp.AssemblyLinearVelocity = Vector3.zero
	H.face(dir or X)
	task.wait(0.4)
end
function H.class(c)
	T("Class", c, "K")
	task.wait(0.8)
	return T("State").class
end
function H.model(n) -- 3 = B (v3), 1 = A (legacy comparison)
	T("Dev", "Found_MoveModel", n)
	task.wait(0.5)
	return T("Move3").v3
end
function H.hs()
	local _, _, hrp = ch()
	local v = hrp.AssemblyLinearVelocity
	return Vector3.new(v.X, 0, v.Z).Magnitude
end
function H.feetY()
	local _, hum, hrp = ch()
	return hrp.Position.Y - hum.HipHeight - hrp.Size.Y / 2
end
function H.sliding()
	return T("State").owner == "slide"
end
function H.record(fn)
	local rows = {}
	local t0 = os.clock()
	local conn = RS.Heartbeat:Connect(function()
		local _, hum, hrp = ch()
		local v = hrp.AssemblyLinearVelocity
		table.insert(rows, { t = os.clock() - t0, x = hrp.Position.X, y = hrp.Position.Y, z = hrp.Position.Z, hs = Vector3.new(v.X, 0, v.Z).Magnitude, vy = v.Y })
	end)
	local ok, err = pcall(fn, rows, t0)
	conn:Disconnect()
	if not ok then
		warn(err)
		rows.err = tostring(err)
	end
	return rows
end
function H.waitX(x, timeout)
	local _, _, hrp = ch()
	local t = os.clock()
	while hrp.Position.X < x and os.clock() - t < (timeout or 12) do
		RS.Heartbeat:Wait()
	end
	return hrp.Position.X >= x
end
function H.waitGround(timeout)
	local _, hum = ch()
	local t = os.clock()
	task.wait(0.1)
	while os.clock() - t < (timeout or 5) do
		local st = hum:GetState()
		if st ~= Enum.HumanoidStateType.Freefall and st ~= Enum.HumanoidStateType.Jumping then
			return true
		end
		RS.Heartbeat:Wait()
	end
	return false
end
function H.fps(rows)
	return #rows / math.max(0.01, rows[#rows].t - rows[1].t)
end
function H.fmt(t)
	local o = {}
	for k, v in t do
		table.insert(o, k .. "=" .. (if typeof(v) == "number" then string.format("%.2f", v) else tostring(v)))
	end
	table.sort(o)
	return table.concat(o, " ")
end
function H.lastSlide(kind)
	local lg = T("Logs").slide
	for i = #lg, 1, -1 do
		if lg[i].kind == kind then
			return lg[i]
		end
	end
	return {}
end
local function arc(rows, y0, fromX)
	local apex, tUp, tDown, xDown = 0, nil, nil, nil
	for _, r in rows do
		if not fromX or r.x >= fromX - 1 then
			apex = math.max(apex, r.y - y0)
			if not tUp and r.y - y0 > 0.03 then
				tUp = r.t
			end
			if tUp and not tDown and r.t > tUp + 0.1 and r.y - y0 <= 0.03 then
				tDown = r.t
				xDown = r.x
			end
		end
	end
	return apex, (tDown or 0) - (tUp or 0), xDown
end

-- ---------------------------------------------------------------- jumps
function H.standJump()
	H.tp(Vector3.new(-440, 4, 580), X)
	local _, _, hrp = ch()
	local y0 = hrp.Position.Y
	local rows = H.record(function()
		task.wait(0.1)
		T("Jump")
		task.wait(0.3)
		H.waitGround(3)
		task.wait(0.15)
	end)
	local apex, air = arc(rows, y0)
	return { apex = apex, air = air, fps = H.fps(rows) }
end

function H.sprintJump()
	H.tp(Vector3.new(-440, 4, 580), X)
	local _, _, hrp = ch()
	local y0 = hrp.Position.Y
	local res = {}
	local rows = H.record(function()
		T("Sprint", true)
		H.move(X)
		H.waitX(-350.5)
		res.vTake = H.hs()
		res.xTake = hrp.Position.X
		T("Jump")
		task.wait(0.25)
		H.waitGround(3)
		res.vLand = H.hs()
		task.wait(0.5)
		H.move(nil)
		T("Sprint", false)
	end)
	local apex, air, xDown = arc(rows, y0, res.xTake)
	local top = 0
	for _, r in rows do
		if r.x < res.xTake then
			top = math.max(top, r.hs)
		end
	end
	for _, r in rows do
		if not res.t95 and r.hs >= 0.95 * top then
			res.t95 = r.t
		end
	end
	res.apex, res.air, res.dist, res.top, res.fps = apex, air, (xDown or hrp.Position.X) - res.xTake, top, H.fps(rows)
	res.xTake = nil
	return res
end

-- ---------------------------------------------------------------- slides (flat)
-- mode nil: hold until the slide ends by itself, then sprint recovery; "jump": jump 0.3 s into the slide
function H.slideFlat(mode)
	H.tp(Vector3.new(-440, 4, 540), X)
	local _, _, hrp = ch()
	local res = {}
	local y0 = hrp.Position.Y
	local rows = H.record(function()
		T("Sprint", true)
		H.move(X)
		H.waitX(-360)
		res.vBefore = H.hs()
		res.x0 = hrp.Position.X
		res.start = T("Crouch", true)
		local t0 = os.clock()
		if mode == "jump" then
			task.wait(0.3)
			res.vAtJump = H.hs()
			res.xJump = hrp.Position.X
			if T("Move3").slide then
				T("Jump")
			else
				game:GetService("VirtualInputManager"):SendKeyEvent(true, Enum.KeyCode.Space, false, game)
				task.wait()
				game:GetService("VirtualInputManager"):SendKeyEvent(false, Enum.KeyCode.Space, false, game)
			end
			T("Crouch", false)
			task.wait(0.3)
			H.waitGround(4)
			res.xLand = hrp.Position.X
			res.vLand = H.hs()
			task.wait(0.6)
		else
			while H.sliding() and os.clock() - t0 < 8 do
				task.wait()
			end
			res.secs = os.clock() - t0
			res.vEnd = H.hs()
			T("Crouch", false)
			local t1 = os.clock()
			while H.hs() < 0.95 * res.vBefore and os.clock() - t1 < 3 do
				task.wait()
			end
			res.recover = os.clock() - t1
			task.wait(0.3)
		end
		H.move(nil)
		T("Sprint", false)
	end)
	local e, s = H.lastSlide("slide_end"), H.lastSlide("slide")
	res.entry, res.boosted, res.how, res.dist, res.endSpeed = s.entry, s.boosted, e.how, e.dist, e.endSpeed
	local apex, maxVy, peak = 0, 0, 0
	for _, r in rows do
		if r.x >= res.x0 then
			apex = math.max(apex, r.y - y0)
			maxVy = math.max(maxVy, r.vy)
			peak = math.max(peak, r.hs)
		end
	end
	res.apex, res.maxVy, res.peakHs, res.fps = apex, maxVy, peak, H.fps(rows)
	if mode == "jump" then
		res.jumpDist = res.xLand - res.xJump
		res.xLand, res.xJump = nil, nil
	end
	local t0
	local prof = {}
	local nextT = 0
	for _, r in rows do
		if not t0 and r.x >= res.x0 then
			t0 = r.t
		end
		if t0 and r.t - t0 >= nextT and nextT <= 2.01 then
			table.insert(prof, string.format("%.1f", r.hs))
			nextT += 0.25
		end
	end
	res.profile = table.concat(prof, ",")
	res.x0 = nil
	return res
end

-- jump, hold slide in the air: the slide starts on landing
function H.jumpSlide()
	H.tp(Vector3.new(-440, 4, 540), X)
	local res = {}
	local n0 = #T("Logs").slide
	H.record(function()
		T("Sprint", true)
		H.move(X)
		H.waitX(-360)
		T("Jump")
		task.wait(0.2)
		res.press = T("Crouch", true)
		task.wait(0.2)
		H.waitGround(3)
		res.vLand = H.hs()
		task.wait(0.15)
		res.slideOnLand = H.sliding()
		local t0 = os.clock()
		while H.sliding() and os.clock() - t0 < 6 do
			task.wait()
		end
		T("Crouch", false)
		H.move(nil)
		T("Sprint", false)
	end)
	local s, e = H.lastSlide("slide"), H.lastSlide("slide_end")
	res.entry, res.from, res.boosted, res.secs, res.dist = s.entry, s.from, s.boosted, e.secs, e.dist
	return res
end

-- slide-hop chain: sprint + slide held, jump 0.25 s into every slide
function H.hopChain(n)
	H.tp(Vector3.new(-440, 4, 540), X)
	local _, _, hrp = ch()
	local entries, maxHs, maxVy = {}, 0, 0
	local rows = H.record(function()
		T("Sprint", true)
		H.move(X)
		H.waitX(-400)
		T("Crouch", true)
		local hops = 0
		local t0 = os.clock()
		while hops < n and os.clock() - t0 < 25 and hrp.Position.X < -70 do
			if H.sliding() then
				local s = H.lastSlide("slide")
				table.insert(entries, string.format("%.1f%s", s.entry or 0, if s.boosted then "*" else ""))
				task.wait(0.25)
				if H.sliding() then
					if T("Move3").slide then
						T("Jump")
					else
						game:GetService("VirtualInputManager"):SendKeyEvent(true, Enum.KeyCode.Space, false, game)
						task.wait()
						game:GetService("VirtualInputManager"):SendKeyEvent(false, Enum.KeyCode.Space, false, game)
					end
				end
				hops += 1
				task.wait(0.2)
			else
				RS.Heartbeat:Wait()
			end
		end
		task.wait(0.5)
		T("Crouch", false)
		H.move(nil)
		T("Sprint", false)
	end)
	for _, r in rows do
		maxHs = math.max(maxHs, r.hs)
		maxVy = math.max(maxVy, r.vy)
	end
	return { entries = table.concat(entries, " "), maxHs = maxHs, maxVy = maxVy, fps = H.fps(rows) }
end

-- slide spam: press / release slide every `gap` seconds while sprinting
function H.spam(gap, secs)
	H.tp(Vector3.new(-440, 4, 540), X)
	local _, _, hrp = ch()
	local maxHs, starts, boosts = 0, 0, 0
	local tStart = os.clock()
	local x0, tRun
	local rows = H.record(function()
		T("Sprint", true)
		H.move(X)
		H.waitX(-410)
		x0, tRun = hrp.Position.X, os.clock()
		while os.clock() - tRun < secs and hrp.Position.X < -70 do
			T("Crouch", true)
			task.wait(gap)
			T("Crouch", false)
			task.wait(gap)
		end
		tRun = os.clock() - tRun
		x0 = hrp.Position.X - x0
		H.move(nil)
		T("Sprint", false)
	end)
	for _, r in rows do
		maxHs = math.max(maxHs, r.hs)
	end
	for _, e in T("Logs").slide do
		if e.kind == "slide" and e.t >= tStart then
			starts += 1
			if e.boosted then
				boosts += 1
			end
		end
	end
	return { maxHs = maxHs, starts = starts, boosts = boosts, avgSpeed = x0 / tRun }
end

-- ---------------------------------------------------------------- ramps
function H.ramp(z, deg)
	local run = 16 / math.tan(math.rad(deg))
	H.tp(Vector3.new(L.X - 192, 20, L.Z + z), X)
	local _, _, hrp = ch()
	local res = {}
	local rows = H.record(function()
		T("Sprint", true)
		H.move(X)
		H.waitX(L.X - 166)
		res.start = T("Crouch", true)
		local t0 = os.clock()
		while H.sliding() and os.clock() - t0 < 10 do
			task.wait()
		end
		res.secs = os.clock() - t0
		T("Crouch", false)
		H.move(nil)
		T("Sprint", false)
		task.wait(0.3)
	end)
	local e = H.lastSlide("slide_end")
	res.how, res.peak, res.dist = e.how, e.peak, e.dist
	local bottomX = L.X - 160 + run
	local maxVy, peakHs = 0, 0
	for _, r in rows do
		if not res.vBottom and r.x >= bottomX then
			res.vBottom = r.hs
		end
		maxVy = math.max(maxVy, r.vy)
		peakHs = math.max(peakHs, r.hs)
	end
	res.maxVy, res.peakHs, res.flatAfter = maxVy, peakHs, hrp.Position.X - bottomX
	return res
end
function H.uphill(z)
	H.tp(Vector3.new(L.X - 40, 4, L.Z + z), X)
	local _, _, hrp = ch()
	local res = {}
	local y0 = hrp.Position.Y
	H.record(function()
		T("Sprint", true)
		H.move(X)
		H.waitX(L.X + 32)
		res.start = T("Crouch", true)
		local t0 = os.clock()
		while H.sliding() and os.clock() - t0 < 6 do
			task.wait()
		end
		res.secs = os.clock() - t0
		res.rise = hrp.Position.Y - y0
		T("Crouch", false)
		H.move(nil)
		T("Sprint", false)
	end)
	local e = H.lastSlide("slide_end")
	res.how, res.dist = e.how, e.dist
	return res
end

-- ---------------------------------------------------------------- low clearance + walls
local zLow = L.Z + 30
-- mode: "stand" | "slide" | "crouch"
function H.beam(bx, depth, mode)
	H.tp(Vector3.new(bx - 60, 4, zLow), X)
	local _, _, hrp = ch()
	local res = {}
	local rows = H.record(function()
		if mode == "crouch" then
			T("Crouch", true)
			H.move(X)
		else
			T("Sprint", true)
			H.move(X)
			if mode == "slide" then
				H.waitX(bx - 12)
				res.start = T("Crouch", true)
			end
		end
		local t0 = os.clock()
		while hrp.Position.X < bx + depth + 4 and os.clock() - t0 < (if mode == "crouch" then 12 else 5) do
			task.wait()
		end
		res.passed = hrp.Position.X >= bx + depth + 3
		res.x = hrp.Position.X - bx
		T("Crouch", false)
		H.move(nil)
		T("Sprint", false)
		task.wait(0.4)
	end)
	local maxVy = 0
	for _, r in rows do
		maxVy = math.max(maxVy, r.vy)
	end
	res.maxVy = maxVy
	return res
end
function H.tunnel()
	local bx = L.X + 30
	H.tp(Vector3.new(bx - 60, 4, zLow), X)
	local _, _, hrp = ch()
	local res = {}
	local y0 = hrp.Position.Y
	local rows = H.record(function()
		T("Sprint", true)
		H.move(X)
		H.waitX(bx - 14)
		res.start = T("Crouch", true)
		task.wait(0.9)
		T("Crouch", false)
		T("Sprint", false) -- released inside the tunnel
		task.wait(0.6)
		local m = T("Move3")
		res.insideX, res.crawl, res.low, res.headroom, res.vInside = hrp.Position.X - bx, m.crawl, m.low, m.headroom, H.hs()
		T("Jump")
		task.wait(0.3)
		res.yAfterJump = hrp.Position.Y - y0
		H.move(nil)
		task.wait(0.5)
		res.lowStopped, res.vStopped = T("Move3").low, H.hs()
		H.move(X)
		local t0 = os.clock()
		while hrp.Position.X < bx + 36 and os.clock() - t0 < 8 do
			task.wait()
		end
		res.outSecs = os.clock() - t0
		task.wait(0.4)
		local m3 = T("Move3")
		res.lowOutside, res.slideOutside, res.blockedJumps = m3.low, m3.slide, m3.lowStats.blockedJumps
		H.move(nil)
	end)
	local maxVy = 0
	for _, r in rows do
		maxVy = math.max(maxVy, r.vy)
	end
	res.maxVy = maxVy
	return res
end
-- slide into a wall whose west face is at bx; fromX = start
function H.wall(bx, fromX)
	H.tp(Vector3.new(fromX, 4, zLow), X)
	local _, _, hrp = ch()
	local res = {}
	local y0 = hrp.Position.Y
	local rows = H.record(function()
		T("Sprint", true)
		H.move(X)
		H.waitX(bx - 14)
		res.start = T("Crouch", true)
		task.wait(1.6)
		res.x = hrp.Position.X - bx
		res.z = hrp.Position.Z - zLow
		T("Crouch", false)
		H.move(nil)
		T("Sprint", false)
		task.wait(0.3)
	end)
	local maxVy, maxY = 0, 0
	for _, r in rows do
		maxVy = math.max(maxVy, r.vy)
		maxY = math.max(maxY, r.y - y0)
	end
	local e = H.lastSlide("slide_end")
	res.maxVy, res.maxRise, res.how, res.state = maxVy, maxY, e.how, T("State").humState
	return res
end

-- ---------------------------------------------------------------- ledges: highest top reached
-- mantle = false: auto-mantle off (a plain jump only); true: jump + mantle as in play
function H.ledges(mantle)
	T("Dev", "Vault_AutoMantle", if mantle then 1 else 0)
	task.wait(0.3)
	local heights = { 2, 3, 4, 5, 6, 7, 8, 10, 12 }
	local best, out = 0, {}
	for i, h in heights do
		local x = L.X - 190 + (i - 1) * 34
		H.tp(Vector3.new(x - 22, 4, L.Z + 80), X)
		local _, _, hrp = ch()
		T("Sprint", true)
		H.move(X)
		H.waitX(x - 5.5, 4)
		if mantle then
			game:GetService("VirtualInputManager"):SendKeyEvent(true, Enum.KeyCode.Space, false, game)
			task.wait(0.05)
			game:GetService("VirtualInputManager"):SendKeyEvent(false, Enum.KeyCode.Space, false, game)
		else
			T("Jump")
		end
		local t0 = os.clock()
		local ok = false
		while os.clock() - t0 < 2.2 do
			if H.feetY() >= h - 0.3 and hrp.Position.X > x + 1 then
				local _, hum = ch()
				local st = hum:GetState()
				if st == Enum.HumanoidStateType.Running or st == Enum.HumanoidStateType.Landed then
					ok = true
					break
				end
			end
			task.wait()
		end
		H.move(nil)
		T("Sprint", false)
		table.insert(out, h .. (if ok then "+" else "-"))
		if ok then
			best = math.max(best, h)
		elseif h > best + 3 then
			break
		end
	end
	T("Dev", "Vault_AutoMantle", 1)
	return { best = best, detail = table.concat(out, " ") }
end

-- drop off the 8-stud deck holding slide: slide on landing
function H.dropSlide()
	H.tp(Vector3.new(L.X - 190, 12, L.Z + 130), X)
	local _, _, hrp = ch()
	local res = {}
	local rows = H.record(function()
		T("Sprint", true)
		H.move(X)
		H.waitX(L.X - 152)
		res.press = T("Crouch", true)
		task.wait(0.3)
		H.waitGround(3)
		res.vLand = H.hs()
		task.wait(0.15)
		res.slideOnLand = H.sliding()
		local t0 = os.clock()
		while H.sliding() and os.clock() - t0 < 6 do
			task.wait()
		end
		T("Crouch", false)
		H.move(nil)
		T("Sprint", false)
	end)
	local minVy = 0
	for _, r in rows do
		minVy = math.min(minVy, r.vy)
	end
	local s, e = H.lastSlide("slide"), H.lastSlide("slide_end")
	res.entry, res.boosted, res.dist, res.fallSpeed = s.entry, s.boosted, e.dist, -minVy
	return res
end

return H
