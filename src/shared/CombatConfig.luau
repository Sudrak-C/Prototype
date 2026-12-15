--!strict
-- All combat tuning numbers live here. Shared so the client can read them too.

local CombatConfig = {
	-- Validation for client-reported melee hits.
	Melee = {
		LatencyTolerance = 0.35, -- seconds a hit may arrive after its hitbox ended
		EarlyTolerance = 0.1, -- seconds a hit may arrive before its delayed hitbox opens
		-- Extra studs allowed over an attack's Range, because the server sees
		-- both bodies a moment later than the attacker does.
		DistanceTolerance = 6,
		MinFacingDot = -0.2, -- target must be roughly in front (1 = straight ahead, 0 = side)
		FacingCheckMinDistance = 5, -- skip the facing check when closer than this
		ClientThrottleScale = 0.9, -- client waits this fraction of a cooldown before re-sending
	},

	-- A new body's attack clips are loaded and tried out invisibly before it
	-- can attack or parry.
	AnimationPreload = {
		Timeout = 5, -- seconds; after this it can act anyway
		PrimeFrames = 2, -- frames each clip plays at weight 0
	},

	AttackAnimationFade = 0.1, -- seconds attack animations blend in and out

	-- Shared by all grab attacks. Each grab's own numbers are in its character.
	Grab = {
		ReportInterval = 0.05, -- seconds between hand position reports
		CollisionGrace = 0.75, -- seconds the two can't collide after letting go
		WallGap = 2, -- studs kept from a wall when letting go next to one
	},

	-- Applied by Damage.apply for any attack with Knockback > 0.
	Knockback = {
		UpSpeed = 12, -- studs/second upward added to every knockback
		Duration = 0.2, -- seconds the push lasts
		MaxForce = 1e6,
	},

	-- Left-click combo. Characters can have their own (`Combo`), which is
	-- paced by its clips and only shares ComboResetTime. One entry per hit; the last entry is the finisher.
	-- Stun: seconds. Knockback: studs/second (0 = none).
	-- Animation: "rbxassetid://123" or "" for none.
	M1 = {
		Hits = {
			{ Damage = 8, Stun = 0.4, Knockback = 0, Animation = "" },
			{ Damage = 8, Stun = 0.4, Knockback = 0, Animation = "" },
			{ Damage = 8, Stun = 0.4, Knockback = 0, Animation = "" },
			{ Damage = 15, Stun = 0.6, Knockback = 55, Animation = "" },
		},
		HitCooldown = 0.35, -- seconds between hits 1-2-3-4
		FinisherCooldown = 1.2, -- seconds after the last hit before M1 works again
		ComboResetTime = 1.0, -- if the next click comes later than this after a hit (or after its clip, with `Combo`), restart at hit 1
		Range = 6, -- max studs between attacker and target root parts
		MaxTargets = 1,
		Parryable = true,
		Hitbox = {
			Size = Vector3.new(4, 5, 4),
			Offset = 3,
			ActiveTime = 0.15,
		},
	},

	-- Hunter only. Crowd control fills the meter; when full the Hunter is
	-- immune to all CC (damage still applies) for Duration, then the meter
	-- resets to 0 and can't fill again during RecoveryTime.
	Overload = {
		MaxMeter = 100,
		StunFillPerSecond = 25, -- meter gained per second of stun received
		KnockbackFill = 15, -- meter gained per knockback received
		Duration = 15,
		RecoveryTime = 4,
	},

	-- F key. A parryable hit landing inside the window is blocked and the
	-- attacker is stunned (through Damage.apply, so it fills Overload).
	Parry = {
		Window = 0.3, -- seconds the parry is active
		Cooldown = 2, -- seconds from pressing F until it works again
		AttackerStun = 1.2, -- seconds the parried attacker is stunned
	},

	-- Used when a player hasn't picked a character (see shared/Characters).
	DefaultCharacter = {
		Id = "default",
		DisplayName = "Default",
		Role = "Survivor",
		Stats = { MaxHealth = 100, WalkSpeed = 16 },
		Abilities = {},
	},

	-- Max force for ability movement (leaps) made by the client.
	AbilityMovement = {
		MaxForce = 1e6,
	},

	Dummy = {
		Name = "Dummy", -- model in Workspace
		MaxHealth = 100,
		HunterMaxHealth = 400, -- while /hunterdummy is on
		RespawnTime = 3,
		Role = "Dummy", -- lets attacks that pick targets by role include it
	},

	-- /dummyattack: the dummy turns to the nearest player and punches.
	DummyAttack = {
		Interval = 2, -- seconds between punches
		WindUp = 0.5, -- seconds the "!" shows before each punch
		FaceRange = 15, -- only turns to players this close
		Attack = {
			Id = "DummyPunch",
			Damage = 10,
			Stun = 0.5,
			Knockback = 0,
			Parryable = true,
			Range = 6,
			Hitbox = {
				Size = Vector3.new(4, 5, 4),
				Offset = 3,
				ActiveTime = 0, -- server hitbox: single check
			},
		},
	},

	Debug = {
		Commands = {
			Hitboxes = "/hitboxes",
			HunterDummy = "/hunterdummy",
			DummyAttack = "/dummyattack",
			Char = "/char", -- /char <id>, e.g. /char rake
			Anim = "/anim", -- /anim idle|walk|run|strafel|strafer|back|off
			Speed = "/speed", -- shows your real speed on screen
			NoCooldowns = "/nocooldowns", -- turns your ability and parry cooldowns off/on
		},
		SpeedReadoutInterval = 0.25, -- seconds each /speed reading is averaged over
		HitboxShowTime = 0.2, -- minimum seconds a debug box stays visible
		-- Extra UserIds allowed to use debug commands. Studio, the place's
		-- owner and a group owner's rank (255) are always allowed.
		DeveloperUserIds = {} :: { number },
	},
}

return CombatConfig
