--!strict
-- Animation ids and settings for characters with their own rig.
-- A character file picks its set with `Rig.Animations`.
--
-- Clip fields:
--   Speed        playback multiplier. Movement clips already follow the real
--                move speed, so 1 = feet don't slide. Negative = reversed.
--   GroundSpeed  studs/s the feet travel at Speed 1 (measured from the clip).
--   Phase        0-1, where in the clip the right foot is planted. Keeps the
--                steps of blended clips in sync.
--   DiagonalBias share of this clip in diagonals (1 = exact foot match).
-- Keep every clip here on the same Priority, or they can't blend. Attacks play
-- on Action (server/Combat/Animations), which overrides Movement.

export type Clip = {
	Id: string,
	Speed: number,
	Looped: boolean,
	Priority: Enum.AnimationPriority,
	GroundSpeed: number?,
	Phase: number?,
	DiagonalBias: number?,
}

export type AnimationSet = {
	MeasuredScale: number, -- model scale the GroundSpeed values were measured at
	FadeTime: number, -- seconds to blend between clips
	FullMoveSpeed: number, -- studs/s at which Idle is fully blended out
	RunAboveSpeed: number, -- also use Run above this speed (e.g. Frenzy without sprint)
	MaxStepsPerSecond: number, -- caps how fast the legs can go (full left+right cycles)
	AirSpeed: number, -- leg speed multiplier while in the air
	TurnResponsiveness: number, -- how fast the body turns to the camera (5-200)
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
		RunAboveSpeed = 20,
		MaxStepsPerSecond = 3,
		AirSpeed = 0.3,
		TurnResponsiveness = 25,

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
				Phase = 0.02,
			},
			Run = {
				Id = "rbxassetid://85251828051010",
				Speed = 1,
				Looped = true,
				Priority = MOVEMENT,
				GroundSpeed = 22.3,
				Phase = 0.1,
				DiagonalBias = 2.5, -- keep diagonal sprints looking like a run
			},
			StrafeLeft = {
				Id = "rbxassetid://81057784331913",
				Speed = 1,
				Looped = true,
				Priority = MOVEMENT,
				GroundSpeed = 4.18,
				Phase = 0.49,
			},
			StrafeRight = {
				Id = "rbxassetid://82542348974540",
				Speed = 1,
				Looped = true,
				Priority = MOVEMENT,
				GroundSpeed = 4.18,
				Phase = 0.99,
			},
			-- Walk, played backwards.
			Back = {
				Id = "rbxassetid://120720428225262",
				Speed = -1,
				Looped = true,
				Priority = MOVEMENT,
				GroundSpeed = 8.25,
				Phase = 0.02,
			},
		},
	},
}

return AnimationConfig
