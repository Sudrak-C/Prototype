--!strict
-- Movement speeds, animation ids and settings for characters with their own
-- rig. A character file picks its set with `Rig.Animations`.
--
-- One formula sets every movement clip's playback speed:
--   playback = intended move speed / GroundSpeed * Speed
-- Intended move speed = WalkSpeed (character file, x sprint, x Frenzy),
-- x StrafeMultiplier when moving sideways.
--
-- Clip fields:
--   Speed        playback multiplier. Movement clips already follow the real
--                move speed, so 1 = feet don't slide. Negative = reversed.
--   GroundSpeed  studs/s the feet travel at Speed 1 (measured from the clip).
--   Phase        0-1, where in the clip the right foot is planted. Keeps the
--                steps of blended clips in sync.
--   DiagonalBias share of this clip in diagonals (higher = more of it).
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
	SprintMultiplier: number, -- sprint speed, as a multiple of walk speed
	StrafeMultiplier: number, -- sideways speed, as a multiple of forward speed (max 1)
	SpeedSmoothing: number, -- seconds for the animation to follow a change of speed
	MaxPlaybackSpeed: number, -- no movement clip plays faster than this
	MaxSyncCorrection: number, -- extra speed allowed to bring blended clips back in step (0.1 = 10%)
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
		SprintMultiplier = 1.15,
		StrafeMultiplier = 0.5,
		SpeedSmoothing = 0.12,
		MaxPlaybackSpeed = 3,
		MaxSyncCorrection = 0.1,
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
