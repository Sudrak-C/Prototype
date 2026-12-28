--!strict
-- The Survivor's guns: every number, name, pose and sound. A new gun is one entry in
-- Guns plus a model with the same name in ReplicatedStorage.GunPack (how that has to
-- be built: GUNS.md). The loadout menu, the HUD and the commands follow by themselves.
--   shared/GunMath, GunRay, GunModel   sums, what a shot hits, the model
--   server/Round/Guns                  decides everything: ammo, fire rate, reload, hits
--   server/Round/GunDev                /gun, /guns, /ammo, /range
--   client/Gun                         keys, aiming, poses, effects, crosshair
--   shared/GunQuality                  limits: how much is shown at once, and how far away
--   shared/GunTuning, client/GunLab    the developers' test panel (F8)
--
-- Balance: a Hunter has 400 health. Someone who lands about 70% of ALL the ammo of two
-- guns (magazines and spare) should do roughly 60% of that, 240, so each gun has about
-- 170 damage in it. Damage x (Mag + Spare) x Pellets has to stay there.
--
-- Studs, seconds, degrees.

export type Spread = {
	Hip: number, -- degrees to each side
	Aim: number,
	Moving: number, -- added while walking...
	Slide: number, -- ...or sliding
	Crouch: number, -- x all of it...
	Crawl: number, -- ...and lying down
	PerShot: number, -- added by every shot...
	Max: number, -- ...up to this much...
	Recover: number, -- ...and lost again per second
}
export type Recoil = {
	Punch: number, -- x everything a shot does to the view and to the gun (Punch, Kick); the Ranger's is 1
	Slower: number, -- x the time both take to come back
	Smooth: { Peak: number, Settle: number }?, -- seconds up and back in two soft moves, instead of Punch's and Kick's own
	Shake: number?, -- x only the sideways and rolling part
	Shoulder: number?, -- degrees the upper body is pushed back, x Punch
	-- The aim itself, while they fire: the numbers of all guns are in Climb.
	Rise: number, -- degrees a second it goes up; a gun that isn't automatic: degrees a shot
	Return: number, -- the share of it that comes back down when they stop
	-- The Warden's own way instead: a step for every shot.
	Up: number?, -- degrees per shot, x AimRecoil while aiming...
	Climb: number?, -- ...but no higher than this while they keep firing...
	Recover: number?, -- ...and how fast it comes down again (higher = faster)
}
-- What a shot looks and sounds like, on top of Effects.
export type Fx = {
	Flash: number, -- studs across
	TracerWidth: number, -- at the muzzle
	SmokeAfter: number, -- shots in a row before the barrel smokes when they stop
	Volume: number, -- x Effects.Sound.Volume, only the shot itself
	Pitch: number,
}
-- One way of holding a gun. An arm is a thick block, and the gun lies on top of its END: where
-- on it says Right and Left, as studs outwards, out of the arm, and up, from the middle of
-- its end. Up 0.35 = the arm's middle line passes 0.35 below the grip; 0.5 is its upper edge.
-- The upper side of the arm is always under the gun; the rolls turn it away from there.
export type Stance = {
	At: Vector3, -- the right hand's grip, from the middle of the chest: right, up, back
	Turn: Vector3, -- the gun: degrees up, left, over to the left
	Twist: number, -- degrees the upper body is turned to the right behind it; a reload keeps Hold's or Aim's
	Along: number, -- studs the left hand is further back on the gun than its LeftGrip
	Right: Vector3, -- the grip on the end of the right arm...
	RightRoll: number, -- ...and degrees that arm is turned around itself
	Left: Vector3,
	LeftRoll: number,
	Cheek: number, -- degrees the head leans over to the stock
}
export type Stances = {
	Hold: Stance,
	Aim: Stance,
	Sprint: Stance, -- lowered; from the chest as the clip has it
	Crawl: Stance, -- lying still
	Up: Stance, -- while reloading: the muzzle up beside the head...
	Out: Stance, -- ...leaning over to the side, the magazine coming out...
	Front: Stance, -- ...and low in front for the new one
}
export type Pose = Stances & {
	Stock: Vector3?, -- the end of its stock, from Root, before Scale; it stays on the shoulder
	Bolt: number, -- studs the bolt or slide goes back, before Scale
	Pump: number?, -- the same for the pump
}
export type Sounds = {
	Fire: string,
	Empty: string, -- trigger on nothing left
	Equip: string,
	Release: string?, -- the click before the magazine comes out
	MagOut: string?,
	MagIn: string?,
	Bolt: string?, -- pulled back...
	BoltHome: string?, -- ...and let go
	Shell: string?, -- one shell going in
	Pump: string?, -- back...
	PumpHome: string?, -- ...and forward
}
export type Gun = {
	Id: string, -- unique; what's stored and sent, and what /gun takes. Never rename one in use.
	Name: string,
	Model: string, -- in ReplicatedStorage.GunPack
	Scale: number, -- x the size it has there, for our copies
	Description: string, -- in the loadout menu
	Mode: "Auto" | "Semi" | "Pump",
	Damage: number, -- per bullet or pellet
	Head: number, -- x that on the head
	Pellets: number,
	FireRate: number, -- shots per second
	Range: number, -- nothing is hit beyond this
	DropFrom: number, -- full damage up to here...
	DropTo: number, -- ...down to MinDamage from here
	MinDamage: number, -- share of the damage
	Spread: Spread,
	Recoil: Recoil,
	Fx: Fx,
	Mag: number,
	Spare: number,
	-- "Mag": all at once after ReloadSeconds. "Shell": one per ShellSeconds; firing stops it.
	-- "Tilt": like Mag, for a model without a magazine of its own.
	Reload: "Mag" | "Shell" | "Tilt",
	ReloadSeconds: number,
	ShellSeconds: number?,
	Raise: number?, -- x the time it takes to come up, to be lowered and to aim, only to see
	Sway: number?, -- degrees the upper body sways under it; nil = not at all
	-- x walk speed, also on top of each other.
	HoldWalk: number,
	AimWalk: number,
	ReloadWalk: number,
	Pose: Pose,
	Sounds: Sounds,
}

