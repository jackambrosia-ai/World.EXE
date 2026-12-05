--!strict
-- MoveEvents (Movement Foundation v3, client): the ONE place other client systems read the local player's movement
-- state from (first-person weapon / arm animation, camera, HUD, audio). Movement modules write it; nothing here moves
-- the character.
--
--   MoveEvents.State     a snapshot updated every frame by Locomotion (read-only for consumers):
--       grounded, airborne, sliding, crouching, sprinting : boolean
--       speed (horizontal studs/s), vy (studs/s), slideSpeed, airTime (s since take-off, 0 on the ground)
--       low (0..1 eased weight of the lowered stance: crouch or slide), model (3 = v3, 1 = legacy comparison)
--   MoveEvents.Connect(fn) -> disconnect      fn(name, data) is called for:
--       "jump"        { kind = "ground" | "coyote" | "buffer" | "slide", speed, up }
--       "land"        { fallSpeed, airTime }
--       "slide_start" { speed, from, boosted }
--       "slide_end"   { how, speed, secs, dist }     how: release / jump / slow / air / blocked / time / ...
--       "crouch"      { on }
-- Handlers run protected (a failing consumer cannot break movement). MoveEvents.Log keeps the last 200 events.

local MoveEvents = {}

MoveEvents.State = {
	grounded = true,
	airborne = false,
	sliding = false,
	crouching = false,
	sprinting = false,
	speed = 0,
	vy = 0,
	slideSpeed = 0,
	airTime = 0,
	low = 0,
	model = 3,
}

MoveEvents.Log = {} :: { { [string]: any } }

local subs: { (string, { [string]: any }) -> () } = {}

function MoveEvents.Connect(fn: (string, { [string]: any }) -> ()): () -> ()
	table.insert(subs, fn)
	return function()
		local i = table.find(subs, fn)
		if i then
			table.remove(subs, i)
		end
	end
end

function MoveEvents.Fire(name: string, data: { [string]: any }?)
	local d = data or {}
	local e = table.clone(d)
	e.kind_ = name
	e.t = os.clock()
	table.insert(MoveEvents.Log, e)
	if #MoveEvents.Log > 200 then
		table.remove(MoveEvents.Log, 1)
	end
	for _, fn in subs do
		local ok, err = pcall(fn, name, d)
		if not ok then
			warn("[MoveEvents] handler failed: " .. tostring(err))
		end
	end
end

return MoveEvents
