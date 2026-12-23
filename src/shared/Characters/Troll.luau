--!strict
-- The Troll (Protector).
-- Left click: left and right arm swipes, then an overhead slam.
-- Q and E are not designed yet.
-- Model: "Troll" by Timsblends (Sketchfab), CC-BY 4.0. Must be credited in the game.

local Types = require(script.Parent.Parent.CombatTypes)

local SWIPE_LEFT = "rbxassetid://111512613182962" -- 1.2 s, lands at 0.40 s
local SWIPE_RIGHT = "rbxassetid://78705875387020" -- 1.2 s, lands at 0.40 s
local SLAM = "rbxassetid://125388316121482" -- 1.2 s, lands at 0.77 s
local DEATH = "rbxassetid://113117129707125" -- 2.4 s
-- Published but not used yet: stomp 119145376102108,
-- hit front 117348346514762, hit back 75261087670444,
-- turn left 89770074915202, turn right 75798040535273.

local Troll: Types.CharacterDef = {
	Id = "troll",
	DisplayName = "The Troll",
	Role = "Protector",

	Stats = {
		MaxHealth = 120,
		WalkSpeed = 16,
	},

	-- Body: ServerStorage.Rigs.Troll (9.4 studs tall, lower while hunched).
	-- Animations in shared/AnimationConfig (set "Troll").
	Rig = {
		Model = "Troll",
		Animations = "Troll",
		RootSize = Vector3.new(4, 5, 4),
		HipHeight = 2,
		HeadHeight = 7,
		CameraHeight = 2,
		OverheadHeight = 3,
	},

	-- Same damage as the shared M1. Hits 1-3 alternate the swipes; hit 4 is the slam.
	Combo = {
		SmashHitLead = 0.08,
		Hands = {
			{ -- left
				Animation = SWIPE_LEFT,
				PlaybackSpeed = 1,
				FallbackLength = 1.2,
				HitTime = 0.33,
				Marker = "Hit",
				Range = 8,
				Hitbox = { Size = Vector3.new(7, 7, 6), Offset = 4, ActiveTime = 0.15 },
			},
			{ -- right
				Animation = SWIPE_RIGHT,
				PlaybackSpeed = 1,
				FallbackLength = 1.2,
				HitTime = 0.33,
				Marker = "Hit",
				Range = 8,
				Hitbox = { Size = Vector3.new(7, 7, 6), Offset = 4, ActiveTime = 0.15 },
			},
		},
		Punch = {
			MaxTargets = 1,
			Parryable = true,
			Cone = { Radius = 8, Angle = 120, Height = 5 },
		},
		-- Free camera only (in shift lock the hit already follows the dot). A click
		-- picks the best target near where the camera looks and turns to it.
		-- See WendigoConfig.Combo.Aim.
		Aim = {
			AimAssistAngle = 70,
			AimAssistRange = 12,
			AimTurnTime = 0.1,
			AimTurnMaxAngle = 120,
			AimHoldTime = 0.6, -- swipes hit at 0.4 s
		},
		Hits = {
			{ Damage = 8, Stun = 0.4, Knockback = 0, ComboAdvanceFraction = 0.65 },
			{ Damage = 8, Stun = 0.4, Knockback = 0, ComboAdvanceFraction = 0.65 },
			{ Damage = 8, Stun = 0.4, Knockback = 0, ComboAdvanceFraction = 0.65 },
			{ -- slam
				Damage = 15,
				Stun = 0.6,
				Knockback = 55,
				ComboAdvanceFraction = 0.9,
				Animation = SLAM,
				PlaybackSpeed = 1,
				FallbackLength = 1.2,
				HitTime = 0.64,
				Marker = "Hit",
				Feedback = "Heavy", -- shared/HitFeedbackConfig
				Aim = {
					AimAssistAngle = 70,
					AimAssistRange = 12,
					AimTurnTime = 0.1,
					AimTurnMaxAngle = 120,
					AimHoldTime = 1, -- the slam hits at 0.77 s
				},
			},
		},
	},

	DeathAnimation = {
		Animation = DEATH,
		SoundId = "",
		PlaybackSpeed = 1,
		FallbackLength = 2.4,
		HoldMargin = 0.1, -- seconds before the end it freezes, lying down
		MaxDrop = 60,
	},

	Preload = {
		SWIPE_LEFT,
		SWIPE_RIGHT,
		SLAM,
		DEATH,
	},

	Abilities = {
		Q = nil, -- TODO
		E = nil, -- TODO
	},
}

return Troll
