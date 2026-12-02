--!nocheck
-- WORLD.EXE Studio Lobby v1 - environment builder (Edit-time tool, NOT run in game).
-- Rebuilds Workspace.Lobby.Env from the v5e export served by tools/serve.js (127.0.0.1:8794).
-- Usage from the command bar / MCP:  require(game.ServerStorage.LobbyTools.LobbyBuilder).run("setup")
--   steps: "setup", "chunk" (arg i), "decals", "city", "finish"
-- Every Studio-side rule lives here (named, counted) so a rebuild reproduces the place exactly.
local HttpService = game:GetService("HttpService")
local MaterialService = game:GetService("MaterialService")
local Lighting = game:GetService("Lighting")

local M = {}
M.URL = "http://127.0.0.1:8794"
M.S = 3.4896 -- studs per metre (owner scale basis)
M.CAM_POS = Vector3.new(2.2682, 5.4089, -0.8724) -- v5e CAM_01 (Roblox space)
-- R13 (owner 2026-12-02): "backdrop" = the 3D city is replaced by a v5e city-only render on a far card (same look, a
-- fraction of the cost); "3d" = the earlier part city (kept for comparison)
M.CITY_MODE = "backdrop"
M.BACKDROP = {yawDeg = 16.9, hfovDeg = 90, distance = 400} -- must match tools/render_city_backdrop.py
M.DECAL_MIRROR = false
M.DECAL_KEEP_U = false

local IDS = {
	concrete = "rbxassetid://123197735375106", cushion = "rbxassetid://125371605444710",
	quilt = "rbxassetid://132691437371628", bedding = "rbxassetid://89314599878667",
	plastic = "rbxassetid://109080075261439", metal_black = "rbxassetid://101411818765496",
	metal_olive = "rbxassetid://93894073362432", metal_scuffed = "rbxassetid://78440046942000",
	metal_teal = "rbxassetid://103831101377507", atlas = "rbxassetid://121709455976671",
	facade = "rbxassetid://90790172005978", skyline = "rbxassetid://99031691415889",
	rain = "rbxassetid://111799712586974", facade_dense = "rbxassetid://80351622606630",
	backdrop_L = "rbxassetid://102847996719668", backdrop_R = "rbxassetid://121708709704288", -- skyline scene (across the skyline)
}
M.IDS = IDS
-- decal atlas rects (tools/prepare_textures.ps1 -> lobby_atlas_decals.json), pixels in the 1024 atlas
local ATLAS = {
	signs = {0, 0, 512, 512}, poster_halo = {512, 0, 256, 352}, poster_amber = {768, 0, 256, 384},
	poster_pulp = {512, 388, 224, 300}, poster_card = {740, 388, 128, 192}, sign_ring = {872, 388, 128, 128},
	screen_comms = {0, 516, 256, 256}, screen_chart = {260, 700, 512, 192},
}

local function c3(t, k) k = k or 1 return Color3.new(math.clamp(t[1] * k, 0, 1), math.clamp(t[2] * k, 0, 1), math.clamp(t[3] * k, 0, 1)) end
local function srgb(t) -- Blender linear tint -> display colour
	local function f(x) x = math.max(0, x) return x <= 0.0031308 and x * 12.92 or 1.055 * x ^ (1 / 2.4) - 0.055 end
	return Color3.new(math.clamp(f(t[1]), 0, 1), math.clamp(f(t[2]), 0, 1), math.clamp(f(t[3]), 0, 1))
end

