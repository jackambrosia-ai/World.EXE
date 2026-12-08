--!nonstrict
-- Destruction FX v1: paste into the SERVER datamodel after Play starts. Parks the character at the bay, and defines
-- _G.DFXShot (camera shot + damage/break of one breakable) and _G.DFXBlasts (8 simultaneous RPG blasts over Row D).
-- Camera shots are sent to the client through Workspace attribute DFX_Shot ("cx,cy,cz,lx,ly,lz", bay-relative).
task.wait(1)
local plr = game.Players:GetPlayers()[1]
local O = workspace.DFX_Bay:GetAttribute("Origin")
plr.Character:PivotTo(CFrame.new(O + Vector3.new(0, 3, 60), O + Vector3.new(0, 3, 0)))
plr.Character.HumanoidRootPart.Anchored = true
local t = game.ServerStorage.DFXTest
_G.DFXShot = function(p, camOff, look, dmgFirst, breakDelay, originOff)
	local rel = p.Position - O
	local c = rel + camOff
	local l = rel + (look or Vector3.zero)
	workspace:SetAttribute("DFX_Shot", string.format("%f,%f,%f,%f,%f,%f", c.X, c.Y, c.Z, l.X, l.Y, l.Z))
	local org = p.Position + (originOff or Vector3.new(0, 0, -6))
	if dmgFirst then
		t:Invoke("Hit", p, p:GetAttribute("CC_Hp") * 0.6 / ({ weak_wall = 1, door = 1.5, barricade = 1.5, cover = 1, floor = 1 })[p:GetAttribute("CC_Kind")], "explosive", org)
	end
	if breakDelay then
		task.delay(breakDelay, function()
			t:Invoke("Hit", p, 2000, "rpg", org)
		end)
	end
end
_G.DFXBlasts = function()
	local res = {}
	local t0 = os.clock()
	for gx = 0, 3 do
		for gz = 0, 1 do
			local r = t:Invoke("Blast", O + Vector3.new(-32 + gx * 24, 3, -77 - gz * 28), 14, 900, "rpg", "rpg")
			table.insert(res, r.broken_or_damaged)
		end
	end
	return (os.clock() - t0) * 1000, res
end
return "server setup ok"
