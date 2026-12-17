--!strict
-- Siren Head (Protector). A tall, slow giant.
-- Left click: slow right and left swings with a very long reach.
-- Q Sonic Blast: a cone in front that throws everyone back.
-- E Deafening Cry: slows everyone around it.
-- Everyone caught by Q or E sees a sound wave on their screen.
-- All numbers and asset ids are in shared/SirenHeadConfig.

local Config = require(script.Parent.Parent.SirenHeadConfig)
local Types = require(script.Parent.Parent.CombatTypes)

local Blast = Config.SonicBlast
local Cry = Config.DeafeningCry

local SirenHead: Types.CharacterDef = {
	Id = "sirenhead",
	DisplayName = "Siren Head",
	Role = "Protector",

	Stats = Config.Stats,

	-- Body: ServerStorage.Rigs.SirenHead. The mesh is 15 studs tall; the
	-- collision box is the Wendigo's, so attacks line up with normal-sized players.
	Rig = {
		Model = "SirenHead",
		Animations = "SirenHead",
		RootSize = Vector3.new(4, 6, 4),
		HipHeight = 2,
		HeadHeight = 9.75,
		CameraHeight = 3,
		OverheadHeight = 6.5,
	},

	LockOffsetScale = Config.LockOffsetScale,
	Sprint = Config.Sprint,
	Combo = Config.Combo,
	ParryAnimation = Config.Parry,
	DeathAnimation = Config.Death,

	Abilities = {
		Q = {
			Name = "Sonic Blast",
			Cooldown = Blast.Cooldown,
			Aim = Blast.Aim,
			Sound = Blast.Sound,
			Distortion = Blast.Distortion,
			Attack = Blast.Attack,

			Server = function(ctx: Types.ServerContext)
				ctx.cast(Blast.Cast, function()
					ctx.openAttack(Blast.Attack)
				end)
			end,
		},
		E = {
			Name = "Deafening Cry",
			Cooldown = Cry.Cooldown,
			Sound = Cry.Sound,
			Distortion = Cry.Distortion,

			Server = function(ctx: Types.ServerContext)
				ctx.cast(Cry.Cast, function()
					ctx.hitArea(Cry.Attack)
				end)
			end,
		},
	},

	Preload = {
		Config.Combo.Hands[1].Animation,
		Config.Combo.Hands[2].Animation,
		Blast.Cast.Animation,
		Cry.Cast.Animation,
		Config.Parry.Animation,
		Config.Death.Animation,
	},
}

return SirenHead
