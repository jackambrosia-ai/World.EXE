--!nonstrict
-- Movement Foundation v3: builds the compact MOVEMENT COURSE (Workspace.MV3_Course) for the jump / slide revision.
-- Edit mode, Studio MCP or command bar, in the isolated test place only. Native anchored Parts, no assets.
-- Idempotent: destroys and rebuilds its own model; refuses if the site holds anything else.
-- Everything is measured in studs; signs also give metres at the WORLD.EXE scale (1 m = 3.4896 studs).
--
-- Lanes run west -> east (+X). Local origin L; the arrival pad is at the west end.
--   z -160  SPRINT / SLIDE lane        marks every 5 studs from the start line, numbers every 25
--   z -120  JUMP DISTANCE lane         take-off line, marks every 2 studs, numbers every 10
--   z  -70  RAMPS 15 degrees           deck 16 high -> down -> flat -> up -> deck
--   z  -20  RAMPS 25 degrees           the same, steeper
--   z   30  LOW CLEARANCE              beams with undersides at 4.8 / 5.2 / 6.0 studs, a 30-stud tunnel at 5.0,
--                                      then a head-on wall and an angled wall (slide collision)
--   z   80  LEDGES                     tops at 2 3 4 5 6 7 8 10 12 studs (jump / mantle reach)
--   z  130  DROP -> SLIDE              decks 4 and 8 high with a flat run-out (landing into a slide)
--   z  170  WALL-RUN wall + GRAPPLE tower + a small cover cluster (combat movement space)
-- Teleports (CC_Teleport pads): course <-> Class Test Yard, and a pad beside the movement-yard spawn.
local CollectionService = game:GetService("CollectionService")
assert(string.find(game.Name, "CoreRound", 1, true), "core round test place only")

local L = Vector3.new(-250, 0, 700)
local STUDS_PER_M = 3.4896
local C = {
	ground = Color3.fromRGB(58, 62, 70),
	lane = Color3.fromRGB(74, 80, 92),
	concrete = Color3.fromRGB(150, 152, 156),
	dark = Color3.fromRGB(24, 28, 36),
	line = Color3.fromRGB(255, 220, 90),
	minor = Color3.fromRGB(200, 205, 215),
	accent = Color3.fromRGB(90, 230, 160),
	beam = Color3.fromRGB(230, 120, 70),
	wall = Color3.fromRGB(110, 130, 170),
}
local count = 0

do
	local old = workspace:FindFirstChild("MV3_Course")
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = if old then { old } else {}
	for _, h in workspace:GetPartBoundsInBox(CFrame.new(L + Vector3.new(0, 40, 0)), Vector3.new(430, 100, 390), op) do
		if not h:IsA("Terrain") then
			error("refusing: site not empty, found " .. h:GetFullName())
		end
	end
	if old then
		old:Destroy()
	end
end

local course = Instance.new("Model")
course.Name = "MV3_Course"
course:SetAttribute("Version", "v3.0")

local function folder(name: string)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = course
	return f
end

local function part(parent, name, size, cf, color, material, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.Concrete
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props or {} do
		p[k] = v
	end
	p.Parent = parent
	count += 1
	return p
end

local function box(parent, name, x0, y0, z0, x1, y1, z1, color, material, props)
	local size = Vector3.new(math.abs(x1 - x0), math.abs(y1 - y0), math.abs(z1 - z0))
	return part(parent, name, size, CFrame.new(L + Vector3.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)), color or C.concrete, material, props)
end

-- ramp along X: from (xLow, y0) rising to (xHigh, y1); lane centre z, width w
local function ramp(parent, name, xLow, xHigh, z, w, y0, y1)
	local len = math.abs(xHigh - xLow)
	local h = y1 - y0
	local p = Instance.new("WedgePart")
	p.Name = name
	p.Anchored = true
	p.Size = Vector3.new(w, h, len)
	p.Color = C.concrete
	p.Material = Enum.Material.Concrete
	-- a WedgePart is full height at local +Z: turn local +Z to the high end
	local yaw = if xHigh > xLow then math.rad(90) else math.rad(-90)
	p.CFrame = CFrame.new(L + Vector3.new((xLow + xHigh) / 2, y0 + h / 2, z)) * CFrame.Angles(0, yaw, 0)
	p.Parent = parent
	count += 1
	return p
end

