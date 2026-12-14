--!strict
-- The Rake (Protector).
-- Q Pounce: leap forward and strike whatever you land on.
-- E Frenzy: short speed and attack boost.

local Types = require(script.Parent.Parent.CombatTypes)

local Rake: Types.CharacterDef = {
	Id = "rake",
	DisplayName = "The Rake",
	Role = "Protector",

	Stats = {
		MaxHealth = 120,
		WalkSpeed = 16,
	},

	Abilities = {
		Q = {
			Name = "Pounce",
			Cooldown = 8,
			LeapForwardSpeed = 55, -- studs/second
			LeapUpSpeed = 25, -- studs/second
			LeapTime = 0.4, -- seconds the forward push lasts
			Attack = {
				Id = "Pounce",
				Damage = 12,
				Stun = 0.8,
				Knockback = 0,
				Parryable = true,
				Range = 8,
				MaxTargets = 1,
				Hitbox = {
					Size = Vector3.new(5, 5, 5),
					Offset = 2.5,
					ActiveTime = 0.5, -- covers the whole leap
				},
			},

			Client = function(ctx: Types.ClientContext)
				local a = ctx.ability
				ctx.leap(a.LeapForwardSpeed, a.LeapUpSpeed, a.LeapTime)
				ctx.startHitbox(a.Attack)
			end,
			Server = function(ctx: Types.ServerContext)
				ctx.openAttack(ctx.ability.Attack)
			end,
		},

		E = {
			Name = "Frenzy",
			Cooldown = 20,
			Duration = 6,
			SpeedMultiplier = 1.3,
			DamageMultiplier = 1.25,
			AttackCooldownMultiplier = 0.75, -- faster M1s

			Server = function(ctx: Types.ServerContext)
				local a = ctx.ability
				ctx.addBuff("Frenzy", {
					Speed = a.SpeedMultiplier,
					Damage = a.DamageMultiplier,
					AttackCooldown = a.AttackCooldownMultiplier,
				}, a.Duration)
			end,
		},
	},
}

return Rake
