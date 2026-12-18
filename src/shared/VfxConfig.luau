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
--   Beat     once at each of the Beats (shares of the time the sound lasts)
-- The sound lasts until the clip starts to blend out (EndFade before its end) or
-- it's interrupted. Nothing new appears after that.
--
-- A layer's Kind says where it goes:
--   Fly     upright, from the origin to the end of the cone
--   Skid    flat on the floor, sliding down the cone
--   Ground  flat on the floor around the feet, growing
--   Orbit   tilted, growing around the origin while it goes round it
--   Face    at the origin, always facing the camera
--   Smoke   puffs from one of the attack's smoke sources
--
-- Fields of every layer except Smoke:
--   Textures   names from Textures below; one is picked at random each time
--   Count      how many at once (default 1)
--   Delay      seconds to wait first (Release, Pulse and Beat)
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
--   Orbit   MinTilt, MaxTilt, Orbit (degrees per second around the origin)
--   Face    Height (studs above the origin)
-- Smoke:
--   Source  name in the attack's Smoke table
--   Count   puffs from each of its spots
--   Chance  0 to 1 that a spot puffs at all (default 1)
--   Sweep   seconds until the furthest spot goes off, so it tears outwards
--
-- Bubble, once per attack: the glass bubble that bends the view. One at the start,
-- then the next when the last one is NextAt through its life, so there's only ever
-- one at full strength: a rhythm of pulses. None start after the attack.
--   Time      how long one lives (it grows and fades out the whole time)
--   NextAt    0 to 1: share of the last one's life when the next starts (1 = none
--             at the same time)
--   StartTransparency  how hard it bends, above 1: the further above, the harder, but
--             also the more it looks like a shiny object. It melts away to 1.
--   EndScale  size at the end, a share of the attack's real width
--   Reach     flies down the cone this far (a share of it) while it grows; without
--             it, it stays round the Origin bone
--
-- An attack may also have:
--   Tint          the colour of its images, in place of Tint below (not the smoke)
--   KickInterval  seconds between PulseKicks, if the shake shouldn't follow
--                 PulseInterval
--   Roles         its own feel for some roles, in place of the ones in Roles below
--   Smoke         none = no smoke at all

