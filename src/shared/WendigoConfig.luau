--!strict
-- Every number and asset id for the Wendigo (shared/Characters/Wendigo).
-- Movement clips are in AnimationConfig; rules shared by all characters
-- (combo cooldowns, parry, Overload) are in CombatConfig.
--
-- Attack timings are fractions of the animation: 0 = start, 1 = end. If the
-- clip has an event marker with the name given, the marker is used instead.
-- In Studio the server prints each clip's length and markers when it starts.
--
-- PlaybackSpeed   1 = as made. Timings follow it.
-- FallbackLength  seconds, only used if the clip can't be read.

local WendigoConfig = {
	-- Overrides MatchConfig.Sprint.
	Sprint = {
		MaxStamina = 140,
		RegenPerSecond = 10,
		SpeedMultiplier = 1.5, -- x walk speed; multiplies with Frenzy
	},

	Frenzy = {
		Cooldown = 25,
		Duration = 8,
		SpeedMultiplier = 1.4,

		-- Only the Wendigo's own player sees this.
		Vignette = {
			Image = "", -- "rbxassetid://..."; "" = plain darkened edges
			ImageColor = Color3.fromRGB(255, 255, 255),
			ImageOpacity = 0.5, -- for your image
			EdgeColor = Color3.fromRGB(60, 0, 0), -- placeholder only, like the next two
			EdgeOpacity = 0.25, -- at the darkest point (the corners)
			EdgeSize = 0.25, -- how far it reaches in, as a share of the screen
			FadeIn = 0.4, -- seconds
			FadeOut = 0.8,
		},
	},

	Headbutt = {
		Cooldown = 14,
		Damage = 25,
		Knockback = 30, -- studs/s, when let go
		ReleaseStun = 0.4, -- seconds, when let go
		Parryable = false,
		LockMovement = false, -- true = can't walk during the animation
		TargetRoles = { Protector = true, Survivor = true, Dummy = true },

		Animation = "rbxassetid://112086937666405",
		PlaybackSpeed = 1,
		FallbackLength = 2,
		GrabStart = 0.3, -- the hands close: the hitbox starts here
		HitTime = 0.6, -- the headbutt connects: damage
		Release = 0.65, -- let go: knockback
		Markers = { GrabStart = "GrabStart", HitTime = "Hit", Release = "Release" },

		GrabWindow = 0.25, -- seconds the hitbox stays active
		MaxHoldTime = 3, -- seconds; always lets go after this
		Range = 9, -- max studs between the two root parts
		Hitbox = { Size = Vector3.new(7, 7, 7), Offset = 4.5 },

		Hold = {
			LeftBone = "mixamorig:LeftHand",
			RightBone = "mixamorig:RightHand",
			Offset = Vector3.new(0, 0, 0), -- moves the victim: X right, Y up, Z back
			MaxHandGap = 4, -- studs; hands wider apart than this nudge the victim...
			NudgeToChest = 1, -- ...up to this many studs towards the chest
			PullInTime = 0.12, -- seconds to slide into the hands
			-- The server can't see the hands. It uses this point, then the one
			-- the Wendigo's client reports if it's within ReportTolerance.
			ServerOffset = Vector3.new(0, 2.5, -5),
			ReportTolerance = 8,
		},
	},

	-- Left click. Cooldowns and combo reset come from CombatConfig.M1.
	-- Hits without their own Animation alternate Hands, random hand first.
	Combo = {
		Hands = {
			{ -- left
				Animation = "rbxassetid://80180706525134",
				PlaybackSpeed = 1,
				FallbackLength = 1,
				HitTime = 0.35,
				Marker = "Hit",
			},
			{ -- right
				Animation = "rbxassetid://91842988172634",
				PlaybackSpeed = 1,
				FallbackLength = 1,
				HitTime = 0.35,
				Marker = "Hit",
			},
		},
		Punch = {
			Range = 6,
			MaxTargets = 1,
			Parryable = true,
			Hitbox = { Size = Vector3.new(4, 5, 4), Offset = 3, ActiveTime = 0.15 },
		},
		Hits = {
			{ Damage = 8, Stun = 0.4, Knockback = 0 },
			{ Damage = 8, Stun = 0.4, Knockback = 0 },
			{ Damage = 8, Stun = 0.4, Knockback = 0 },
			{ -- Smash: hits everyone around the Wendigo
				Damage = 15,
				Stun = 0.8,
				Knockback = 30,
				Parryable = true,
				Radius = 12, -- studs, from the middle of the body
				Animation = "rbxassetid://116464512031495",
				PlaybackSpeed = 1,
				FallbackLength = 1.5,
				HitTime = 0.5,
				Marker = "Hit",
			},
		},
	},

	-- Played when entering Overload.
	Scream = {
		Animation = "rbxassetid://135646045865845",
		PlaybackSpeed = 1,
		FallbackLength = 2,
		LockMovementDuringScream = false,
	},
}

return WendigoConfig
