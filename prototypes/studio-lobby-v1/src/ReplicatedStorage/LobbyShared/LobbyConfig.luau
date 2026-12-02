--!strict
-- Studio Lobby v1 settings (isolated prototype; nothing here touches gameplay, data stores, purchases or teleports).
return {
	DefaultFOV = 51.5, -- vertical degrees; matches the v5e 21 mm shot. The LobbyCameraMarker "FieldOfView" attribute wins.
	SimulatedQueueSeconds = 4.0, -- local placeholder queue; then a simulated match-ready event fires
	MatchFoundHold = 0.9, -- banner before the workstation wakes
	DeploySeconds = 3.6, -- headset deployment 0 -> 1
	RetractSeconds = 1.6, -- reset path back to parked
	WornHold = 0.5, -- headset settled before the fade
	LoadingSeconds = 2.6, -- placeholder "entering" bar
	Callsign = "OPERATOR", -- never show the account name in the lobby UI (project rule)
	Level = 27,
	Colors = {
		Panel = Color3.fromRGB(8, 16, 20), Cyan = Color3.fromRGB(46, 232, 222), CyanDim = Color3.fromRGB(26, 120, 118),
		Amber = Color3.fromRGB(255, 172, 72), Text = Color3.fromRGB(214, 236, 236), TextDim = Color3.fromRGB(120, 150, 152),
		Danger = Color3.fromRGB(255, 96, 86),
	},
}
