--!strict
-- How the sound wave on your screen looks (client/SoundWave) when a sound
-- attack reaches you. Only looks; it never changes what you can do.
-- Each attack has its own Distortion = { Duration, Intensity, Radius }:
--   Duration   seconds the whole effect lasts
--   Intensity  0 to 1. The strengths below are for Intensity 1.
--   Radius     studs it reaches (checked by server/Combat/SoundWave)

local SoundWaveConfig = {
	Rings = {
		Interval = 0.13, -- seconds between two rings
		GrowTime = 0.5, -- seconds a ring takes from the centre to the corners
		Thickness = 7, -- pixels on a 720 high screen; at least MinThickness
		MinThickness = 2,
		Transparency = 0.35, -- at Intensity 1...
		FaintTransparency = 0.7, -- ...and near 0
		Colors = { -- taken in turn
			Color3.fromRGB(240, 240, 240),
			Color3.fromRGB(150, 150, 150),
		},
	},

	-- The rest is strongest after AttackTime, then fades until Duration is over.
	AttackTime = 0.08, -- seconds
	FovPulse = 6, -- degrees the view widens and narrows
	FovPulseRate = 3, -- times per second
	ShakeRoll = 1.5, -- degrees the view tilts
	ShakeOffset = 0.2, -- studs it moves
	ShakeRate = 12, -- how fast
	Blur = 8, -- BlurEffect size
	-- With Roblox's "Reduce Motion" setting on, only the rings and blur show.
}

return SoundWaveConfig
