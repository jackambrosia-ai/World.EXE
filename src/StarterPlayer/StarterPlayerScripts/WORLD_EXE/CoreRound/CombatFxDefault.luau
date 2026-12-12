--!nonstrict
-- CombatFxDefault (Combat Polish v1, client). The Session 1 PLACEHOLDER presentation for every CombatFx hook: the same
-- pooled neon parts and pitched built-in sounds Class Combat v1 drew inline in CCClient, moved here unchanged so the
-- look and sound of the prototype are the same until Session 4 overrides a hook. Uses Fx only through its public API
-- (Fx.Play / Burst / Ring / Sound); Fx.luau itself is Session 4's module and is not edited.
local CoreRound = game:GetService("ReplicatedStorage"):WaitForChild("WORLD_EXE"):WaitForChild("CoreRound")
local ClassKit = require(CoreRound:WaitForChild("ClassKit"))
local CombatFx = require(script.Parent:WaitForChild("CombatFx"))

local D = {}

function D.Start(deps)
	local Fx = deps.fx
	local shake = deps.shake -- function(amount)
	local low = function()
		return Fx.Reduced
	end

	local function tracer(from: Vector3, to: Vector3, color: Color3, width: number)
		local dist = (to - from).Magnitude
		if dist < 0.5 then
			return
		end
		local mid = (from + to) / 2
		Fx.Play(Enum.PartType.Block, CFrame.lookAt(mid, to), color, Vector3.new(width, width, dist), Vector3.new(width * 0.3, width * 0.3, dist), 0.07, 0.2, 1)
	end

	local set = CombatFx.SetDefault

	---------------------------------------------------------------------------------------------------------- weapons
	set("weapon_fire", function(p)
		local def = ClassKit.Weapons[p.weapon]
		local col = def and def.fx.tracer or Color3.new(1, 1, 1)
		if p.own then
			if p.muzzle then
				local k = if p.fp then 0.18 else 1
				tracer(p.muzzle, p.to, col, if p.fp then 0.05 else 0.12)
				local f = (def and def.fx.flash or 0.6) * k
				Fx.Play(Enum.PartType.Ball, CFrame.new(p.muzzle), Color3.fromRGB(255, 230, 160), Vector3.one * 0.6 * f, Vector3.one * 1.2 * f, 0.05, 0.1, 1)
			end
			Fx.Sound("throw", nil, (def and def.fx.sound or 3) / 1.7)
		else
			tracer(p.muzzle, p.to, col, 0.1)
			Fx.Sound("throw", p.muzzle, (def and def.fx.sound or 3) / 1.7)
		end
	end)
	set("weapon_impact", function(p)
		if p.kind == "world" or p.kind == "muzzle_blocked" then
			Fx.Play(Enum.PartType.Ball, CFrame.new(p.pos), Color3.fromRGB(255, 240, 200), Vector3.one * 0.3, Vector3.one * 0.8, 0.12, 0.2, 1)
		end
	end)
	set("weapon_dry", function()
		Fx.Sound("empty")
	end)
	set("weapon_reload_start", function()
		Fx.Sound("reload")
	end)
	set("weapon_reload_end", function()
		Fx.Sound("reload", nil, 1.35)
	end)
	set("weapon_equip", function() end)
	set("weapon_ads", function() end)

	---------------------------------------------------------------------------------------------------------- hit feedback
	set("hit_confirm", function(p)
		if p.kill then
			Fx.Sound("kill")
		else
			Fx.Sound(if p.head then "hit_head" else "hit_body")
		end
	end)
	set("hit_blocked", function() end)
	set("hit_stun", function()
		Fx.Sound("zap")
	end)
	set("hurt", function() end)
	set("kill", function() end)

	---------------------------------------------------------------------------------------------------------- specializations
	set("ability_deny", function()
		Fx.Sound("deny")
	end)
	set("ability_ready", function(p)
		Fx.Sound("charge_max", nil, if p.slot == "spec" then 0.8 else 1.0)
	end)
	set("shockwave_windup", function(p)
		Fx.Ring(p.pos - Vector3.new(0, 2.8, 0), Vector3.new(0, 1, 0), Color3.fromRGB(120, 200, 255), 9, p.windup)
		Fx.Play(Enum.PartType.Ball, CFrame.new(p.pos), Color3.fromRGB(120, 200, 255), Vector3.one * 7, Vector3.one * 3, p.windup, 0.6, 0.9)
	end)
	-- Shockwave v2 orb: drawn from the server's start / direction / speed until its blast (or the range) ends it
	local orbs = {}
	set("shockwave_hold", function()
		Fx.Sound("charge_max", nil, 0.6)
	end)
	set("shockwave_orb", function(p)
		local col = if p.empowered then Color3.fromRGB(190, 140, 255) else Color3.fromRGB(120, 200, 255)
		local ball = Instance.new("Part")
		ball.Name = "ShockwaveOrb"
		ball.Shape = Enum.PartType.Ball
		ball.Size = Vector3.one * (if p.empowered then 2.2 else 1.8)
		ball.Material = Enum.Material.Neon
		ball.Color = col
		ball.Anchored, ball.CanCollide, ball.CanQuery, ball.CanTouch, ball.CastShadow = true, false, false, false, false
		ball.CFrame = CFrame.new(p.origin)
		ball.Parent = Fx.Folder()
		local light = Instance.new("PointLight")
		light.Color, light.Range, light.Brightness = col, 10, 2
		light.Parent = ball
		local t0 = os.clock()
		local orb = { ball = ball }
		orbs[p.id] = orb
		Fx.Sound("shockwave", p.origin, 1.4)
		orb.conn = game:GetService("RunService").RenderStepped:Connect(function()
			local dist = (os.clock() - t0) * p.speed
			if dist >= p.range or not ball.Parent then
				orb.conn:Disconnect()
				ball:Destroy()
				orbs[p.id] = nil
				return
			end
			ball.CFrame = CFrame.new(p.origin + p.dir * dist)
		end)
		task.delay(p.range / p.speed + 1, function()
			if orbs[p.id] == orb then
				orb.conn:Disconnect()
				ball:Destroy()
				orbs[p.id] = nil
			end
		end)
	end)
	set("shockwave_blast", function(p)
		local orb = orbs[p.id]
		if orb then
			orb.conn:Disconnect()
			orb.ball:Destroy()
			orbs[p.id] = nil
		end
		local col = if p.empowered then Color3.fromRGB(190, 140, 255) else Color3.fromRGB(140, 210, 255)
		Fx.Play(Enum.PartType.Ball, CFrame.new(p.pos), col, Vector3.one * 2, Vector3.one * p.radius * 2, 0.35, 0.45, 1, Enum.Material.ForceField)
		Fx.Ring(p.pos, Vector3.new(0, 1, 0), col, p.radius * 2, 0.4)
		Fx.Sound("shockwave", p.pos)
		if p.near and not low() then
			shake(0.5)
		end
	end)
	set("shockwave", function(p)
		Fx.Sound("shockwave", p.origin)
		local steps = if low() then 3 else 6
		for i = 1, steps do
			task.delay(p.travel * (i - 1) / steps, function()
				local dist = p.range * i / steps
				local pos = p.origin + p.dir * dist
				local width = 2 * dist * math.tan(math.rad(p.half)) + 3
				Fx.Play(Enum.PartType.Block, CFrame.lookAt(pos, pos + p.dir), Color3.fromRGB(140, 210, 255), Vector3.new(width, 5, 0.6), Vector3.new(width * 1.05, 6, 0.3), 0.18, 0.35, 1)
			end)
		end
	end)
	set("rampage_start", function()
		Fx.Sound("rampage", nil)
	end)
	set("slam_start", function()
		Fx.Sound("rampage", nil, 0.8)
	end)
	set("slam", function(p)
		Fx.Ring(p.pos + Vector3.new(0, 0.3, 0), Vector3.new(0, 1, 0), Color3.fromRGB(255, 170, 70), p.radius * 2, 0.4)
		Fx.Burst(p.pos, Color3.fromRGB(255, 200, 120), 5)
		Fx.Sound("boom", p.pos, 0.7)
		if p.near and not low() then
			shake(0.8)
		end
	end)

	---------------------------------------------------------------------------------------------------------- gadgets
	set("stun_beam", function(p)
		tracer(p.from, p.to, Color3.fromRGB(190, 120, 255), p.width)
		if p.burst then
			Fx.Burst(p.to, Color3.fromRGB(190, 120, 255), if p.own and p.width < 0.1 then 1.5 else 2.5)
		end
		Fx.Sound("zap", p.from)
	end)
	set("disrupted", function()
		Fx.Sound("zap")
	end)
	set("tracking_pulse", function(p)
		Fx.Play(Enum.PartType.Ball, CFrame.new(p.pos), Color3.fromRGB(80, 220, 160), Vector3.one * 2, Vector3.one * p.radius * 2, 0.6, 0.6, 1, Enum.Material.ForceField)
		Fx.Sound("pulse", p.pos)
	end)
	set("scanned", function()
		Fx.Sound("pulse")
	end)
	set("mine_trigger", function(p)
		Fx.Sound("beep", p.pos)
		Fx.Burst(p.pos, Color3.fromRGB(255, 60, 50), 1.5)
	end)
	set("jump_pad_launch", function(p)
		if p.pos then
			Fx.Ring(p.pos + Vector3.new(0, 0.4, 0), Vector3.new(0, 1, 0), Color3.fromRGB(120, 255, 160), 8, 0.3)
		end
		if p.own then
			Fx.Sound("pad")
		end
	end)
	set("rpg_launch", function(p)
		Fx.Sound("boom_small", p.pos, 1.4)
	end)
	set("gadget_gone", function(p)
		Fx.Burst(p.pos, Color3.fromRGB(180, 180, 180), 1)
	end)
	set("explosion", function(p)
		Fx.Play(Enum.PartType.Ball, CFrame.new(p.pos), Color3.fromRGB(255, 160, 60), Vector3.one * 2, Vector3.one * p.radius * 2, 0.35, 0.25, 1)
		Fx.Burst(p.pos, Color3.fromRGB(255, 220, 120), 4)
		Fx.Sound(if p.radius >= 12 then "boom" else "boom_small", p.pos)
		if p.near and not low() then
			shake(0.6)
		end
	end)

	---------------------------------------------------------------------------------------------------------- destruction
	-- v1 placeholder debris (client-only, budgeted). Session 4 replaces these two hooks with the material-specific system.
	local debrisLive = 0
	set("destruct_break", function(p)
		if not low() or debrisLive < 10 then
			local B = ClassKit.Breakable
			local n = math.min(if low() then 3 else B.DebrisPerBreak, B.DebrisBudget - debrisLive)
			for _ = 1, n do
				local cf = p.cf * CFrame.new((math.random() - 0.5) * p.size.X, (math.random() - 0.5) * p.size.Y, (math.random() - 0.5) * p.size.Z)
				local vel = Vector3.new(math.random() - 0.5, math.random() * 0.8, math.random() - 0.5) * 30
				local s = Vector3.new(0.6 + math.random() * 1.2, 0.5 + math.random(), 0.4 + math.random() * 0.6)
				Fx.Play(Enum.PartType.Block, cf, p.color, s, s * 0.6, B.DebrisSeconds * 0.3, 0, 1, Enum.Material.Concrete, vel)
				debrisLive += 1
				task.delay(B.DebrisSeconds * 0.3, function()
					debrisLive -= 1
				end)
			end
		end
		Fx.Burst(p.pos, Color3.fromRGB(200, 190, 170), 3)
		Fx.Sound("block", p.pos, 0.6)
	end)
	set("destruct_crack", function(p)
		Fx.Burst(p.pos, Color3.fromRGB(150, 140, 130), 1.5)
	end)

	---------------------------------------------------------------------------------------------------------- HUD cues
	set("ui_low_ammo", function()
		Fx.Sound("empty", nil, 0.7)
	end)
	set("ui_objective", function(p)
		Fx.Sound(if p.event == "upload_stolen" or p.event == "upload_contested" then "deny" else "beep", nil, if p.own then 1.0 else 0.8)
	end)
	set("ui_collapse", function()
		Fx.Sound("pulse", nil, 0.6)
	end)
end

return D
