--!strict
-- How a hit feels: the target's flash, camera shake, hit sound, hit-stop and
-- damage numbers. Every hit that goes through Damage.apply gets this; the server
-- only says that it happened (server/Combat/HitFeedback) and each client shows
-- it (client/HitFeedback). Only looks: nothing here changes damage or movement.
--
-- An attack picks its feel with a Feedback field next to its Damage:
--   nil                      the Default profile
--   "Heavy"                  one of the Profiles below
--   { Profile = "Heavy", HitStop = 0.12, TargetShake = { Amount = 1 } }
--                            a profile with some of its numbers changed
--   false                    nothing at all (Siren Head's sound attacks)
-- A table in the override only changes the fields it names; false turns that
-- part off (Flash = false: no flash).
--
-- Fields of a profile:
--   Flash          the target lights up white for a moment, or false
--     Color        fill and outline colour
--     Fill         fill transparency at its brightest (1 = none)
--     Outline      outline transparency at its brightest (1 = none)
--     In           seconds to light up
--     Hold         seconds it stays lit
--     Out          seconds to fade away. It's gone after In + Hold + Out.
--   AttackerShake  the attacker's camera, or false
--   TargetShake    the target's camera, or false
--     Amount       1 = the full sizes in VfxConfig.Shake. Dies down by itself.
--     Turn         share of it that also turns the view (0 = it only moves)
--     Fov          degrees the view widens for a moment
--   Sound          played at the target, heard by everyone near it, or false
--     SoundId      "rbxassetid://..."; "" = none
--     Volume
--     PlaybackSpeed
--     PitchVary    0 to 1: random difference in PlaybackSpeed, up or down
--     MaxDistance  studs it can be heard from
--   HitStop        seconds the TARGET's animations freeze (the attacker never
--                  freezes, so its own combo and abilities flow on).
--                  ONLY when the attacker is a Hunter (Role "Hunter"): hits by
--                  Saviors, the Survivor or the Dummy never freeze anything,
--                  whatever this says. Only the animations stop, never the
--                  movement or the server. 0 = none.
--   Number         damage numbers for this profile even with DamageNumbers off:
--                  { TextSize, HeadTextSize, Side (studs beside the head), Rise, Pop }
--   Marker         true: a hit marker on the attacker's crosshair (client/Gun)
--   Private        true: only the attacker and the target are told, nobody else
--   KillSound      instead of Sound for the hit that kills; HeadSound for a headshot
-- A gun's hit also says Headshot (true / false).
--
-- Camera shake never happens with Roblox's "Reduce Motion" setting on, and goes
-- through client/CameraShake, so it never fights the camera lock or the aim.

local WHITE = Color3.fromRGB(255, 255, 255)

local HitFeedbackConfig = {
	-- Floating numbers above the target with the damage dealt, for every profile.
	DamageNumbers = false,
	-- Who sees them: "Attacker", "Involved" (attacker and target) or "Everyone".
	DamageNumberViewers = "Attacker",
	DamageNumber = {
		Font = Font.fromEnum(Enum.Font.SpecialElite), -- typewriter, worn
		Weight = Enum.FontWeight.Bold,
		Color = WHITE,
		StrokeColor = Color3.fromRGB(0, 0, 0),
		StrokeTransparency = 0.35,
		TextSize = 26, -- pixels; the same at every distance
		Height = 1.5, -- studs above the target's Head
		Spread = 1, -- studs it may start off to the side, at random
		Rise = 2, -- studs it floats up over its Life
		PopScale = 1.6, -- size it appears at...
		PopTime = 0.12, -- ...shrinking back to 1 over this many seconds
		Life = 0.8, -- seconds on screen
		FadeTime = 0.35, -- the last seconds of Life it fades out
		MaxDistance = 120, -- studs; further away it isn't drawn
	},

	HitStop = {
		-- Seconds a track can stay frozen in all, however many hits land at once.
		-- New hits during a freeze make it last longer, up to this.
		MaxTotal = 0.25,
	},

	Profiles = {
		-- Melee. Punchy for the attacker, a bit more for whoever is hit.
		Default = {
			Flash = { Color = WHITE, Fill = 0.35, Outline = 0.5, In = 0.02, Hold = 0.08, Out = 0.12 },
			AttackerShake = { Amount = 0.25, Turn = 0.5, Fov = 0 },
			TargetShake = { Amount = 0.45, Turn = 0.6, Fov = 1 },
			Sound = { SoundId = "", Volume = 0.8, PlaybackSpeed = 1, PitchVary = 0.08, MaxDistance = 80 },
			HitStop = 0.06,
		},
		-- Quick, small hits (the Rake's claws).
		Light = {
			Flash = { Color = WHITE, Fill = 0.5, Outline = 0.65, In = 0.02, Hold = 0.06, Out = 0.1 },
			AttackerShake = { Amount = 0.15, Turn = 0.4, Fov = 0 },
			TargetShake = { Amount = 0.3, Turn = 0.5, Fov = 0.5 },
			Sound = { SoundId = "", Volume = 0.7, PlaybackSpeed = 1.1, PitchVary = 0.08, MaxDistance = 70 },
			HitStop = 0.04,
		},
		-- Big swings and slams.
		Heavy = {
			Flash = { Color = WHITE, Fill = 0.25, Outline = 0.4, In = 0.02, Hold = 0.1, Out = 0.16 },
			AttackerShake = { Amount = 0.5, Turn = 0.6, Fov = 1.5 },
			TargetShake = { Amount = 0.85, Turn = 0.7, Fov = 3 },
			Sound = { SoundId = "", Volume = 1, PlaybackSpeed = 0.9, PitchVary = 0.06, MaxDistance = 100 },
			HitStop = 0.1,
		},
		-- The Survivor's guns: the target only flinches a tiny bit, also from a gun that
		-- hits 17 times a second. The shooter has the recoil already. No flash and never
		-- any hit-stop.
		Gun = {
			Flash = false,
			AttackerShake = false,
			TargetShake = { Amount = 0.05, Turn = 0.4, Fov = 0 },
			-- Short and crisp. The attacker hears it as if it were right next to them.
			Sound = { SoundId = "", Volume = 0.7, PlaybackSpeed = 1, PitchVary = 0.06, MaxDistance = 90 },
			HeadSound = { SoundId = "", Volume = 0.95, PlaybackSpeed = 1.25, PitchVary = 0.04, MaxDistance = 90 },
			KillSound = { SoundId = "", Volume = 1.1, PlaybackSpeed = 0.8, PitchVary = 0.03, MaxDistance = 90 },
			HitStop = 0,
			Private = true,
			Number = { TextSize = 15, HeadTextSize = 18, Side = 0.8, Rise = 0.7, Pop = 1.25 },
			Marker = true,
		},
	},

	-- A hit that was parried, instead of the attack's own feedback: a short white
	-- flash on the one who parried, a strong shake for the attacker who was
	-- parried. The parrier gets no damage feedback (no hit flash or number).
	Parried = {
		ParrierFlash = { Color = WHITE, Fill = 0.45, Outline = 0.2, In = 0.01, Hold = 0.04, Out = 0.1 },
		AttackerShake = { Amount = 0.9, Turn = 0.7, Fov = 3 },
		ParrierShake = false, -- e.g. { Amount = 0.15, Turn = 0.3, Fov = 0 }
		Sound = { SoundId = "", Volume = 1, PlaybackSpeed = 1, PitchVary = 0.05, MaxDistance = 90 }, -- at the parrier
	},
}

return HitFeedbackConfig
