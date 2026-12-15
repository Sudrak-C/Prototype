--!strict
-- Wendigo (Hunter). Hunters get Overload automatically.
-- E Frenzy: speed boost. Q and R (ultimate) are not designed yet.

local AnimationConfig = require(script.Parent.Parent.AnimationConfig)
local Types = require(script.Parent.Parent.CombatTypes)

local Wendigo: Types.CharacterDef = {
	Id = "wendigo",
	DisplayName = "Wendigo",
	Role = "Hunter",

	Stats = {
		MaxHealth = 400,
		WalkSpeed = 16,
	},

	-- Body: ServerStorage.Rigs.Wendigo. The mesh is 14.5 studs tall; the
	-- collision box is smaller so M1s line up with normal-sized players.
	Rig = {
		Model = "Wendigo",
		Animations = "Wendigo",
		RootSize = Vector3.new(4, 6, 4),
		HipHeight = 2,
		HeadHeight = 9.75,
		CameraHeight = 3,
		OverheadHeight = 6,
	},

	-- Overrides MatchConfig.Sprint: a longer but slower-recovering sprint.
	Sprint = {
		MaxStamina = 140,
		RegenPerSecond = 10,
		SpeedMultiplier = AnimationConfig.Wendigo.SprintMultiplier,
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
