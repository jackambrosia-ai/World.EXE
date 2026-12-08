--!strict
-- Sfx (client, Session 4 Destruction FX v1): local sound-design prototype player.
--   * Sounds are ORIGINAL procedural WAVs made by tools/audio/dfx_synth.py (see docs/prototypes/DFX_SOUND_SOURCES.md).
--     They are NOT uploaded: for local audition they are copied into the Studio install's content folder and played
--     as rbxasset://sounds/worldexe_dfx/<file>.wav (Studio-only; a published game would need approved uploads).
--   * Sfx.Play(id, at?, opts?) - id from SfxBank (e.g. "wpn_smg_fire", "dfx_stone_break"). Variants rotate without
--     immediate repeats; each id has a voice limit and the whole bank a global voice cap from the quality level.
--   * Sfx.FromLegacy(name, at, pitch) maps the existing Fx.Sound placeholder names (no Session 1 code change).
--   * A/B: Sfx.Mode = "new" | "old" ("old" = the original pitch-shifted built-in placeholders).
local SoundService = game:GetService("SoundService")
local Players = game:GetService("Players")
local Bank = require(script.Parent:WaitForChild("SfxBank"))

local Sfx = {}
Sfx.Mode = "new"
Sfx.MaxVoices = 40
Sfx.Played = 0
Sfx.Culled = 0

local ROOT = "rbxasset://sounds/worldexe_dfx/"

local groups: { [string]: SoundGroup } = {}
local function group(name: string): SoundGroup
	local g = groups[name]
	if g then
		return g
	end
	g = Instance.new("SoundGroup")
	g.Name = "DFX_" .. name
	g.Volume = 1
	g.Parent = SoundService
	groups[name] = g
	return g
end

type Voice = { s: Sound, id: string, t: number, holder: Instance, pos: boolean, gen: number }
local live: { Voice } = {}
local lastVariant: { [string]: number } = {}

-- Sound pooling (facility v1): voices are reused instead of created/destroyed per shot.
-- Positional voices = Attachment + Sound parked under Terrain; 2D voices = Sound under SoundService.
local freePos: { Voice } = {}
local free2D: { Voice } = {}
Sfx.Created = 0
Sfx.Reused = 0

local function release(v: Voice)
	v.gen += 1
	v.s:Stop()
	if v.pos then
		table.insert(freePos, v)
	else
		table.insert(free2D, v)
	end
end

local function cleanup()
	for i = #live, 1, -1 do
		local v = live[i]
		if not v.s.IsPlaying and os.clock() - v.t > 0.1 then
			table.remove(live, i)
			release(v)
		end
	end
end

local function steal(id: string?)
	-- stop the oldest voice (of this id when given)
	local oldest, idx = math.huge, nil
	for i, v in live do
		if (id == nil or v.id == id) and v.t < oldest then
			oldest, idx = v.t, i
		end
	end
	if idx then
		local v = live[idx]
		table.remove(live, idx)
		release(v)
	end
end

local function acquire(pos: boolean): Voice
	local list = pos and freePos or free2D
	local v = table.remove(list)
	if v and v.s.Parent then
		Sfx.Reused += 1
		return v
	end
	Sfx.Created += 1
	local s = Instance.new("Sound")
	if pos then
		local a = Instance.new("Attachment")
		a.Name = "DFX_Voice"
		s.Parent = a
		a.Parent = workspace.Terrain
		return { s = s, id = "", t = 0, holder = a, pos = true, gen = 0 }
	end
	s.Name = "DFX_Voice"
	s.Parent = SoundService
	return { s = s, id = "", t = 0, holder = s, pos = false, gen = 0 }
end

function Sfx.PoolSize(): number
	return #freePos + #free2D + #live
end

local function listener(): Vector3?
	local cam = workspace.CurrentCamera
	return cam and cam.CFrame.Position
end

export type Opts = { volume: number?, pitch: number?, maxDist: number? }

