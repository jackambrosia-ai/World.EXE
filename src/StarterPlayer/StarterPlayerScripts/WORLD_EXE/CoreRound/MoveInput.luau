--!strict
-- MoveInput (Movement Foundation v1, client): the ONE input map of the movement yard (ContextActionService, one
-- priority, every action sinks its keys). Roblox's own movement and jump controls are untouched (WASD / left stick /
-- touch thumbstick; Space / A / touch jump - jump also triggers vault / mantle / wall-jump / Power Slide Jump).
--
--   action        keyboard + mouse     gamepad           touch
--   Sprint        hold Left Shift      L3 (toggle)       SPRINT (toggle)
--   Crouch/Slide  hold C or Left Ctrl  hold B            SLIDE (toggle)
--   Ability       Q                    X                 ABILITY      (equipped: Grapple / Super Dash / Dash)
--   Gadget 1 / 2  E / F                LB / RB           G1 / G2      (placeholders: server eligibility check only)
--   Camera        V (dev)              D-pad up (dev)    -            first / third person
--   Dev panel     F4                   D-pad down        -
--   Cursor        Left Alt (Aim)       -                 -            frees the desktop cursor to click the panel
-- No conflicts: every key has exactly one action; Q never dashes when the grapple is equipped (the Ability action
-- runs the EQUIPPED ability only). Left Ctrl = alternate slide key (owner 2026-12-02; Studio-only Ctrl+A / Ctrl+D hazard, see MF_Crouch).

local ContextActionService = game:GetService("ContextActionService")
local UserInputService = game:GetService("UserInputService")

local MoveInput = {}

MoveInput.Map = {
	{ action = "Sprint", keys = "hold Left Shift", pad = "L3 toggle", touch = "SPRINT toggle" },
	{ action = "Crouch / Slide", keys = "hold C / Left Ctrl", pad = "hold B", touch = "SLIDE toggle" },
	{ action = "Jump / Vault / Mantle", keys = "Space", pad = "A", touch = "jump" },
	{ action = "Ability", keys = "Q", pad = "X", touch = "ABILITY" },
	{ action = "Gadget 1 / 2", keys = "E / F", pad = "LB / RB", touch = "G1 / G2" },
	{ action = "Camera 1P/3P (dev)", keys = "V", pad = "D-pad up", touch = "-" },
	{ action = "Dev panel", keys = "F4", pad = "D-pad down", touch = "-" },
	{ action = "Free cursor", keys = "Left Alt", pad = "-", touch = "-" },
}

type Handlers = {
	sprint: (boolean) -> (),
	sprintToggle: () -> (),
	crouch: (boolean) -> (),
	crouchToggle: () -> (),
	ability: () -> (),
	abilityUp: (() -> ())?, -- Q released (Shockwave v2 hold-to-empower)
	gadget: (number, boolean?) -> (), -- (slot, down); release events added for Remote Detonator hold (Class Combat v1)
	camera: () -> (),
	panel: () -> (),
}

local PRIORITY = Enum.ContextActionPriority.High.Value + 10

local function isTouch(obj: InputObject): boolean
	return obj.UserInputType == Enum.UserInputType.Touch
end

function MoveInput.Start(h: Handlers)
	ContextActionService:BindActionAtPriority("MF_Sprint", function(_, state, obj)
		if isTouch(obj) or obj.KeyCode == Enum.KeyCode.ButtonL3 then
			if state == Enum.UserInputState.Begin then
				h.sprintToggle()
			end
		elseif state == Enum.UserInputState.Begin then
			h.sprint(true)
		elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
			h.sprint(false)
		end
		return Enum.ContextActionResult.Sink
	end, true, PRIORITY, Enum.KeyCode.LeftShift, Enum.KeyCode.ButtonL3)

	ContextActionService:BindActionAtPriority("MF_Crouch", function(_, state, obj)
		if isTouch(obj) then
			if state == Enum.UserInputState.Begin then
				h.crouchToggle()
			end
		elseif state == Enum.UserInputState.Begin then
			h.crouch(true)
		elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
			h.crouch(false)
		end
		return Enum.ContextActionResult.Sink
	-- Owner 2026-12-02: Left Ctrl added as an alternate slide key. Known Studio-only hazard (Core Round Step 1D): in
	-- Studio test windows Ctrl + A / Ctrl + D are Studio's Select All / Duplicate, so sliding while strafing can duplicate
	-- the selection in that window. Not an issue in the Roblox player. C stays the safe key in Studio.
	end, true, PRIORITY, Enum.KeyCode.C, Enum.KeyCode.LeftControl, Enum.KeyCode.ButtonB)

	ContextActionService:BindActionAtPriority("MF_Ability", function(_, state)
		if state == Enum.UserInputState.Begin then
			h.ability()
		elseif state == Enum.UserInputState.End and h.abilityUp then
			h.abilityUp()
		end
		return Enum.ContextActionResult.Sink
	end, true, PRIORITY, Enum.KeyCode.Q, Enum.KeyCode.ButtonX)

	ContextActionService:BindActionAtPriority("MF_Gadget1", function(_, state)
		if state == Enum.UserInputState.Begin then
			h.gadget(1, true)
		elseif state == Enum.UserInputState.End then
			h.gadget(1, false)
		end
		return Enum.ContextActionResult.Sink
	end, true, PRIORITY, Enum.KeyCode.E, Enum.KeyCode.ButtonL1)

	ContextActionService:BindActionAtPriority("MF_Gadget2", function(_, state)
		if state == Enum.UserInputState.Begin then
			h.gadget(2, true)
		elseif state == Enum.UserInputState.End then
			h.gadget(2, false)
		end
		return Enum.ContextActionResult.Sink
	end, true, PRIORITY, Enum.KeyCode.F, Enum.KeyCode.ButtonR1)

	ContextActionService:BindActionAtPriority("MF_Camera", function(_, state)
		if state == Enum.UserInputState.Begin then
			h.camera()
		end
		return Enum.ContextActionResult.Sink
	end, false, PRIORITY, Enum.KeyCode.V, Enum.KeyCode.DPadUp)

	ContextActionService:BindActionAtPriority("MF_Panel", function(_, state)
		if state == Enum.UserInputState.Begin then
			h.panel()
		end
		return Enum.ContextActionResult.Sink
	end, false, PRIORITY, Enum.KeyCode.F4, Enum.KeyCode.DPadDown)

	-- touch layout (inside Roblox's ContextActionGui; the native jump button sits bottom-right)
	ContextActionService:SetTitle("MF_Sprint", "SPRINT")
	ContextActionService:SetTitle("MF_Crouch", "SLIDE")
	ContextActionService:SetTitle("MF_Ability", "ABILITY")
	ContextActionService:SetTitle("MF_Gadget1", "G1")
	ContextActionService:SetTitle("MF_Gadget2", "G2")
	ContextActionService:SetPosition("MF_Ability", UDim2.new(1, -110, 1, -235))
	ContextActionService:SetPosition("MF_Crouch", UDim2.new(1, -190, 1, -90))
	ContextActionService:SetPosition("MF_Sprint", UDim2.new(1, -265, 1, -110))
	ContextActionService:SetPosition("MF_Gadget1", UDim2.new(1, -190, 1, -170))
	ContextActionService:SetPosition("MF_Gadget2", UDim2.new(1, -40, 1, -260))

	-- losing focus (alt-tab) releases held actions so nothing is stuck
	UserInputService.WindowFocusReleased:Connect(function()
		h.sprint(false)
		h.crouch(false)
	end)
end

return MoveInput
