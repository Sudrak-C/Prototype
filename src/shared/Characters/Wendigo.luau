--!strict
-- Wendigo (Hunter). Hunters get Overload automatically.
-- E Frenzy: speed boost. Q and R (ultimate) are not designed yet.

local Types = require(script.Parent.Parent.CombatTypes)

local Wendigo: Types.CharacterDef = {
	Id = "wendigo",
	DisplayName = "Wendigo",
	Role = "Hunter",

	Stats = {
		MaxHealth = 400,
		WalkSpeed = 16,
	},

	-- Overrides MatchConfig.Sprint: a longer but slower-recovering sprint.
	Sprint = {
		MaxStamina = 140,
		RegenPerSecond = 10,
	},

	Abilities = {
		Q = nil, -- TODO
		E = {
			Name = "Frenzy",
			Cooldown = 25,
			Duration = 8,
			SpeedMultiplier = 1.4,

			Server = function(ctx: Types.ServerContext)
				local a = ctx.ability
				ctx.addBuff("Frenzy", { Speed = a.SpeedMultiplier }, a.Duration)
			end,
		},
		R = nil, -- TODO: ultimate
	},
}

return Wendigo