-- How each kind of gun is held; what's different for one gun is with the gun. All of them
-- were made by looking at pictures of them (GUNS.md); the test panel has sliders for them.
-- A long gun: the stock on the front of the right shoulder, the right hand on the grip, the
-- left one under the front, and the body turned sideways so that it reaches there.
local PISTOL: Stances = {
	Hold = {
		At = Vector3.new(0.1, 0.4, -1.35), Turn = Vector3.new(-4, 0, 0), Twist = 6, Along = 0.2,
		Right = Vector3.new(-0.3, -0.15, 0.3), RightRoll = 0,
		Left = Vector3.new(-0.3, -0.15, 0.4), LeftRoll = 0, Cheek = 0,
	},
	Aim = {
		At = Vector3.new(0.12, 0.85, -1.4), Turn = Vector3.new(0, 0, 0), Twist = 6, Along = 0.2,
		Right = Vector3.new(-0.3, -0.15, 0.3), RightRoll = 0,
		Left = Vector3.new(-0.3, -0.15, 0.4), LeftRoll = 0, Cheek = 3,
	},
	Sprint = {
		At = Vector3.new(0.1, -0.35, -1.15), Turn = Vector3.new(-30, 10, 0), Twist = 0, Along = 0.2,
		Right = Vector3.new(-0.3, -0.15, 0.3), RightRoll = 0,
		Left = Vector3.new(-0.3, -0.15, 0.4), LeftRoll = 0, Cheek = 0,
	},
	Crawl = {
		At = Vector3.new(0.5, 0.1, -1.95), Turn = Vector3.new(0, 0, 0), Twist = 3, Along = 0.2,
		Right = Vector3.new(-0.3, -0.15, 0.3), RightRoll = 0,
		Left = Vector3.new(-0.3, -0.15, 0.4), LeftRoll = 0, Cheek = 0,
	},
	Up = {
		At = Vector3.new(0.3, 0.55, -1.25), Turn = Vector3.new(50, 10, 0), Twist = 6, Along = 0,
		Right = Vector3.new(-0.3, -0.15, 0.3), RightRoll = 0,
		Left = Vector3.new(0, 0.08, 0.4), LeftRoll = 0, Cheek = 0,
	},
	Out = {
		At = Vector3.new(0.25, 0.68, -1.3), Turn = Vector3.new(12, 5, -15), Twist = 6, Along = 0,
		Right = Vector3.new(-0.3, -0.15, 0.3), RightRoll = 0,
		Left = Vector3.new(0, 0.08, 0.4), LeftRoll = 0, Cheek = 0,
	},
	Front = {
		At = Vector3.new(0.2, 0.62, -1.35), Turn = Vector3.new(2, 8, -10), Twist = 6, Along = 0,
		Right = Vector3.new(-0.3, -0.15, 0.3), RightRoll = 0,
		Left = Vector3.new(0, 0.22, 0.4), LeftRoll = 0, Cheek = 0,
	},
}
local LONG: Stances = {
	Hold = {
		At = Vector3.new(0.72, 0.38, -0.72), Turn = Vector3.new(-4, 0, 0), Twist = 42, Along = 0,
		Right = Vector3.new(0, 0, 0.47), RightRoll = 0,
		Left = Vector3.new(0, -0.15, 0.55), LeftRoll = 0, Cheek = 0,
	},
	Aim = {
		At = Vector3.new(0.68, 0.62, -0.75), Turn = Vector3.new(0, 0, 0), Twist = 40, Along = 0,
		Right = Vector3.new(0, 0, 0.47), RightRoll = 0,
		Left = Vector3.new(0, -0.15, 0.55), LeftRoll = 0, Cheek = 8,
	},
	Sprint = {
		At = Vector3.new(0.5, -0.3, -0.85), Turn = Vector3.new(-22, 48, 0), Twist = 0, Along = 0,
		Right = Vector3.new(0, 0, 0.47), RightRoll = 0,
		Left = Vector3.new(0, -0.15, 0.55), LeftRoll = 0, Cheek = 0,
	},
	Crawl = {
		At = Vector3.new(0.9, 0.05, -1.2), Turn = Vector3.new(0, 0, 0), Twist = 12, Along = 0,
		Right = Vector3.new(0, 0, 0.47), RightRoll = 0,
		Left = Vector3.new(0, -0.15, 0.55), LeftRoll = 0, Cheek = 0,
	},
	Up = {
		At = Vector3.new(0.62, 0.62, -1.15), Turn = Vector3.new(42, 14, 8), Twist = 42, Along = 0,
		Right = Vector3.new(0, 0, 0.47), RightRoll = 0,
		Left = Vector3.new(0, 0.08, 0.5), LeftRoll = 0, Cheek = 0,
	},
	Out = {
		At = Vector3.new(0.78, 0.58, -1), Turn = Vector3.new(18, 8, -20), Twist = 42, Along = 0,
		Right = Vector3.new(0, 0, 0.47), RightRoll = 0,
		Left = Vector3.new(0, 0.08, 0.5), LeftRoll = 0, Cheek = 0,
	},
	Front = {
		At = Vector3.new(0.66, 0.42, -1), Turn = Vector3.new(12, 12, -13), Twist = 42, Along = 0,
		Right = Vector3.new(0, 0, 0.47), RightRoll = 0,
		Left = Vector3.new(0, 0.08, 0.5), LeftRoll = 0, Cheek = 0,
	},
}

