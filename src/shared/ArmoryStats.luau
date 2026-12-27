--!strict
-- A survivor's stats with a loadout on: the default character's health, the Survivor's
-- walk speed and the sprint stamina (the same values the round uses), plus what the
-- equipped items add (ArmoryConfig Stats). Applied to the Survivor at the start
-- of a round (server/Round/SurvivorKit).

local CombatConfig = require(script.Parent.CombatConfig)
local MatchConfig = require(script.Parent.MatchConfig)
local MovementConfig = require(script.Parent.SurvivorMovementConfig)
local Config = require(script.Parent.ArmoryConfig)

export type Totals = {
	Health: number,
	DamageReduction: number, -- 0.25 = 25% less damage taken
	MoveSpeed: number,
	Stamina: number,
}

local ArmoryStats = {}

function ArmoryStats.base(): Totals
	return {
		Health = CombatConfig.DefaultCharacter.Stats.MaxHealth,
		DamageReduction = Config.BaseDamageReduction,
		MoveSpeed = MovementConfig.Walk.Speed,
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
