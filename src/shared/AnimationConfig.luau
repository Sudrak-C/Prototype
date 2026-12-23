--!strict
-- Animation ids and settings for characters with their own rig.
-- A character file picks its set with `Rig.Animations`.
--
-- Clip fields:
--   Speed        playback speed. 1 = as made, negative = reversed.
--   GroundSpeed  studs/s the feet travel at Speed 1 (measured from the clip).
--                With MatchGround on, playback is also multiplied by
--                state speed (WalkSpeed) / GroundSpeed, kept within MinMatch
--                and MaxMatch. This never changes how fast the body moves.
--   PlaybackScale  your own tuning, multiplied on last (0.8 = 20% slower).
--                Only the animation changes, not how fast the body moves.
--   DiagonalBias share of this clip in diagonals (higher = more of it).
-- Keep every clip here on the same Priority, or they can't blend. Attacks play
-- on Action (server/Combat/Animations), which overrides Movement.

export type Clip = {
	Id: string,
	Speed: number,
	Looped: boolean,
	Priority: Enum.AnimationPriority,
	GroundSpeed: number?,
	PlaybackScale: number?, -- default 1
	DiagonalBias: number?,
}

export type AnimationSet = {
	MeasuredScale: number, -- model scale the GroundSpeed values were measured at
	FadeTime: number, -- seconds to blend between clips
	FullMoveSpeed: number, -- studs/s at which Idle is fully blended out
	StrafeSpeedMultiplier: number, -- sideways speed in lock mode, 0.1-1 (1 = off)
	MatchGround: boolean, -- false = every clip just plays at its own Speed
	MinMatch: number, -- limits for the move speed / GroundSpeed multiplier
	MaxMatch: number,
	-- Extra playback scales on top of the above. Movement speed never changes.
	FrenzySprintAnimScale: number, -- Run clip, while Frenzy is active
	WalkStrafeAnimScale: number, -- strafe clips while walking
	SprintStrafeAnimScale: number, -- strafe clips while sprinting or in Frenzy
	SpeedSmoothing: number, -- seconds for playback to follow a change of speed
	-- Standing still while the body turns with the camera: some strafe clip is
	-- mixed into Idle so the feet step round.
	TurnInPlace: {
		Weight: number, -- share of the strafe clip (0 = off, 1 = no Idle)
		StartRate: number, -- degrees/s of turning before it starts
		StopRate: number, -- and below which it stops (keep under StartRate)
		FullRate: number, -- degrees/s at which the clip plays at Speed 1
		MinSpeed: number, -- playback limits
		MaxSpeed: number,
		FadeTime: number, -- seconds to blend in and out
	},
	Clips: {
		Idle: Clip,
		Walk: Clip,
		Run: Clip,
		StrafeLeft: Clip,
		StrafeRight: Clip,
		Back: Clip,
	},
}

local MOVEMENT = Enum.AnimationPriority.Movement