-- A shotgun stays at the shoulder while the shells go in, a little up and rolled over.
local SHELLS = { At = Vector3.new(0.7, 0.5, -0.8), Turn = Vector3.new(16, 10, 12) }

type Own = { [string]: { [string]: any } }

-- `own`: what this gun has different in a stance, or in all of them (All).
local function posed(kind: Stances, own: Own, stock: Vector3?, bolt: number, pump: number?): Pose
	local pose = { Stock = stock, Bolt = bolt, Pump = pump } :: any
	for name, stance in kind :: any do
		pose[name] = table.clone(stance)
		for _, changes in { own.All or {}, own[name] or {} } do
			for key, value in changes do
				pose[name][key] = value
			end
		end
	end
	return pose
end

-- The sounds are out of the guns in ServerStorage.OldGuns; the test panel plays them all.
local SOUND = {
	Click = "rbxassetid://484110242", -- MP5: Click
	MagOut = "rbxassetid://292201848", -- M4: MagOut
	MagIn = "rbxassetid://293309896", -- M4: MagIn
	QuickMagIn = "rbxassetid://2546411966", -- M4A1: MagIn
	HeavyMagOut = "rbxassetid://4681158033", -- MP5: MagOut
	HeavyMagIn = "rbxassetid://4681157223", -- MP5: MagIn
	BoltBack = "rbxassetid://393678915", -- MP5: SlidePull
	BoltHome = "rbxassetid://393678926", -- MP5: SlideRelease
	PumpBack = "rbxassetid://270374745", -- Pump Shotgun: BoltBack
	PumpHome = "rbxassetid://270374761", -- Pump Shotgun: BoltForward
	Equip = "rbxassetid://3746973755", -- MP5 MOD: SlidePull
	Rifle = "rbxassetid://4004631906", -- AK47: Fire
}

local function sounds(own: { [string]: string }): Sounds
	local all = { Empty = SOUND.Click, Equip = SOUND.Equip }
	for name, id in own do
		all[name] = id
	end
	return all :: any
end

