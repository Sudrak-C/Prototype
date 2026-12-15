--!strict
-- Camera lock (client/CameraLock) and how characters turn. Every character
-- uses this, with or without a custom rig.

local CameraConfig = {
	Lock = {
		Keys = { Enum.KeyCode.LeftControl, Enum.KeyCode.RightControl }, -- toggle
		-- Extra camera offset while locked. X = right, Y = up, Z = back.
		CameraOffset = Vector3.new(0, 0, 0),
		OffsetTime = 0.25, -- seconds to slide to and from CameraOffset
		-- Seconds for mouse look to ease in after entering or leaving lock.
		EaseTime = 0.25,
	},

	-- Shown in the centre while locked. Set Image to "rbxassetid://..." to
	-- replace the dot with your own crosshair (and raise Size to fit it).
	Crosshair = {
		Image = "", -- "" = plain round dot
		Size = 4, -- pixels
		Color = Color3.fromRGB(255, 255, 255), -- tints the image too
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

	-- How the body turns.
	Turn = {
		Free = 25, -- towards the movement direction (5 = slow, 200 = instant)
		LockedTime = 0.1, -- seconds to catch up with the camera (higher = softer)
		LockedMaxSpeed = 720, -- fastest turn towards the camera, degrees/s
	},

	-- Free camera only: turn the body to the camera when attacking? Off = the
	-- attack goes where the body already faces.
	FaceCameraOnM1 = false,
	FaceCameraOnAbility = false,
	-- With those on: seconds the body keeps facing the camera afterwards.
	-- Longer hitboxes keep it facing until they end.
	AttackFaceTime = 0.4,

	-- Zoomed in closer than this counts as first person, where the body faces
	-- the camera like in lock mode.
	FirstPersonDistance = 0.75,
}

return CameraConfig