-- Blender material -> Roblox look. tile = Blender mapping scale (repeats per metre) -> StudsPerTile = S / scale
local MATS = {
	PSX_Concrete_Teal_Wall = {tex = "concrete", base = Enum.Material.Concrete, scale = 0.4167, tint = {0.26, 0.43, 0.42}},
	PSX_Concrete_Pod = {tex = "concrete", base = Enum.Material.Concrete, scale = 0.5556, tint = {0.44, 0.46, 0.40}},
	PSX_Floor_Dark_Teal = {tex = "concrete", base = Enum.Material.Concrete, scale = 0.7143, tint = {0.13, 0.19, 0.19}},
	PSX_Ceiling_Dark_Teal = {tex = "concrete", base = Enum.Material.Concrete, scale = 0.3333, tint = {0.13, 0.19, 0.19}},
	PSX_Blanket_Teal = {tex = "cushion", base = Enum.Material.Fabric, scale = 1.6667, tint = {0.42, 0.72, 0.68}},
	PSX_Quilt_Tufted = {tex = "quilt", base = Enum.Material.Fabric, scale = 2.2222},
	PSX_Pillow_Grey = {tex = "bedding", base = Enum.Material.Fabric, scale = 1.1111, tint = {0.5, 0.56, 0.56}},
	PSX_Desk_Black = {tex = "plastic", base = Enum.Material.Plastic, scale = 1.6667},
	PSX_Plastic_Dark = {tex = "plastic", base = Enum.Material.Plastic, scale = 2.0},
	PSX_Metal_Black = {tex = "metal_black", base = Enum.Material.Metal, scale = 1.6667},
	PSX_Metal_Dark_Teal = {tex = "metal_black", base = Enum.Material.Metal, scale = 1.6667, tint = {0.62, 0.9, 0.9}},
	PSX_Metal_Olive = {tex = "metal_olive", base = Enum.Material.Metal, scale = 1.4286},
	PSX_Clamp_Yellow = {tex = "metal_olive", base = Enum.Material.Metal, scale = 1.4286, tint = {1.7, 1.3, 0.45}},
	PSX_Metal_Scuffed = {tex = "metal_scuffed", base = Enum.Material.Metal, scale = 1.25},
	PSX_Metal_Teal = {tex = "metal_teal", base = Enum.Material.Metal, scale = 1.1111},
	PSX_Repair_Tape = {solid = Color3.fromRGB(150, 140, 110), base = Enum.Material.SmoothPlastic},
	PSX_Poster = {solid = Color3.fromRGB(70, 90, 95), base = Enum.Material.SmoothPlastic},
	PSX_Glass_Rain_Soft = {glass = true},
	PSX_City_Facade_Sparse = {facade = true},
	PSX_City_Street_Glow = {neon = {1.0, 0.45, 0.12}, k = 0.35},
	-- emissive (Neon) - colour scaled so Roblox neon bloom roughly matches the v5e strength order
	Fixture_LED_Cyan = {neon = {0.12, 0.95, 0.88}, k = 0.62}, -- v5e strips read thinner/softer than Roblox neon
	Fixture_LED_Amber = {neon = {1.0, 0.48, 0.1}, k = 0.9},
	LED_Red = {neon = {1.0, 0.1, 0.08}, k = 0.9},
	City_Panel_Amber = {neon = {1.0, 0.66, 0.42}, k = 0.72}, -- v5e reads peach-white after AgX, not red
	City_Panel_Cyan = {neon = {0.45, 0.9, 1.0}, k = 0.72},
	City_Tower_Crown = {neon = {0.15, 0.75, 1.0}, k = 0.6},
	City_Tower_Stripe = {neon = {0.45, 0.75, 1.0}, k = 0.6},
	VR_Mount_Status = {neon = {1.0, 0.55, 0.12}, k = 0.9},
	VR_Visor_Glow = {neon = {0.25, 0.9, 1.0}, k = 0.5},
}
M.MATS = MATS

local function get(path)
	return HttpService:JSONDecode(HttpService:GetAsync(M.URL .. path, true))
end

local function variantName(mname) return "Lobby_" .. mname end

local function ensureVariants()
	for mname, d in pairs(MATS) do
		if d.tex then
			local v = MaterialService:FindFirstChild(variantName(mname)) or Instance.new("MaterialVariant")
			v.Name = variantName(mname)
			v.BaseMaterial = d.base
			v.ColorMapContent = Content.fromUri(IDS[d.tex])
			v.StudsPerTile = M.S / d.scale
			v.Parent = MaterialService
		end
	end
end

function M.applyMat(p, mname)
	local d = MATS[mname]
	if not d then
		p.Material = Enum.Material.SmoothPlastic; p.Color = Color3.fromRGB(40, 48, 52)
		p:SetAttribute("UnmappedMaterial", mname)
		return
	end
	if d.tex then
		p.Material = d.base
		p.MaterialVariant = variantName(mname)
		p.Color = d.tint and srgb(d.tint) or Color3.new(1, 1, 1)
	elseif d.neon then
		p.Material = Enum.Material.Neon; p.Color = c3(d.neon, d.k)
	elseif d.glass then
		-- R8: NOT Material.Glass - Roblox hides transparent surfaces (SurfaceGuis, decals) behind Glass, which blacked out the city
		p.Material = Enum.Material.SmoothPlastic; p.Color = Color3.fromRGB(70, 110, 120); p.Transparency = 0.93
		local tx = Instance.new("Texture"); tx.Texture = IDS.rain; tx.Face = Enum.NormalId.Front; tx.StudsPerTileU = 2.5; tx.StudsPerTileV = 2.5; tx.Transparency = 0.55; tx.Parent = p
		local tx2 = tx:Clone(); tx2.Face = Enum.NormalId.Back; tx2.Parent = p
	elseif d.facade then
		p.Material = Enum.Material.SmoothPlastic; p.Color = Color3.fromRGB(8, 11, 14)
	elseif d.solid then
		p.Material = d.base; p.Color = d.solid
	end
end

local function folder(parent, name)
	local f = parent:FindFirstChild(name)
	if not f then f = Instance.new("Folder"); f.Name = name; f.Parent = parent end
	return f
end
M.folder = folder

local function cfOf(t)
	return CFrame.fromMatrix(Vector3.new(t[1], t[2], t[3]), Vector3.new(t[4], t[5], t[6]), Vector3.new(t[7], t[8], t[9]), Vector3.new(t[10], t[11], t[12]))
