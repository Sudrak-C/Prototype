--!strict
-- Siren Head (Protector). A tall, slow giant.
-- Left click: slow right and left swings with a very long reach.
-- Q Sonic Blast: a cone in front that throws the Hunter back, as long as Q is held.
-- E Deafening Cry: slows the Hunter anywhere around it.
-- Both are channelled: they start on the key press and it stands still until the
-- clip ends. Everyone in reach sees a sound wave on their screen, but only its
-- TargetRoles are hurt, pushed or slowed.
-- All numbers and asset ids are in shared/SirenHeadConfig; looks in VfxConfig.

local Config = require(script.Parent.Parent.SirenHeadConfig)
local Types = require(script.Parent.Parent.CombatTypes)

local Blast = Config.SonicBlast
local Cry = Config.DeafeningCry

local SirenHead: Types.CharacterDef = {
	Id = "sirenhead",
	DisplayName = "Siren Head",
	Role = "Protector",

	Stats = Config.Stats,
	TargetRoles = Config.TargetRoles,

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
			Distortion = Blast.Distortion,
			Hold = Blast.Hold,
			MinHoldTime = Blast.MinHoldTime,

			Server = function(ctx: Types.ServerContext)
				ctx.channel(Blast.Cast, Blast.Attack)
			end,
		},
		E = {
			Name = "Deafening Cry",
			Cooldown = Cry.Cooldown,
			Distortion = Cry.Distortion,

			Server = function(ctx: Types.ServerContext)
				ctx.channel(Cry.Cast, Cry.Attack)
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