local AnimationConfig: { [string]: AnimationSet } = {
	Wendigo = {
		MeasuredScale = 5.524,
		FadeTime = 0.2,
		FullMoveSpeed = 4,
		StrafeSpeedMultiplier = 1,
		MatchGround = true,
		MinMatch = 0.5,
		MaxMatch = 2,
		FrenzySprintAnimScale = 0.8,
		WalkStrafeAnimScale = 0.65,
		SprintStrafeAnimScale = 1.09,
		SpeedSmoothing = 0.15,
		TurnInPlace = {
			Weight = 0.4,
			StartRate = 60,
			StopRate = 25,
			FullRate = 180,
			MinSpeed = 0.5,
			MaxSpeed = 1.5,
			FadeTime = 0.25,
		},

		Clips = {
			Idle = {
				Id = "rbxassetid://127129587981850",
				Speed = 1,
				Looped = true,
				Priority = MOVEMENT,
			},
			Walk = {
				Id = "rbxassetid://120720428225262",
				Speed = 1,
				Looped = true,
				Priority = MOVEMENT,
				GroundSpeed = 8.25,
				PlaybackScale = 0.8,
			},
			Run = {
				Id = "rbxassetid://85251828051010",
				Speed = 1,
				Looped = true,
				Priority = MOVEMENT,
				GroundSpeed = 22.3,
				PlaybackScale = 1.1,
				DiagonalBias = 2.5, -- keep diagonal sprints looking like a run
			},
			StrafeLeft = {
				Id = "rbxassetid://81057784331913",
				Speed = 1,
				Looped = true,
				Priority = MOVEMENT,
				GroundSpeed = 4.18,
				PlaybackScale = 1,
			},
			StrafeRight = {
				Id = "rbxassetid://82542348974540",
				Speed = 1,
				Looped = true,
				Priority = MOVEMENT,
				GroundSpeed = 4.18,
				PlaybackScale = 1,
			},
			-- Walk, played backwards.
			Back = {
				Id = "rbxassetid://120720428225262",
				Speed = -1,
				Looped = true,
				Priority = MOVEMENT,
				GroundSpeed = 8.25,
				PlaybackScale = 0.8,
			},
		},
	},

	-- The same settings as the Wendigo. GroundSpeeds were measured from the feet
	-- in these clips. Attack, parry and death clips are in SirenHeadConfig.
	SirenHead = {
		MeasuredScale = 1.1919,
		FadeTime = 0.2,
		FullMoveSpeed = 4,
		StrafeSpeedMultiplier = 1,
		MatchGround = true,
		MinMatch = 0.5,
		MaxMatch = 2,
		FrenzySprintAnimScale = 0.8, -- not used: it has no Frenzy
		WalkStrafeAnimScale = 0.65,
		SprintStrafeAnimScale = 1.09,
		SpeedSmoothing = 0.15,
		TurnInPlace = {
			Weight = 0.4,
			StartRate = 60,
			StopRate = 25,
			FullRate = 180,
			MinSpeed = 0.5,
			MaxSpeed = 1.5,
			FadeTime = 0.25,
		},

		Clips = {
			Idle = {
				Id = "rbxassetid://122531211929887",
				Speed = 1,
				Looped = true,
				Priority = MOVEMENT,
			},
			Walk = {
				Id = "rbxassetid://132896558504323",
				Speed = 1,
				Looped = true,
				Priority = MOVEMENT,
				GroundSpeed = 8.25,
				PlaybackScale = 0.8,
			},
			Run = {
				Id = "rbxassetid://123807972526022",
				Speed = 1,
				Looped = true,
				Priority = MOVEMENT,
				GroundSpeed = 25,
				PlaybackScale = 1.1,
				DiagonalBias = 2.5,
			},
			StrafeLeft = {
				Id = "rbxassetid://98973768469265",
				Speed = 1,
				Looped = true,
				Priority = MOVEMENT,
				GroundSpeed = 5.2,
				PlaybackScale = 1,
			},
			StrafeRight = {
				Id = "rbxassetid://127492352951093",
				Speed = 1,
				Looped = true,
				Priority = MOVEMENT,
				GroundSpeed = 5.2,
				PlaybackScale = 1,
			},
			-- Walk, played backwards.
			Back = {
				Id = "rbxassetid://132896558504323",
				Speed = -1,
				Looped = true,
				Priority = MOVEMENT,
				GroundSpeed = 8.25,
				PlaybackScale = 0.8,
			},
		},
	},

	-- Custode (white scythe guy). Rig: ServerStorage.Rigs.Custode (10.4 studs tall).
	-- Mixamo clips, re-published with their broken flip frames removed.
	-- GroundSpeed values were measured from his feet in Studio.
	-- Strafes are Mixamo "Jog Strafe" with his run's upper body (two-handed grip). Strafe/back GroundSpeed are estimates: tune if feet slide.
	Custode = {
		MeasuredScale = 0.044,
		FadeTime = 0.2,
		FullMoveSpeed = 4,
		StrafeSpeedMultiplier = 1,
		MatchGround = true,
		MinMatch = 0.5,
		MaxMatch = 2,
		FrenzySprintAnimScale = 0.8,
		WalkStrafeAnimScale = 0.65,
		SprintStrafeAnimScale = 1.09,
		SpeedSmoothing = 0.15,
		TurnInPlace = {
			Weight = 0.4,
			StartRate = 60,
			StopRate = 25,
			FullRate = 180,
			MinSpeed = 0.5,
			MaxSpeed = 1.5,
			FadeTime = 0.25,
		},

		Clips = {
			-- His original idle, playing normally (set Speed = 0 to freeze it on one pose).
			Idle = {
				Id = "rbxassetid://138912064796669",
				Speed = 1,
				Looped = true,
				Priority = MOVEMENT,
			},
			Walk = {
				Id = "rbxassetid://73131338194436",
				Speed = 1,
				Looped = true,
				Priority = MOVEMENT,
				GroundSpeed = 9.5,
			},
			Run = {
				Id = "rbxassetid://72573674916411",
				Speed = 1,
				Looped = true,
				Priority = MOVEMENT,
				GroundSpeed = 15.6,
			},
			StrafeLeft = {
				Id = "rbxassetid://79197339563996",
				Speed = 1,
				Looped = true,
				Priority = MOVEMENT,
				GroundSpeed = 12,
			},
			StrafeRight = {
				Id = "rbxassetid://70745810661721",
				Speed = 1,
				Looped = true,
				Priority = MOVEMENT,
				GroundSpeed = 12,
			},
			-- Walking Backwards, in place. Upper body (two-handed scythe grip) from his walk.
			Back = {
				Id = "rbxassetid://138192914936855",
				Speed = 1,
				Looped = true,
				Priority = MOVEMENT,
				GroundSpeed = 8,
			},
		},
	},

	-- The Rake. Rig: ServerStorage.Rigs.Rake ("Nightmare Creature 4" by Kolbaca, CC-BY),
	-- scaled x3. Clips were converted straight from the model's glTF file, because
	-- Roblox's import of its built-in animations is broken (bones flipped 180 degrees).
	-- GroundSpeed values measured from his feet in Studio.
	-- Moving uses his standing run; sprinting drops him to the crawl.
	-- Strafes are his run with the body turned 55 degrees toward the side; back is the run reversed.
	-- Unused for now: walk 96788340464747, crawl idle 124165251273500.
	Rake = {
		MeasuredScale = 3,
		FadeTime = 0.2,
		FullMoveSpeed = 4,
		StrafeSpeedMultiplier = 1,
		MatchGround = true,
		MinMatch = 0.5,
		MaxMatch = 2,
		FrenzySprintAnimScale = 0.8,
		WalkStrafeAnimScale = 0.65,
		SprintStrafeAnimScale = 1.09,
		SpeedSmoothing = 0.15,
		TurnInPlace = {
			Weight = 0.4,
			StartRate = 60,
			StopRate = 25,
			FullRate = 180,
			MinSpeed = 0.5,
			MaxSpeed = 1.5,
			FadeTime = 0.25,
		},

		Clips = {
			Idle = {
				Id = "rbxassetid://127503564462333",
				Speed = 1,
				Looped = true,
				Priority = MOVEMENT,
			},
			Walk = {
				Id = "rbxassetid://138891983162651",
				Speed = 1,
				Looped = true,
				Priority = MOVEMENT,
				GroundSpeed = 6.9,
			},
			Run = {
				Id = "rbxassetid://132269697716827",
				Speed = 1,
				Looped = true,
				Priority = MOVEMENT,
				GroundSpeed = 7.9,
			},
			StrafeLeft = {
				Id = "rbxassetid://78973191797282",
				Speed = 1,
				Looped = true,
				Priority = MOVEMENT,
				GroundSpeed = 6.9,
			},
			StrafeRight = {
				Id = "rbxassetid://140023848448185",
				Speed = 1,
				Looped = true,
				Priority = MOVEMENT,
				GroundSpeed = 6.9,
			},
			Back = {
				Id = "rbxassetid://138891983162651",
				Speed = -1,
				Looped = true,
				Priority = MOVEMENT,
				GroundSpeed = 6.9,
			},
		},
	},

	-- The Troll. Rig: ServerStorage.Rigs.Troll ("Troll" by Timsblends, CC-BY 4.0).
	-- Moving uses his run; his walk is only used backwards. GroundSpeed values are
	-- rough, tune by eye.
	Troll = {
		MeasuredScale = 1,
		FadeTime = 0.2,
		FullMoveSpeed = 4,
		StrafeSpeedMultiplier = 1,
		MatchGround = true,
		MinMatch = 0.5,
		MaxMatch = 2,
		FrenzySprintAnimScale = 0.8,
		WalkStrafeAnimScale = 1,
		SprintStrafeAnimScale = 1.2,
		SpeedSmoothing = 0.15,
		TurnInPlace = {
			Weight = 0.4,
			StartRate = 60,
			StopRate = 25,
			FullRate = 180,
			MinSpeed = 0.5,
			MaxSpeed = 1.5,
			FadeTime = 0.25,
		},

		Clips = {
			Idle = {
				Id = "rbxassetid://113863458769252",
				Speed = 1,
				Looped = true,
				Priority = MOVEMENT,
			},
			Walk = {
				Id = "rbxassetid://90680775392793",
				Speed = 1,
				Looped = true,
				Priority = MOVEMENT,
				GroundSpeed = 14,
			},
			Run = {
				Id = "rbxassetid://90680775392793",
				Speed = 1,
				Looped = true,
				Priority = MOVEMENT,
				GroundSpeed = 14,
			},
			StrafeLeft = {
				Id = "rbxassetid://92469096001470",
				Speed = 1,
				Looped = true,
				Priority = MOVEMENT,
				GroundSpeed = 4.5,
			},
			StrafeRight = {
				Id = "rbxassetid://76925750701881",
				Speed = 1,
				Looped = true,
				Priority = MOVEMENT,
				GroundSpeed = 4.5,
			},
			Back = {
				Id = "rbxassetid://108460538641160",
				Speed = -1,
				Looped = true,
				Priority = MOVEMENT,
				GroundSpeed = 4.5,
			},
		},
	},
}

return AnimationConfig
