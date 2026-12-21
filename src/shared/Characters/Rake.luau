--!strict
-- The Rake (Protector).
-- Q Pounce: leap forward and strike whatever you land on.
-- E Frenzy: short speed and attack boost.

local Types = require(script.Parent.Parent.CombatTypes)

local ATTACK1 = "rbxassetid://100507541265326" -- right claw swipe, 1.67 s, lands at ~40%
local ATTACK2 = "rbxassetid://106087300835997" -- left claw swipe, 1.67 s, lands at ~52%
local ATTACK3 = "rbxassetid://83582732544641" -- lunge (finisher), 1.67 s, lands at ~42%

local Rake: Types.CharacterDef = {
	Id = "rake",
	DisplayName = "The Rake",
	Role = "Protector",

	Stats = {
		MaxHealth = 120,
		WalkSpeed = 16,
	},

	-- Body: ServerStorage.Rigs.Rake (about 8 studs tall, much lower when crawling).
	-- Animations in shared/AnimationConfig (set "Rake").
	Rig = {
		Model = "Rake",
		Animations = "Rake",
		RootSize = Vector3.new(3, 5, 3),
		HipHeight = 2,
		HeadHeight = 6.5,
		CameraHeight = 1.5,
		OverheadHeight = 1.5,
	},

	-- Left click: his own claw attack (same numbers as the shared M1).
	-- Hits 1-3 alternate attack 1 / attack 2; hit 4 is his lunge (attack 3).
	-- PlaybackSpeed 1.5 makes each about 1.1 s.
	Combo = {
		SmashHitLead = 0.08,
		Feedback = "Light", -- every claw hit (shared/HitFeedbackConfig)
		Hands = {
			{
				Animation = ATTACK1,
				PlaybackSpeed = 1.5,
				FallbackLength = 1.667,
				HitTime = 0.4,
				Marker = "Hit",
				Range = 6,
				Hitbox = { Size = Vector3.new(4, 5, 4), Offset = 3, ActiveTime = 0.15 },
			},
			{
				Animation = ATTACK2,
				PlaybackSpeed = 1.5,
				FallbackLength = 1.667,
				HitTime = 0.52,
				Marker = "Hit",
				Range = 6,
				Hitbox = { Size = Vector3.new(4, 5, 4), Offset = 3, ActiveTime = 0.15 },
			},
		},
		Punch = {
			MaxTargets = 1,
			Parryable = true,
			Cone = { Radius = 6, Angle = 60, Height = 5 }, -- about as wide as the Hitbox
		},
		Hits = {
			{ Damage = 8, Stun = 0.4, Knockback = 0, ComboAdvanceFraction = 0.6 },
			{ Damage = 8, Stun = 0.4, Knockback = 0, ComboAdvanceFraction = 0.6 },
			{ Damage = 8, Stun = 0.4, Knockback = 0, ComboAdvanceFraction = 0.6 },
			{
				Damage = 15,
				Stun = 0.6,
				Knockback = 55,
				ComboAdvanceFraction = 0.8,
				Animation = ATTACK3,
				PlaybackSpeed = 1.5,
				FallbackLength = 1.667,
				HitTime = 0.42,
				Marker = "Hit",
			},
		},
	},

	Preload = {
		ATTACK1,
		ATTACK2,
		ATTACK3,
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
				Feedback = "Light",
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
