--!strict
-- Camera lock (client/CameraLock) and how characters turn. Every character
-- uses this, with or without a custom rig.

local CameraConfig = {
	-- Studs from the body, after the heli's camera gives it back (client/PlayerCamera).
	DefaultZoom = 12.5,
	-- How close and how far the Survivor can zoom, so they stay in third person. They
	-- start at DefaultZoom.
	SurvivorZoom = { Min = 6, Max = 20 },

	Lock = {
		Keys = { Enum.KeyCode.LeftControl, Enum.KeyCode.RightControl }, -- toggle
		-- While locked the camera looks over the character's shoulder, so the dot
		-- has a clear view. In studs, along the camera's own right and up, and
		-- multiplied by the character's LockOffsetScale (default 1).
		LockShoulderOffsetX = 2,
		LockShoulderOffsetY = 0.5,
		LockShoulderSide = "Right", -- or "Left"; /lockside flips it live
		LockOffsetBlendTime = 0.2, -- seconds to slide in, out and to the other side
		LockWallGap = 0.5, -- studs the shifted camera keeps from walls beside you

		-- While locked, attacks go from the body to whoever the dot is on: the
		-- first one within this many studs to each side of the dot's line...
		LockAimWidth = 2.5,
		LockAimRange = 30, -- ...and this close. Nobody there = straight ahead.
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
