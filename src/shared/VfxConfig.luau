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
--   Stream   each layer again and again, steadily, every Interval
--   Pulse    all of them together, every PulseInterval
--   Beat     once at each of the Beats (shares of the attack's time)
--   End      once when it ends by itself (not when it's interrupted)
--
-- A layer's Kind says where it goes:
--   Fly     upright, from the origin to the end of the cone
--   Skid    flat on the floor, sliding down the cone
--   Ground  flat on the floor around the feet, growing
--   Dome    glass balls under the feet, so only their top shows
--   Orbit   tilted, growing around the origin while it goes round it
--   Face    at the origin, always facing the camera
--   Smoke   puffs from one of the attack's smoke sources
--
-- Fields of every layer except Smoke:
--   Textures   names from Textures below; one is picked at random each time
--   Count      how many at once (default 1)
--   Delay      seconds to wait first (Release, Pulse, Beat and End)
--   Interval   seconds between two (Stream)
--   Uneven     0 to 1: how much the Interval may differ (Stream, default 0)
--   Time       how long one lives
--   StartSize  size when it appears
--   EndSize    size at the end, or...
--   EndScale   ...a share of the attack's real width
--   Ease       1 = grows evenly, higher = explodes first and then slows down
--   FadeFrom   transparency at its clearest. It starts and ends at 1.
--   FadeIn, FadeOut  shares of its life; only to differ from the ones below
--   Spin       degrees per second, in a random direction
--   Vary       0 to 1: random difference in size (only smaller) and time
-- Only some kinds:
--   Fly     Wobble (degrees it may tilt), Jitter (studs it may be off to the
--           side), Reach (share of the cone it flies, default 1)
--   Skid    Reach
--   Dome    Depth (studs its middle is under the floor)
--   Orbit   MinTilt, MaxTilt, Orbit (degrees per second around the origin)
--   Face    Height (studs above the origin)
-- Glass = "Disc" or "Ball" instead of Textures makes a layer bend what's behind
-- it: a few shells around each other, set in Glass below. It uses StartSize and
-- EndSize or EndScale (of the biggest shell) and the fields of its Kind. These
-- are only needed to differ from Glass: Time (= GlassLife), ShellCount,
-- ShellSizeStep, ShellDelay, ShellTransparency, Thickness and, in a Stream,
-- Interval or Overlap.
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
		-- A line. Not used by any layer.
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
	-- Shares of its life every ring takes to appear and to fade away, gently.
	FadeIn = 0.15,
	FadeOut = 0.5,
	GroundSearch = 60, -- studs below the body to look for the floor
	GroundGap = 0.35, -- studs flat rings float above the floor
	TurnSpeed = 15, -- how fast the waves follow when the blast turns

	-- Shockwaves of glass: nearly invisible shells around each other that bend
	-- what's behind them. Only on high graphics quality and never on phones.
	Glass = {
		Enabled = true,
		MaxGlass = 24, -- shells alive at once; more are left out
		ShellCount = 4, -- in one shockwave
		ShellSizeStep = 1.15, -- each is this much bigger than the one inside it
		ShellDelay = 0.05, -- seconds each starts after the one inside it
		ShellTransparency = 0.94, -- at its clearest. Lower = bends and shows more.
		GlassLife = 1.05, -- seconds one shell lives
		Overlap = 3, -- shockwaves alive at once: a new one every GlassLife / Overlap
		-- Shares of its life, like FadeIn and FadeOut above.
		FadeIn = 0.25,
		FadeOut = 0.4,
		-- Studs, of a disc. It gets this thin while it fades out; a ball can't, so
		-- that one only fades.
		Thickness = 1.2,
		EndThickness = 0.05,
		-- Glass hides see-through things behind it, also other glass. So it's moved
		-- away from the camera, sideways, to be behind the rings...
		PushBack = 2, -- studs
		ShellGap = 0.3, -- ...and each bigger shell this much further
		GroundGap = 0.1, -- studs flat glass floats above the floor, below the rings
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
		PulseInterval = 0.35, -- the rhythm. Change the Delays in Pulse along with it.
		Beats = { 0.21 }, -- both arms are thrust out here

		Release = {
			-- The burst out of the siren.
			{ Kind = "Face", Textures = { "circle_3" }, Time = 0.5, StartSize = 3, EndSize = 30, Ease = 3, FadeFrom = 0.25, Spin = 20 },
			{ Kind = "Face", Textures = { "light_1" }, Time = 0.3, StartSize = 5, EndSize = 13, Ease = 2, FadeFrom = 0.45, FadeIn = 0.3, Spin = 20 },
			-- Three rings down the cone, evenly after each other.
			{ Kind = "Fly", Textures = { "circle_3" }, Time = 0.55, StartSize = 5, EndScale = 1, Ease = 2.2, FadeFrom = 0.25, Spin = 20 },
			{ Kind = "Fly", Textures = { "circle_2" }, Delay = 0.08, Time = 0.65, StartSize = 4, EndScale = 1, Ease = 2.2, FadeFrom = 0.35, Spin = 20 },
			{ Kind = "Fly", Textures = { "light_2" }, Delay = 0.16, Time = 0.75, StartSize = 4, EndScale = 0.95, Ease = 2.2, FadeFrom = 0.5, Spin = 15 },
			-- The shockwave on the floor.
			{ Kind = "Ground", Textures = { "circle_3" }, Time = 0.6, StartSize = 4, EndSize = 34, Ease = 2.4, FadeFrom = 0.25, Spin = 20 },
			{ Kind = "Ground", Textures = { "circle_2" }, Delay = 0.1, Time = 0.7, StartSize = 4, EndSize = 26, Ease = 2.4, FadeFrom = 0.5, Spin = 20 },
			{ Kind = "Skid", Textures = { "circle_2" }, Time = 0.6, StartSize = 6, EndScale = 0.75, Reach = 0.6, Ease = 2, FadeFrom = 0.5, Spin = 20 },
			{ Kind = "Smoke", Source = "Feet", Count = 2 },
			{ Kind = "Smoke", Source = "Trench", Count = 2, Sweep = 0.28 },
			{ Kind = "Fly", Glass = "Disc", ShellCount = 5, Time = 1.2, StartSize = 5, EndScale = 0.9 },
		} :: { any },
		Stream = {
			-- The main rings are in Pulse. Now and then a crescent.
			{ Kind = "Fly", Interval = 0.7, Textures = { "circle_7", "circle_8" }, Time = 0.8, StartSize = 3.5, EndScale = 0.95, FadeFrom = 0.75, Spin = 25 },
			-- Along the floor.
			{ Kind = "Skid", Interval = 0.35, Textures = { "circle_2" }, Time = 0.8, StartSize = 5, EndScale = 0.75, Reach = 0.6, Ease = 1.3, FadeFrom = 0.65, Spin = 20 },
			-- The siren itself, like a speaker.
			{ Kind = "Face", Interval = 0.175, Textures = { "light_1", "light_2" }, Time = 0.3, StartSize = 3, EndSize = 8, Ease = 1.5, FadeFrom = 0.55, FadeIn = 0.3, Spin = 20 },
			{ Kind = "Smoke", Interval = 0.18, Uneven = 0.3, Source = "Trench", Count = 1, Chance = 0.55 },
			-- The air bending, starting with every strong ring.
			{ Kind = "Fly", Glass = "Disc", StartSize = 4, EndScale = 0.9 },
		} :: { any },
		Pulse = {
			-- The main rings, with a Delay that puts them evenly behind each other:
			-- a strong one, a thin one halfway, and faint ones between those.
			{ Kind = "Fly", Textures = { "circle_3" }, Time = 0.8, StartSize = 3, EndScale = 1, FadeFrom = 0.45, Spin = 20 },
			{ Kind = "Fly", Textures = { "circle_2" }, Delay = 0.175, Time = 0.8, StartSize = 3, EndScale = 1, FadeFrom = 0.5, Spin = 20 },
			{ Kind = "Fly", Textures = { "light_2" }, Delay = 0.0875, Time = 0.8, StartSize = 3, EndScale = 1, FadeFrom = 0.72, Spin = 15 },
			{ Kind = "Fly", Textures = { "circle_1", "circle_4" }, Delay = 0.2625, Time = 0.8, StartSize = 3, EndScale = 1, FadeFrom = 0.7, Spin = 15 },
			{ Kind = "Face", Textures = { "circle_2" }, Time = 0.4, StartSize = 3, EndSize = 14, Ease = 2, FadeFrom = 0.55, Spin = 20 },
			{ Kind = "Smoke", Source = "Trench", Count = 1, Chance = 0.5, Sweep = 0.4 },
		} :: { any },
		Beat = {
			{ Kind = "Face", Textures = { "circle_3" }, Time = 0.45, StartSize = 3, EndSize = 26, Ease = 3, FadeFrom = 0.3, Spin = 20 },
			{ Kind = "Fly", Textures = { "circle_3" }, Time = 0.55, StartSize = 5, EndScale = 1, Ease = 2, FadeFrom = 0.3, Spin = 20 },
			{ Kind = "Fly", Textures = { "circle_2" }, Delay = 0.08, Time = 0.65, StartSize = 4, EndScale = 1, Ease = 2, FadeFrom = 0.4, Spin = 20 },
			{ Kind = "Ground", Textures = { "circle_3" }, Time = 0.6, StartSize = 4, EndSize = 30, Ease = 2.4, FadeFrom = 0.35, Spin = 20 },
			{ Kind = "Smoke", Source = "Feet", Count = 2, Chance = 0.75 },
			{ Kind = "Smoke", Source = "Trench", Count = 2, Chance = 0.75, Sweep = 0.25 },
		} :: { any },
		End = {
			{ Kind = "Fly", Textures = { "circle_3" }, Time = 0.9, StartSize = 6, EndScale = 1, Ease = 1.8, FadeFrom = 0.3, Spin = 20 },
			{ Kind = "Fly", Textures = { "light_2" }, Delay = 0.1, Time = 1.2, StartSize = 5, EndScale = 0.95, Ease = 1.8, FadeFrom = 0.65, Spin = 15 },
			{ Kind = "Smoke", Source = "Trench", Count = 1, Sweep = 0.2 },
			{ Kind = "Smoke", Source = "Haze", Count = 1, Sweep = 0.15 },
			{ Kind = "Fly", Glass = "Disc", Time = 1.2, StartSize = 5, EndScale = 0.9 },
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
				Height = 0.4, -- studs above the floor
				Textures = SMOKE,
				Lifetime = NumberRange.new(0.6, 1.2),
				Speed = NumberRange.new(8, 18), -- studs/s
				Drag = 3,
				LiftAngle = 6, -- upwards
				Spread = 12,
				Rise = 0.5, -- studs/s² upwards
				StartSize = 3.5,
				EndSize = 9,
				FadeFrom = 0.55,
				RotSpeed = NumberRange.new(-30, 30),
			},
			Feet = {
				Points = 10,
				Radius = 3,
				Height = 0.4,
				Textures = SMOKE,
				Lifetime = NumberRange.new(0.6, 1.1),
				Speed = NumberRange.new(14, 26),
				Drag = 4,
				LiftAngle = 5,
				Spread = 10,
				Rise = 0.5,
				StartSize = 3.5,
				EndSize = 9,
				FadeFrom = 0.55,
				RotSpeed = NumberRange.new(-30, 30),
			},
			Haze = {
				Distances = { 0.25, 0.55, 0.85 },
				Sides = { -0.5, 0.5 },
				Height = 1,
				Textures = SMOKE,
				Lifetime = NumberRange.new(1.8, 3),
				Speed = NumberRange.new(2, 5),
				Drag = 1,
				LiftAngle = 5,
				Spread = 15,
				Rise = 0.2,
				StartSize = 6,
				EndSize = 13,
				FadeFrom = 0.78,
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
		PulseInterval = 0.35, -- the rhythm. Change the Delays in Pulse along with it.
		Beats = { 0.5 }, -- it bends down into the cry here

		Release = {
			-- Out across the floor, evenly after each other.
			{ Kind = "Ground", Textures = { "circle_3" }, Time = 0.7, StartSize = 5, EndScale = 1, Ease = 2, FadeFrom = 0.25, Spin = 20 },
			{ Kind = "Ground", Textures = { "circle_2" }, Delay = 0.1, Time = 0.8, StartSize = 5, EndScale = 1, Ease = 2, FadeFrom = 0.35, Spin = 20 },
			{ Kind = "Ground", Textures = { "light_2" }, Delay = 0.2, Time = 1, StartSize = 5, EndScale = 0.95, Ease = 2, FadeFrom = 0.6, Spin = 15 },
			-- The edge of the dome.
			{ Kind = "Face", Textures = { "circle_3" }, Time = 0.6, StartSize = 5, EndScale = 0.9, Ease = 2.2, FadeFrom = 0.45, Spin = 20 },
			{ Kind = "Orbit", Textures = { "circle_2" }, Count = 2, Time = 0.8, StartSize = 5, EndScale = 0.9, Ease = 2, MinTilt = 30, MaxTilt = 80, Orbit = 40, FadeFrom = 0.7, Spin = 20 },
			{ Kind = "Face", Textures = { "light_1" }, Time = 0.3, StartSize = 6, EndSize = 17, Ease = 2, FadeFrom = 0.45, FadeIn = 0.3, Spin = 20 },
			{ Kind = "Smoke", Source = "Core", Count = 3 },
			{ Kind = "Smoke", Source = "Edge", Count = 1, Delay = 0.35 },
			-- The big one, which bends the floor in a ring where it goes in.
			{ Kind = "Dome", Glass = "Ball", ShellCount = 5, Time = 1.2, Depth = 2, StartSize = 8, EndScale = 1 },
			{ Kind = "Ground", Glass = "Disc", ShellCount = 1, Thickness = 0.15, Time = 1.2, StartSize = 8, EndScale = 1 },
		} :: { any },
		Stream = {
			-- The main rings are in Pulse. The dome: tilted rings, now and then a crescent...
			{ Kind = "Orbit", Interval = 0.35, Textures = { "circle_2", "light_2" }, Time = 1.1, StartSize = 5, EndScale = 0.85, Ease = 1.2, MinTilt = 30, MaxTilt = 85, Orbit = 30, FadeFrom = 0.75, Spin = 20, Vary = 0.2 },
			{ Kind = "Orbit", Interval = 0.5, Textures = { "circle_7", "circle_8" }, Time = 0.9, StartSize = 6, EndScale = 0.75, Ease = 1.2, MinTilt = 20, MaxTilt = 80, Orbit = 60, FadeFrom = 0.82, Spin = 25, Vary = 0.2 },
			-- ...and its faint skin.
			{ Kind = "Face", Interval = 0.35, Textures = { "circle_1", "circle_4" }, Time = 0.9, StartSize = 6, EndScale = 0.95, FadeFrom = 0.7, Spin = 15 },
			-- The chest itself, like a speaker.
			{ Kind = "Face", Interval = 0.175, Textures = { "light_1" }, Time = 0.3, StartSize = 4, EndSize = 11, Ease = 1.5, FadeFrom = 0.55, FadeIn = 0.3, Spin = 20 },
			{ Kind = "Smoke", Interval = 0.24, Uneven = 0.3, Source = "Core", Count = 1, Chance = 0.5 },
			-- The air and the floor bending.
			{ Kind = "Dome", Glass = "Ball", Depth = 2, StartSize = 8, EndScale = 1 },
			{ Kind = "Ground", Glass = "Disc", ShellCount = 1, Thickness = 0.15, StartSize = 8, EndScale = 1 },
		} :: { any },
		Pulse = {
			-- The main rings on the floor, with a Delay that puts them evenly behind
			-- each other: a strong one, a thin one halfway, and a faint one between.
			{ Kind = "Ground", Textures = { "circle_3" }, Time = 0.9, StartSize = 4, EndScale = 1, FadeFrom = 0.45, Spin = 20 },
			{ Kind = "Ground", Textures = { "circle_2" }, Delay = 0.175, Time = 0.9, StartSize = 4, EndScale = 1, FadeFrom = 0.5, Spin = 20 },
			{ Kind = "Ground", Textures = { "light_2" }, Delay = 0.0875, Time = 0.9, StartSize = 4, EndScale = 1, FadeFrom = 0.72, Spin = 15 },
			{ Kind = "Face", Textures = { "circle_2" }, Time = 0.7, StartSize = 5, EndScale = 0.7, Ease = 1.5, FadeFrom = 0.72, Spin = 20 },
			-- Goes off when the wave gets there.
			{ Kind = "Smoke", Source = "Edge", Count = 1, Chance = 0.8, Delay = 0.65 },
		} :: { any },
		Beat = {
			{ Kind = "Ground", Textures = { "circle_3" }, Time = 0.7, StartSize = 5, EndScale = 1, Ease = 2, FadeFrom = 0.3, Spin = 20 },
			{ Kind = "Ground", Textures = { "circle_2" }, Delay = 0.1, Time = 0.8, StartSize = 5, EndScale = 1, Ease = 2, FadeFrom = 0.4, Spin = 20 },
			{ Kind = "Face", Textures = { "circle_3" }, Time = 0.6, StartSize = 5, EndScale = 0.9, Ease = 2.2, FadeFrom = 0.5, Spin = 20 },
			{ Kind = "Orbit", Textures = { "circle_2" }, Time = 0.8, StartSize = 5, EndScale = 0.9, Ease = 2, MinTilt = 35, MaxTilt = 80, Orbit = 40, FadeFrom = 0.7, Spin = 20 },
			{ Kind = "Smoke", Source = "Core", Count = 2 },
			{ Kind = "Smoke", Source = "Edge", Count = 1, Delay = 0.35 },
		} :: { any },
		End = {
			-- The last and biggest ring.
			{ Kind = "Ground", Textures = { "circle_3" }, Time = 1.1, StartSize = 6, EndScale = 1, Ease = 2, FadeFrom = 0.2, Spin = 20 },
			{ Kind = "Ground", Textures = { "circle_2" }, Delay = 0.12, Time = 1.2, StartSize = 6, EndScale = 1, Ease = 2, FadeFrom = 0.35, Spin = 20 },
			{ Kind = "Ground", Textures = { "light_2" }, Delay = 0.24, Time = 1.5, StartSize = 6, EndScale = 0.95, Ease = 2, FadeFrom = 0.55, Spin = 15 },
			{ Kind = "Face", Textures = { "circle_3" }, Time = 0.9, StartSize = 6, EndScale = 1, Ease = 2, FadeFrom = 0.45, Spin = 20 },
			{ Kind = "Smoke", Source = "Core", Count = 2 },
			{ Kind = "Smoke", Source = "Edge", Count = 2, Delay = 0.45 },
			{ Kind = "Smoke", Source = "Haze", Count = 1, Delay = 0.1 },
			{ Kind = "Dome", Glass = "Ball", ShellCount = 5, Time = 1.2, Depth = 2, StartSize = 8, EndScale = 1 },
			{ Kind = "Ground", Glass = "Disc", ShellCount = 1, Thickness = 0.15, Time = 1.2, StartSize = 8, EndScale = 1 },
		} :: { any },

		Smoke = {
			Core = {
				Points = 10,
				Radius = 3.5,
				Height = 0.4,
				Textures = SMOKE,
				Lifetime = NumberRange.new(0.6, 1.2),
				Speed = NumberRange.new(18, 36),
				Drag = 3.5,
				LiftAngle = 5,
				Spread = 10,
				Rise = 0.5,
				StartSize = 3.5,
				EndSize = 10,
				FadeFrom = 0.55,
				RotSpeed = NumberRange.new(-30, 30),
			},
			Edge = {
				Points = 24,
				Edge = 0.82, -- it blows the rest of the way
				Height = 0.4,
				Textures = SMOKE,
				Lifetime = NumberRange.new(0.6, 1.1),
				Speed = NumberRange.new(10, 20),
				Drag = 3.5,
				LiftAngle = 8,
				Spread = 12,
				Rise = 0.5,
				StartSize = 5,
				EndSize = 11,
				FadeFrom = 0.55,
				RotSpeed = NumberRange.new(-30, 30),
			},
			Haze = {
				Points = 10,
				Edge = 0.5,
				Height = 1,
				Textures = SMOKE,
				Lifetime = NumberRange.new(1.6, 2.6),
				Speed = NumberRange.new(3, 6),
				Drag = 1,
				LiftAngle = 5,
				Spread = 15,
				Rise = 0.2,
				StartSize = 6,
				EndSize = 13,
				FadeFrom = 0.8,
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
