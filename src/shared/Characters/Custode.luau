--!strict
-- Custode (Hunter): the white guy with the scythe. Hunters get Overload automatically.
-- Only reachable with /char custode for now.
-- Left click: alternates his scythe swing and a big two-handed slash. Q, E and R are not designed yet.

local Types = require(script.Parent.Parent.CombatTypes)

local SWING = "rbxassetid://135449902880341" -- scythe swing, 1.03 s
local SLASH = "rbxassetid://70566949142390" -- Mixamo Great Sword Slash: bones fixed, blade turned, left hand on the bottom grip, 1.83 s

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

	-- Hits alternate between the scythe swing and the slash. HitTime is a
	-- fraction of the clip; add a "Hit" marker to tune it.
	-- The slash hits at about 55% (blade moving fastest). PlaybackSpeed 1.4
	-- makes it about 1.3 s so it isn't much slower than the swing.
	Combo = {
		SmashHitLead = 0.08,
		Hands = {
			{
				Animation = SWING,
				PlaybackSpeed = 1,
				FallbackLength = 1.033,
				HitTime = 0.5,
				Marker = "Hit",
				Range = 8,
				Hitbox = { Size = Vector3.new(6, 5, 5), Offset = 4, ActiveTime = 0.15 },
			},
			{
				Animation = SLASH,
				PlaybackSpeed = 1.4,
				FallbackLength = 1.833,
				HitTime = 0.53,
				Marker = "Hit",
				Range = 8,
				Hitbox = { Size = Vector3.new(6, 5, 5), Offset = 4, ActiveTime = 0.15 },
			},
		},
		Punch = {
			-- Reach (Range and Radius) is a bit longer than a punch: he has a scythe
			MaxTargets = 1,
			Parryable = true,
			Cone = { Radius = 8, Angle = 60, Height = 5 }, -- about as wide as the Hitbox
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
		SLASH,
	},

	Abilities = {
		Q = nil, -- TODO
		E = nil, -- TODO
		R = nil, -- TODO: ultimate
	},
}

return Custode