end
M.cfOf = cfOf

local COLLIDE = {Floor = true, Wall_Back = true, Wall_Left = true, Wall_Far_L = true, Wall_Far_L2 = true, Wall_Far_R = true,
	Wall_Right_Sill = true, Desk_Top = true, Ceiling = true}

function M.setup()
	local lobby = folder(workspace, "Lobby")
	local env = lobby:FindFirstChild("Env")
	if env then env:Destroy() end
	local vrOld = lobby:FindFirstChild("VR")
	if vrOld then vrOld:Destroy() end
	env = folder(lobby, "Env")
	for _, g in ipairs({"Architecture", "Furniture", "Workstation", "VRMechanism", "ExteriorCity", "Decals"}) do folder(env, g) end
	ensureVariants()
	return "setup ok"
end

function M.chunk(i)
	local env = workspace.Lobby.Env
	local recs = get("/geom/chunk?i=" .. i)
	local stage = Instance.new("Folder")
	local n = 0
	local made = {}
	for _, r in ipairs(recs) do
		if M.CITY_MODE == "backdrop" and r.g == "ExteriorCity" then continue end
		local p
		if r.c == "WedgePart" then p = Instance.new("WedgePart") else p = Instance.new("Part") end
		if r.shape == "Cylinder" then p.Shape = Enum.PartType.Cylinder end
		p.Name = r.n
		p.Anchored = true
		p.Size = Vector3.new(math.max(r.s[1], 0.001), math.max(r.s[2], 0.001), math.max(r.s[3], 0.001))
		p.CFrame = cfOf(r.cf)
		p.TopSurface = Enum.SurfaceType.Smooth; p.BottomSurface = Enum.SurfaceType.Smooth
		p.CanCollide = COLLIDE[r.n] == true
		p.CanTouch = false
		p.CanQuery = r.g ~= "ExteriorCity"
		p.CastShadow = r.g ~= "ExteriorCity"
		M.applyMat(p, r.m)
		p:SetAttribute("SrcMat", r.m)
		p.Parent = stage
		made[#made + 1] = {p, r.g}
		n += 1
	end
	for _, pr in ipairs(made) do pr[1].Parent = env[pr[2]] or env end
	stage:Destroy()
	return ("chunk %d: %d parts"):format(i, n)
end

-- R5 decals: plate + SurfaceGui (Front face toward the viewer) showing the atlas slice
local DECAL_SRC = {
	PSX_Poster_poster_halo = {"poster_halo", 1, 0}, PSX_Poster_poster_card = {"poster_card", 1, 0},
	PSX_Poster_poster_pulp = {"poster_pulp", 1, 0}, PSX_Lightbox_Amber = {"poster_amber", 0, 1.25},
	PSX_WS_screen_chart = {"screen_chart", 0, 1.35}, PSX_WS_screen_comms = {"screen_comms", 0, 1.3},
	PSX_City_Signs_Far = {"signs", 0, 2.2}, PSX_City_Ring_Emblem = {"sign_ring", 0, 2.6},
	PSX_Skyline_Card_Cold = {"skyline", 0, 1.1},
}
function M.decals()
	local env = workspace.Lobby.Env
	local out = folder(env, "Decals")
	out:ClearAllChildren()
	local recs = get("/geom/decals")
	local n = 0
	local cam = M.CAM_POS
	for _, d in ipairs(recs) do
		if M.CITY_MODE == "backdrop" and d.g == "ExteriorCity" then continue end
		local src = DECAL_SRC[d.m]
		if src then
			local nrm = Vector3.new(d.nrm[1], d.nrm[2], d.nrm[3])
			local V = Vector3.new(d.v[1], d.v[2], d.v[3])
			local U = Vector3.new(d.u[1], d.u[2], d.u[3])
			-- R5b: Blender renders planes double-sided; face the image toward the lobby camera
			local flipped = nrm:Dot(cam - Vector3.new(d.c[1], d.c[2], d.c[3])) < 0
			if flipped then nrm = -nrm end
			local Z = -nrm
			local X = V:Cross(Z)
			if M.DECAL_MIRROR then X = -X end
			if X:Dot(U) < 0 and M.DECAL_KEEP_U then X = -X end
			local p = Instance.new("Part")
			p.Name = d.n; p.Anchored = true; p.CanCollide = false; p.CanTouch = false; p.CanQuery = false
			p.CastShadow = false
			p.Size = Vector3.new(d.w, d.h, 0.04)
			-- front face 0.036 off the surface (exported plates are centred on it, +-0.025)
			p.CFrame = CFrame.fromMatrix(Vector3.new(d.c[1], d.c[2], d.c[3]) + nrm * 0.016, X, V, Z)
			p.Material = Enum.Material.SmoothPlastic; p.Color = Color3.fromRGB(8, 10, 12)
			p:SetAttribute("SrcMat", d.m)
			local sg = Instance.new("SurfaceGui")
			sg.Face = Enum.NormalId.Front
			sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			sg.PixelsPerStud = d.w > 50 and 2 or 60
			sg.MaxDistance = 6000
			if d.w > 1000 then sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize; sg.CanvasSize = Vector2.new(2048, 77) end -- huge skyline card: canvas cap
			sg.LightInfluence = src[2]
			sg.Brightness = src[3] > 0 and src[3] or 1
			sg.ZOffset = 0
			sg.Parent = p
			local img = Instance.new("ImageLabel")
			img.Size = UDim2.fromScale(1, 1)
			img.BackgroundTransparency = 1
			img.ResampleMode = Enum.ResamplerMode.Pixelated
			if src[1] == "skyline" then
				img.Image = IDS.skyline
				p.Transparency = 1
			else
				img.Image = IDS.atlas
				local a = ATLAS[src[1]]
				local u0, v0, u1, v1 = d.uv[1], d.uv[2], d.uv[3], d.uv[4]
				img.ImageRectOffset = Vector2.new(a[1] + u0 * a[3], a[2] + (1 - v1) * a[4])
				img.ImageRectSize = Vector2.new((u1 - u0) * a[3], (v1 - v0) * a[4])
				if src[2] == 0 and d.g == "ExteriorCity" then p.Transparency = 1 end
			end
			img.Parent = sg
			p.Parent = out
			n += 1
		end
	end
	return "decals: " .. n
end

-- city facades: lit-window SurfaceGuis on the faces that look toward the lobby camera (R7)
function M.city(camPos)
	if M.CITY_MODE == "backdrop" then return M.backdrop() end
	camPos = camPos or Vector3.new(2.27, 5.41, -0.87)
	local n = 0
	for _, p in ipairs(workspace.Lobby.Env.ExteriorCity:GetChildren()) do
		if p:IsA("BasePart") and p:GetAttribute("SrcMat") == "PSX_City_Facade_Sparse" then
			for _, sg in ipairs(p:GetChildren()) do if sg:IsA("SurfaceGui") then sg:Destroy() end end
			for _, face in ipairs({Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right}) do
				local nW = p.CFrame:VectorToWorldSpace(Vector3.FromNormalId(face))
				local toCam = (camPos - p.Position)
				if nW:Dot(toCam.Unit) > 0.05 and math.abs(nW.Y) < 0.5 then
					local sg = Instance.new("SurfaceGui")
					sg.Face = face
					sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
					sg.PixelsPerStud = 2
					sg.MaxDistance = 6000
					sg.LightInfluence = 0
					sg.Brightness = 1.6
					local img = Instance.new("ImageLabel")
					img.Size = UDim2.fromScale(1, 1); img.BackgroundTransparency = 1
					img.Image = IDS.facade_dense; img.ScaleType = Enum.ScaleType.Tile -- R7b: dense windows survive distance filtering
					img.TileSize = UDim2.fromOffset(256, 256) -- 128 studs per tile at 2 px/stud: 25 windows ~5 studs apart
					img.ResampleMode = Enum.ResamplerMode.Pixelated
					img.Parent = sg
					sg.Parent = p
					n += 1
				end
			end
		end
	end
	return "city facade guis: " .. n
end

-- atmosphere: night, dark-teal ambient, restrained bloom + grade (tuned against the v5e renders, not Blender values)
M.ATMOS = {
	Ambient = Color3.fromRGB(34, 52, 56), OutdoorAmbient = Color3.fromRGB(22, 34, 40), Brightness = 0.6, ClockTime = 0.2,
	EnvDiffuse = 0.25, EnvSpecular = 0.35, Exposure = 0.15,
	AtmoDensity = 0.27, AtmoOffset = 0.05, AtmoColor = Color3.fromRGB(42, 70, 86), AtmoDecay = Color3.fromRGB(14, 22, 30), AtmoHaze = 0.9, -- light haze; 0.30/1.4 washed the facades out (play test)
	Bloom = {0.75, 26, 1.15}, CC = {0.0, 0.12, -0.08, Color3.fromRGB(228, 246, 246)},
}
-- R13 backdrop card: two 1024 px tiles side by side, perpendicular to the render direction, at distance L from the
-- lobby camera position; size from the render FOV (2:1 frame), so from the camera it lines up with the old 3D city.
function M.backdrop()
	local env = workspace.Lobby.Env
	local old = env:FindFirstChild("CityBackdrop"); if old then old:Destroy() end
	local b = M.BACKDROP
	local yaw = math.rad(b.yawDeg)
	local dir = Vector3.new(math.cos(yaw), 0, -math.sin(yaw)) -- Blender (cos, sin, 0) -> Roblox (x, z, -y)
	local L = b.distance
	local width = 2 * L * math.tan(math.rad(b.hfovDeg / 2))
	local height = width / 2
	local up = Vector3.yAxis
	local right = dir:Cross(up) -- the viewer's right when looking along dir
	local centre = M.CAM_POS + dir * L
	local model = Instance.new("Model"); model.Name = "CityBackdrop"
	model:SetAttribute("Source", "skyline scene render (build_skyline_backdrop.py seed 1207, eye 95 m, hfov " .. b.hfovDeg .. "), graded gamma 1.8")
	for i, t in ipairs({{"L", -1}, {"R", 1}}) do
		local p = Instance.new("Part")
		p.Name = "Backdrop_" .. t[1]; p.Anchored = true; p.CanCollide = false; p.CanQuery = false; p.CanTouch = false; p.CastShadow = false
		p.Transparency = 1; p.Size = Vector3.new(width / 2, height, 1)
		local c = centre + right * (t[2] * width / 4)
		local Z = dir; local X = up:Cross(Z) -- same convention as the R5 decals (front face toward the camera)
		p.CFrame = CFrame.fromMatrix(c, X, up, Z)
		local sg = Instance.new("SurfaceGui"); sg.Face = Enum.NormalId.Front; sg.LightInfluence = 0; sg.Brightness = 1
		sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize; sg.CanvasSize = Vector2.new(1024, 1024); sg.MaxDistance = 6000
		local img = Instance.new("ImageLabel"); img.Size = UDim2.fromScale(1, 1); img.BackgroundTransparency = 1
		img.Image = IDS["backdrop_" .. t[1]]; img.Parent = sg
		sg.Parent = p; p.Parent = model
	end
	model.Parent = env
	return ("backdrop: 2 tiles, card %.0f x %.0f studs at %d studs"):format(width, height, L)
end

function M.atmos()
	local a = M.ATMOS
	Lighting.Ambient = a.Ambient; Lighting.OutdoorAmbient = a.OutdoorAmbient; Lighting.Brightness = a.Brightness
	Lighting.ClockTime = a.ClockTime; Lighting.EnvironmentDiffuseScale = a.EnvDiffuse; Lighting.EnvironmentSpecularScale = a.EnvSpecular
	Lighting.ExposureCompensation = a.Exposure; Lighting.GlobalShadows = true
	for _, c in ipairs(Lighting:GetChildren()) do if c.Name:sub(1, 6) == "Lobby_" then c:Destroy() end end
	local sky = Instance.new("Sky"); sky.Name = "Lobby_Sky"; sky.CelestialBodiesShown = false; sky.StarCount = 0; sky.Parent = Lighting
	local at = Instance.new("Atmosphere"); at.Name = "Lobby_Atmosphere"
	at.Density = a.AtmoDensity; at.Offset = a.AtmoOffset; at.Color = a.AtmoColor; at.Decay = a.AtmoDecay; at.Glare = 0; at.Haze = a.AtmoHaze
	if M.CITY_MODE == "backdrop" then at.Density = 0; at.Haze = 0 end -- haze is baked into the backdrop picture
	at.Parent = Lighting
	local bl = Instance.new("BloomEffect"); bl.Name = "Lobby_Bloom"; bl.Intensity = a.Bloom[1]; bl.Size = a.Bloom[2]; bl.Threshold = a.Bloom[3]; bl.Parent = Lighting
	local cc = Instance.new("ColorCorrectionEffect"); cc.Name = "Lobby_Grade"
	cc.Brightness = a.CC[1]; cc.Contrast = a.CC[2]; cc.Saturation = a.CC[3]; cc.TintColor = a.CC[4]; cc.Parent = Lighting
	return "atmos ok"
end

-- 10 tuned lights (v5e had 19): {ref light name, kind, colour, brightness, range, holder size (Surface), angle, shadows}
M.LIGHTS = {
	{"L_Window_City", "Spot", Color3.fromRGB(110, 185, 205), 2.4, 26, nil, 100, true, 2.2, Vector3.new(0, -0.3, 0)},  -- spot 2.2 studs inside the glass, tipped down: a window-sized SurfaceLight flared the pier beside the window
	{"L_Pod_Lip_Cyan", "Surface", Color3.fromRGB(80, 215, 205), 0.75, 8, Vector2.new(5.5, 0.3), 110, false},
	{"L_Pod_Canopy_Cyan", "Surface", Color3.fromRGB(80, 215, 205), 0.65, 9, Vector2.new(6, 0.3), 120, true},
	{"L_Pod_Screen", "Point", Color3.fromRGB(110, 220, 230), 0.8, 7, nil, nil, false},
	{"L_Screen_Wide", "Surface", Color3.fromRGB(150, 230, 210), 1.1, 11, Vector2.new(3.5, 1.4), 110, true},
	{"L_Lightbox_Amber", "Surface", Color3.fromRGB(255, 150, 60), 1.0, 9, Vector2.new(1.8, 2.6), 110, false},
	{"L_Desk_Underglow", "Surface", Color3.fromRGB(255, 140, 45), 1.4, 6, Vector2.new(6, 0.3), 120, false},
	{"L_Shelf_Cyan", "Surface", Color3.fromRGB(60, 230, 220), 0.9, 6, Vector2.new(1.5, 0.3), 110, false},
	{"L_Downlight_Amber", "Spot", Color3.fromRGB(255, 170, 90), 1.2, 15, nil, 70, true},
	{"L_Room_Fill_Teal", "Point", Color3.fromRGB(70, 150, 150), 0.25, 24, nil, nil, false},
}
M.EXTRA_LIGHTS = {
	{"Fill_Desk_Window", "Point", Vector3.new(11.5, 7.6, -3.6), Vector3.new(0, -1, 0), Color3.fromRGB(90, 160, 172), 1.25, 15, Vector2.new(0.2, 0.2)},
	{"Spill_Monitor_To_Chair", "Surface", Vector3.new(11.86, 4.0, -6.55), Vector3.new(0, 0, 1), Color3.fromRGB(140, 220, 200), 0.8, 10, Vector2.new(3.6, 1.4), 120},
}
function M.lights()
	local ref = get("/ref")
	local byName = {}
	for _, l in ipairs(ref.lights) do byName[l.n] = l end
	local lf = folder(workspace.Lobby, "Lights")
	lf:ClearAllChildren()
	local n = 0
	for _, d in ipairs(M.LIGHTS) do
		local l = byName[d[1]]
		if l then
			local dir = Vector3.new(l.dir[1], l.dir[2], l.dir[3])
			if d[10] then dir = (dir + d[10]).Unit end
			local pos = Vector3.new(l.p[1], l.p[2], l.p[3]) + Vector3.new(l.dir[1], l.dir[2], l.dir[3]) * (d[9] or 0)
			local h = Instance.new("Part")
			h.Name = d[1]; h.Anchored = true; h.CanCollide = false; h.CanQuery = false; h.CanTouch = false; h.CastShadow = false
			h.Transparency = 1
			local sz = d[6] or Vector2.new(0.2, 0.2)
			h.Size = Vector3.new(sz.X, sz.Y, 0.05)
			local up = math.abs(dir.Y) > 0.9 and Vector3.new(1, 0, 0) or Vector3.new(0, 1, 0)
			h.CFrame = CFrame.lookAt(pos, pos + dir, up)
			local li
			if d[2] == "Surface" then li = Instance.new("SurfaceLight"); li.Face = Enum.NormalId.Front; li.Angle = d[7]
			elseif d[2] == "Spot" then li = Instance.new("SpotLight"); li.Face = Enum.NormalId.Front; li.Angle = d[7]
			else li = Instance.new("PointLight") end
			li.Color = d[3]; li.Brightness = d[4]; li.Range = d[5]; li.Shadows = d[8]
			li.Parent = h
			h.Parent = lf
			n += 1
		end
	end
	-- Studio-only fills (no v5e equivalent; replace the light v5e got from its 19 lights + AgX): {name, kind, pos, dir, colour, brightness, range, size, angle}
	for _, d in ipairs(M.EXTRA_LIGHTS) do
		local h = Instance.new("Part")
		h.Name = d[1]; h.Anchored = true; h.CanCollide = false; h.CanQuery = false; h.CanTouch = false; h.CastShadow = false; h.Transparency = 1
		h.Size = Vector3.new(d[8].X, d[8].Y, 0.05)
		h.CFrame = CFrame.lookAt(d[3], d[3] + d[4])
		local li = d[2] == "Surface" and Instance.new("SurfaceLight") or Instance.new("PointLight")
		if d[2] == "Surface" then li.Face = Enum.NormalId.Front; li.Angle = d[9] end
		li.Color = d[5]; li.Brightness = d[6]; li.Range = d[7]; li.Shadows = false; li.Parent = h
		h.Parent = lf
		n += 1
	end
	return "lights: " .. n
end

-- R9 VR rig: split the exported VRMechanism parts into a static Mount and a movable Headset model (pivot = the v5e
-- VR_Headset object at frame 1), pooled coil segments, a link overlay on the middle monitor, visor light.
M.COIL_SEGMENTS = 84
function M.vr()
	local lobby = workspace.Lobby
	local src = workspace.Lobby.Env.VRMechanism
	local old = lobby:FindFirstChild("VR")
	if old then -- re-runnable: put the exported rig parts back before rebuilding the rig
		for _, mdl in ipairs({old:FindFirstChild("Mount"), old:FindFirstChild("Headset")}) do
			if mdl then for _, p in ipairs(mdl:GetChildren()) do if p:IsA("BasePart") and p.Name ~= "HeadsetPivot" then p.Parent = src end end end
		end
		old:Destroy()
	end
	local ref = get("/ref")
	local vr = folder(lobby, "VR")
	local mount = Instance.new("Model"); mount.Name = "Mount"; mount.Parent = vr
	local headset = Instance.new("Model"); headset.Name = "Headset"; headset.Parent = vr
	local inHeadset = {VR_Headset = true}
	for _, n in ipairs(ref.vr.headset_parts) do inHeadset[n] = true end
	local nh, nm = 0, 0
	for _, p in ipairs(workspace.Lobby.Env.VRMechanism:GetChildren()) do
		if inHeadset[p.Name] then p.Parent = headset; nh += 1 else p.Parent = mount; nm += 1 end
	end
	local pv = Instance.new("Part")
	pv.Name = "HeadsetPivot"; pv.Anchored = true; pv.CanCollide = false; pv.CanQuery = false; pv.CanTouch = false; pv.CastShadow = false
	pv.Transparency = 1; pv.Size = Vector3.new(0.2, 0.2, 0.2)
	pv.CFrame = cfOf(ref.vr.f1.VR_Headset)
	pv.Parent = headset
	headset.PrimaryPart = pv
	local visor = headset:FindFirstChild("VR_Visor_Slit")
	if visor then
		local pl = Instance.new("PointLight"); pl.Color = Color3.fromRGB(90, 230, 255); pl.Range = 6; pl.Brightness = 0; pl.Enabled = false; pl.Shadows = false
		pl.Parent = visor
	end
	local coils = folder(vr, "Coils")
	for c = 0, 1 do
		local f = folder(coils, "Coil_" .. c)
		for i = 1, M.COIL_SEGMENTS do
			local s = Instance.new("Part")
			s.Name = "Seg"; s.Shape = Enum.PartType.Cylinder; s.Anchored = true
			s.CanCollide = false; s.CanQuery = false; s.CanTouch = false; s.CastShadow = false
			s.Material = Enum.Material.SmoothPlastic; s.Color = Color3.fromRGB(34, 34, 38)
			s.Size = Vector3.new(0.1, 0.042, 0.042)
			s:SetAttribute("i", i)
			s.Parent = f
		end
	end
	local mid = workspace.Lobby.Env.Decals:FindFirstChild("Mon_Wide_Screen_1")
	if mid then
		local ls = Instance.new("Part")
		ls.Name = "LinkScreen"; ls.Anchored = true; ls.CanCollide = false; ls.CanQuery = false; ls.CanTouch = false; ls.CastShadow = false
		ls.Transparency = 1; ls.Size = Vector3.new(mid.Size.X * 0.9, 0.42, 0.02)
		ls.CFrame = mid.CFrame * CFrame.new(0, -mid.Size.Y * 0.18, -0.03)
		local sg = Instance.new("SurfaceGui"); sg.Face = Enum.NormalId.Front; sg.LightInfluence = 0; sg.Brightness = 2.2; sg.Enabled = false
		sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud; sg.PixelsPerStud = 120
		local lbl = Instance.new("TextLabel"); lbl.Name = "Label"; lbl.Size = UDim2.fromScale(1, 1); lbl.BackgroundColor3 = Color3.fromRGB(4, 20, 22)
		lbl.BackgroundTransparency = 0.25; lbl.Font = Enum.Font.Code; lbl.TextScaled = true; lbl.TextColor3 = Color3.fromRGB(80, 240, 230); lbl.Text = "LINK"
		lbl.Parent = sg; sg.Parent = ls; ls.Parent = vr
	end
	local shared = game.ReplicatedStorage:FindFirstChild("LobbyShared")
	if shared and shared:FindFirstChild("VRDeploy") then
		local c = shared:Clone(); c.Parent = game.ReplicatedStorage
		local ok, err = pcall(function()
			local rig = require(c.VRDeploy).new(lobby, nil)
			rig:SetProgress(0)
		end)
		c:Destroy()
		if not ok then warn("coil pose: " .. tostring(err)) end
	end
	return ("vr: headset %d parts, mount %d parts, coils 2 x %d"):format(nh, nm, M.COIL_SEGMENTS)
end

-- R10 lobby fixtures: owner-adjustable camera marker, hidden player hold, walk spawn, test event channel
function M.fixtures()
	local lobby = workspace.Lobby
	local ref = get("/ref")
	local cam = ref.cameras.CAM_01_Lobby_Main
	local m = lobby:FindFirstChild("LobbyCameraMarker")
	if not m then
		m = Instance.new("Part"); m.Name = "LobbyCameraMarker"
		m.CFrame = cfOf(cam.cf) -- first creation only: a rebuild never overwrites the owner's framing
		m:SetAttribute("FieldOfView", math.floor(cam.vfov * 10 + 0.5) / 10)
	end
	m.Anchored = true; m.CanCollide = false; m.CanQuery = false; m.CanTouch = false; m.CastShadow = false
	m.Transparency = 1; m.Size = Vector3.new(0.6, 0.4, 1.2)
	m:SetAttribute("Help", "Lobby camera = this part's CFrame (looks out of its Front face, -Z). Move/rotate it freely. FieldOfView = vertical degrees.")
	m.Parent = lobby
	local hold = lobby:FindFirstChild("PlayerHold"); if hold then hold:Destroy() end
	hold = Instance.new("Model"); hold.Name = "PlayerHold"
	local floorP = Instance.new("Part"); floorP.Name = "HoldFloor"; floorP.Anchored = true; floorP.Size = Vector3.new(24, 1, 24)
	floorP.CFrame = CFrame.new(0, -80, 40); floorP.Color = Color3.fromRGB(20, 26, 30); floorP.Parent = hold
	local sp = Instance.new("SpawnLocation"); sp.Name = "HoldSpawn"; sp.Anchored = true; sp.Size = Vector3.new(6, 1, 6)
	sp.CFrame = CFrame.new(0, -79, 40); sp.Duration = 0; sp.Transparency = 1; sp.CanCollide = true; sp.Neutral = true; sp.Parent = hold
	hold.Parent = lobby
	local walk = lobby:FindFirstChild("WalkSpawn") or Instance.new("Part")
	walk.Name = "WalkSpawn"; walk.Anchored = true; walk.CanCollide = false; walk.CanQuery = false; walk.CanTouch = false; walk.Transparency = 1
	walk.Size = Vector3.new(1, 1, 1); walk.CFrame = CFrame.new(7.0, 0.5, -2.0) * CFrame.Angles(0, math.rad(-30), 0); walk.Parent = lobby
	local ev = game.ReplicatedStorage:FindFirstChild("LobbyEvents") or Instance.new("Folder")
	ev.Name = "LobbyEvents"; ev.Parent = game.ReplicatedStorage
	local cmd = ev:FindFirstChild("Command") or Instance.new("BindableEvent"); cmd.Name = "Command"; cmd.Parent = ev
	return "fixtures ok (marker FOV " .. tostring(m:GetAttribute("FieldOfView")) .. ")"
end

-- R11 runtime install: copy the repo sources (served by tools/serve.js) into the place
local RUNTIME = {
	{"ReplicatedStorage", "LobbyShared", {"LobbyConfig", "NetoRigData", "NetoRig", "NetoDisplay", "VRDeploy", "LobbyCamera", "LobbyUI"}, "ReplicatedStorage/LobbyShared/"},
	{"ServerStorage", "LobbyTools", {"LobbyBuilder", "LobbyCameraTools"}, "ServerStorage/LobbyTools/"},
}
function M.runtime()
	local out = {}
	for _, r in ipairs(RUNTIME) do
		local parent = folder(game:GetService(r[1]), r[2])
		for _, n in ipairs(r[3]) do
			local s = parent:FindFirstChild(n) or Instance.new("ModuleScript")
			s.Name = n
			s.Source = HttpService:GetAsync(M.URL .. "/src/" .. r[4] .. n .. ".luau", true)
			s.Parent = parent
			table.insert(out, n)
		end
	end
	local sps = game:GetService("StarterPlayer"):WaitForChild("StarterPlayerScripts")
	local lc = sps:FindFirstChild("LobbyClient") or Instance.new("LocalScript")
	lc.Name = "LobbyClient"
	lc.Source = HttpService:GetAsync(M.URL .. "/src/StarterPlayer/StarterPlayerScripts/LobbyClient.client.luau", true)
	lc.Parent = sps
	table.insert(out, "LobbyClient")
	local nd = folder(game.ReplicatedStorage, "LobbyNeto_Data")
	nd:SetAttribute("Credit", "Neto model created by @evanciao - local prototype only, never publish or upload")
	local list = HttpService:JSONDecode(HttpService:GetAsync(M.URL .. "/neto-list", true))
	for _, fn in ipairs(list) do
		local n = string.gsub(fn, "%.module%.luau$", "")
		local s = nd:FindFirstChild(n) or Instance.new("ModuleScript")
		s.Name = n
		s.Source = HttpService:GetAsync(M.URL .. "/neto/" .. fn, true)
		s.Parent = nd
	end
	table.insert(out, "LobbyNeto_Data x" .. #list)
	return "runtime: " .. table.concat(out, ", ")
end

function M.all()
	local meta = get("/geom/meta")
	local out = {M.setup()}
	for i = 0, meta.chunks - 1 do table.insert(out, M.chunk(i)); task.wait() end
	table.insert(out, M.decals()); table.insert(out, M.city()); table.insert(out, M.atmos()); table.insert(out, M.lights())
	table.insert(out, M.runtime()); table.insert(out, M.fixtures()); table.insert(out, M.vr())
	return table.concat(out, " | ")
end

function M.run(step, arg)
	if step == "all" then return M.all() end
	if step == "atmos" then return M.atmos() end
	if step == "lights" then return M.lights() end
	if step == "setup" then return M.setup() end
	if step == "chunk" then return M.chunk(arg) end
	if step == "decals" then return M.decals() end
	if step == "city" then return M.city(arg) end
	if step == "vr" then return M.vr() end
	if step == "fixtures" then return M.fixtures() end
	if step == "runtime" then return M.runtime() end
	return "unknown step"
end

return M
