--!strict
-- Camera lock (client/CameraLock) and how characters turn. Every character
-- uses this, with or without a custom rig.

local CameraConfig = {
	Lock = {
		Keys = { Enum.KeyCode.LeftControl, Enum.KeyCode.RightControl }, -- toggle
		-- Extra camera offset while locked. X = right, Y = up, Z = back.
		CameraOffset = Vector3.new(0, 0, 0),
	},

	Dot = {
		Size = 4, -- pixels
		Color = Color3.fromRGB(255, 255, 255),
		Transparency = 0.15,
	},

	-- Phones only.
	TouchButton = {
		Size = 44, -- pixels
		Position = UDim2.new(1, -16, 0.4, 0), -- right edge, middle of the button
		TextSize = 12,
		TextOff = "Lock",
		TextOn = "Lock\nON",
		Color = Color3.fromRGB(20, 20, 20),
		TextColor = Color3.fromRGB(255, 255, 255),
		Transparency = 0.4,
	},

	-- How fast the body turns (5 = slow, 200 = instant).
	Turn = {
		Free = 25, -- towards the movement direction
		Locked = 50, -- towards the camera
	},
	-- Free camera: seconds the body keeps facing the camera after an attack or
	-- ability. Longer hitboxes keep it facing until they end.
	AttackFaceTime = 0.4,
	-- Zoomed in closer than this counts as first person, where the body faces
	-- the camera like in lock mode.
	FirstPersonDistance = 0.75,
}

return CameraConfig
