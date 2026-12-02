--!nonstrict
-- CCHit (Three-Class Combat Prototype v1, shared): the ONE hit model for every weapon, explosion line test and debug
-- overlay. Ported from the Combat Lab HitModel (alpha/combat-lab 42c8688, vault L-0166 / L-0179 lessons) at standard
-- scale 1: head sphere around the drawn head, upper-body capsule, leg capsule; during a slide everything collapses
-- into Core Round's slide body (blend weight from CoreCombat's recorded pose).
local ClassKit = require(script.Parent:WaitForChild("ClassKit"))
local H = ClassKit.Hit
local M = {}

local function segSeg(p1, q1, p2, q2) -- closest distance between two segments, and the parameter on the first
	local d1, d2, r = q1 - p1, q2 - p2, p1 - p2
	local a, e, f = d1:Dot(d1), d2:Dot(d2), d2:Dot(r)
	local s, t
	if a <= 1e-9 and e <= 1e-9 then
		return r.Magnitude, 0
	end
	if a <= 1e-9 then
		s, t = 0, math.clamp(f / e, 0, 1)
	else
		local c = d1:Dot(r)
		if e <= 1e-9 then
			t, s = 0, math.clamp(-c / a, 0, 1)
		else
			local b = d1:Dot(d2)
			local den = a * e - b * b
			s = if den > 1e-9 then math.clamp((b * f - c * e) / den, 0, 1) else 0
			t = (b * s + f) / e
			if t < 0 then
				t, s = 0, math.clamp(-c / a, 0, 1)
			elseif t > 1 then
				t, s = 1, math.clamp((b - c) / a, 0, 1)
			end
		end
	end
	return ((p1 + d1 * s) - (p2 + d2 * t)).Magnitude, s
end
M.SegSeg = segSeg

-- cf: root CFrame; head: recorded head centre (Head part, Step 1E wall-run corrected); slideW 0..1
function M.Volumes(cf, head, slideW)
	local w = math.clamp(slideW or 0, 0, 1)
	local root = cf.Position
	local up = cf.UpVector
	local stand = head - up * H.HeadDrop
	local slideH = root + Vector3.new(0, H.SlideHead, 0)
	local h = stand:Lerp(slideH, w)
	local toRoot = root - h
	local down = if toRoot.Magnitude > 1e-3 then toRoot.Unit else -up
	local upperA = root + up * H.UpperBottom
	local upperB = h + down * H.UpperTopBelowHead
	local legA = root - up * H.LegBottom
	local legB = root - up * H.LegTop
	local slideTop = root + Vector3.new(0, H.SlideBodyTop, 0)
	local slideBot = root + Vector3.new(0, H.SlideBodyBottom, 0)
	return {
		head = h, headR = H.HeadRadius,
		a = upperA:Lerp(slideBot, w), b = upperB:Lerp(slideTop, w), bodyR = H.BodyRadius,
		la = legA:Lerp(slideBot, w), lb = legB:Lerp(slideTop, w), legR = H.LegRadius + (H.BodyRadius - H.LegRadius) * w,
	}
end

-- ray (origin, far) against volumes: distance along the ray to the first volume, and "HEAD" / "BODY"
function M.Test(origin, far, v)
	local b = origin + far
	local dH, sH = segSeg(origin, b, v.head, v.head)
	local dB, sB = segSeg(origin, b, v.a, v.b)
	local best, zone
	if dH <= v.headR then
		best, zone = sH, "HEAD"
	end
	if dB <= v.bodyR and (not best or sB < best - 0.002) then
		best, zone = sB, "BODY"
	end
	local dL, sL = segSeg(origin, b, v.la, v.lb)
	if dL <= v.legR and (not best or sL < best - 0.002) then
		best, zone = sL, "BODY"
	end
	if best then
		return best * far.Magnitude, zone
	end
	return nil
end

-- the volume centre nearest to a point (explosions: distance to the body, not to the root)
function M.Nearest(p, v)
	local function onSeg(a, b)
		local ab = b - a
		local t = if ab:Dot(ab) > 1e-9 then math.clamp((p - a):Dot(ab) / ab:Dot(ab), 0, 1) else 0
		return a + ab * t
	end
	local best, bp = math.huge, v.a
	for _, q in { v.head, onSeg(v.a, v.b), onSeg(v.la, v.lb) } do
		local d = (q - p).Magnitude
		if d < best then
			best, bp = d, q
		end
	end
	return bp, best
end

return M
