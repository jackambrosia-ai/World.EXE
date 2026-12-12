--!nonstrict
-- FPAnimator (First-Person Animation Foundation v1, client, LOGIC ONLY): the action state machine and the clip
-- sampler. No instances, no camera, no movement, nothing the server sees. FPWeaponView feeds it and draws the result.
--
-- STATE MODEL (all three are reported by State() and are independent):
--   loco    idle | walk | sprint | crouch | slide | air       from MoveEvents (computed by FPWeaponView)
--   aim     hip | ads                                         from CCClient's ADS weight
--   action  none | equip | unequip | gadget | ability         one at a time; rules in FPAnimConfig.Rules
--   reload  a driven layer (time = the server's reload progress), muted while an action plays
-- LAYERS, bottom to top: base pose -> locomotion (procedural) -> reload clip -> action clip(s) -> recoil springs.
-- Every clip is additive on the base pose and starts and ends at zero; a replaced clip fades out while the new one
-- fades in, so an interruption at any time cannot snap and cannot leave a half-played state behind: the outgoing
-- clip's weight always reaches zero and it is then dropped.
local Cfg = require(script.Parent:WaitForChild("FPAnimConfig"))

local A = {}

A.Conditions = {} -- name -> () -> boolean, for clip.hold (set by FPWeaponView: "rampage", "grapple")
A.Freeze = nil :: number?
A.OnEvent = nil :: ((string) -> ())? -- clip sound events

local cur = nil -- { kind, name, clip, t, w, dur, id, fired = {} }
local fading = {} -- outgoing clips: same records, w falling
local reload = { clip = nil, t = 0, w = 0, fired = {}, name = nil }
local lastEnd = "none"

local function ease(a: number, mode: string?): number
	if mode == "lin" then
		return a
	elseif mode == "in" then
		return a * a
	elseif mode == "out" then
		return 1 - (1 - a) * (1 - a)
	end
	return a * a * (3 - 2 * a)
end

-- keys around time t: returns k0, k1, alpha (alpha eased by k1.e); nil outside the keyed range unless clamped
local function span(track, t: number)
	local n = #track
	if n == 0 then
		return nil
	end
	if t <= track[1].t then
		return track[1], track[1], 0
	end
	for i = 2, n do
		local k1 = track[i]
		if t <= k1.t then
			local k0 = track[i - 1]
			local d = k1.t - k0.t
			return k0, k1, ease(if d > 0 then (t - k0.t) / d else 1, k1.e)
		end
	end
	return track[n], track[n], 0
end
A.Span = span

function A.Kind(): string
	return if cur then cur.kind else "none"
end

-- Play an action. kind: equip | unequip | gadget | ability. Returns true when it started.
function A.Play(kind: string, name: string, dur: number?, id: string?): boolean
	local clip = Cfg.Clips[name]
	if not clip then
		return false
	end
	local rules = Cfg.Rules[A.Kind()]
	if not (rules and rules[kind]) then
		return false
	end
	if cur then
		table.insert(fading, cur)
	end
	cur = { kind = kind, name = name, clip = clip, t = 0, w = 0, dur = dur or (if type(clip.dur) == "number" then clip.dur else 1), id = id, fired = {}, fade = Cfg.FadeOut }
	return true
end

-- end the current action early (cross-fades out). fast = firing / aiming took over.
function A.Cancel(fast: boolean?)
	if cur then
		cur.fade = if fast then Cfg.FadeFire else Cfg.FadeOut
		table.insert(fading, cur)
		cur = nil
		lastEnd = "cancel"
	end
end

-- Combat Dev (equipped gadgets): Spend = the held item was used (its forever holds release, the clip plays out);
-- Seek = jump the current clip to time t (only between keys with the same pose, so nothing snaps)
function A.Spend()
	if cur then
		cur.spent = true
	end
end
function A.Seek(t: number)
	if cur then
		cur.t = t
	end
end

-- hard reset: death, respawn, class or weapon change, camera replacement. Nothing fades; nothing is left.
function A.Reset()
	cur = nil
	table.clear(fading)
	reload.clip, reload.w, reload.t = nil, 0, 0
	table.clear(reload.fired)
	lastEnd = "reset"
end

local function fire(rec, t0: number, t1: number)
	local ev = rec.clip.ev
	if not ev or not A.OnEvent then
		return
	end
	for i, e in ev do
		if not rec.fired[i] and e.t > t0 - 1e-6 and e.t <= t1 then
			rec.fired[i] = true
			A.OnEvent(e.s)
		end
	end
end

-- advance. reloadClip / reloadT: the weapon's reload clip and the server progress (nil when not reloading).
-- busy: firing this frame (cancels kinds listed in FPAnimConfig.FireCancels; aiming alone does not cancel).
function A.Step(dt: number, reloadName: string?, reloadT: number?, busy: boolean)
	if cur and not A.Freeze then
		if busy and Cfg.FireCancels[cur.kind] and cur.t > 0.15 then
			A.Cancel(true)
		end
	end
	if cur and A.Freeze then -- test hook: hold the current action clip at a time
		cur.t, cur.w = A.Freeze, 1
	elseif cur then
		local t0 = cur.t
		local t1 = t0 + dt / cur.dur
		-- Combat Dev (equipped gadgets, 2026-12-11): a clip may have several holds (clip.holds); a `forever` hold has no
		-- watchdog and waits while its condition is true and the clip has not been spent (A.Spend)
		local hold = nil
		for _, h in cur.clip.holds or { cur.clip.hold } do
			if t0 <= h.at and t1 > h.at then
				hold = h
				break
			end
		end
		if hold and hold.forever then
			local f = A.Conditions[hold.cond]
			if f ~= nil and f() == true and not cur.spent then
				t1 = hold.at
			end
		elseif hold and t0 <= hold.at and t1 > hold.at then
			-- at the hold point: wait while the condition is true (8 s watchdog: a held clip can never stick), or up to
			-- 0.25 s for it to become true the first time (the state arrives a few frames after the press)
			local f = A.Conditions[hold.cond]
			local on = f ~= nil and f() == true
			cur.held = (cur.held or 0) + dt
			if on then
				cur.wasOn = true
			end
			if (on and cur.held < 8) or (not on and not cur.wasOn and cur.held < 0.25) then
				t1 = hold.at
			end
		end
		cur.t = t1
		cur.w = math.min(1, cur.w + dt / Cfg.FadeIn)
		fire(cur, t0, t1)
		if cur.t >= 1 then
			cur = nil
			lastEnd = "done"
		end
	end
	for i = #fading, 1, -1 do
		local r = fading[i]
		r.w -= dt / (r.fade or Cfg.FadeOut)
		if r.w <= 0 then
			table.remove(fading, i)
		end
	end
	-- reload layer
	local want = 0
	if reloadT and reloadName and Cfg.Clips[reloadName] then
		if reload.name ~= reloadName or reloadT < reload.t - 0.2 then
			table.clear(reload.fired) -- a new reload
		end
		reload.name, reload.clip = reloadName, Cfg.Clips[reloadName]
		if cur == nil then
			fire(reload, reload.t, reloadT)
		end
		reload.t = reloadT
		want = if cur then 0 else 1
	end
	local sp = if want > reload.w then 1 / Cfg.FadeIn else 1 / Cfg.FadeOut
	reload.w = math.clamp(reload.w + math.clamp(want - reload.w, -dt * sp, dt * sp), 0, 1)
	if reload.w <= 0 and not reloadT then
		reload.clip = nil
		reload.t = 0
		table.clear(reload.fired)
	end
end

-- iterate the live layers: fn(clip, t, weight, record)
function A.Layers(fn)
	if reload.clip and reload.w > 0 then
		fn(reload.clip, reload.t, reload.w, reload)
	end
	for _, r in fading do
		fn(r.clip, math.min(r.t, 1), math.max(r.w, 0), r)
	end
	if cur then
		fn(cur.clip, cur.t, cur.w, cur)
	end
end

-- how much the weapon is "not ready" (0..1): releases the ADS pose and the trigger finger
function A.Stow(): number
	local s = 0
	A.Layers(function(clip, _, w)
		if clip.stow then
			s = math.max(s, w)
		end
	end)
	return s
end

function A.State()
	return {
		action = A.Kind(), clip = cur and cur.name, t = cur and cur.t, w = cur and cur.w, fading = #fading,
		reload = reload.clip ~= nil and reload.w > 0, reloadT = reload.t, reloadW = reload.w, lastEnd = lastEnd,
		id = cur and cur.id,
	}
end

return A
