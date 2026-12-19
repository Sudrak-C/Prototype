--!strict
-- The stats the shop shows. An entity with a character in shared/Characters
-- shows that character's real ones, worked out the way the server does, so the
-- two can't drift apart. Only the others use the demo values in ShopConfig.

local Config = require(script.Parent.ShopConfig)
local MatchConfig = require(script.Parent.MatchConfig)
local Registry = require(script.Parent.CharacterRegistry)

local ShopStats = {}

-- nil if the entity has neither a character nor demo values.
function ShopStats.of(entity: Config.Entity): Config.Stats?
	local def = Registry.findByName(entity.Name)
	if not def then
		return entity.Stats
	end
	local sprint = def.Sprint or {}
	return {
		Health = def.Stats.MaxHealth,
		WalkSpeed = def.Stats.WalkSpeed,
		SprintSpeed = def.Stats.WalkSpeed * (sprint.SpeedMultiplier or MatchConfig.Sprint.SpeedMultiplier),
		Stamina = sprint.MaxStamina or MatchConfig.Sprint.MaxStamina,
	}
end

return ShopStats
