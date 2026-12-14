--!strict
-- All combat tuning numbers live here. Shared so the client can read them too.

local CombatConfig = {
	-- Left-click combo. One entry per hit; the last entry is the finisher.
	-- Animation: "rbxassetid://123" or "" for none.
	M1 = {
		Hits = {
			{ Damage = 8, Animation = "" },
			{ Damage = 8, Animation = "" },
			{ Damage = 8, Animation = "" },
			{ Damage = 15, Animation = "" },
		},
		HitCooldown = 0.35, -- seconds between hits 1-2-3-4
		FinisherCooldown = 1.2, -- seconds after the last hit before M1 works again
		ComboResetTime = 1.0, -- if the next click comes later than this after a hit, restart at hit 1
		Range = 6, -- max studs between attacker and target root parts
		HitboxSize = Vector3.new(4, 5, 4),
		HitboxOffset = 3, -- studs in front of the attacker's root part
	},

	Dummy = {
		Name = "Dummy", -- model in Workspace
		MaxHealth = 100,
		RespawnTime = 3,
	},

	Debug = {
		HitboxCommand = "/hitboxes",
		HitboxShowTime = 0.2,
		-- Extra UserIds allowed to use debug commands. Studio, the place's
		-- owner and a group owner's rank (255) are always allowed.
		DeveloperUserIds = {} :: { number },
	},
}

return CombatConfig
