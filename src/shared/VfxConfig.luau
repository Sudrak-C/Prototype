--!strict
-- Every number and texture for how the sound attacks look and feel: the waves
-- in the world (client/SoundVfx), the effect on the screen (client/SoundWave)
-- and the camera shake (client/CameraShake). Only looks. How far the waves reach
-- comes from the attack's real hitbox in SirenHeadConfig, so they always match.
-- /vfxtest shows both attacks over and over, without damage.
--
-- Sizes are studs across, times are seconds, angles are degrees, transparency
-- is 0 (solid) to 1 (invisible).
--
-- Each attack is a pile of layers, in sets:
--   Release  once, on the key press
--   Stream   each layer again and again, every Interval
--   Pulse    all of them together, every PulseInterval
--   Beat     once at each of the Beats (shares of the attack's time)
--   End      once when it ends by itself (not when it's interrupted)
--
-- A layer's Kind says where it goes:
--   Fly     upright, from the origin to the end of the cone
--   Streak  a line along the side of the cone, flying outwards
--   Skid    flat on the floor, sliding down the cone
--   Ground  flat on the floor around the feet, growing
--   Orbit   tilted, growing around the origin while it goes round it
--   Face    at the origin, always facing the camera
--   Smoke   puffs from one of the attack's smoke sources
--
-- Fields of every layer except Smoke:
--   Textures   names from Textures below; one is picked at random each time
--   Glass      "Disc" or "Ball" instead of Textures: bends what's behind it
--   Count      how many at once (default 1)
--   Delay      seconds to wait first (Release, Pulse, Beat and End)
--   Interval   seconds between two (Stream)
--   Time       how long one lives
--   StartSize  size when it appears
--   EndSize    size at the end, or...
--   EndScale   ...a share of the attack's real width
--   Ease       1 = grows evenly, higher = explodes first and then slows down
--   FadeFrom   transparency when it appears. It always ends at 1.
--   Hold       share of its life before it starts to fade
--   Spin       degrees per second, in a random direction
--   Vary       0 to 1: random difference in size (only smaller) and time
-- Only some kinds:
--   Fly     Wobble (degrees it may tilt), Jitter (studs it may be off to the
--           side), Reach (share of the cone it flies, default 1)
--   Streak  From, To (shares of the cone)
--   Skid    Reach
--   Orbit   MinTilt, MaxTilt, Orbit (degrees per second around the origin)
--   Face    Height (studs above the origin)
-- Smoke:
--   Source  name in the attack's Smoke table
--   Count   puffs from each of its spots
--   Chance  0 to 1 that a spot puffs at all (default 1)
--   Sweep   seconds until the furthest spot goes off, so it tears outwards

export type Feel = {
	Rings: number, Blur: number,
	Kick: number, FovPunch: number, Rumble: number, FovHold: number, FovPulse: number,
	PulseKick: number, BeatKick: number, EndKick: number, Turn: number,
}

local SMOKE = { "smoke_2", "smoke_3", "smoke_4" }

local VFX = {
	-- Id = "" leaves a texture out (one warning, everything else still shows).
	-- Fill = how much of the image's width the drawing takes up; the rest is
	-- empty margin. Used to make the visible edge end where the attack ends.
	Textures = {
		-- Rings. 2 and 3 are the strong ones; 1 and 4 are very faint.
		circle_1 = { Id = "rbxassetid://104903482059645", Fill = 0.73 },
		circle_2 = { Id = "rbxassetid://88092779386526", Fill = 0.7 },
		circle_3 = { Id = "rbxassetid://81198251431967", Fill = 0.9 },
		circle_4 = { Id = "rbxassetid://88232903592000", Fill = 0.77 },
		-- Crescents
		circle_7 = { Id = "rbxassetid://93662469130308", Fill = 0.94 },
		circle_8 = { Id = "rbxassetid://124144428451593", Fill = 0.94 },
		slash_3 = { Id = "rbxassetid://137181534675052", Fill = 0.73 },
		-- Soft ball. Not used by any layer: it looks like a little sun.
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
	-- x the tint of the images (not the smoke). The place's light falls on them,
	-- so at 1 they look grey-blue in the shade. Much higher starts to glow.
	Brightness = 1.6,
	-- Only smoke has these two settings. Roblox always draws the rings (decals)
	-- as if they were 0 and 1.
	LightEmission = 0, -- 1 = glows
	LightInfluence = 1, -- 0 = ignores the place's lighting

	-- Images alive at once, for all players together. When it's full the most
	-- faded one makes room.
	MaxPlanes = 70,
	PlaneThickness = 0.05, -- studs
	FadePower = 1.6, -- 1 = fades evenly, 2 = stays clear longer and fades late
	GroundSearch = 60, -- studs below the body to look for the floor
	GroundGap = 0.35, -- studs flat rings float above the floor
	TurnSpeed = 15, -- how fast the waves follow when the blast turns

	-- Invisible except that it bends what's behind it. Only on high graphics
	-- quality and never on phones.
	Glass = {
		Enabled = true,
		MaxGlass = 8,
		-- Studs it's moved away from the camera, sideways. Glass hides see-through
		-- things behind it; this puts it behind the rings instead.
		PushBack = 2,
	},

	-- Camera shake. An amount of 1 moves and turns the camera by Move and Turn.
	Shake = {
		Move = Vector3.new(0.6, 0.55, 0.25), -- studs right, up and back
		Turn = Vector3.new(1.1, 0.8, 1.7), -- degrees up/down, left/right and tilt
		-- Noise added together: Rate = shakes per second, Weight = its share.
		-- The slow one is the weight of it, the fast ones the rattle.
		Layers = {
			{ Rate = 7, Weight = 1 },
			{ Rate = 16, Weight = 0.55 },
			{ Rate = 31, Weight = 0.25 },
		},
		KickHalfLife = 0.13, -- seconds until a kick is half as strong
		MaxAmount = 2.4, -- more than this is never added together
		-- A kick also throws the camera back and up a little, per amount of 1.
		PushBack = 0.9, -- studs
		PushUp = 0.8, -- degrees
		PushHalfLife = 0.09,
		FovHalfLife = 0.16, -- of the wider view after a kick
		PunchSpeed = 45, -- how hard the push and wider view snap in
		HoldSpeed = 9, -- how fast a rumble comes and goes
		MaxFov = 26, -- degrees wider, at most
		-- With Roblox's "Reduce Motion" setting on there's no shake or wider view.
	},

	-- What each player feels. Who's caught is x the attack's
	-- Distortion.Intensity in SirenHeadConfig; the others x its ShakeScale below.
	--   Rings      strength of the rings on the screen (0 = none)
	--   Blur       BlurEffect size
	--   Kick       shake when it starts, or the moment you're caught
	--   FovPunch   degrees the view gets wider at that moment
	--   Rumble     shake the whole time
	--   FovHold    degrees the view stays wider the whole time
	--   FovPulse   degrees it swings around that, FovPulseRate times per second
	--   PulseKick  extra shake on every Pulse
	--   BeatKick   ...on every Beat
	--   EndKick    ...on the last wave
	--   Turn       share of the shake that turns the view (0 = it only moves)
	Roles = {
		-- Siren Head itself. Heavy, but the rumble is low enough to aim with.
		Caster = {
			Rings = 0, Blur = 0,
			Kick = 1.7, FovPunch = 16, Rumble = 0.3, FovHold = 5, FovPulse = 0,
			PulseKick = 0.22, BeatKick = 1.2, EndKick = 1.1, Turn = 1,
		},
		-- Caught in the attack, by role.
		Hunter = {
			Rings = 1.35, Blur = 14,
			Kick = 2.3, FovPunch = 20, Rumble = 0.85, FovHold = 8, FovPulse = 6,
			PulseKick = 0.4, BeatKick = 1.4, EndKick = 1.4, Turn = 1,
		},
		Protector = { -- the other Saviors
			Rings = 1, Blur = 9,
			Kick = 1.5, FovPunch = 13, Rumble = 0.5, FovHold = 5, FovPulse = 3,
			PulseKick = 0.25, BeatKick = 0.9, EndKick = 0.9, Turn = 1,
		},
		Survivor = { -- only on the screen: the view itself never moves
			Rings = 1, Blur = 6,
			Kick = 0, FovPunch = 0, Rumble = 0, FovHold = 0, FovPulse = 0,
			PulseKick = 0, BeatKick = 0, EndKick = 0, Turn = 0,
		},
		-- Anyone not caught but within NearbyRange x its reach.
		Nearby = {
			Rings = 0, Blur = 0,
			Kick = 0.4, FovPunch = 0, Rumble = 0.14, FovHold = 0, FovPulse = 0,
			PulseKick = 0.06, BeatKick = 0.2, EndKick = 0.25, Turn = 0,
		},
	} :: { [string]: Feel },
	NearbyRange = 2,
	NearbyFarStrength = 0.35, -- x Nearby at the edge of that; 1 up close

	SonicBlast = {
		-- The sound comes from this bone as the animation moves it, plus studs
		-- right, up and forwards. It goes the way the attack does; AxisFix turns
		-- that (degrees up, left, rolled) if it should ever come out crooked.
		Origin = {
			Bone = "mixamorig:Head",
			Offset = Vector3.new(0, 0.8, 1.2),
			AxisFix = Vector3.new(0, 0, 0),
		},
		EndHeight = 5, -- studs above the middle of the body where the waves end up
		ShakeScale = 1,
		PulseInterval = 0.3,
		Beats = { 0.21 }, -- both arms are thrust out here

		Release = {
			-- The burst out of the siren.
			{ Kind = "Face", Textures = { "circle_3" }, Time = 0.38, StartSize = 3, EndSize = 30, Ease = 3, FadeFrom = 0, Hold = 0.2, Spin = 60 },
			{ Kind = "Face", Textures = { "circle_8" }, Count = 3, Time = 0.45, StartSize = 4, EndSize = 24, Ease = 3, FadeFrom = 0, Hold = 0.2, Spin = 420, Vary = 0.35 },
			{ Kind = "Face", Textures = { "light_1" }, Time = 0.16, StartSize = 5, EndSize = 13, Ease = 2, FadeFrom = 0.25, Spin = 90 },
			-- A wall of rings down the cone.
			{ Kind = "Fly", Textures = { "circle_3" }, Time = 0.42, StartSize = 5, EndScale = 1, Ease = 2.4, FadeFrom = 0, Hold = 0.35, Spin = 60 },
			{ Kind = "Fly", Textures = { "circle_2" }, Delay = 0.05, Time = 0.46, StartSize = 4, EndScale = 0.92, Ease = 2.2, FadeFrom = 0, Hold = 0.3, Spin = 90 },
			{ Kind = "Fly", Textures = { "light_3" }, Delay = 0.03, Time = 0.7, StartSize = 4, EndScale = 0.95, Ease = 2.8, FadeFrom = 0.1, Hold = 0.3, Spin = 50 },
			-- The shockwave on the floor.
			{ Kind = "Ground", Textures = { "circle_3" }, Time = 0.5, StartSize = 4, EndSize = 34, Ease = 2.6, FadeFrom = 0, Hold = 0.25, Spin = 60 },
			{ Kind = "Ground", Textures = { "light_2" }, Delay = 0.06, Time = 0.8, StartSize = 4, EndSize = 26, Ease = 2.6, FadeFrom = 0.1, Hold = 0.2, Spin = 40 },
			{ Kind = "Skid", Textures = { "circle_3" }, Time = 0.5, StartSize = 6, EndScale = 0.75, Reach = 0.6, Ease = 2.2, FadeFrom = 0, Hold = 0.3, Spin = 40 },
			{ Kind = "Smoke", Source = "Feet", Count = 4 },
			{ Kind = "Smoke", Source = "Trench", Count = 4, Sweep = 0.28 },
			{ Kind = "Smoke", Source = "Mouth", Count = 10 },
			{ Kind = "Face", Glass = "Ball", Time = 0.35, StartSize = 3, EndSize = 26, Ease = 2.5, FadeFrom = 0.75 },
			{ Kind = "Fly", Glass = "Disc", Thickness = 1.5, Time = 0.4, StartSize = 5, EndScale = 0.9, Ease = 2.2, FadeFrom = 0.75 },
		} :: { any },
		Stream = {
			-- The tunnel: the dense main rings...
			{ Kind = "Fly", Interval = 0.06, Textures = { "circle_2", "circle_3", "circle_2" }, Time = 0.5, StartSize = 2.5, EndScale = 1, Ease = 1.1, FadeFrom = 0, Hold = 0.3, Spin = 90, Wobble = 7, Jitter = 0.5, Vary = 0.16 },
			-- ...thin ones that overtake them...
			{ Kind = "Fly", Interval = 0.13, Textures = { "circle_2" }, Time = 0.28, StartSize = 1.5, EndScale = 0.62, Ease = 1, FadeFrom = 0.05, Hold = 0.4, Spin = 140, Wobble = 10, Jitter = 0.8, Vary = 0.25 },
			-- ...slow thick ones that stay behind...
			{ Kind = "Fly", Interval = 0.2, Textures = { "light_2", "light_3" }, Time = 0.85, StartSize = 4, EndScale = 0.95, Ease = 1.35, FadeFrom = 0.15, Hold = 0.25, Spin = 45, Wobble = 12, Jitter = 1, Vary = 0.2 },
			-- ...and a faint haze of air between them.
			{ Kind = "Fly", Interval = 0.17, Textures = { "circle_1", "circle_4" }, Time = 0.6, StartSize = 4, EndScale = 1, Ease = 1.2, FadeFrom = 0, Hold = 0.35, Spin = 60, Wobble = 5, Vary = 0.2 },
			-- Crescents whirling round the front.
			{ Kind = "Fly", Interval = 0.12, Count = 2, Textures = { "circle_7", "circle_8", "circle_8" }, Time = 0.38, StartSize = 3.5, EndScale = 1, Ease = 1.1, FadeFrom = 0, Hold = 0.35, Spin = 480, Wobble = 14, Jitter = 0.6, Vary = 0.3 },
			-- Speed lines along the side of the cone.
			{ Kind = "Streak", Interval = 0.08, Textures = { "slash_3" }, Time = 0.28, StartSize = 6, EndSize = 20, Ease = 1.1, From = 0.12, To = 0.85, FadeFrom = 0.3, Hold = 0.3, Vary = 0.4 },
			-- Rings tearing along the floor.
			{ Kind = "Skid", Interval = 0.2, Textures = { "circle_3", "light_2" }, Time = 0.55, StartSize = 5, EndScale = 0.75, Reach = 0.6, Ease = 1.6, FadeFrom = 0.1, Hold = 0.25, Spin = 90, Vary = 0.25 },
			-- Quick light at the siren.
			{ Kind = "Face", Interval = 0.15, Textures = { "light_1", "light_2" }, Time = 0.16, StartSize = 3, EndSize = 8, Ease = 2, FadeFrom = 0.4, Spin = 120, Vary = 0.3 },
			{ Kind = "Smoke", Interval = 0.09, Source = "Trench", Count = 1, Chance = 0.55 },
			{ Kind = "Smoke", Interval = 0.1, Source = "Mouth", Count = 1 },
		} :: { any },
		Pulse = {
			{ Kind = "Fly", Textures = { "circle_3" }, Time = 0.4, StartSize = 5, EndScale = 1, Ease = 1.4, FadeFrom = 0, Hold = 0.45, Spin = 70 },
			{ Kind = "Fly", Textures = { "circle_8" }, Count = 2, Time = 0.34, StartSize = 5, EndScale = 1, Ease = 1.3, FadeFrom = 0, Hold = 0.45, Spin = 560, Vary = 0.15 },
			{ Kind = "Face", Textures = { "circle_2" }, Time = 0.24, StartSize = 3, EndSize = 14, Ease = 2.5, FadeFrom = 0.1, Hold = 0.15, Vary = 0.2 },
			{ Kind = "Fly", Glass = "Disc", Thickness = 1.2, Time = 0.3, StartSize = 4, EndScale = 0.8, Ease = 1.4, FadeFrom = 0.8 },
			{ Kind = "Smoke", Source = "Trench", Count = 1, Sweep = 0.2 },
		} :: { any },
		Beat = {
			{ Kind = "Face", Textures = { "circle_3" }, Time = 0.34, StartSize = 3, EndSize = 26, Ease = 3, FadeFrom = 0, Hold = 0.2, Spin = 60 },
			{ Kind = "Fly", Textures = { "circle_3" }, Count = 2, Time = 0.45, StartSize = 5, EndScale = 1, Ease = 2.2, FadeFrom = 0, Hold = 0.4, Spin = 80, Wobble = 8, Vary = 0.15 },
			{ Kind = "Fly", Textures = { "light_3" }, Delay = 0.04, Time = 0.75, StartSize = 4, EndScale = 0.95, Ease = 2.6, FadeFrom = 0.1, Hold = 0.3, Spin = 40 },
			{ Kind = "Ground", Textures = { "circle_3" }, Time = 0.5, StartSize = 4, EndSize = 30, Ease = 2.6, FadeFrom = 0, Hold = 0.2 },
			{ Kind = "Smoke", Source = "Feet", Count = 3 },
			{ Kind = "Smoke", Source = "Trench", Count = 3, Sweep = 0.25 },
			{ Kind = "Face", Glass = "Ball", Time = 0.3, StartSize = 3, EndSize = 20, Ease = 2.5, FadeFrom = 0.78 },
		} :: { any },
		End = {
			{ Kind = "Fly", Textures = { "circle_3" }, Time = 0.6, StartSize = 6, EndScale = 1, Ease = 2, FadeFrom = 0, Hold = 0.35, Spin = 50 },
			{ Kind = "Fly", Textures = { "light_2", "light_3" }, Count = 2, Delay = 0.05, Time = 1.3, StartSize = 6, EndScale = 0.95, Ease = 3, FadeFrom = 0.25, Hold = 0.2, Spin = 25, Wobble = 12, Vary = 0.2 },
			{ Kind = "Smoke", Source = "Trench", Count = 2, Sweep = 0.2 },
			{ Kind = "Smoke", Source = "Haze", Count = 3, Sweep = 0.15 },
			{ Kind = "Smoke", Source = "Mouth", Count = 5 },
		} :: { any },

		-- Where smoke comes out, and how it looks.
		--   Distances x Sides  a spot on the floor at each combination: shares of
		--                      the cone's length and half-angle (-1 = left edge)
		--   Points + Radius    or that many in a circle, studs from the feet
		--   Points + Edge      ...or a share of the attack's reach from them
		--   none of these      one spot at the origin, blowing the attack's way
		-- It blows away from the body; Splay turns it further to the sides.
		Smoke = {
			Trench = {
				Distances = { 0.12, 0.34, 0.58, 0.82 },
				Sides = { -0.6, 0, 0.6 },
				Splay = 40,
				Height = 0.5, -- studs above the floor
				Textures = SMOKE,
				Lifetime = NumberRange.new(0.6, 1.2),
				Speed = NumberRange.new(14, 30), -- studs/s
				Drag = 3,
				LiftAngle = 22, -- upwards
				Spread = 24,
				Rise = 4, -- studs/s² upwards
				StartSize = 5,
				EndSize = 16,
				FadeFrom = 0.1,
				RotSpeed = NumberRange.new(-60, 60),
			},
			Feet = {
				Points = 10,
				Radius = 3,
				Height = 0.5,
				Textures = SMOKE,
				Lifetime = NumberRange.new(0.6, 1.1),
				Speed = NumberRange.new(22, 40),
				Drag = 4,
				LiftAngle = 12,
				Spread = 18,
				Rise = 3,
				StartSize = 5,
				EndSize = 14,
				FadeFrom = 0.1,
				RotSpeed = NumberRange.new(-70, 70),
			},
			Mouth = {
				Textures = SMOKE,
				Lifetime = NumberRange.new(0.35, 0.6),
				Speed = NumberRange.new(30, 55),
				Drag = 2.5,
				LiftAngle = 0,
				Spread = 22,
				Rise = 2,
				StartSize = 2,
				EndSize = 10,
				FadeFrom = 0.35,
				RotSpeed = NumberRange.new(-90, 90),
			},
			Haze = {
				Distances = { 0.25, 0.55, 0.85 },
				Sides = { -0.5, 0.5 },
				Height = 3,
				Textures = SMOKE,
				Lifetime = NumberRange.new(1.8, 3),
				Speed = NumberRange.new(2, 6),
				Drag = 1,
				LiftAngle = 15,
				Spread = 40,
				Rise = 0.8,
				StartSize = 11,
				EndSize = 24,
				FadeFrom = 0.55,
				RotSpeed = NumberRange.new(-15, 15),
			},
		},
	},

	DeafeningCry = {
		-- Rings on the floor are around the middle of the body instead, like the
		-- real area.
		Origin = {
			Bone = "mixamorig:Spine2",
			Offset = Vector3.new(0, 0, 0),
			AxisFix = Vector3.new(0, 0, 0),
		},
		EndHeight = 0, -- not used: there's no cone
		ShakeScale = 1.15,
		PulseInterval = 0.4,
		Beats = { 0.5 }, -- it bends down into the cry here

		Release = {
			-- Out across the floor, in three speeds.
			{ Kind = "Ground", Textures = { "circle_3" }, Time = 0.5, StartSize = 5, EndScale = 1, Ease = 2.2, FadeFrom = 0, Hold = 0.4, Spin = 40 },
			{ Kind = "Ground", Textures = { "circle_2" }, Delay = 0.06, Time = 0.65, StartSize = 5, EndScale = 0.95, Ease = 2.2, FadeFrom = 0, Hold = 0.35, Spin = 60 },
			{ Kind = "Ground", Textures = { "light_3" }, Delay = 0.03, Time = 1, StartSize = 5, EndScale = 0.85, Ease = 2.6, FadeFrom = 0.1, Hold = 0.25, Spin = 30 },
			-- The edge of the dome, and crescents thrown out with it.
			{ Kind = "Face", Textures = { "circle_3" }, Time = 0.45, StartSize = 5, EndScale = 0.9, Ease = 2.4, FadeFrom = 0, Hold = 0.25, Spin = 40 },
			{ Kind = "Orbit", Textures = { "circle_3", "circle_2" }, Count = 3, Time = 0.6, StartSize = 5, EndScale = 0.9, Ease = 2.4, MinTilt = 25, MaxTilt = 75, Orbit = 140, FadeFrom = 0, Hold = 0.3, Spin = 60, Vary = 0.25 },
			{ Kind = "Orbit", Textures = { "circle_8" }, Count = 4, Time = 0.5, StartSize = 5, EndScale = 0.8, Ease = 2.4, MinTilt = 10, MaxTilt = 80, Orbit = 220, FadeFrom = 0, Hold = 0.3, Spin = 420, Vary = 0.4 },
			{ Kind = "Face", Textures = { "light_1" }, Time = 0.18, StartSize = 6, EndSize = 17, Ease = 2, FadeFrom = 0.3, Spin = 90 },
			{ Kind = "Smoke", Source = "Core", Count = 6 },
			{ Kind = "Smoke", Source = "Edge", Count = 2, Delay = 0.28 },
			-- Two domes inside each other. Their middle is under the floor, so they
			-- never hide the rings.
			{ Kind = "Face", Glass = "Ball", Height = -11, Time = 0.55, StartSize = 8, EndScale = 1, Ease = 2, FadeFrom = 0.72 },
			{ Kind = "Face", Glass = "Ball", Height = -11, Delay = 0.1, Time = 0.6, StartSize = 8, EndScale = 0.75, Ease = 2, FadeFrom = 0.75 },
		} :: { any },
		Stream = {
			-- Thin fast rings and slow thick ones on the floor, between the pulses.
			{ Kind = "Ground", Interval = 0.19, Textures = { "circle_2" }, Time = 0.5, StartSize = 4, EndScale = 1, Ease = 1.3, FadeFrom = 0.05, Hold = 0.35, Spin = 90, Vary = 0.12 },
			{ Kind = "Ground", Interval = 0.3, Textures = { "light_2", "light_3" }, Time = 1.05, StartSize = 5, EndScale = 0.85, Ease = 1.8, FadeFrom = 0.15, Hold = 0.3, Spin = 35, Vary = 0.2 },
			-- The dome: tilted rings going round the body...
			{ Kind = "Orbit", Interval = 0.15, Textures = { "circle_2", "circle_3", "light_2" }, Time = 0.85, StartSize = 5, EndScale = 0.85, Ease = 1.8, MinTilt = 30, MaxTilt = 85, Orbit = 110, FadeFrom = 0.08, Hold = 0.3, Spin = 70, Vary = 0.4 },
			-- ...crescents whipping round it...
			{ Kind = "Orbit", Interval = 0.1, Count = 1, Textures = { "circle_7", "circle_8", "circle_8" }, Time = 0.55, StartSize = 6, EndScale = 0.75, Ease = 1.6, MinTilt = 5, MaxTilt = 85, Orbit = 260, FadeFrom = 0, Hold = 0.35, Spin = 380, Vary = 0.55 },
			-- ...and its faint skin.
			{ Kind = "Face", Interval = 0.24, Textures = { "circle_1", "circle_4" }, Time = 0.7, StartSize = 6, EndScale = 0.95, Ease = 1.6, FadeFrom = 0, Hold = 0.4, Spin = 40, Vary = 0.3 },
			-- Quick light at the chest.
			{ Kind = "Face", Interval = 0.17, Textures = { "light_1", "light_2" }, Time = 0.18, StartSize = 4, EndSize = 11, Ease = 2, FadeFrom = 0.45, Spin = 120, Vary = 0.3 },
			{ Kind = "Smoke", Interval = 0.12, Source = "Core", Count = 1, Chance = 0.5 },
		} :: { any },
		Pulse = {
			{ Kind = "Ground", Textures = { "circle_3" }, Time = 0.55, StartSize = 5, EndScale = 1, Ease = 1.7, FadeFrom = 0, Hold = 0.4, Spin = 50 },
			{ Kind = "Ground", Textures = { "circle_8" }, Count = 2, Time = 0.5, StartSize = 6, EndScale = 0.95, Ease = 1.6, FadeFrom = 0, Hold = 0.35, Spin = 300, Vary = 0.2 },
			{ Kind = "Face", Textures = { "circle_3", "circle_2" }, Time = 0.5, StartSize = 5, EndScale = 0.7, Ease = 2, FadeFrom = 0.1, Hold = 0.2, Spin = 50, Vary = 0.15 },
			-- Goes off when the wave gets there.
			{ Kind = "Smoke", Source = "Edge", Count = 2, Delay = 0.3 },
			{ Kind = "Face", Glass = "Ball", Height = -11, Time = 0.55, StartSize = 8, EndScale = 1, Ease = 1.6, FadeFrom = 0.75 },
		} :: { any },
		Beat = {
			{ Kind = "Ground", Textures = { "circle_3" }, Count = 2, Time = 0.55, StartSize = 5, EndScale = 1, Ease = 2.2, FadeFrom = 0, Hold = 0.4, Spin = 60, Vary = 0.15 },
			{ Kind = "Face", Textures = { "circle_3" }, Time = 0.45, StartSize = 5, EndScale = 0.9, Ease = 2.4, FadeFrom = 0, Hold = 0.25, Spin = 40 },
			{ Kind = "Orbit", Textures = { "circle_3" }, Count = 2, Time = 0.6, StartSize = 5, EndScale = 0.9, Ease = 2.2, MinTilt = 35, MaxTilt = 80, Orbit = 160, FadeFrom = 0, Hold = 0.3, Spin = 60, Vary = 0.2 },
			{ Kind = "Smoke", Source = "Core", Count = 5 },
			{ Kind = "Smoke", Source = "Edge", Count = 2, Delay = 0.28 },
		} :: { any },
		End = {
			-- The last and biggest ring.
			{ Kind = "Ground", Textures = { "circle_3" }, Time = 0.8, StartSize = 6, EndScale = 1, Ease = 2.4, FadeFrom = 0, Hold = 0.5, Spin = 30 },
			{ Kind = "Ground", Textures = { "circle_2" }, Delay = 0.08, Time = 0.9, StartSize = 6, EndScale = 0.97, Ease = 2.4, FadeFrom = 0, Hold = 0.4, Spin = 50 },
			{ Kind = "Ground", Textures = { "light_3" }, Delay = 0.04, Time = 1.5, StartSize = 6, EndScale = 0.95, Ease = 3, FadeFrom = 0.1, Hold = 0.25, Spin = 20 },
			{ Kind = "Face", Textures = { "circle_3" }, Time = 0.7, StartSize = 6, EndScale = 1, Ease = 2.4, FadeFrom = 0, Hold = 0.35, Spin = 30 },
			{ Kind = "Face", Glass = "Ball", Height = -11, Time = 0.75, StartSize = 8, EndScale = 1, Ease = 2, FadeFrom = 0.7 },
			{ Kind = "Smoke", Source = "Core", Count = 4 },
			{ Kind = "Smoke", Source = "Edge", Count = 4, Delay = 0.35 },
			{ Kind = "Smoke", Source = "Haze", Count = 2, Delay = 0.1 },
		} :: { any },

		Smoke = {
			Core = {
				Points = 10,
				Radius = 3.5,
				Height = 0.5,
				Textures = SMOKE,
				Lifetime = NumberRange.new(0.6, 1.2),
				Speed = NumberRange.new(30, 60),
				Drag = 3.5,
				LiftAngle = 10,
				Spread = 18,
				Rise = 3,
				StartSize = 5,
				EndSize = 17,
				FadeFrom = 0.1,
				RotSpeed = NumberRange.new(-70, 70),
			},
			Edge = {
				Points = 24,
				Edge = 0.82, -- it blows the rest of the way
				Height = 0.5,
				Textures = SMOKE,
				Lifetime = NumberRange.new(0.6, 1.1),
				Speed = NumberRange.new(16, 30),
				Drag = 3.5,
				LiftAngle = 25,
				Spread = 22,
				Rise = 4,
				StartSize = 9,
				EndSize = 20,
				FadeFrom = 0.1,
				RotSpeed = NumberRange.new(-60, 60),
			},
			Haze = {
				Points = 10,
				Edge = 0.5,
				Height = 2.5,
				Textures = SMOKE,
				Lifetime = NumberRange.new(1.6, 2.6),
				Speed = NumberRange.new(3, 8),
				Drag = 1,
				LiftAngle = 12,
				Spread = 40,
				Rise = 0.8,
				StartSize = 12,
				EndSize = 24,
				FadeFrom = 0.6,
				RotSpeed = NumberRange.new(-15, 15),
			},
		},
	},

	-- On the screen of everyone caught, as long as they are. How strong it is
	-- depends on Rings and Blur in Roles.
	Screen = {
		Rings = {
			Textures = { "light_2", "light_3", "circle_3" },
			Interval = 0.2, -- between two rings
			GrowTime = 0.65, -- from the centre to EndScale
			EndScale = 1.15, -- x the screen's diagonal
			FadeFrom = 0.3, -- at strength 1...
			FaintFadeFrom = 0.8, -- ...and near 0
			Spin = 60, -- degrees each one turns while it grows, either way
		},
		AttackTime = 0.08, -- to full strength
		ReleaseTime = 0.4, -- back to nothing after leaving the area
		FovPulseRate = 3, -- times per second
	},

	-- /vfxtest (server/VfxDev)
	Test = {
		Distance = 34, -- studs in front of you
		Turn = 90, -- degrees it's turned to your right, so the blast flies past
		Gap = 0.9, -- seconds between two attacks
		ShakeLikeCaster = true, -- you feel it as if it were your own; false = as Nearby
	},
}

return VFX
