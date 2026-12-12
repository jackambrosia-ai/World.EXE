--!nonstrict
-- CCViewModel (Weapon Integration v1, client): the facade CCClient and the gunplay lab talk to. Same API as the v1.1
-- proxy (Shot / Reset / Start / Muzzle / Coverage / State / Tune), now backed by two presentations:
--   FPWeaponView      the finished v2 weapon models + first-person arms (default)
--   CCViewModelProxy  the old native-part proxy, kept as the A/B and performance baseline (Tune.proxy = 1)
-- Presentation only: nothing here touches aim, camera recoil, ammo, damage or anything the server sees.
local Proxy = require(script.Parent:WaitForChild("CCViewModelProxy"))
local Real = require(script.Parent:WaitForChild("FPWeaponView"))

local VM = {}
VM.Tune = Proxy.Tune -- one shared table: scale / hipX / hipY / hipZ (proxy only), kick / roll (both)
VM.Tune.proxy = 0 -- 0 = finished models, 1 = old proxy
VM.Tune.arms = 1 -- 1 = first-person arms shown with the finished models
Real.Tune = VM.Tune
VM.Real, VM.Proxy = Real, Proxy

local function useReal(): boolean
	return VM.Tune.proxy ~= 1 and Real.Available()
end
Proxy.Gate = function()
	return not useReal()
end
Real.Gate = useReal

function VM.Shot(def)
	Proxy.Shot(def)
	Real.Shot(def)
end

function VM.Reset(equip: boolean?)
	Proxy.Reset()
	Real.Reset(equip)
end

-- First-Person Animation Foundation v1: presentation hooks (never decide an outcome)
--   Present("gadget" | "ability", id)   play the clip FPAnimConfig.Present maps to this id
--   Preset(name?)                       view-model composition preset A / B / C (nil cycles); returns its label
function VM.Present(kind: string, id: string): boolean
	if useReal() then
		return Real.Present(kind, id)
	end
	return false
end
-- Combat Dev (equipped gadgets): pass-through to the finished view (presentation only)
function VM.Spend()
	Real.Spend()
end
function VM.Seek(t: number)
	Real.Seek(t)
end
function VM.Held(): (string?, number?)
	return Real.Held()
end
-- first-person cosmetics: { gloves = id?, sleeve = id?, arm = id? } or nil for the class default (presentation only)
function VM.Cosmetics(loadout)
	Real.SetCosmetics(loadout)
end

function VM.Preset(name: string?): string
	return Real.Preset(name)
end

function VM.Start(deps)
	Proxy.Start(deps)
	Real.Start(deps)
end

function VM.Muzzle(): Vector3?
	if useReal() then
		return Real.Muzzle()
	end
	return Proxy.Muzzle()
end

-- objective measure: fraction of the screen covered by the first-person weapon (and arms), and the fraction of a
-- central box (half-width `centre` of the screen height, default 0.1) around the aim point. Analytic ray / box test
-- on an nx x ny grid of pixel centres against the parts' bounding boxes (an upper bound for mesh parts).
function VM.Coverage(nx: number?, ny: number?, centre: number?)
	nx, ny, centre = nx or 128, ny or 72, centre or 0.1
	local list = if useReal() then Real.Boxes() else Proxy.Boxes()
	if not list then
		return nil
	end
	local cam = workspace.CurrentCamera
	local vs = cam.ViewportSize
	local all, hit, cAll, cHit = 0, 0, 0, 0
	local cw = centre * vs.Y
	for iy = 0, ny - 1 do
		for ix = 0, nx - 1 do
			local px, py = (ix + 0.5) / nx * vs.X, (iy + 0.5) / ny * vs.Y
			local ray = cam:ViewportPointToRay(px, py)
			local covered = false
			for _, b in list do
				local o = b.inv * ray.Origin
				local dvec = b.inv:VectorToWorldSpace(ray.Direction)
				local t0, t1 = 0, 50
				local ok = true
				for _, ax in { "X", "Y", "Z" } do
					local oo, dd, h = o[ax], dvec[ax], b.half[ax]
					if math.abs(dd) < 1e-9 then
						if math.abs(oo) > h then
							ok = false
							break
						end
					else
						local a1, a2 = (-h - oo) / dd, (h - oo) / dd
						if a1 > a2 then
							a1, a2 = a2, a1
						end
						t0, t1 = math.max(t0, a1), math.min(t1, a2)
						if t0 > t1 then
							ok = false
							break
						end
					end
				end
				if ok then
					covered = true
					break
				end
			end
			all += 1
			if covered then
				hit += 1
			end
			if math.abs(px - vs.X / 2) <= cw and math.abs(py - vs.Y / 2) <= cw then
				cAll += 1
				if covered then
					cHit += 1
				end
			end
		end
	end
	return { screen = hit / all, centre = if cAll > 0 then cHit / cAll else 0, viewport = vs, real = useReal() }
end

function VM.State()
	if useReal() then
		return Real.State()
	end
	return Proxy.State()
end

return VM
