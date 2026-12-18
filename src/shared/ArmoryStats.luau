--!strict
-- A survivor's stats with a loadout on: the default character's health and
-- speed and the sprint stamina (the same values the round uses), plus what the
-- equipped items add (ArmoryConfig Stats). Used by the armory's LOADOUT panel,
-- and for the gameplay that will apply the items.

local CombatConfig = require(script.Parent.CombatConfig)
local MatchConfig = require(script.Parent.MatchConfig)
local Config = require(script.Parent.ArmoryConfig)

export type Totals = {
	Health: number,
	DamageReduction: number, -- 0.25 = 25% less damage taken
	MoveSpeed: number,
	Stamina: number,
}

local ArmoryStats = {}

function ArmoryStats.base(): Totals
	local default = CombatConfig.DefaultCharacter
	return {
		Health = default.Stats.MaxHealth,
		DamageReduction = Config.BaseDamageReduction,
		MoveSpeed = default.Stats.WalkSpeed,
		Stamina = MatchConfig.Sprint.MaxStamina,
	}
end

-- `items` = what's equipped, in any order; the same item twice counts twice.
function ArmoryStats.totals(items: { Config.Item }): Totals
	local totals = ArmoryStats.base()
	for _, item in items do
		local stats = item.Stats
		if stats then
			totals.Health += stats.Health or 0
			totals.DamageReduction += stats.DamageReduction or 0
			totals.MoveSpeed += stats.MoveSpeed or 0
			totals.Stamina += stats.Stamina or 0
		end
	end
	totals.DamageReduction = math.clamp(totals.DamageReduction, 0, Config.MaxDamageReduction)
	totals.MoveSpeed = math.max(totals.MoveSpeed, 0)
	return totals
end

return ArmoryStats
