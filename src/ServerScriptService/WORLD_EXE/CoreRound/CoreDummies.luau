--!strict
-- CoreDummies (Core Round Step 1, server): the yard's target dummies (built by cr_20_build_yard.luau).
-- Each dummy is a Model under Workspace.CoreRoundYard.Dummies with a HumanoidRootPart + Head (anchored parts)
-- and attributes:
--   CR_Dummy = true, CR_Team = "Orange" | "Cyan" | "" (dummies are targets for the other team)
--   CR_MoveA / CR_MoveB (Vector3) + CR_MoveSpeed (studs/s): patrols between A and B (moving target)
--   CR_ShieldFixedYaw (degrees): holds a permanent shield facing that yaw (shield test fixture)
-- A diagnostic BillboardGui "Diag" shows meter / stuns / last hit (server-updated text).

local CoreCombat = require(script.Parent:WaitForChild("CoreCombat"))

local CoreDummies = {}

type D = {
	model: Model,
	root: BasePart,
	a: Vector3?,
	b: Vector3?,
	speed: number,
	phase: number,
	label: TextLabel?,
	t: number?,
	dir: number?,
	flipAt: number?,
	k: number?,
}
local list: { D } = {}

function CoreDummies.Init()
	local yard = workspace:FindFirstChild("CoreRoundYard")
	local folder = yard and yard:FindFirstChild("Dummies")
	if not folder then
		warn("[CoreRound] no Workspace.CoreRoundYard.Dummies (build the yard first)")
		return
	end
	for _, m in folder:GetChildren() do
		if m:IsA("Model") and m:GetAttribute("CR_Dummy") == true then
			local root = m:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				CoreCombat.Register(m, nil)
				local a, b = m:GetAttribute("CR_MoveA"), m:GetAttribute("CR_MoveB")
				local diag = root:FindFirstChild("Diag")
				local label = diag and diag:FindFirstChildWhichIsA("TextLabel") :: TextLabel?
				table.insert(list, {
					model = m,
					root = root,
					a = if typeof(a) == "Vector3" then a else nil,
					b = if typeof(b) == "Vector3" then b else nil,
					speed = (m:GetAttribute("CR_MoveSpeed") :: number?) or 12,
					phase = 0,
					label = label,
				})
			end
		end
	end
end

function CoreDummies.Update(dt: number)
	local nowT = workspace:GetServerTimeNow()
	for _, d in list do
		local held = nowT < ((d.model:GetAttribute("CC_HeldUntil") :: number?) or 0) -- Nullifier hold: patrol paused
		if d.a and d.b and d.model.Parent and not held and d.model:GetAttribute("OC_Forced") ~= true then
			local live = d.model:GetAttribute("CR_MoveSpeed")
			if typeof(live) == "number" and live >= 0 and live < 200 then
				d.speed = live -- live-tunable (latency test: running-speed target)
			end
			local span = (d.b - d.a).Magnitude
			local pattern = d.model:GetAttribute("CR_MovePattern")
			if typeof(pattern) == "string" and span > 0.1 then
				-- v1.3 gunplay lab movers (test fixtures only; lab dummies carry CR_MovePattern):
				--   "strafe": A-B with deterministic direction changes every 0.35-1.25 s (ADAD-like)
				--   "hop":    A-B patrol plus a hop of CR_HopHeight (default 6) every CR_HopEvery s (default 1.3)
				--   "circle": circles A at radius |B - A|
				local tt = (d.t or 0) + dt
				d.t = tt
				local a, b = d.a :: Vector3, d.b :: Vector3
				local pos: Vector3, look: Vector3
				if pattern == "circle" then
					local ang = tt * d.speed / span
					pos = a + Vector3.new(math.cos(ang), 0, math.sin(ang)) * span
					look = (a - pos) * Vector3.new(1, 0, 1)
				else
					if pattern == "strafe" then
						local dir = d.dir or 1
						if tt >= (d.flipAt or 0.8) then
							local k = (d.k or 0) + 1
							d.k = k
							dir = -dir
							d.flipAt = tt + 0.35 + 0.9 * ((math.sin(k * 12.9898) * 43758.5453) % 1)
						end
						d.phase = math.clamp(d.phase + dir * d.speed * dt / span, 0, 1)
						if d.phase <= 0 then
							dir = 1
						elseif d.phase >= 1 then
							dir = -1
						end
						d.dir = dir
						pos = a:Lerp(b, d.phase)
					else
						d.phase = (d.phase + d.speed * dt / span) % 2
						pos = a:Lerp(b, if d.phase <= 1 then d.phase else 2 - d.phase)
					end
					if pattern == "hop" then
						local every = (d.model:GetAttribute("CR_HopEvery") :: number?) or 1.3
						local hgt = (d.model:GetAttribute("CR_HopHeight") :: number?) or 6
						local u = (tt % every) / every
						if u < 0.6 then
							local x = u / 0.6
							pos += Vector3.new(0, hgt * 4 * x * (1 - x), 0)
						end
					end
					local ab = (b - a).Unit
					look = Vector3.new(ab.Z, 0, -ab.X)
				end
				if look.Magnitude > 1e-3 then
					d.model:PivotTo(CFrame.lookAt(pos, pos + look.Unit))
				end
			elseif span > 0.1 then
				d.phase = (d.phase + d.speed * dt / span) % 2
				local f = if d.phase <= 1 then d.phase else 2 - d.phase
				local pos = d.a:Lerp(d.b, f)
				local dir = if d.phase <= 1 then (d.b - d.a).Unit else (d.a - d.b).Unit
				local look = Vector3.new(dir.Z, 0, -dir.X) -- face sideways to the path (a crossing target)
				d.model:PivotTo(CFrame.lookAt(pos, pos + look))
			end
		end
		if d.label then
			local m = d.model
			local meter = (m:GetAttribute("CR_Meter") :: number?) or 0
			local stuns = (m:GetAttribute("CR_Stuns") :: number?) or 0
			local last = (m:GetAttribute("CR_LastHit") :: string?) or "-"
			local stunned = workspace:GetServerTimeNow() < ((m:GetAttribute("CR_StunUntil") :: number?) or 0)
			local text = string.format("%s\nmeter %d  stuns %d  last %s%s", m.Name, meter, stuns, last, if stunned then "  STUNNED" else "")
			if d.label.Text ~= text then
				d.label.Text = text
			end
		end
	end
end

function CoreDummies.Find(name: string): Model?
	for _, d in list do
		if d.model.Name == name then
			return d.model
		end
	end
	return nil
end

function CoreDummies.List(): { Model }
	local out = {}
	for _, d in list do
		table.insert(out, d.model)
	end
	return out
end

return CoreDummies
