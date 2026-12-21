--!strict
-- Every number and asset id for the Wendigo (shared/Characters/Wendigo).
-- Movement clips are in AnimationConfig; rules shared by all characters
-- (combo cooldowns, parry, Overload) are in CombatConfig.
--
-- Attack timings are fractions of the animation: 0 = start, 1 = end. If the
-- clip has an event marker with the name given, the marker is used instead.
-- In Studio the server prints each clip's length and markers when it starts.
--
-- PlaybackSpeed   1 = as made. Timings follow it.
-- FallbackLength  seconds, only used if the clip can't be read.

local WendigoConfig = {
	-- Makes every hit shape bigger at once: boxes (with their Offset, Height and
	-- Range), cone radius, Smash radius and AimAssistRange. The numbers further
	-- down are before this is applied (at the end of this file).
	WendigoHitboxScale = 1.3,

	-- How much further the locked camera moves to the side (and up) than for a
	-- normal avatar. See CameraConfig.Lock.
	LockOffsetScale = 2,

	-- Overrides MatchConfig.Sprint.
	Sprint = {
		MaxStamina = 140,
		RegenPerSecond = 10,
		SpeedMultiplier = 1.5, -- x walk speed; multiplies with Frenzy
	},

	Frenzy = {
		Cooldown = 25,
		Duration = 8,
		SpeedMultiplier = 1.4, -- movement
		-- Punches and Smash: clips, hit times and combo pacing together. A
		-- swing keeps the speed it started with.
		FrenzyAttackSpeedMultiplier = 1.3,
		FrenzyDamageMultiplier = 1.15, -- punches, Smash and Headbutt

		-- Only the Wendigo's own player sees this.
		Vignette = {
			Image = "", -- "rbxassetid://..."; "" = plain darkened edges
			ImageColor = Color3.fromRGB(255, 255, 255),
			ImageOpacity = 0.5, -- for your image
			EdgeColor = Color3.fromRGB(60, 0, 0), -- placeholder only, like the next two
			EdgeOpacity = 0.25, -- at the darkest point (the corners)
			EdgeSize = 0.25, -- how far it reaches in, as a share of the screen
			FadeIn = 0.4, -- seconds
			FadeOut = 0.8,
		},
	},

	Headbutt = {
		Cooldown = 14,
		Damage = 25, -- at Release, like the next two
		Knockback = 30, -- studs/s
		ReleaseStun = 0.4, -- seconds
		-- How the headbutt feels, and the catch before it (shared/HitFeedbackConfig).
		Feedback = "Heavy",
		CatchFeedback = false,
		Parryable = false,
		LockMovement = false, -- true = can't walk during the animation
		TargetRoles = { Protector = true, Survivor = true, Dummy = true },

		Animation = "rbxassetid://112086937666405",
		-- Every time below follows it: they're all fractions of the clip, or
		-- seconds as they'd be at PlaybackSpeed 1.
		PlaybackSpeed = 0.92,
		FallbackLength = 3.2,
		-- The catch is decided as soon as Q is pressed. Until GrabStart the
		-- victim can still act, but moves at CaughtSlowMultiplier of its speed.
		CaughtSlowMultiplier = 0.15,
		GrabStart = 0.1875, -- clip time 0.6 s: pulled into the hands and held
		Release = 0.4156, -- clip time 1.33 s: the headbutt connects, damage, let go
		Markers = { GrabStart = "GrabStart", Release = "Release" },

		-- Real seconds after Release until M1, abilities and parry work again.
		-- The rest of the clip plays on until the next action replaces it.
		HeadbuttRecovery = 0.2,

		MaxHoldTime = 3, -- seconds; always lets go after this
		Range = 9, -- max studs between the two root parts
		Hitbox = { Size = Vector3.new(7, 7, 7), Offset = 4.5 },
		Cone = { Radius = 9, Angle = 140, Height = 5 }, -- catches here too
		-- Like Combo.Aim below. The camera stays free; only the body turns.
		Aim = {
			AimAssistAngle = 70,
			AimAssistRange = 14,
			AimTurnTime = 0.1,
			AimTurnMaxAngle = 120,
			AimHoldTime = 0.7, -- until the victim is pulled in (0.65 s)
		},

		Hold = {
			LeftBone = "mixamorig:LeftHand",
			RightBone = "mixamorig:RightHand",
			Offset = Vector3.new(0, 0, 0), -- moves the victim: X right, Y up, Z back
			MaxHandGap = 4, -- studs; hands wider apart than this nudge the victim...
			NudgeToChest = 1, -- ...up to this many studs towards the chest
			-- Studs the victim always stays in front of the body's centre. The
			-- hands pull back into the chest just before Release.
			MinForward = 3,
			PullInTime = 0.12, -- seconds to slide into the hands
			-- The server can't see the hands. It uses this point, then the one
			-- the Wendigo's client reports if it's within ReportTolerance.
			ServerOffset = Vector3.new(0.4, 3.3, -4.2),
			ReportTolerance = 8,
		},
	},

	-- Left click. Hits without their own Animation alternate Hands, random hand
	-- first. The next click only counts once the current clip has played up to
	-- ComboAdvanceFraction (1 = its very end); earlier clicks are ignored. The
	-- combo restarts if no click comes within CombatConfig.M1.ComboResetTime
	-- after the clip ends. For a faster combo, raise PlaybackSpeed.
	--
	-- A punch hits whoever is in its hand's Hitbox or in Punch.Cone, closest
	-- first, from HitTime for ActiveTime seconds. Both follow the body and
	-- point at the aimed target (see Aim), or else where the body faces.
	--   Size    width, height, depth in studs
	--   Offset  studs from the body's centre to the box's centre, forwards
	--   Height  the same, upwards (the body's centre is 5 studs off the floor)
	--   Range   max studs between the two root parts (server check, plus
	--           CombatConfig.Melee.DistanceTolerance)
	Combo = {
		-- Seconds the Smash hits before its HitTime, to cover network delay.
		SmashHitLead = 0.08,
		-- How the punches feel (shared/HitFeedbackConfig); the Smash has its own. A
		-- Hunter's hits also freeze both bodies' animations for the profile's HitStop.
		Feedback = "Default",
		Hands = {
			{ -- left
				Animation = "rbxassetid://80180706525134",
				PlaybackSpeed = 1.24,
				FallbackLength = 2.733,
				-- The fist is in front of the body from 0.38 to 0.44, furthest
				-- out (7.4 studs) at 0.40. 0.38 = 0.84 s after the click.
				HitTime = 0.38,
				Marker = "Hit",
				Range = 9,
				Hitbox = { Size = Vector3.new(8, 8, 7), Offset = 5, Height = 0.5, ActiveTime = 0.12 },
			},
			{ -- right
				Animation = "rbxassetid://91842988172634",
				PlaybackSpeed = 1.24,
				FallbackLength = 2.733,
				-- The fist is in front of the body from 0.38 to 0.44, furthest
				-- out (7.4 studs) at 0.40. 0.38 = 0.84 s after the click.
				HitTime = 0.38,
				Marker = "Hit",
				Range = 9,
				Hitbox = { Size = Vector3.new(8, 8, 7), Offset = 5, Height = 0.5, ActiveTime = 0.12 },
			},
		},
		Punch = {
			MaxTargets = 1,
			Parryable = true,
			-- Radius and Height in studs from the body's centre to the target's;
			-- Angle is the whole slice, in degrees.
			Cone = { Radius = 9, Angle = 140, Height = 5 },
		},
		-- For the punches; the Smash has its own.
		-- Free camera only. A click picks the best target near where the camera
		-- looks; the body turns to it and the hit goes its way.
		Aim = {
			AimAssistAngle = 70, -- degrees to each side of the camera direction
			AimAssistRange = 14, -- studs
			AimTurnTime = 0.1, -- seconds to turn to the target
			AimTurnMaxAngle = 120, -- degrees; turns at most this far
			-- Seconds from the click the body keeps facing it, so the fist goes
			-- the right way while you walk. Covers the hit (0.84 s) plus network
			-- delay; shorter in Frenzy. 0.1 (= AimTurnTime) lets go at once.
			AimHoldTime = 1,
		},
		Hits = {
			{ Damage = 8, Stun = 0.4, Knockback = 0, ComboAdvanceFraction = 0.7 },
			{ Damage = 8, Stun = 0.4, Knockback = 0, ComboAdvanceFraction = 0.7 },
			{ Damage = 8, Stun = 0.4, Knockback = 0, ComboAdvanceFraction = 0.7 },
			{ -- Smash: hits everyone around the Wendigo
				Damage = 15,
				Stun = 0.8,
				Knockback = 30,
				Parryable = true,
				Radius = 12, -- studs, from the middle of the body, all the way round
				Feedback = "Heavy",
				Aim = {
					AimAssistAngle = 70,
					AimAssistRange = 14,
					AimTurnTime = 0.1,
					AimTurnMaxAngle = 120,
					AimHoldTime = 1.2, -- it lands at 1.07 s
				},
				Animation = "rbxassetid://116464512031495",
				PlaybackSpeed = 1,
				FallbackLength = 3.433,
				HitTime = 0.335, -- 1.15 s: the fists reach the floor
				ComboAdvanceFraction = 0.85,
				Marker = "Hit",
			},
		},
	},

	-- Played on F. The parry itself (window, cooldown, stun) is in
	-- CombatConfig.Parry and starts right away; none of this delays it.
	Parry = {
		Animation = "rbxassetid://125508117835593",
		PlaybackSpeed = 1,
		FallbackLength = 1.2,
		-- The clip already starts in the guard pose, so the pose is reached
		-- when ParryFadeIn ends.
		ParryFadeIn = 0.06, -- seconds
		ParryFadeOut = 0.12, -- seconds, back into idle or movement
		ParryStartOffset = 0, -- seconds of the clip to skip
	},

	-- Played when entering Overload.
	Scream = {
		Animation = "rbxassetid://135646045865845",
		PlaybackSpeed = 1,
		FallbackLength = 2,
		LockMovementDuringScream = false,
	},
}

local function scaleShapes(scale: number)
	local combo = WendigoConfig.Combo
	for _, attack in { WendigoConfig.Headbutt, combo.Hands[1], combo.Hands[2] } :: { any } do
		attack.Range *= scale
		attack.Hitbox.Size *= scale
		attack.Hitbox.Offset *= scale
		attack.Hitbox.Height = (attack.Hitbox.Height or 0) * scale
	end
	for _, attack in { WendigoConfig.Headbutt, combo.Punch } :: { any } do
		attack.Cone.Radius *= scale
	end
	for _, hit in combo.Hits :: { any } do
		if hit.Radius then
			hit.Radius *= scale
		end
		if hit.Aim then
			hit.Aim.AimAssistRange *= scale
		end
	end
	combo.Aim.AimAssistRange *= scale
	WendigoConfig.Headbutt.Aim.AimAssistRange *= scale
end
scaleShapes(WendigoConfig.WendigoHitboxScale)

return WendigoConfig
