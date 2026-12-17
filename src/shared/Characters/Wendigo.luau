--!strict
-- Wendigo (Hunter). Hunters get Overload automatically.
-- Left click: alternating punches, then an area Smash.
-- Q Headbutt: grabs the target, headbutts it and lets go.
-- E Frenzy: moves and attacks faster, hits harder. R (ultimate) is not designed yet.
-- Screams when entering Overload.
-- All numbers and asset ids are in shared/WendigoConfig.

local Config = require(script.Parent.Parent.WendigoConfig)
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

	LockOffsetScale = Config.LockOffsetScale,
	Sprint = Config.Sprint,
	Combo = Config.Combo,
	ParryAnimation = Config.Parry,

	Abilities = {
		Q = {
			Name = "Headbutt",
			Cooldown = Config.Headbutt.Cooldown,
			Aim = Config.Headbutt.Aim,

			Server = function(ctx: Types.ServerContext)
				ctx.grab(Config.Headbutt)
			end,
		},
		E = {
			Name = "Frenzy",
			Cooldown = Config.Frenzy.Cooldown,
			Vignette = Config.Frenzy.Vignette,

			Server = function(ctx: Types.ServerContext)
				local a = Config.Frenzy
				ctx.addBuff("Frenzy", {
					Speed = a.SpeedMultiplier,
					AttackSpeed = a.FrenzyAttackSpeedMultiplier,
					Damage = a.FrenzyDamageMultiplier,
				}, a.Duration)
			end,
		},
		R = nil, -- TODO: ultimate
	},

	OnOverload = function(ctx: Types.OverloadContext)
		local a = Config.Scream
		local length = ctx.playAnimation(a)
		if a.LockMovementDuringScream then
			ctx.lockMovement(length)
		end
	end,

	Preload = {
		Config.Headbutt.Animation,
		Config.Combo.Hands[1].Animation,
		Config.Combo.Hands[2].Animation,
		Config.Combo.Hits[4].Animation :: string,
		Config.Scream.Animation,
		Config.Parry.Animation,
	},
}

return Wendigo