function Sfx.Play(id: string, at: Vector3?, opts: Opts?): Sound?
	local def = Bank[id]
	if not def then
		return nil
	end
	cleanup()
	local o = opts or {}
	local maxDist = o.maxDist or def.max or 260
	if at then
		local l = listener()
		if l and (l - at).Magnitude > maxDist then
			Sfx.Culled += 1
			return nil
		end
	end
	local n = 0
	for _, v in live do
		if v.id == id then
			n += 1
		end
	end
	if n >= (def.voices or 4) then
		steal(id)
	end
	if #live >= Sfx.MaxVoices then
		steal(nil)
	end
	local files = def.files
	local k = math.random(1, #files)
	if #files > 1 and k == lastVariant[id] then
		k = k % #files + 1
	end
	lastVariant[id] = k
	local v = acquire(at ~= nil)
	local s = v.s
	s.SoundId = ROOT .. files[k]
	s.TimePosition = 0
	s.Volume = (def.vol or 0.6) * (o.volume or 1)
	s.PlaybackSpeed = (o.pitch or 1) * (1 + (math.random() * 2 - 1) * (def.pj or 0.04))
	s.SoundGroup = group(def.group or "fx")
	if at then
		(v.holder :: Attachment).WorldPosition = at
		s.RollOffMode = Enum.RollOffMode.InverseTapered
		s.RollOffMinDistance = def.rmin or 10
		s.RollOffMaxDistance = maxDist
	end
	s:Play()
	v.id = id
	v.t = os.clock()
	table.insert(live, v)
	Sfx.Played += 1
	local gen = v.gen
	task.delay((def.len or 2) / s.PlaybackSpeed + 0.3, function()
		if v.gen == gen then
			local i = table.find(live, v)
			if i then
				table.remove(live, i)
			end
			release(v)
		end
	end)
	return s
end

function Sfx.Live(): number
	cleanup()
	return #live
end

-- legacy Fx.Sound names -> new ids (pitch disambiguates the shared "throw" / "reload" placeholders)
local function near(a: number?, b: number): boolean
	return a ~= nil and math.abs(a - b) < 0.02
end
function Sfx.FromLegacy(name: string, at: Vector3?, pitch: number?): string?
	if name == "throw" then
		if near(pitch, 3.9 / 1.7) then
			return "wpn_smg_fire"
		elseif near(pitch, 3.2 / 1.7) then
			return "wpn_ar_fire"
		elseif near(pitch, 2.4 / 1.7) then
			return "wpn_lmg_fire"
		elseif near(pitch, 1.35) then
			return "move_grapple_fire"
		end
		return "ab_throw"
	elseif name == "reload" then
		if near(pitch, 0.85) then
			return "wpn_mag_in"
		elseif near(pitch, 1.35) then
			return "wpn_bolt"
		end
		return "wpn_mag_in"
	elseif name == "empty" then
		if near(pitch, 0.7) then
			return "wpn_mag_out"
		end
		return "wpn_empty"
	elseif name == "catch" then
		if near(pitch, 1.2) then
			return "wpn_equip"
		elseif near(pitch, 1.3) then
			return "move_grapple_attach"
		end
		return "ui_confirm"
	elseif name == "block" then
		if near(pitch, 1.6) then
			return "move_grapple_attach"
		end
		return nil -- destruction handled by DFX
	end
	local MAP: { [string]: string } = {
		hit_body = "hit_body", hit_head = "hit_head", kill = "kill",
		boom = "exp_rpg", boom_small = "exp_grenade", shockwave = "ab_shockwave", rampage = "ab_rampage",
		beep = "ab_det_beep", pulse = "ab_pulse", pad = "ab_jumppad", zap = "ab_zap", place = "ab_place",
		deny = "ui_error", slide_start = "move_slide", land_hard = "move_land", wall_jump = "move_jump",
		wall_catch = "move_land", dash = "move_jump", super = "move_jump", power_jump = "move_jump",
		shield_up = "ab_pulse", shield_break = "dfx_glass_break", stun = "ab_zap", bounce = "dfx_metal_hit",
		charge_tick = "ui_select", charge_max = "ui_notify", throw_max = "ab_throw",
	}
	return MAP[name]
end

function Sfx.SetMode(mode: string)
	Sfx.Mode = mode
	local lp = Players.LocalPlayer
	if lp then
		lp:SetAttribute("DFX_SfxMode", mode)
	end
end

return Sfx
