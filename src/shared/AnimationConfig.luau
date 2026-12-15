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
--   DiagonalBias share of this clip in diagonals (higher = more of it).
-- Keep every clip here on the same Priority, or they can't blend. Attacks play
-- on Action (server/Combat/Animations), which overrides Movement.

export type Clip = {
	Id: string,
	Speed: number,
	Looped: boolean,
	Priority: Enum.AnimationPriority,
	GroundSpeed: number?,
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
	SpeedSmoothing: number, -- seconds for playback to follow a change of speed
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
		SpeedSmoothing = 0.15,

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
			},
			Run = {
				Id = "rbxassetid://85251828051010",
				Speed = 1,
				Looped = true,
				Priority = MOVEMENT,
				GroundSpeed = 22.3,
				DiagonalBias = 2.5, -- keep diagonal sprints looking like a run
			},
			StrafeLeft = {
				Id = "rbxassetid://81057784331913",
				Speed = 1,
				Looped = true,
				Priority = MOVEMENT,
				GroundSpeed = 4.18,
			},
			StrafeRight = {
				Id = "rbxassetid://82542348974540",
				Speed = 1,
				Looped = true,
				Priority = MOVEMENT,
				GroundSpeed = 4.18,
			},
			-- Walk, played backwards.
			Back = {
				Id = "rbxassetid://120720428225262",
				Speed = -1,
				Looped = true,
				Priority = MOVEMENT,
				GroundSpeed = 8.25,
			},
		},
	},
}

return AnimationConfig
