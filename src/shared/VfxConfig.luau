--!strict
-- Every number and texture for the sound attacks' looks: the waves in the world
-- (client/SoundVfx) and on the screen of whoever is caught (client/SoundWave).
-- Only looks. How far the waves reach comes from the attack's real hitbox in
-- SirenHeadConfig, so they always match. The groups are named after Attack.Id.
--
-- Sizes are studs across, times are seconds, angles are degrees, transparency
-- is 0 (solid) to 1 (invisible). In the list of fields used by most layers:
--   Textures   names from Textures below; one is picked at random each time
--   Time       how long one lives
--   StartSize  size when it appears
--   EndSize    size at the end, or...
--   EndScale   ...a multiple of the attack's real size
--   FadeFrom   transparency when it appears. It always ends at 1.
--   Spin       degrees per second, in a random direction

local VFX = {
	-- Id = "" leaves a texture out (one warning, everything else still shows).
	-- Fill = how much of the image's width the drawing takes up; the rest is
	-- empty margin. Used to make the visible edge end where the attack ends.
	Textures = {
		-- Rings
		circle_1 = { Id = "rbxassetid://104903482059645", Fill = 0.73 },
		circle_2 = { Id = "rbxassetid://88092779386526", Fill = 0.7 },
		circle_3 = { Id = "rbxassetid://81198251431967", Fill = 0.9 },
		circle_4 = { Id = "rbxassetid://88232903592000", Fill = 0.77 },
		-- Crescents
		circle_7 = { Id = "rbxassetid://93662469130308", Fill = 0.94 },
		circle_8 = { Id = "rbxassetid://124144428451593", Fill = 0.94 },
		slash_3 = { Id = "rbxassetid://137181534675052", Fill = 0.73 },
		-- Soft burst
		circle_5 = { Id = "rbxassetid://97210179990300", Fill = 0.47 },
		-- Light rings
		light_1 = { Id = "rbxassetid://88254368407165", Fill = 0.83 },
		light_2 = { Id = "rbxassetid://92637029629919", Fill = 0.86 },
		light_3 = { Id = "rbxassetid://113133236588392", Fill = 0.87 },
		-- Smoke (Fill isn't used)
		smoke_2 = { Id = "rbxassetid://102720044731651", Fill = 1 },
		smoke_3 = { Id = "rbxassetid://77110529590171", Fill = 1 },
		smoke_4 = { Id = "rbxassetid://105995907751669", Fill = 1 },
	} :: { [string]: { Id: string, Fill: number } },

	Tint = Color3.fromRGB(235, 235, 240),
	-- Only smoke has these two settings. Roblox always draws the rings (decals)
	-- as if they were 0 and 1.
	LightEmission = 0, -- 1 = glows
	LightInfluence = 1, -- 0 = ignores the place's lighting

	MaxPlanes = 40, -- rings alive at once, for all players together; more are skipped
	PlaneThickness = 0.05, -- studs
	FadePower = 2, -- 1 = fades evenly, 2 = stays clear longer and fades late
	GroundSearch = 60, -- studs below the body to look for the floor
	GroundGap = 0.3, -- studs flat rings float above the floor

	-- Invisible except that it bends what's behind it. Only on high graphics
	-- quality and never on phones.
	Glass = {
		Enabled = true,
		MaxGlass = 6,
		Transparency = 0.9, -- at the start; ends at 1
		-- Studs it's moved away from the camera. Glass can hide other see-through
		-- things behind it; this puts it behind the rings instead.
		PushBack = 3,
	},

	SonicBlast = {
		WaveInterval = 0.12,
		-- Where it comes from: this bone, plus studs right, up and forwards.
		Mouth = { Bone = "Head_1", Offset = Vector3.new(0, 0, 1.5) },

		-- Upright rings that fly from the mouth to the end of the cone.
		Rings = {
			Textures = { "circle_1", "circle_2", "circle_3", "circle_4" },
			Time = 0.45,
			StartSize = 3,
			EndScale = 1, -- x the cone's width at its end
			EndHeight = 3, -- studs above the middle of the body where they end up
			FadeFrom = 0.15,
			Spin = 90,
			Jitter = 0.5, -- studs each one is off to the side, at most
		},
		-- Crescents just in front of the rings.
		Fronts = {
			Textures = { "circle_7", "circle_8", "slash_3" },
			Every = 2, -- with every 2nd ring
			Time = 0.38,
			Lead = 2.5, -- studs ahead
			StartSize = 4,
			EndScale = 1.15,
			FadeFrom = 0.1,
			Spin = 90,
		},
		-- Pulses at the mouth.
		MouthLight = {
			Textures = { "light_1", "light_2", "light_3" },
			Time = 0.3, -- one pulse; the next starts right after
			StartSize = 4,
			EndSize = 8,
			FadeFrom = 0.3, -- at its clearest, in the middle of the pulse
			Spin = 90,
		},
		StartBurst = {
			Textures = { "circle_5" },
			Time = 0.35,
			StartSize = 3,
			EndSize = 14,
			FadeFrom = 0.2,
		},
		-- Dust along the floor under the cone.
		Smoke = {
			Textures = { "smoke_2", "smoke_3", "smoke_4" },
			-- One source at each combination of these two:
			Distances = { 0.3, 0.6, 0.9 }, -- x the cone's length
			Sides = { -0.6, 0.6 }, -- -1 = left edge of the cone, 1 = right edge
			Rate = 42, -- particles per second, all sources together
			Lifetime = NumberRange.new(0.6, 1.1),
			Speed = NumberRange.new(10, 18), -- studs/s, away from the body
			Drag = 2,
			LiftAngle = 12, -- upwards
			Spread = 20,
			Rise = 2, -- studs/s² upwards
			StartSize = 3,
			EndSize = 9,
			FadeFrom = 0.35,
			RotSpeed = NumberRange.new(-40, 40),
		},
		Glass = {
			Every = 2, -- with every 2nd ring
			Shape = "Disc", -- "Disc" (faces the same way as the ring) or "Sphere"
			Thickness = 1, -- of a disc
			SizeScale = 1, -- x the ring's size
		},
	},

	DeafeningCry = {
		WaveInterval = 0.18,
		Mouth = { Bone = "Head_1", Offset = Vector3.new(0, 0, 0) },

		StartBurst = {
			Textures = { "circle_5" },
			Time = 0.4,
			StartSize = 4,
			EndSize = 24,
			FadeFrom = 0.2,
		},
		StartLight = {
			Textures = { "light_3" },
			Time = 0.4,
			StartSize = 4,
			EndSize = 28,
			FadeFrom = 0.15,
			Spin = 90,
		},
		-- Flat on the floor, out to the real radius.
		GroundRings = {
			Textures = { "circle_2", "circle_3" },
			Time = 0.5,
			StartSize = 4,
			EndScale = 1, -- x the area's width
			FadeFrom = 0.15,
			Spin = 90,
		},
		-- Around the upper body, at random angles.
		TiltedRings = {
			Textures = { "circle_1", "circle_4", "light_1", "light_2" },
			MinCount = 1, -- per wave
			MaxCount = 2,
			MinTilt = 30,
			MaxTilt = 70,
			Height = 5, -- studs above the middle of the body
			Time = 0.5,
			StartSize = 4,
			EndScale = 0.7,
			FadeFrom = 0.2,
			Spin = 120,
		},
		-- Puffs around the edge of the area.
		Smoke = {
			Textures = { "smoke_2", "smoke_3", "smoke_4" },
			Interval = 0.5, -- between puffs
			Points = 12, -- sources around the circle
			Count = 2, -- particles per source and puff
			Edge = 0.8, -- x the radius
			Lifetime = NumberRange.new(0.7, 1.2),
			Speed = NumberRange.new(8, 14),
			Drag = 2,
			LiftAngle = 10,
			Spread = 25,
			Rise = 2,
			StartSize = 4,
			EndSize = 10,
			FadeFrom = 0.35,
			RotSpeed = NumberRange.new(-40, 40),
		},
		Glass = {
			Every = 1,
			Time = 0.5,
			StartSize = 2,
			EndScale = 1, -- x the area's width
			GroundThickness = 0.6, -- of the flat one on the floor
		},
	},

	-- On the screen of everyone in the area, as long as they're in it. Strength
	-- is the attack's Distortion.Intensity x the role's Strength.
	Screen = {
		Roles = {
			-- Shake = the view also pulses and shakes.
			Survivor = { Strength = 1, Shake = false },
			Protector = { Strength = 1, Shake = true }, -- the Saviors
			Hunter = { Strength = 1.25, Shake = true },
		} :: { [string]: { Strength: number, Shake: boolean } },

		Rings = {
			Textures = { "light_2", "circle_4" },
			Interval = 0.3, -- between two rings
			GrowTime = 0.8, -- from the centre to EndScale
			EndScale = 1.1, -- x the screen's diagonal
			FadeFrom = 0.35, -- at strength 1...
			FaintFadeFrom = 0.75, -- ...and near 0
		},
		AttackTime = 0.15, -- to full strength
		ReleaseTime = 0.35, -- back to nothing after leaving the area
		Blur = 6, -- BlurEffect size
		FovPulse = 4, -- degrees the view widens and narrows
		FovPulseRate = 2.5, -- times per second
		ShakeRoll = 1, -- degrees the view tilts
		ShakeOffset = 0.15, -- studs it moves
		ShakeRate = 10, -- how fast
		-- With Roblox's "Reduce Motion" setting on, only the rings and blur show.
	},
}

return VFX
