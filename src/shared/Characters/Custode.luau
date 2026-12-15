--!strict
-- Custode (Hunter): the white guy with the scythe. Hunters get Overload automatically.
-- Only reachable with /char custode for now.
-- Left click: scythe swing (his own combo). Q, E and R are not designed yet.

local Types = require(script.Parent.Parent.CombatTypes)

local SWING = "rbxassetid://135449902880341" -- scythe swing, 1.03 s

local Custode: Types.CharacterDef = {
	Id = "custode",
	DisplayName = "Custode",
	Role = "Hunter",

	Stats = {
		MaxHealth = 400,
		WalkSpeed = 16,
	},

	-- Body: ServerStorage.Rigs.Custode. The mesh is 10.4 studs tall.
	Rig = {
		Model = "Custode",
		Animations = "Custode",
		RootSize = Vector3.new(3, 5, 3),
		HipHeight = 2,
		HeadHeight = 9.3,
		CameraHeight = 2.5,
		OverheadHeight = 1.5,
	},

	-- Every hit uses the scythe swing for now. HitTime is a guess
	-- (about when the blade comes down); add a "Hit" marker to tune it.
	Combo = {
		SmashHitLead = 0.08,
		Hands = {
			{ Animation = SWING, PlaybackSpeed = 1, FallbackLength = 1.033, HitTime = 0.5, Marker = "Hit" },
			{ Animation = SWING, PlaybackSpeed = 1, FallbackLength = 1.033, HitTime = 0.5, Marker = "Hit" },
		},
		Punch = {
			Range = 8, -- a bit longer than a punch: he has a scythe
			MaxTargets = 1,
			Parryable = true,
			Hitbox = { Size = Vector3.new(6, 5, 5), Offset = 4, ActiveTime = 0.15 },
		},
		Hits = {
			{ Damage = 8, Stun = 0.4, Knockback = 0, ComboAdvanceFraction = 0.7 },
			{ Damage = 8, Stun = 0.4, Knockback = 0, ComboAdvanceFraction = 0.7 },
			{ Damage = 8, Stun = 0.4, Knockback = 0, ComboAdvanceFraction = 0.7 },
			{ Damage = 15, Stun = 0.6, Knockback = 40, ComboAdvanceFraction = 0.85 },
		},
	},

	Preload = {
		SWING,
	},

	Abilities = {
		Q = nil, -- TODO
		E = nil, -- TODO
		R = nil, -- TODO: ultimate
	},
}

return Custode