export type Feel = {
	Rings: number, Blur: number,
	Kick: number, FovPunch: number, Rumble: number, FovHold: number, FovPulse: number,
	PulseKick: number, BeatKick: number, Turn: number,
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

	-- The glass bubbles of every attack (client/DistortionBubble). They only show on
	-- high graphics quality and never on phones.
	Glass = {
		-- THE SWITCH. false = no glass bubbles in any attack. The rings, smoke and
		-- camera shake all stay as they are.
		Enabled = true,
		MaxBubbles = 30, -- alive at once, for all players together; more are left out
		-- Above 1 the glass bends the view. At 1 it does nothing, so ending there
		-- makes it melt away. Below 1 it's normal glass.
		EndTransparency = 1,
		StartSize = 0.05, -- studs. This small, nobody sees it appear.
		Tint = Color3.fromRGB(160, 160, 160), -- neutral grey, so the edge isn't light
		-- Glass hides see-through things behind it, also other glass. So it's moved
		-- away from the camera, sideways, to be behind the rings...
		PushBack = 2, -- studs
		-- ...and big bubbles behind small ones: extra studs per stud across.
		PushPerStud = 0.03,
	},

	-- Camera shake. An amount of 1 moves and turns the camera by Move and Turn.
	Shake = {
		Move = Vector3.new(0.6, 0.55, 0.25), -- studs right, up and back
		Turn = Vector3.new(1.1, 0.8, 1.7), -- degrees up/down, left/right and tilt
		-- Noise added together: Rate = shakes per second, Weight = its share.
		-- The slow one is the weight of it, the fast ones the rattle.
		Layers = {
			{ Rate = 10, Weight = 1 },
			{ Rate = 22, Weight = 0.55 },
			{ Rate = 40, Weight = 0.25 },
		},
		KickHalfLife = 0.13, -- seconds until a kick is half as strong
		MaxAmount = 4, -- more than this is never added together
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
	--   Turn       share of the shake that turns the view (0 = it only moves)
	Roles = {
		-- Siren Head itself. Heavy, but the rumble is low enough to aim with.
		Caster = {
			Rings = 0, Blur = 0,
			Kick = 1.7, FovPunch = 16, Rumble = 0.3, FovHold = 5, FovPulse = 0,
			PulseKick = 0.22, BeatKick = 1.2, Turn = 1,
		},
		-- Caught in the attack, by role.
		Hunter = {
			Rings = 1.35, Blur = 14,
			Kick = 2.3, FovPunch = 20, Rumble = 0.85, FovHold = 8, FovPulse = 6,
			PulseKick = 0.4, BeatKick = 1.4, Turn = 1,
		},
		Protector = { -- the other Saviors
			Rings = 1, Blur = 9,
			Kick = 1.5, FovPunch = 13, Rumble = 0.5, FovHold = 5, FovPulse = 3,
			PulseKick = 0.25, BeatKick = 0.9, Turn = 1,
		},
		Survivor = { -- only on the screen: the view itself never moves
			Rings = 1, Blur = 6,
			Kick = 0, FovPunch = 0, Rumble = 0, FovHold = 0, FovPulse = 0,
			PulseKick = 0, BeatKick = 0, Turn = 0,
		},
		-- Anyone not caught but within NearbyRange x its reach.
		Nearby = {
			Rings = 0, Blur = 0,
			Kick = 0.4, FovPunch = 0, Rumble = 0.14, FovHold = 0, FovPulse = 0,
			PulseKick = 0.06, BeatKick = 0.2, Turn = 0,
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
		-- A faint grey-blue instead of Tint above, so it reads as sound, not white air.
		Tint = Color3.fromRGB(200, 210, 225),
		PulseInterval = 0.55, -- the rhythm of the rings. Change the Delays in Pulse along with it.
		-- The camera's rhythm (PulseKick), faster than the rings', so it keeps rattling.
		KickInterval = 0.2,
		Beats = { 0.227 }, -- both arms are thrust out here

		-- A heavy blast in the camera. These replace the same roles in Roles above for
		-- this attack only; whoever's caught gets them x Distortion.Intensity (0.8).
		-- Survivor isn't here, so a caught Survivor's view still never moves.
		Roles = {
			-- Siren Head itself. It can't move during the blast and the shake never
			-- changes where it aims, so this can be strong.
			Caster = {
				Rings = 0, Blur = 0,
				Kick = 3.2, FovPunch = 20, Rumble = 1.15, FovHold = 6, FovPulse = 0,
				PulseKick = 0.55, BeatKick = 2.6, Turn = 1,
			},
			Hunter = {
				Rings = 1.35, Blur = 14,
				Kick = 4.2, FovPunch = 24, Rumble = 2, FovHold = 8, FovPulse = 6,
				PulseKick = 0.85, BeatKick = 3, Turn = 1,
			},
			Protector = {
				Rings = 1, Blur = 9,
				Kick = 3.5, FovPunch = 18, Rumble = 1.6, FovHold = 5, FovPulse = 3,
				PulseKick = 0.7, BeatKick = 2.5, Turn = 1,
			},
			Nearby = {
				Rings = 0, Blur = 0,
				Kick = 1.3, FovPunch = 4, Rumble = 0.65, FovHold = 0, FovPulse = 0,
				PulseKick = 0.24, BeatKick = 0.85, Turn = 0.3,
			},
		} :: { [string]: Feel },

		-- From the head down the cone, about 5 in one blast. At the end it's 60% as wide
		-- as the cone is there (for an Angle of 60).
		Bubble = { Time = 1.2, NextAt = 0.7, StartTransparency = 2.2, EndScale = 0.52, Reach = 0.75 },

		-- Only the thin rings (circle_2) and the very faint ones (circle_1, circle_4),
		-- all of them nearly see-through. No soft balls, light rings or crescents.
		Release = {
			-- A small burst out of the siren.
			{ Kind = "Face", Textures = { "circle_2" }, Time = 0.4, StartSize = 2, EndSize = 12, Ease = 2.5, FadeFrom = 0.85, Spin = 15 },
			-- Two rings down the cone.
			{ Kind = "Fly", Textures = { "circle_2" }, Time = 0.6, StartSize = 4, EndScale = 0.9, Ease = 2, FadeFrom = 0.82, Spin = 15 },
			{ Kind = "Fly", Textures = { "circle_1", "circle_4" }, Delay = 0.12, Time = 0.7, StartSize = 4, EndScale = 0.9, Ease = 2, FadeFrom = 0.92, Spin = 15 },
			-- A faint one on the floor.
			{ Kind = "Ground", Textures = { "circle_2" }, Time = 0.6, StartSize = 4, EndSize = 18, Ease = 2.4, FadeFrom = 0.9, Spin = 15 },
		} :: { any },
		Stream = {
			-- Now and then a very faint ring along the floor.
			{ Kind = "Skid", Interval = 0.9, Uneven = 0.2, Textures = { "circle_1", "circle_4" }, Time = 0.8, StartSize = 5, EndScale = 0.7, Reach = 0.6, Ease = 1.3, FadeFrom = 0.93, Spin = 15 },
		} :: { any },
		Pulse = {
			-- A thin ring, and a fainter one halfway to the next pulse.
			{ Kind = "Fly", Textures = { "circle_2" }, Time = 0.8, StartSize = 3, EndScale = 1, FadeFrom = 0.83, Spin = 15 },
			{ Kind = "Fly", Textures = { "circle_1", "circle_4" }, Delay = 0.275, Time = 0.8, StartSize = 3, EndScale = 1, FadeFrom = 0.92, Spin = 15 },
		} :: { any },
		Beat = {
			{ Kind = "Fly", Textures = { "circle_2" }, Time = 0.6, StartSize = 4, EndScale = 1, Ease = 2, FadeFrom = 0.8, Spin = 15 },
			{ Kind = "Ground", Textures = { "circle_2" }, Time = 0.6, StartSize = 4, EndSize = 20, Ease = 2.4, FadeFrom = 0.9, Spin = 15 },
		} :: { any },
		-- No Smoke: the blast kicks up no dust.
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
		ShakeScale = 1, -- Roles below are already as strong as they should be
		PulseInterval = 0.35, -- the rhythm of the ground ring
		KickInterval = 0.25, -- the shake's (PulseKick), a little faster
		Beats = { 0.57 }, -- it bends down into the cry here

		-- Round the chest, out to the real radius. 3 in one cry.
		Bubble = { Time = 1.2, NextAt = 0.7, StartTransparency = 2.2, EndScale = 1 },

		-- Felt more than seen. These replace the same roles in Roles above for this
		-- attack only. Survivor isn't here, so a caught Survivor's view still never moves.
		Roles = {
			-- Siren Head itself: a big punch, then a heavy rumble the whole cry. It
			-- can't move while crying, so it doesn't need to aim.
			Caster = {
				Rings = 0, Blur = 0,
				Kick = 2.9, FovPunch = 20, Rumble = 1.05, FovHold = 5, FovPulse = 0,
				PulseKick = 0.35, BeatKick = 2, Turn = 1,
			},
			Hunter = {
				Rings = 1.35, Blur = 20,
				Kick = 3.3, FovPunch = 22, Rumble = 1.55, FovHold = 8, FovPulse = 6,
				PulseKick = 0.62, BeatKick = 2.2, Turn = 1,
			},
			Protector = {
				Rings = 1, Blur = 16,
				Kick = 2.9, FovPunch = 18, Rumble = 1.3, FovHold = 6, FovPulse = 4,
				PulseKick = 0.5, BeatKick = 1.9, Turn = 1,
			},
			Nearby = {
				Rings = 0, Blur = 0,
				Kick = 1.1, FovPunch = 4, Rumble = 0.5, FovHold = 0, FovPulse = 0,
				PulseKick = 0.17, BeatKick = 0.66, Turn = 0.3,
			},
		} :: { [string]: Feel },

		-- Only dust kicked up round the feet and one very faint ring on the floor.
		Release = {
			{ Kind = "Ground", Textures = { "circle_2" }, Time = 0.8, StartSize = 5, EndScale = 1, Ease = 2, FadeFrom = 0.88, Spin = 15 },
			{ Kind = "Smoke", Source = "Dust", Count = 2 },
		} :: { any },
		Stream = {
			{ Kind = "Smoke", Interval = 0.3, Uneven = 0.3, Source = "Dust", Count = 1, Chance = 0.5 },
		} :: { any },
		Pulse = {
			{ Kind = "Ground", Textures = { "circle_2" }, Time = 0.9, StartSize = 4, EndScale = 1, FadeFrom = 0.92, Spin = 15 },
		} :: { any },
		Beat = {
			{ Kind = "Smoke", Source = "Dust", Count = 2 },
		} :: { any },

		Smoke = {
			-- Low and faint, blown out along the floor.
			Dust = {
				Points = 10,
				Radius = 3.5,
				Height = 0.25,
				Textures = SMOKE,
				Lifetime = NumberRange.new(0.7, 1.3),
				Speed = NumberRange.new(12, 24),
				Drag = 3.5,
				LiftAngle = 2,
				Spread = 6,
				Rise = 0,
				StartSize = 3,
				EndSize = 8,
				FadeFrom = 0.82,
				RotSpeed = NumberRange.new(-30, 30),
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
		Distance = 50, -- studs in front of you; more than Deafening Cry reaches (36)
		Turn = 90, -- degrees it's turned to your right, so the blast flies past
		Gap = 0.9, -- seconds between two attacks
		ShakeLikeCaster = true, -- you feel it as if it were your own; false = as Nearby
	},
}

return VFX