local GunConfig = {
	Folder = "GunPack", -- in ReplicatedStorage; it's in the place, not in the repo

	Slots = 2, -- weapon slots, the ones of SurvivorUiConfig.Keys.Weapons

	-- Guns only hit these; bullets fly through everyone else.
	TargetRoles = { Hunter = true, Dummy = true } :: { [string]: boolean },

	Commands = {
		Gun = "/gun", -- /gun <name> [1 or 2]
		Guns = "/guns",
		Ammo = "/ammo",
		Range = "/range",
	},

	Keys = {
		Reload = { Enum.KeyCode.R, Enum.KeyCode.ButtonX },
		-- Besides the left and right mouse button.
		Fire = { Enum.KeyCode.ButtonR2 },
		Aim = { Enum.KeyCode.ButtonL2 },
	},

	EquipSeconds = 0.35, -- before the first shot
	RaiseSeconds = 0.14, -- from lowered to ready, also after a sprint
	AimSeconds = 0.16, -- in and out of aiming
	ClickBuffer = 0.12, -- a click this early still counts
	SprintDelay = 0.35, -- a held sprint key works again this long after firing or aiming
	ShellStart = 0.35, -- before the first shell goes in
	PumpDelay = 0.3, -- after the shot, once most of the kick is over
	PumpSeconds = 0.42,

	-- What happens when while a magazine is changed: from and to, as shares of the gun's
	-- ReloadSeconds. The poses are the gun's Up, Out and Front. Each part starts and ends
	-- gently, and the upper body keeps its direction all the way.
	Reload = {
		Up = { 0, 0.17 }, -- the muzzle goes up
		ToMag = { 0.03, 0.17 }, -- the left hand
		ToSide = { 0.17, 0.32 }, -- the gun leans over...
		Pull = { 0.31, 0.4 }, -- the magazine
		ToFront = { 0.38, 0.56 }, -- ...and back
		ToBelt = { 0.39, 0.51 },
		FromBelt = { 0.53, 0.67 },
		Push = { 0.68, 0.76 },
		ToBolt = { 0.76, 0.845 },
		Bolt = { 0.845, 0.885 },
		BoltHome = { 0.89, 0.925 },
		LeftHome = { 0.91, 1 },
		Home = { 0.87, 1 }, -- back to how it was held
		Out = Vector3.new(-0.15, -0.6, 0.05), -- where the magazine is pulled to, before Scale
		NewOut = Vector3.new(-0.1, -0.3, 0), -- where the new one comes up to
		BoltFront = -0.7, -- the hand pulls the bolt between these two, from the grip, before Scale
		BoltBack = -0.55,
		Sounds = { Click = 0.2, MagOut = 0.36, MagIn = 0.75, Bolt = 0.85, BoltHome = 0.9 },
		-- One shell, as shares of ShellSeconds.
		Shell = {
			Port = Vector3.new(0, 0.12, -0.6), -- where they go in, before Scale
			FromBelt = { 0.05, 0.5 },
			In = { 0.48, 0.6 },
			ToBelt = { 0.58, 1 },
			Sound = 0.52,
		},
		MixSeconds = 0.25, -- into a reload and out of one, also halfway
	},

	-- The camera with a gun out: studs to the right, up and back from the middle of the body
	-- (HumanoidRootPart), and its FieldOfView. Walls bring it closer, never through them.
	Camera = {
		Hold = { Right = 1.75, Up = 2.4, Back = 5.3, Fov = 70 }, -- over the right shoulder
		-- Aiming brings the world closer, but the own body stays as big as with `Back` and
		-- `BackFov`: with another Fov the camera goes further back by itself (GunMath.camera).
		Aim = { Right = 2, Up = 2, Back = 2.2, BackFov = 87, Fov = 55 },
		Zoom = { Min = 3.5, Max = 9, Step = 0.6 }, -- of Hold.Back, with the wheel
		-- Into aiming and out of it: seconds until 80% of the way, and until all of it.
		In = { Most = 0.1, All = 0.25 },
		Out = { Most = 0.15, All = 0.3 },
		-- The screen while aiming: soft dark corners, and a little less colour.
		Corners = { Texture = "circle_5", Opacity = 0.55, Size = 0.8 }, -- Size: share of the screen
		Saturation = -0.18,
	},

	-- What every shot does to the view, but never to where it's aimed: the numbers of a gun
	-- with a Recoil.Punch of 1. Degrees and seconds. Not with "Reduce Motion".
	Punch = {
		Share = 1, -- of all of it and of Kick ("camera shake" in the test panel); not of the climb
		Up = 1.5,
		Side = 0.7, -- at most, to either side at random
		Roll = 1.5, -- at most, either way...
		RollLeast = 1, -- ...and at least
		Fov = 2.5, -- wider; less while aiming, as the view is narrower then
		Peak = 0.02, -- until it's at its furthest
		Back = 0.1, -- until it's back where it was...
		Dip = 1, -- ...from where it goes this far below...
		Settle = 0.16, -- ...and is still again this much later
	},
	-- The same for the gun in the hands. Studs, degrees, seconds.
	Kick = {
		Back = 0.1,
		BackMost = 0.26, -- more would push the stock through the shoulder; the body goes back too
		Up = 2,
		UpLeast = 1,
		Roll = 1,
		Peak = 0.015,
		Seconds = 0.08,
	},
	LowRecoil = { Crouch = 0.8, Crawl = 0.55 } :: { [string]: number }, -- x the punch and the climb
	-- The steady climb while they fire (Recoil.Rise and Return; client/Gun/Climb).
	Climb = {
		RampShots = 2.5, -- it takes this many shots to reach its full speed
		RiseSeconds = 0.15, -- one shot's, for a gun that isn't automatic
		ReturnSeconds = 0.3,
		Grace = 0.05, -- seconds the next shot may be late...
		Pause = 0.45, -- ...and a slower gun has stopped after this long
		Drift = 0.08, -- share of it that goes sideways at most, slowly there and back
		DriftSpeed = 2.2, -- radians a second
	},
	-- The Warden's (Recoil.Up).
	AimRecoil = 0.75,
	RecoilSnap = 28, -- how fast it comes (higher = harder)
	RecoilFiring = 0.3, -- x Recover while they keep firing

	CrawlHeight = -1.9, -- of the gun, from the middle of the body, lying down

	-- How far the arms go along with looking up and down, degrees.
	MaxPitch = 65,
	MaxYaw = 100, -- from where the body faces, in a slide

	-- What the server allows for the network.
	Server = {
		StateSeconds = 0.25, -- a MoveState that allowed it this recently still does
		CrawlStill = 1.5, -- studs/second; slower counts as lying still
		RateSlack = 0.15, -- seconds a shot may come early, made up for by the next ones
		MuzzleReach = 11, -- from the server's copy of the body to where the shot starts
		LagSeconds = 0.35, -- how far back a target's place still counts
		LagSlack = 1.6, -- studs a shot may miss the body the server sees
		HeadSlack = 0.9, -- the same for the head
		PassSlack = 14, -- studs around a shot in which a body is looked at more closely, on top of its size
		WallSlack = 1.5, -- studs a wall may cover of the last bit before the target
	},

	-- How thick skinned bodies are around their bones, by the Rig of their character file;
	-- studs. Anything else is hit on its parts.
	Bodies = {
		Default = { Torso = 1, Limb = 0.55, Head = 0.9 },
		Wendigo = { Torso = 1.25, Limb = 0.6, Head = 1.1 },
		Custode = { Torso = 0.85, Limb = 0.45, Head = 0.75 },
	} :: { [string]: { Torso: number, Limb: number, Head: number } },

	-- The gun without its model: a plain block of this size, the grip at its back.
	Block = {
		Size = Vector3.new(0.3, 0.4, 2.2),
		Color = Color3.fromRGB(90, 90, 90),
	},

	Effects = {
		-- A streak that's there and gone. Only looks: the shot itself hits at once.
		Tracer = {
			Near = Color3.fromRGB(255, 186, 64), -- at the muzzle...
			Far = Color3.fromRGB(232, 26, 18), -- ...and where it's going
			First = 0.6, -- share of the way it covers in its first frame
			Arrive = 0.02, -- seconds until its tip is there...
			Seconds = 0.05, -- ...and until all of it is gone
			TipWidth = 0.3, -- x the gun's TracerWidth
			Brightness = 2.5,
			Transparency = 0.1,
			MinDistance = 6, -- closer shots have none
		},
		-- The same for each pellet of a shotgun: thin all the way and a little longer, so that
		-- they can be told apart where they are.
		Pellet = {
			Seconds = 0.1,
			TipWidth = 0.7,
			MinDistance = 1.5,
			Wall = {
				Textures = { "smoke_2", "smoke_3", "smoke_4" },
				Tint = Color3.fromRGB(150, 146, 140),
				LightInfluence = 1,
				StartSize = 0.2,
				EndSize = 0.65,
				Grow = 0.15,
				Time = 0.4,
				Transparency = 0.2,
				Speed = 1,
				Count = 1,
			},
		},
		-- The flash is round and white, the light it throws on everything around warm.
		Flash = {
			Textures = { "circle_5" }, -- keys of VfxConfig.Textures
			Tint = Color3.fromRGB(255, 255, 255),
			Vary = 0.12, -- 0 to 1: random difference in size
			Brightness = 3,
			Time = 0.035,
			Transparency = 0,
			LightColor = Color3.fromRGB(255, 150, 58),
			LightRange = 18,
			LightBrightness = 3.2,
			LightTime = 0.08, -- it fades until then
		},
		Casing = {
			Size = Vector3.new(0.07, 0.07, 0.17),
			ShellSize = Vector3.new(0.11, 0.11, 0.26),
			Color = Color3.fromRGB(150, 120, 66),
			ShellColor = Color3.fromRGB(110, 26, 24),
			Side = 7, -- studs/second, to the right
			Up = 8,
			Bounce = 0.35, -- share of its speed left after the floor
			Life = 1.1,
		},
		Wall = {
			Textures = { "smoke_2", "smoke_3", "smoke_4" },
			Tint = Color3.fromRGB(150, 146, 140),
			LightInfluence = 1,
			StartSize = 0.4,
			EndSize = 1.8,
			Grow = 0.4,
			Time = 0.4,
			Transparency = 0.3,
			Speed = 2,
			Count = 2,
		},
		-- A red dot that opens up where someone was hit, and slowly fades.
		Blood = {
			Textures = { "circle_5" },
			Tint = Color3.fromRGB(196, 10, 12),
			LightInfluence = 0.4, -- 1 = as dark as the place
			StartSize = 0.25,
			EndSize = 2,
			Grow = 0.1, -- seconds
			Time = 1.1,
			Transparency = 0.1,
			Speed = 0,
			Count = 1,
		},
		-- Out of the barrel after a longer burst.
		Smoke = {
			Textures = { "smoke_2", "smoke_3", "smoke_4" },
			Tint = Color3.fromRGB(170, 168, 164),
			StartSize = 0.25,
			EndSize = 1.6,
			Time = 0.9,
			Transparency = 0.72,
			Count = 3,
			Delay = 0.14, -- seconds after the last shot
		},
		-- What a bullet does to the body it hits, for a moment.
		Flinch = { Degrees = 1.6, HeadDegrees = 3, Seconds = 0.14 },
		Sound = { Volume = 0.8, Quiet = 0.45, PitchVary = 0.04, MaxDistance = 260, QuietDistance = 45 },
	},

	Hud = {
		-- Everything in the middle of the screen is this, flat and without an outline. Pixels.
		Color = Color3.new(1, 1, 1),
		Dot = 2, -- while aiming it's all there is; a shotgun's is Ring.Dot
		-- The four lines. Even thickness, or they aren't exactly in the middle.
		Cross = {
			Thickness = 2,
			Length = 7,
			Rest = 5, -- from the middle, with the gun's Spread.Hip
			PerDegree = 3, -- further out for every degree more (not the real circle: that's far too wide)
			Least = 3,
			Most = 15,
		},
		-- The four curved lines of a shotgun, one in each corner. How big: that's the real spread.
		Ring = { Thickness = 3, Degrees = 28, Least = 8, Dot = 4 },
		OpenSpeed = 20, -- how fast it follows the spread (higher = faster), opening...
		CloseSpeed = 12, -- ...and closing
		FadeSpeed = 25,
		Blocked = 0.5, -- transparency while it can't fire
		-- The hit marker, a thin X: appears Pop times as far out and shrinks to its size at once.
		Hit = { Length = 6, Thickness = 2, Gap = 4, Seconds = 0.15, Pop = 1.3, Color = Color3.new(1, 1, 1) },
		HeadHit = { Length = 9, Thickness = 2, Gap = 4, Seconds = 0.2, Pop = 1.5, Color = Color3.new(1, 1, 1) },
		KillHit = { Length = 12, Thickness = 2, Gap = 5, Seconds = 0.35, Pop = 1.8, Color = Color3.fromRGB(196, 38, 34) },
		PopSeconds = 0.04,
		ReloadBar = { Size = Vector2.new(64, 2), TrackTransparency = 0.8, Below = 32 }, -- under the middle
		LowAmmo = 0.25, -- share of the magazine; from here the number is red
		LowColor = Color3.fromRGB(196, 38, 34),
	},

	-- A gun's picture in the hotbar and the loadout menu, made from its model.
	Picture = {
		FieldOfView = 8,
		Margin = 0.08, -- share of its size left free around it
		Ambient = Color3.fromRGB(150, 146, 138),
		Light = Color3.fromRGB(120, 117, 110),
		LightDirection = Vector3.new(-1, -1.2, 0.3),
		SlotShare = 0.86, -- of a hotbar slot
		MenuShare = 0.88, -- of a slot or tile in the menu
	},

	-- In the order of /guns and the loadout menu.
	Guns = {
		{
			Id = "Warden",
			Name = "Warden",
			Model = "USP",
			Scale = 1.3,
			Description = "A sidearm that does what you ask. Steady and quick to reload.",
			Mode = "Semi",
			Damage = 4.7,
			Head = 1.5,
			Pellets = 1,
			FireRate = 5,
			Range = 220,
			DropFrom = 45,
			DropTo = 110,
			MinDamage = 0.6,
			Spread = { Hip = 1.5, Aim = 0.3, Moving = 0.6, Slide = 3, Crouch = 0.7, Crawl = 0.45, PerShot = 0.35, Max = 1.6, Recover = 5 },
			Recoil = { Punch = 0.8, Slower = 1, Rise = 0, Return = 0.33, Up = 0.15, Climb = 0.8, Recover = 8 },
			Fx = { Flash = 0.5, TracerWidth = 0.24, SmokeAfter = 6, Volume = 1, Pitch = 1 },
			Mag = 12,
			Spare = 24,
			Reload = "Mag",
			ReloadSeconds = 1.5,
			HoldWalk = 1,
			AimWalk = 0.8,
			ReloadWalk = 1,
			Pose = posed(PISTOL, {}, nil, 0.28),
			Sounds = sounds({
				Fire = "rbxassetid://467459539", -- MP5 MOD: Fire2, an M1911
				Release = SOUND.Click,
				MagOut = SOUND.MagOut,
				MagIn = SOUND.QuickMagIn,
				Bolt = SOUND.BoltBack,
				BoltHome = "rbxassetid://330005730", -- M911: BoltForward
			}),
		},
		{
			Id = "Wasp",
			Name = "Wasp",
			Model = "MP7A1",
			Scale = 1.35,
			Description = "Light and very fast. Best up close.",
			Mode = "Auto",
			Damage = 1.4,
			Head = 1.5,
			Pellets = 1,
			FireRate = 15,
			Range = 180,
			DropFrom = 30,
			DropTo = 80,
			MinDamage = 0.45,
			Spread = { Hip = 2.2, Aim = 0.7, Moving = 0.6, Slide = 2.5, Crouch = 0.7, Crawl = 0.45, PerShot = 0.16, Max = 1.8, Recover = 6 },
			Recoil = { Punch = 0.6, Slower = 1, Rise = 0.8, Return = 0.33 },
			Fx = { Flash = 0.45, TracerWidth = 0.2, SmokeAfter = 14, Volume = 1.8, Pitch = 3 },
			Mag = 40,
			Spare = 80,
			Reload = "Mag",
			ReloadSeconds = 1.8,
			HoldWalk = 1,
			AimWalk = 0.8,
			ReloadWalk = 0.95,
			Pose = posed(LONG, {
				All = { Right = Vector3.new(0, 0.05, 0.48) }, -- (its grip is long: in front of the hand)
				Hold = { At = Vector3.new(0.72, 0.38, -1.22), Along = -0.14, Left = Vector3.new(0, -0.05, 0.55) },
				Aim = { At = Vector3.new(0.68, 0.62, -1.24), Along = -0.14, Left = Vector3.new(0, -0.05, 0.55) },
				Up = { At = Vector3.new(0.68, 0.74, -1.34), Turn = Vector3.new(22, 12, 8) },
				Out = { At = Vector3.new(0.76, 0.6, -1.3), Turn = Vector3.new(15, 8, -20) },
				Front = { At = Vector3.new(0.68, 0.46, -1.3), Turn = Vector3.new(10, 12, -13) },
			}, Vector3.new(0, 0.2, 1.27), 0.18),
			Sounds = sounds({
				Fire = "rbxassetid://4827160636", -- MP7: Fire; plays at 3 x its speed there too
				Release = SOUND.Click,
				MagOut = SOUND.HeavyMagOut,
				MagIn = SOUND.HeavyMagIn,
				Bolt = SOUND.BoltBack,
				BoltHome = SOUND.BoltHome,
			}),
		},
		{
			Id = "Shrike",
			Name = "Shrike",
			Model = "Kriss Vector .45",
			Scale = 1.28,
			Description = "Tears through a small magazine in a moment. Close range only.",
			Mode = "Auto",
			Damage = 1.7,
			Head = 1.5,
			Pellets = 1,
			FireRate = 20,
			Range = 150,
			DropFrom = 22,
			DropTo = 65,
			MinDamage = 0.4,
			Spread = { Hip = 2.4, Aim = 0.8, Moving = 0.6, Slide = 2.5, Crouch = 0.7, Crawl = 0.45, PerShot = 0.18, Max = 2, Recover = 6 },
			Recoil = { Punch = 0.6, Slower = 1, Rise = 0.8, Return = 0.33 },
			Fx = { Flash = 0.45, TracerWidth = 0.2, SmokeAfter = 14, Volume = 0.9, Pitch = 1.1 },
			Mag = 25,
			Spare = 75,
			Reload = "Mag",
			ReloadSeconds = 1.9,
			HoldWalk = 1,
			AimWalk = 0.8,
			ReloadWalk = 0.95,
			Pose = posed(LONG, {
				Hold = { At = Vector3.new(0.72, 0.43, -0.82), Along = -0.15 },
				Aim = { At = Vector3.new(0.68, 0.68, -0.86), Along = -0.15 },
				Up = { At = Vector3.new(0.64, 0.74, -1.2), Turn = Vector3.new(34, 14, 8) },
			}, Vector3.new(0, 0, 0.89), 0.14),
			Sounds = sounds({
				Fire = "rbxassetid://529942030", -- MP5: Echo, a .45
				Release = SOUND.Click,
				MagOut = SOUND.MagOut,
				MagIn = SOUND.QuickMagIn,
				Bolt = SOUND.BoltBack,
				BoltHome = SOUND.BoltHome,
			}),
		},
		{
			Id = "Kodiak",
			Name = "Kodiak",
			Model = "AKM",
			Scale = 1.12,
			Description = "Hits hard at any distance, and kicks just as hard.",
			Mode = "Auto",
			Damage = 2.3,
			Head = 1.5,
			Pellets = 1,
			FireRate = 8.5,
			Range = 300,
			DropFrom = 70,
			DropTo = 170,
			MinDamage = 0.65,
			Spread = { Hip = 2.4, Aim = 0.4, Moving = 0.9, Slide = 3.5, Crouch = 0.65, Crawl = 0.4, PerShot = 0.3, Max = 2.2, Recover = 5 },
			Recoil = { Punch = 1.25, Slower = 1, Rise = 2.2, Return = 0.33 },
			Fx = { Flash = 0.7, TracerWidth = 0.32, SmokeAfter = 10, Volume = 2, Pitch = 0.9 },
			Mag = 30,
			Spare = 45,
			Reload = "Mag",
			ReloadSeconds = 3.9,
			HoldWalk = 0.95,
			AimWalk = 0.7,
			ReloadWalk = 0.85,
			Pose = posed(LONG, {
				Hold = { At = Vector3.new(0.72, 0.38, -0.82), Along = 0.08, Left = Vector3.new(0, -0.22, 0.55) },
				Aim = { At = Vector3.new(0.68, 0.62, -0.84), Along = 0.08, Left = Vector3.new(0, -0.22, 0.55) },
			}, Vector3.new(0, 0.1, 1.05), 0.25),
			Sounds = sounds({
				Fire = SOUND.Rifle,
				Release = SOUND.Click,
				MagOut = SOUND.MagOut,
				MagIn = SOUND.MagIn,
				Bolt = "rbxassetid://601901732", -- SMG: BoltBack, an AK-12's, back and home
			}),
		},
		{
			Id = "Ranger",
			Name = "Ranger",
			Model = "M4A1",
			Scale = 1.12,
			Description = "Accurate and easy to keep on target.",
			Mode = "Auto",
			Damage = 1.9,
			Head = 1.5,
			Pellets = 1,
			FireRate = 10,
			Range = 300,
			DropFrom = 65,
			DropTo = 160,
			MinDamage = 0.6,
			Spread = { Hip = 2, Aim = 0.3, Moving = 0.8, Slide = 3, Crouch = 0.65, Crawl = 0.4, PerShot = 0.2, Max = 1.8, Recover = 6 },
			Recoil = { Punch = 1, Slower = 1, Rise = 1.2, Return = 0.33 },
			Fx = { Flash = 0.6, TracerWidth = 0.28, SmokeAfter = 12, Volume = 1, Pitch = 1.4 },
			Mag = 30,
			Spare = 60,
			Reload = "Mag",
			ReloadSeconds = 3.7,
			HoldWalk = 0.95,
			AimWalk = 0.7,
			ReloadWalk = 0.85,
			Pose = posed(LONG, {
				Hold = { At = Vector3.new(0.72, 0.38, -0.72), Along = 0.12 },
				Aim = { At = Vector3.new(0.68, 0.62, -0.73), Along = 0.15 },
			}, Vector3.new(0, 0.25, 0.95), 0.25),
			Sounds = sounds({
				Fire = "rbxassetid://2047319236", -- M4: Fire, an M16
				Release = SOUND.Click,
				MagOut = SOUND.MagOut,
				MagIn = SOUND.MagIn,
				Bolt = "rbxassetid://2604458933", -- M4: SlidePull, back and home
			}),
		},
		{
			Id = "Mule",
			Name = "Mule",
			Model = "Mossberg",
			Scale = 1,
			Description = "One slow, enormous kick at a time. Get close.",
			Mode = "Pump",
			Damage = 2,
			Head = 1.2,
			Pellets = 9,
			FireRate = 1.1,
			Range = 90,
			DropFrom = 14,
			DropTo = 45,
			MinDamage = 0.2,
			Spread = { Hip = 4.6, Aim = 3.2, Moving = 0.5, Slide = 1.5, Crouch = 0.85, Crawl = 0.75, PerShot = 1, Max = 1, Recover = 2 },
			Recoil = { Punch = 3.9, Slower = 1, Smooth = { Peak = 0.05, Settle = 0.35 }, Shake = 0.67, Shoulder = 1.8, Rise = 1.5, Return = 0.33 },
			Fx = { Flash = 1.1, TracerWidth = 0.1, SmokeAfter = 1, Volume = 2.4, Pitch = 0.6 },
			Mag = 5,
			Spare = 5,
			Reload = "Shell",
			ReloadSeconds = 0,
			ShellSeconds = 0.6,
			HoldWalk = 0.95,
			AimWalk = 0.75,
			ReloadWalk = 0.85,
			Pose = posed(LONG, {
				Hold = { At = Vector3.new(0.72, 0.46, -0.6), Along = 0.25 },
				Aim = { At = Vector3.new(0.68, 0.7, -0.62), Along = 0.25 },
				Up = SHELLS,
			}, Vector3.new(0, -0.12, 0.89), 0.24, 0.32),
			Sounds = sounds({
				Fire = SOUND.Rifle, -- (there was no shotgun's: this one, slower)
				Shell = SOUND.QuickMagIn,
				Pump = SOUND.PumpBack,
				PumpHome = SOUND.PumpHome,
			}),
		},
		{
			Id = "Breaker",
			Name = "Breaker",
			Model = "Spas 12",
			Scale = 1.04,
			Description = "A shotgun that keeps going. Weaker, but far quicker.",
			Mode = "Semi",
			Damage = 1,
			Head = 1.2,
			Pellets = 9,
			FireRate = 2.4,
			Range = 90,
			DropFrom = 12,
			DropTo = 40,
			MinDamage = 0.2,
			Spread = { Hip = 5.2, Aim = 3.8, Moving = 0.5, Slide = 1.5, Crouch = 0.85, Crawl = 0.75, PerShot = 0.5, Max = 1.5, Recover = 3 },
			Recoil = { Punch = 2.7, Slower = 1, Smooth = { Peak = 0.05, Settle = 0.25 }, Shake = 0.74, Shoulder = 1.9, Rise = 1.5, Return = 0.33 },
			Fx = { Flash = 0.9, TracerWidth = 0.1, SmokeAfter = 3, Volume = 2.2, Pitch = 0.7 },
			Mag = 8,
			Spare = 12,
			Reload = "Shell",
			ReloadSeconds = 0,
			ShellSeconds = 0.5,
			HoldWalk = 0.95,
			AimWalk = 0.75,
			ReloadWalk = 0.85,
			Pose = posed(LONG, {
				Hold = { At = Vector3.new(0.72, 0.44, -0.74), Along = 0.25 },
				Aim = { At = Vector3.new(0.68, 0.67, -0.76), Along = 0.25 },
				Up = SHELLS,
			}, Vector3.new(0, 0.04, 1.02), 0.25, 0.25),
			Sounds = sounds({
				Fire = SOUND.Rifle, -- (like the Mule's)
				Shell = SOUND.QuickMagIn,
				Pump = SOUND.PumpBack,
				PumpHome = SOUND.PumpHome,
			}),
		},
		{
			Id = "Hail",
			Name = "Hail",
			Model = "M249",
			Scale = 1.12,
			Description = "Never seems to run dry. Very heavy, and takes forever to reload.",
			Mode = "Auto",
			Damage = 1.5,
			Head = 1.3,
			Pellets = 1,
			FireRate = 12,
			Range = 300,
			DropFrom = 60,
			DropTo = 160,
			MinDamage = 0.6,
			Spread = { Hip = 3.2, Aim = 0.9, Moving = 1.6, Slide = 4, Crouch = 0.5, Crawl = 0.3, PerShot = 0.12, Max = 1.6, Recover = 4 },
			Recoil = { Punch = 1.54, Slower = 1, Shake = 1.2, Shoulder = 3.6, Rise = 3.2, Return = 0.33 },
			Fx = { Flash = 0.65, TracerWidth = 0.32, SmokeAfter = 12, Volume = 1.2, Pitch = 0.8 },
			Mag = 80,
			Spare = 40,
			Reload = "Mag",
			ReloadSeconds = 5,
			Raise = 1.9,
			Sway = 1.2,
			HoldWalk = 0.75,
			AimWalk = 0.55,
			ReloadWalk = 0.6,
			Pose = posed(LONG, {
				Hold = { At = Vector3.new(0.72, 0.12, -0.86), Twist = 43, Right = Vector3.new(0, 0, 0.42) },
				Aim = { At = Vector3.new(0.68, 0.18, -0.84), Twist = 43, Right = Vector3.new(0, 0, 0.36) },
			}, Vector3.new(0, 0.25, 1.1), 0.2),
			Sounds = sounds({
				Fire = "rbxassetid://657362003", -- HK416: Fire, at 0.8 x like there
				Release = SOUND.Click,
				MagOut = SOUND.HeavyMagOut,
				MagIn = SOUND.HeavyMagIn,
				Bolt = SOUND.BoltBack,
				BoltHome = SOUND.BoltHome,
			}),
		},
	} :: { Gun },

	-- /range (developers): dummies with a Hunter's health in front of you. Positions are
	-- from where you stand: right, forward. `Walk` = studs it walks to each side.
	-- `Body` = a character's own rig instead of a plain R6 dummy.
	Range = {
		Health = 400,
		RespawnSeconds = 3,
		WalkSpeed = 10,
		Color = Color3.fromRGB(205, 203, 198),
		WallColor = Color3.fromRGB(110, 104, 98),
		WallMaterial = Enum.Material.Brick,
		Dummies = {
			{ Name = "Close", Right = -8, Forward = 18 },
			{ Name = "Middle", Right = 4, Forward = 40 },
			{ Name = "Far", Right = -4, Forward = 90 },
			{ Name = "Walker", Right = 12, Forward = 30, Walk = 9 },
			{ Name = "Far walker", Right = -16, Forward = 60, Walk = 12 },
			{ Name = "Big one", Right = 26, Forward = 45, Body = "wendigo" },
		} :: { { Name: string, Right: number, Forward: number, Walk: number?, Body: string? } },
		-- Size is width, height, length.
		Walls = {
			{ Size = Vector3.new(10, 9, 1.5), Right = 4, Forward = 26 },
			{ Size = Vector3.new(3, 12, 3), Right = -14, Forward = 34 },
			{ Size = Vector3.new(3, 12, 3), Right = 16, Forward = 52 },
			{ Size = Vector3.new(14, 4, 1.5), Right = -4, Forward = 78 },
		} :: { { Size: Vector3, Right: number, Forward: number } },
	},
}

return GunConfig