local function sign(parent, text: string, pos: Vector3, facing: Vector3, w: number?, hgt: number?)
	w = w or (#text * 0.9 + 2)
	hgt = hgt or 2.2
	local p = part(parent, "Sign", Vector3.new(w, hgt, 0.3), CFrame.lookAt(L + pos, L + pos + facing), C.dark, Enum.Material.SmoothPlastic, { CanCollide = false, CanQuery = false })
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.CanvasSize = Vector2.new(w * 40, hgt * 40)
	sg.Parent = p
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.TextColor3 = Color3.new(1, 1, 1)
	t.Font = Enum.Font.GothamBold
	t.TextScaled = true
	t.Text = text
	t.Parent = sg
	return p
end
local SOUTH = Vector3.new(0, 0, 1)
local WEST = Vector3.new(-1, 0, 0)
local function m(studs: number): string
	return string.format("%.1f st / %.2f m", studs, studs / STUDS_PER_M)
end
local function mark(parent, x, z, w, color, thick)
	return part(parent, "Mark", Vector3.new(thick or 0.25, 0.06, w), CFrame.new(L + Vector3.new(x, 0.03, z)), color, Enum.Material.Neon, { CanCollide = false, CanQuery = false })
end

------------------------------------------------------------------------------------------------ ground
local X0, X1, Z0, Z1 = -210, 210, -190, 190
part(course, "Ground", Vector3.new(X1 - X0, 2, Z1 - Z0), CFrame.new(L + Vector3.new(0, -1, 0)), C.ground, Enum.Material.Asphalt)
sign(course, "MOVEMENT COURSE v3  -  jump + slide revision   (F4: dev panel, switch 'A: old movement' to compare)", Vector3.new(-204, 9, 0), Vector3.new(1, 0, 0), 60, 2.6)
local arrival = part(course, "Arrival", Vector3.new(6, 0.06, 6), CFrame.new(L + Vector3.new(-200, 0.03, 0)), C.accent, Enum.Material.Neon, { CanCollide = false })

------------------------------------------------------------------------------------------------ sprint / slide lane
local A = folder("SprintSlide")
do
	local z = -160
	box(A, "Lane", -195, -0.02, z - 7, 200, 0.02, z + 7, C.lane, Enum.Material.SmoothPlastic, { CanCollide = false })
	sign(A, "SPRINT / SLIDE LANE  -  sprint from the green line, press slide at the yellow 0 line; marks every 5 studs", Vector3.new(-150, 3, z - 9), SOUTH, 62)
	mark(A, -190, z, 14, C.accent, 0.5).Name = "RunStart"
	local zero = -110 -- 80 studs of run-up
	for i = 0, 60 do
		local x = zero + i * 5
		local big = i % 5 == 0
		mark(A, x, z, if big then 14 else 8, if big then C.line else C.minor, if big then 0.4 else 0.15).Name = "S" .. (i * 5)
		if big then
			sign(A, tostring(i * 5), Vector3.new(x, 1.6, z - 8.5), SOUTH, 4, 1.8)
		end
	end
	A:SetAttribute("ZeroX", L.X + zero)
	A:SetAttribute("Z", L.Z + z)
end

------------------------------------------------------------------------------------------------ jump distance lane
local B = folder("JumpDistance")
do
	local z = -120
	box(B, "Lane", -195, -0.02, z - 7, 80, 0.02, z + 7, C.lane, Enum.Material.SmoothPlastic, { CanCollide = false })
	sign(B, "JUMP DISTANCE  -  jump at the yellow 0 line; marks every 2 studs", Vector3.new(-150, 3, z - 9), SOUTH, 40)
	mark(B, -190, z, 14, C.accent, 0.5).Name = "RunStart"
	local zero = -100
	for i = 0, 25 do
		local x = zero + i * 2
		local big = i % 5 == 0
		mark(B, x, z, if big then 14 else 8, if big then C.line else C.minor, if big then 0.4 else 0.12).Name = "J" .. (i * 2)
		if big then
			sign(B, tostring(i * 2), Vector3.new(x, 1.6, z - 8.5), SOUTH, 4, 1.8)
		end
	end
	B:SetAttribute("ZeroX", L.X + zero)
	B:SetAttribute("Z", L.Z + z)
end

------------------------------------------------------------------------------------------------ ramps
local function rampLane(name, z, deg)
	local f = folder(name)
	local H = 16
	local run = H / math.tan(math.rad(deg))
	sign(f, string.format("RAMPS %d deg  -  deck %s high: slide down, run out, slide / run up", deg, m(H)), Vector3.new(-150, H + 4, z - 9), SOUTH, 46)
	box(f, "DeckWest", -195, 0, z - 7, -160, H, z + 7)
	ramp(f, "Down", -160 + run, -160, z, 14, 0, H)
	box(f, "Flat", -160 + run, -0.02, z - 7, 40, 0.02, z + 7, C.lane, Enum.Material.SmoothPlastic, { CanCollide = false })
	ramp(f, "Up", 40, 40 + run, z, 14, 0, H)
	box(f, "DeckEast", 40 + run, 0, z - 7, 40 + run + 30, H, z + 7)
	-- ladder back up to the west deck
	local st = Instance.new("TrussPart")
	st.Name = "Ladder"
	st.Anchored = true
	st.Size = Vector3.new(2, H + 2, 2)
	st.CFrame = CFrame.new(L + Vector3.new(-196, (H + 2) / 2, z))
	st.Parent = f
	count += 1
	f:SetAttribute("Degrees", deg)
	f:SetAttribute("Run", run)
	f:SetAttribute("Z", L.Z + z)
	return f
end
rampLane("Ramps15", -70, 15)
rampLane("Ramps25", -20, 25)

------------------------------------------------------------------------------------------------ low clearance
local D = folder("LowClearance")
do
	local z = 30
	box(D, "Lane", -195, -0.02, z - 7, 200, 0.02, z + 7, C.lane, Enum.Material.SmoothPlastic, { CanCollide = false })
	sign(D, "LOW CLEARANCE  -  standing body 5.7, sliding / crouched body 4.4 studs. Slide or crouch under the beams", Vector3.new(-150, 9, z - 9), SOUTH, 60)
	local function beam(name, x, under, depth)
		box(D, name, x, under, z - 7, x + depth, under + 2.5, z + 7, C.beam, Enum.Material.Metal)
		box(D, name .. "_PostN", x, 0, z - 8, x + depth, under + 2.5, z - 7, C.dark)
		box(D, name .. "_PostS", x, 0, z + 7, x + depth, under + 2.5, z + 8, C.dark)
		sign(D, string.format("underside %s", m(under)), Vector3.new(x - 0.3, under + 1.25, z), WEST, 9, 1.6)
	end
	beam("Beam48", -120, 4.8, 6)
	beam("Beam52", -70, 5.2, 6)
	beam("Beam60", -20, 6.0, 6)
	beam("Tunnel50", 30, 5.0, 30)
	-- slide collision: a head-on wall and an angled wall
	box(D, "WallHeadOn", 150, 0, z - 7, 152, 10, z + 7, C.wall)
	sign(D, "HEAD-ON WALL", Vector3.new(149.6, 6, z), WEST, 12, 1.8)
	part(D, "WallAngled", Vector3.new(2, 10, 26), CFrame.new(L + Vector3.new(84, 5, z)) * CFrame.Angles(0, math.rad(55), 0), C.wall)
	D:SetAttribute("Z", L.Z + z)
end

------------------------------------------------------------------------------------------------ ledges
local E = folder("Ledges")
do
	local z = 80
	sign(E, "LEDGES  -  tops in studs / metres. Ordinary jump apex is ~4.1 studs; higher tops need a mantle (auto while pushing in)", Vector3.new(-90, 16, z - 12), SOUTH, 66)
	local heights = { 2, 3, 4, 5, 6, 7, 8, 10, 12 }
	for i, h in heights do
		local x = -190 + (i - 1) * 34
		box(E, "Ledge" .. h, x, 0, z - 8, x + 16, h, z + 8, C.concrete)
		sign(E, m(h), Vector3.new(x + 8, h + 1.6, z - 8.2), -SOUTH, 9, 1.6)
		sign(E, m(h), Vector3.new(x - 0.2, math.max(1.2, h - 1.2), z), WEST, 9, 1.6)
	end
	E:SetAttribute("Z", L.Z + z)
end

------------------------------------------------------------------------------------------------ drop -> slide
local F = folder("DropSlide")
do
	local z = 130
	box(F, "Lane", -195, -0.02, z - 7, 100, 0.02, z + 7, C.lane, Enum.Material.SmoothPlastic, { CanCollide = false })
	sign(F, "DROP -> SLIDE  -  sprint off the deck holding slide: the slide starts on landing", Vector3.new(-120, 12, z - 9), SOUTH, 50)
	box(F, "Deck8", -195, 0, z - 7, -150, 8, z + 7)
	local lad = Instance.new("TrussPart")
	lad.Name = "Ladder"
	lad.Anchored = true
	lad.Size = Vector3.new(2, 10, 2)
	lad.CFrame = CFrame.new(L + Vector3.new(-196, 5, z))
	lad.Parent = F
	count += 1
	box(F, "Deck4", 0, 0, z - 7, 30, 4, z + 7)
	ramp(F, "Deck4Ramp", -16, 0, z, 14, 0, 4)
	F:SetAttribute("Z", L.Z + z)
end

------------------------------------------------------------------------------------------------ wall-run, grapple, cover
local G = folder("WallGrappleCover")
do
	box(G, "WallRunWall", -120, 0, 182, -30, 26, 184, C.wall)
	sign(G, "WALL-RUN WALL  (dev panel: Wall-run on)", Vector3.new(-75, 4, 181.6), -SOUTH, 26)
	box(G, "GrappleTower", 60, 0, 160, 72, 44, 172, C.concrete)
	box(G, "GrappleDeck", 54, 44, 154, 78, 45, 178, C.dark)
	sign(G, "GRAPPLE TOWER 44", Vector3.new(66, 20, 159.6), -SOUTH, 14)
	-- cover cluster (combat movement space): low walls to slide behind, crates to jump on
	box(G, "CoverLowA", 120, 0, 110, 136, 3.6, 112, C.wall)
	box(G, "CoverLowB", 150, 0, 130, 152, 3.6, 146, C.wall)
	box(G, "CoverHighA", 170, 0, 110, 172, 7, 124, C.wall)
	box(G, "Crate4", 130, 0, 140, 138, 4, 148, C.concrete)
	box(G, "Crate7", 160, 0, 150, 172, 7, 162, C.concrete)
	box(G, "Crate2", 144, 0, 112, 150, 2, 118, C.concrete)
	sign(G, "COVER CLUSTER  (weapons: Class Test Yard pad)", Vector3.new(150, 9, 108), -SOUTH, 30)
end

------------------------------------------------------------------------------------------------ teleports
local tp = folder("Teleports")
local back = part(tp, "TP_ToClassYard", Vector3.new(8, 0.4, 8), CFrame.new(L + Vector3.new(-200, 0.2, 14)), Color3.fromRGB(120, 200, 255), Enum.Material.Neon, { CanCollide = false })
sign(tp, "TO CLASS TEST YARD", Vector3.new(-200, 4, 19), -SOUTH, 10)
back:SetAttribute("CC_To", Vector3.new(800, 4, 234))
CollectionService:AddTag(back, "CC_Teleport")
local toYard = part(tp, "TP_ToMoveYard", Vector3.new(8, 0.4, 8), CFrame.new(L + Vector3.new(-200, 0.2, -14)), Color3.fromRGB(200, 160, 255), Enum.Material.Neon, { CanCollide = false })
sign(tp, "TO MOVEMENT YARD", Vector3.new(-200, 4, -19), SOUTH, 10)
toYard:SetAttribute("CC_To", Vector3.new(0, 4, 12))
CollectionService:AddTag(toYard, "CC_Teleport")

local target = L + Vector3.new(-200, 4, 0)
local function padAt(name: string, pos: Vector3, parent: Instance, signFacing: Vector3)
	local old = parent:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local oldS = parent:FindFirstChild(name .. "_Sign")
	if oldS then
		oldS:Destroy()
	end
	local to = Instance.new("Part")
	to.Name = name
	to.Anchored, to.CanCollide = true, false
	to.Size = Vector3.new(8, 0.4, 8)
	to.CFrame = CFrame.new(pos)
	to.Color = C.accent
	to.Material = Enum.Material.Neon
	to:SetAttribute("CC_To", target)
	CollectionService:AddTag(to, "CC_Teleport")
	to.Parent = parent
	local s = sign(parent, "TO MOVEMENT COURSE v3", pos + Vector3.new(0, 3.8, 0) + signFacing * -4 - L, signFacing, 12)
	s.Name = name .. "_Sign"
	count -= 1
end
local cy = workspace:FindFirstChild("ClassYard")
local cyTp = cy and cy:FindFirstChild("Teleports")
if cyTp then
	padAt("TP_ToMoveCourse", Vector3.new(816, 0.2, 240), cyTp, SOUTH)
end
local my = workspace:FindFirstChild("MoveYard")
if my then
	padAt("TP_ToMoveCourse", Vector3.new(14, 0.2, 14), my, SOUTH)
end

course.Parent = workspace
return { parts = count, arrival = arrival.Position, classYardPad = cyTp ~= nil, moveYardPad = my ~= nil }
