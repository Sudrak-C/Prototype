--!strict
-- All combat tuning numbers live here. Shared so the client can read them too.

local CombatConfig = {
	Punch = {
		Damage = 10,
		Cooldown = 0.5, -- seconds between punches
		Range = 6, -- max studs between attacker and target root parts
		HitboxSize = Vector3.new(4, 5, 4),
		HitboxOffset = 3, -- studs in front of the attacker's root part
	},

	Dummy = {
		Name = "Dummy", -- model in Workspace
		MaxHealth = 100,
		RespawnTime = 3,
	},
}

return CombatConfig
