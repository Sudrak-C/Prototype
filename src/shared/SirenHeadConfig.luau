--!strict
-- Every number and asset id for Siren Head (shared/Characters/SirenHead),
-- except the movement clips, which are in AnimationConfig. Works like
-- WendigoConfig, which explains the shared fields (Aim, Hitbox, Cone, Combo).
-- How Sonic Blast and Deafening Cry look is in VfxConfig.
--
-- Attack timings are fractions of the animation: 0 = start, 1 = end. An event
-- marker with the name given wins over them.
-- SoundId is "rbxassetid://..." or "" for none.

local SirenHeadConfig = {
	-- Make one attack's hit shapes bigger or smaller: boxes (with their Offset,
	-- Height and Range), cone and area radius, and AimAssistRange. The visible
	-- waves follow. The numbers further down are before this is applied (at the
	-- end of this file).
	HitboxScale = {
		Punch = 1.3,
		SonicBlast = 1.2,
		DeafeningCry = 1.2,
	},

	-- The only roles any of its hits work on: punches, Sonic Blast and Deafening
	-- Cry. Survivors and Saviors (Protector) in a sound attack only get the
	-- effect on their screen (VfxConfig.Roles).
	TargetRoles = { Hunter = true, Dummy = true },

	Stats = {
		MaxHealth = 180,
		WalkSpeed = 14, -- studs/s; the Wendigo's is 16
	},

	-- See CameraConfig.Lock. The same as the Wendigo's.
	LockOffsetScale = 2,

	-- Overrides MatchConfig.Sprint. The same as the Wendigo's.
	Sprint = {
		MaxStamina = 140,
		RegenPerSecond = 10,
		SpeedMultiplier = 1.5, -- x walk speed
	},

	-- Left click: right and left swings in turn, one at a time.
	Combo = {
		SmashHitLead = 0, -- only for area hits, which this combo doesn't have
		Feedback = "Heavy", -- how the swings feel (shared/HitFeedbackConfig)
		Hands = {
			{ -- right
				Animation = "rbxassetid://77611071805493",
				SoundId = "",
				PlaybackSpeed = 0.85, -- the clip then takes 1.7 s
				FallbackLength = 1.433,
				-- The hand sweeps up in front of the body from 0.30 to 0.40,
				-- 7 to 8 studs out. 0.32 = 0.54 s after the click.
				HitTime = 0.32,
				Marker = "Hit",
				Range = 11.5,
				Hitbox = { Size = Vector3.new(9, 8, 10), Offset = 6, Height = 0.5, ActiveTime = 0.15 },
			},
			{ -- left, the mirror image
				Animation = "rbxassetid://92364603288124",
				SoundId = "",
				PlaybackSpeed = 0.85,
				FallbackLength = 1.433,
				HitTime = 0.32,
				Marker = "Hit",
				Range = 11.5,
				Hitbox = { Size = Vector3.new(9, 8, 10), Offset = 6, Height = 0.5, ActiveTime = 0.15 },
			},
		},
		Punch = {
			MaxTargets = 1,
			Parryable = true,
			Cone = { Radius = 11.5, Angle = 140, Height = 5 },
		},
		Aim = {
			AimAssistAngle = 70,
			AimAssistRange = 14,
			AimTurnTime = 0.15,
			AimTurnMaxAngle = 120,
			AimHoldTime = 0.7, -- covers the hit (0.54 s) plus network delay
		},
		Hits = {
			-- Every swing is the same. The next one starts 1.55 s after the last, just
			-- before the clip would blend out (CombatConfig.AttackAnimationFade), so
			-- they blend into each other. Earlier clicks wait (M1.ClickBuffer).
			{ Damage = 12, Stun = 0.5, Knockback = 0, ComboAdvanceFraction = 0.92 },
		},
	},

	SonicBlast = {
		Cooldown = 12, -- seconds, from the key press, also when it's let go early

		-- Held: it goes on while Q is held and stops when it's let go, but always lasts
		-- MinHoldTime seconds (a quick tap) and never longer than the clip.
		Hold = true,
		MinHoldTime = 0.3,

		-- Can't move for the whole clip (4.0 s), or until Q is let go. The sound, the hits and the waves
		-- start at HitTime and last until the clip ends, or it dies, is stunned or
		-- is parried. The waves already stop when the clip starts to blend out.
		Cast = {
			Animation = "rbxassetid://93901318490773",
			SoundId = "", -- plays when the cast starts
			PlaybackSpeed = 0.7,
			FallbackLength = 2.833,
			HitTime = 0, -- as soon as the key is pressed
			RecoverTime = 1, -- fraction of the clip where the hits stop
			EndFade = 0.3, -- seconds the clip blends out
			LockMovement = true,
			-- Seconds between checks of who is in the cone. Everyone is hit once,
			-- also if they walk in later.
			TickInterval = 0.1,
		},
		Attack = {
			Id = "SonicBlast",
			Feedback = false, -- only its own waves and shake (VfxConfig)
			Damage = 15,
			Stun = 0.4,
			Knockback = 80, -- studs/s
			Parryable = true,
			Range = 25,
			MaxTargets = 10,
			Hitbox = { Size = Vector3.new(10, 8, 12), Offset = 7, Height = 0, ActiveTime = 0.15 },
			Cone = { Radius = 25, Angle = 60, Height = 8 },
		},
		Aim = {
			AimAssistAngle = 45,
			AimAssistRange = 25,
			AimTurnTime = 0.2,
			AimTurnMaxAngle = 120,
			AimHoldTime = 4.2, -- covers the whole clip plus network delay
		},
		-- How strong the screen effect and camera shake are for everyone in the
		-- cone (VfxConfig.Roles). 0 to 1.
		Distortion = { Intensity = 0.8 },
	},

	DeafeningCry = {
		Cooldown = 22,

		Cast = {
			Animation = "rbxassetid://129754722581873",
			SoundId = "",
			PlaybackSpeed = 1.4,
			FallbackLength = 3.367,
			HitTime = 0,
			RecoverTime = 1, -- 2.4 s
			EndFade = 0.3,
			LockMovement = true,
			TickInterval = 0.1,
		},
		Attack = {
			Id = "DeafeningCry",
			Feedback = false, -- only its own waves and shake (VfxConfig)
			Damage = 0,
			Stun = 0,
			Knockback = 0,
			Parryable = false,
			-- Studs from the middle of the body, all the way round. x HitboxScale
			-- this is 36.
			Radius = 30,
			Slow = { Multiplier = 0.5, Duration = 3 }, -- x speed, seconds
		},
		Distortion = { Intensity = 1 },
	},

	-- Played on F. The parry itself is in CombatConfig.Parry.
	Parry = {
		Animation = "rbxassetid://125628407203887",
		SoundId = "",
		PlaybackSpeed = 1,
		FallbackLength = 0.633,
		ParryFadeIn = 0.06,
		ParryFadeOut = 0.12,
		ParryStartOffset = 0.2, -- the arm only starts to come up here
	},

	Death = {
		Animation = "rbxassetid://71625621746194",
		SoundId = "",
		-- The clip is 3.6 s as made. At 1.25 it takes 2.9 s, so it's over before
		-- the place's respawn time (Players.RespawnTime, 3 s).
		PlaybackSpeed = 1.25,
		FallbackLength = 3.633,
		HoldMargin = 0.1, -- seconds before the end it freezes, lying down
		MaxDrop = 60, -- studs it can fall to the floor when it dies in the air
	},
}

local function scaleBox(attack: any, scale: number)
	attack.Range *= scale
	attack.Hitbox.Size *= scale
	attack.Hitbox.Offset *= scale
	attack.Hitbox.Height *= scale
end

local function scaleShapes(scales: { Punch: number, SonicBlast: number, DeafeningCry: number })
	local combo = SirenHeadConfig.Combo
	scaleBox(combo.Hands[1], scales.Punch)
	scaleBox(combo.Hands[2], scales.Punch)
	combo.Punch.Cone.Radius *= scales.Punch
	combo.Aim.AimAssistRange *= scales.Punch

	local blast = SirenHeadConfig.SonicBlast
	scaleBox(blast.Attack, scales.SonicBlast)
	blast.Attack.Cone.Radius *= scales.SonicBlast
	blast.Aim.AimAssistRange *= scales.SonicBlast

	SirenHeadConfig.DeafeningCry.Attack.Radius *= scales.DeafeningCry
end
scaleShapes(SirenHeadConfig.HitboxScale)

return SirenHeadConfig
