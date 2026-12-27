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
	Up: number, -- degrees the camera is kicked, x AimRecoil while aiming
	Side: number, -- at most, to either side at random
	Kick: number, -- studs the gun jumps back in the hands...
	Stiff: number, -- ...how hard it's pulled back to its place...
	Damp: number, -- ...and how soon it stops there; low = it springs past it
	Roll: number, -- degrees the gun is twisted at most, to either side at random
	Recover: number, -- how fast the camera settles back (higher = faster)
	Climb: number, -- degrees the camera goes up at most while the trigger is held
	Shake: number, -- of the camera; 1 = the full sizes in VfxConfig.Shake
	Punch: number, -- degrees the view widens for a moment
}
-- What a shot looks and sounds like, on top of Effects.
export type Fx = {
	Flash: number, -- studs across
	TracerSpeed: number,
	TracerWidth: number,
	SmokeAfter: number, -- shots in a row before the barrel smokes when they stop
	Volume: number, -- x Effects.Sound.Volume, only the shot itself
	Pitch: number,
}
-- One way of holding a gun. An arm is a thick block, so the grip is always at its END: where
-- on it says Right and Left, as studs outwards, out of the arm, and up, from the middle of
-- its end. Up 0.5 is its upper edge: the gun lies on the hand instead of inside it.
export type Stance = {
	At: Vector3, -- the right hand's grip, from the middle of the chest: right, up, back
	Turn: Vector3, -- the gun: degrees up, left, over to the left
	Twist: number, -- degrees the upper body is turned to the right behind it
	Along: number, -- studs the left hand is further back on the gun than its LeftGrip
	Right: Vector3, -- the grip on the end of the right arm...
	RightRoll: number, -- ...and degrees that arm is turned around itself
	Left: Vector3,
	LeftRoll: number,
}
export type Stances = {
	Hold: Stance,
	Aim: Stance,
	Sprint: Stance, -- lowered; from the chest as the clip has it
	Crawl: Stance, -- lying still
	Up: Stance, -- while reloading: the muzzle up beside the head...
	Out: Stance, -- ...turned to the side, the magazine coming out...
	Front: Stance, -- ...and low in front for the new one
}
export type Pose = Stances & {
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
	ReloadTurn: number, -- degrees the upper body turns to the side for the magazine
	-- x walk speed, also on top of each other.
	HoldWalk: number,
	AimWalk: number,
	ReloadWalk: number,
	Pose: Pose,
	Sounds: Sounds,
	BorrowedFire: string?, -- the Id of the gun whose Fire sound this really is
}

-- How each kind of gun is held. Found with a search for the poses that show the most of the
-- gun from all sides while the hands stay on it and the arms at their shoulders (GUNS.md);
-- the test panel has sliders for them.
local PISTOL: Stances = {
	Hold = {
		At = Vector3.new(0.23, 0.49, -1.24), Turn = Vector3.new(0, 0, 0), Twist = 8, Along = 0,
		Right = Vector3.new(-0.26, 0.03, 0.23), RightRoll = -26,
		Left = Vector3.new(-0.31, 0.03, 0.15), LeftRoll = -24,
	},
	Aim = {
		At = Vector3.new(0.44, 0.96, -1), Turn = Vector3.new(0, 0, 0), Twist = 5, Along = 0,
		Right = Vector3.new(-0.37, -0.15, 0.5), RightRoll = -13,
		Left = Vector3.new(-0.45, 0.03, 0.49), LeftRoll = -29,
	},
	Sprint = {
		At = Vector3.new(-0.1, -0.49, -1.06), Turn = Vector3.new(-25, 0, 0), Twist = 0, Along = 0,
		Right = Vector3.new(0.32, -0.18, 0.5), RightRoll = -54,
		Left = Vector3.new(-0.39, 0.03, 0.55), LeftRoll = -29,
	},
	Crawl = {
		At = Vector3.new(0.7, 0.2, -1.92), Turn = Vector3.new(0, 3, 0), Twist = 3, Along = 0,
		Right = Vector3.new(-0.4, 0.01, 0.49), RightRoll = -64,
		Left = Vector3.new(-0.35, 0.03, 0.53), LeftRoll = -90,
	},
	Up = {
		At = Vector3.new(0.45, 0.53, -1.16), Turn = Vector3.new(62, 0, 0), Twist = 25, Along = 0,
		Right = Vector3.new(-0.33, -0.02, 0.25), RightRoll = -31,
		Left = Vector3.new(-0.45, 0.03, 0.17), LeftRoll = -24,
	},
	Out = {
		At = Vector3.new(0.11, 0.79, -1.28), Turn = Vector3.new(17, 1, 0), Twist = 7, Along = 0,
		Right = Vector3.new(-0.4, 0.02, 0.37), RightRoll = -26,
		Left = Vector3.new(-0.4, 0.03, 0.14), LeftRoll = -25,
	},
	Front = {
		At = Vector3.new(0.1, -0.3, -1.25), Turn = Vector3.new(12, 0, 0), Twist = 0, Along = 0,
		Right = Vector3.new(-0.39, -0.06, 0.5), RightRoll = -40,
		Left = Vector3.new(0.31, 0.03, 0.55), LeftRoll = -57,
	},
}
local SMG: Stances = {
	Hold = {
		At = Vector3.new(0.9, 0.37, -1.24), Turn = Vector3.new(1, 7, -2), Twist = 25, Along = 0,
		Right = Vector3.new(-0.4, 0.03, 0.15), RightRoll = -10,
		Left = Vector3.new(0.45, 0.03, 0.55), LeftRoll = 17,
	},
	Aim = {
		At = Vector3.new(0.74, 1, -0.94), Turn = Vector3.new(0, 3, 0), Twist = 25, Along = 0,
		Right = Vector3.new(-0.32, -0.01, 0.44), RightRoll = -12,
		Left = Vector3.new(-0.38, 0.03, 0.55), LeftRoll = -12,
	},
	Sprint = {
		At = Vector3.new(0.1, 0.3, -1.34), Turn = Vector3.new(-29, 39, 3), Twist = 0, Along = 0,
		Right = Vector3.new(-0.05, 0.03, 0.43), RightRoll = -19,
		Left = Vector3.new(-0.25, 0.03, 0.51), LeftRoll = -19,
	},
	Crawl = {
		At = Vector3.new(1.1, 0.13, -1.42), Turn = Vector3.new(0, 4, 0), Twist = 10, Along = 0,
		Right = Vector3.new(-0.4, -0.05, 0.5), RightRoll = -57,
		Left = Vector3.new(0.45, 0.03, 0.55), LeftRoll = -37,
	},
	Up = {
		At = Vector3.new(0.45, 0.12, -1.19), Turn = Vector3.new(67, 41, 31), Twist = 25, Along = 0,
		Right = Vector3.new(-0.4, 0.02, 0.12), RightRoll = -37,
		Left = Vector3.new(-0.21, 0.03, 0.55), LeftRoll = 2,
	},
	Out = {
		At = Vector3.new(0.9, 0.8, -1.14), Turn = Vector3.new(14, 8, -23), Twist = 15, Along = 0,
		Right = Vector3.new(-0.4, -0.04, 0.5), RightRoll = -4,
		Left = Vector3.new(0.45, 0.03, 0.55), LeftRoll = -10,
	},
	Front = {
		At = Vector3.new(0.7, 0.2, -1.14), Turn = Vector3.new(10, 14, -13), Twist = 20, Along = 0,
		Right = Vector3.new(-0.4, -0.02, 0.24), RightRoll = -11,
		Left = Vector3.new(0.45, 0.03, 0.55), LeftRoll = -32,
	},
}
local RIFLE: Stances = {
	Hold = {
		At = Vector3.new(0.9, -0.28, -0.78), Turn = Vector3.new(-1, 7, -1), Twist = 25, Along = 0,
		Right = Vector3.new(-0.39, -0.34, 0.46), RightRoll = -5,
		Left = Vector3.new(0.45, 0.03, 0.55), LeftRoll = 3,
	},
	Aim = {
		At = Vector3.new(0.72, 0.91, -0.76), Turn = Vector3.new(0, 3, 0), Twist = 25, Along = 0,
		Right = Vector3.new(-0.37, 0.01, 0.45), RightRoll = -17,
		Left = Vector3.new(0.4, 0.03, 0.55), LeftRoll = 28,
	},
	Sprint = {
		At = Vector3.new(0.38, -0.62, -1.02), Turn = Vector3.new(-24, 60, 10), Twist = 0, Along = 0,
		Right = Vector3.new(-0.35, -0.1, 0.48), RightRoll = -32,
		Left = Vector3.new(0.45, 0.03, 0.55), LeftRoll = -32,
	},
	Crawl = {
		At = Vector3.new(1.1, 0, -1), Turn = Vector3.new(0, 3, 0), Twist = 8, Along = 0,
		Right = Vector3.new(-0.06, -0.38, 0.48), RightRoll = -62,
		Left = Vector3.new(0.45, 0.03, 0.55), LeftRoll = -42,
	},
	Up = {
		At = Vector3.new(0.68, 0.33, -1.14), Turn = Vector3.new(67, 41, 31), Twist = 25, Along = 0,
		Right = Vector3.new(-0.4, 0.02, 0.12), RightRoll = -29,
		Left = Vector3.new(-0.18, 0.03, 0.49), LeftRoll = -1,
	},
	Out = {
		At = Vector3.new(0.9, 0.52, -0.92), Turn = Vector3.new(18, 8, -19), Twist = 15, Along = 0,
		Right = Vector3.new(-0.4, -0.05, 0.25), RightRoll = -12,
		Left = Vector3.new(0.45, 0.03, 0.55), LeftRoll = -1,
	},
	Front = {
		At = Vector3.new(0.27, 0.2, -1.29), Turn = Vector3.new(10, 14, -13), Twist = 20, Along = 0,
		Right = Vector3.new(0, 0.03, 0.26), RightRoll = -30,
		Left = Vector3.new(0.03, 0.03, 0.55), LeftRoll = -2,
	},
}
local SHOTGUN: Stances = {
	Hold = {
		At = Vector3.new(0.72, 0.6, -0.6), Turn = Vector3.new(-6, 7, 0), Twist = 25, Along = 0,
		Right = Vector3.new(-0.36, -0.27, 0.44), RightRoll = -19,
		Left = Vector3.new(0.45, 0.03, 0.54), LeftRoll = 26,
	},
	Aim = {
		At = Vector3.new(0.68, 0.91, -0.5), Turn = Vector3.new(0, 3, 0), Twist = 25, Along = 0,
		Right = Vector3.new(-0.4, -0.36, 0.5), RightRoll = -24,
		Left = Vector3.new(0.45, 0.03, 0.55), LeftRoll = 30,
	},
	Sprint = {
		At = Vector3.new(0.51, -0.47, -0.76), Turn = Vector3.new(-15, 55, 0), Twist = 0, Along = 0,
		Right = Vector3.new(-0.37, -0.37, 0.5), RightRoll = -34,
		Left = Vector3.new(0.45, 0.03, 0.55), LeftRoll = -23,
	},
	Crawl = {
		At = Vector3.new(1.1, 0, -1), Turn = Vector3.new(0, 4, 0), Twist = 15, Along = 0,
		Right = Vector3.new(-0.32, -0.36, 0.45), RightRoll = -79,
		Left = Vector3.new(0.45, 0.03, 0.53), LeftRoll = 36,
	},
	Up = {
		At = Vector3.new(0.51, 0.56, -1.11), Turn = Vector3.new(39, 12, 7), Twist = 25, Along = 0,
		Right = Vector3.new(-0.19, 0.03, 0.33), RightRoll = -23,
		Left = Vector3.new(-0.23, 0.03, 0.55), LeftRoll = -4,
	},
	Front = {
		At = Vector3.new(0.25, 0.2, -1.23), Turn = Vector3.new(27, 16, 0), Twist = 20, Along = 0,
		Right = Vector3.new(-0.32, 0.03, 0.14), RightRoll = -38,
		Left = Vector3.new(-0.39, 0.03, 0.31), LeftRoll = -11,
	},
	Out = nil :: any, -- (shells go in one by one)
}
SHOTGUN.Out = SHOTGUN.Up

-- `along`: this gun's own Along, by stance.
local function posed(kind: Stances, along: { [string]: number }, bolt: number, pump: number?): Pose
	local pose = { Bolt = bolt, Pump = pump } :: any
	for name, stance in kind :: any do
		pose[name] = table.clone(stance)
		pose[name].Along = along[name] or 0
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
	PumpDelay = 0.1, -- after the shot
	PumpSeconds = 0.42,

	-- What happens when while a magazine is changed: from and to, as shares of the gun's
	-- ReloadSeconds. The poses are the gun's Up, Out and Front.
	Reload = {
		Up = { 0, 0.13 }, -- the muzzle goes up
		ToMag = { 0.04, 0.12 }, -- the left hand
		Turn = { 0.29, 0.33 }, -- the upper body, to the side...
		Pull = { 0.335, 0.38 }, -- the magazine
		Back = { 0.39, 0.42 }, -- ...and back
		ToBelt = { 0.39, 0.48 },
		FromBelt = { 0.53, 0.66 },
		Push = { 0.7, 0.76 },
		ToBolt = { 0.79, 0.84 },
		Bolt = { 0.845, 0.885 },
		BoltHome = { 0.9, 0.925 },
		LeftHome = { 0.93, 0.985 },
		Home = { 0.95, 1 }, -- back to how it was held
		Overshoot = 0.05, -- share the quick turns go too far...
		Settle = 0.5, -- ...and x their time until that's gone
		Out = Vector3.new(-0.15, -0.6, 0.05), -- where the magazine is pulled to, before Scale
		NewOut = Vector3.new(-0.1, -0.3, 0), -- where the new one comes up to
		BoltFront = -0.7, -- the hand pulls the bolt between these two, from the grip, before Scale
		BoltBack = -0.55,
		Sounds = { Click = 0.16, MagOut = 0.38, MagIn = 0.755, Bolt = 0.85, BoltHome = 0.905 },
		-- One shell, as shares of ShellSeconds.
		Shell = {
			Port = Vector3.new(0, 0.12, -0.6), -- where they go in, before Scale
			FromBelt = { 0.15, 0.55 },
			In = { 0.55, 0.7 },
			ToBelt = { 0.72, 1 },
			Sound = 0.6,
		},
		StopSeconds = 0.15, -- until a reload that's stopped is gone
	},

	-- The camera with a gun out. The shoulder numbers replace CameraConfig.Lock's.
	Camera = {
		ShoulderX = 2,
		ShoulderY = 0.6,
		AimShoulderX = 1.9,
		AimShoulderY = 0.85,
		AimDistance = 5.5, -- studs, or closer if that's how far they had zoomed in
		AimFov = 58,
	},
	AimRecoil = 0.75,
	LowRecoil = { Crouch = 0.8, Crawl = 0.55 } :: { [string]: number },
	CrawlHeight = -1.9, -- of the gun, from the middle of the body, lying down
	RecoilSnap = 28, -- how fast the kick comes (higher = harder)
	RecoilFiring = 0.3, -- x Recover while the trigger is still held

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
		Tracer = {
			Color = Color3.fromRGB(236, 230, 216),
			Length = 9, -- of the streak
			Transparency = 0.35,
			MinDistance = 6, -- closer shots have none
		},
		Flash = {
			Textures = { "light_2", "circle_5" }, -- keys of VfxConfig.Textures
			Tint = Color3.fromRGB(255, 236, 200),
			Vary = 0.3, -- 0 to 1: random difference in size
			Brightness = 2,
			Time = 0.05,
			Transparency = 0.1,
			LightColor = Color3.fromRGB(255, 214, 160),
			LightRange = 11,
			LightBrightness = 2.2,
			LightTime = 0.05,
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
			StartSize = 0.4,
			EndSize = 1.8,
			Time = 0.4,
			Transparency = 0.3,
		},
		Blood = {
			Textures = { "smoke_2", "smoke_3", "smoke_4" },
			Tint = Color3.fromRGB(70, 6, 8),
			StartSize = 0.5,
			EndSize = 2.1,
			Time = 0.38,
			Transparency = 0.1,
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
		Color = Color3.new(1, 1, 1),
		Outline = Color3.new(0, 0, 0),
		Line = Vector2.new(2, 7), -- pixels: thickness, length of one crosshair line
		MinGap = 4, -- from the middle
		Blocked = 0.65, -- transparency while it can't fire
		Dot = 2,
		-- The hit marker appears Pop times as far out and shrinks to its size at once.
		Hit = { Length = 8, Thickness = 2, Gap = 6, Seconds = 0.16, Pop = 1.5, Color = Color3.new(1, 1, 1) },
		HeadHit = { Length = 14, Thickness = 3, Gap = 7, Seconds = 0.26, Pop = 1.8, Color = Color3.new(1, 1, 1) },
		KillHit = { Length = 18, Thickness = 4, Gap = 8, Seconds = 0.42, Pop = 2.1, Color = Color3.fromRGB(196, 38, 34) },
		PopSeconds = 0.05,
		ReloadBar = { Size = Vector2.new(86, 3), Below = 34, TrackTransparency = 0.55 },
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
			Recoil = {
				Up = 1, Side = 0.25, Kick = 0.14,
				Stiff = 480, Damp = 28, Roll = 2,
				Recover = 10, Climb = 4, Shake = 0.05, Punch = 0.5,
			},
			Fx = { Flash = 1.4, TracerSpeed = 900, TracerWidth = 0.05, SmokeAfter = 6, Volume = 1, Pitch = 1 },
			Mag = 12,
			Spare = 24,
			Reload = "Mag",
			ReloadSeconds = 1.5,
			ReloadTurn = 30,
			HoldWalk = 1,
			AimWalk = 0.8,
			ReloadWalk = 1,
			Pose = posed(PISTOL, { Hold = 0.15, Aim = 0.15, Sprint = 0.15, Crawl = 0.14 }, 0.28),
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
			Recoil = {
				Up = 0.34, Side = 0.2, Kick = 0.07,
				Stiff = 640, Damp = 36, Roll = 1.2,
				Recover = 9, Climb = 3, Shake = 0.028, Punch = 0.15,
			},
			Fx = { Flash = 1.1, TracerSpeed = 950, TracerWidth = 0.04, SmokeAfter = 14, Volume = 1.8, Pitch = 3 },
			Mag = 40,
			Spare = 80,
			Reload = "Mag",
			ReloadSeconds = 1.8,
			ReloadTurn = 70,
			HoldWalk = 1,
			AimWalk = 0.8,
			ReloadWalk = 0.95,
			Pose = posed(SMG, { Hold = 0.35, Aim = 0.37, Sprint = 0.49, Crawl = 0.32 }, 0.18),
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
			FireRate = 17,
			Range = 150,
			DropFrom = 22,
			DropTo = 65,
			MinDamage = 0.4,
			Spread = { Hip = 2.4, Aim = 0.8, Moving = 0.6, Slide = 2.5, Crouch = 0.7, Crawl = 0.45, PerShot = 0.18, Max = 2, Recover = 6 },
			Recoil = {
				Up = 0.36, Side = 0.24, Kick = 0.07,
				Stiff = 640, Damp = 36, Roll = 1.4,
				Recover = 9, Climb = 3.2, Shake = 0.03, Punch = 0.16,
			},
			Fx = { Flash = 1.2, TracerSpeed = 900, TracerWidth = 0.04, SmokeAfter = 14, Volume = 0.9, Pitch = 1.1 },
			Mag = 25,
			Spare = 75,
			Reload = "Mag",
			ReloadSeconds = 1.9,
			ReloadTurn = 70,
			HoldWalk = 1,
			AimWalk = 0.8,
			ReloadWalk = 0.95,
			Pose = posed(SMG, { Hold = 0.75, Aim = 0.75, Sprint = 0.75, Crawl = 0.75 }, 0.14),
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
			FireRate = 9.5,
			Range = 300,
			DropFrom = 70,
			DropTo = 170,
			MinDamage = 0.65,
			Spread = { Hip = 2.4, Aim = 0.4, Moving = 0.9, Slide = 3.5, Crouch = 0.65, Crawl = 0.4, PerShot = 0.3, Max = 2.2, Recover = 5 },
			Recoil = {
				Up = 0.8, Side = 0.4, Kick = 0.13,
				Stiff = 340, Damp = 25, Roll = 2.4,
				Recover = 7, Climb = 6, Shake = 0.07, Punch = 0.4,
			},
			Fx = { Flash = 1.9, TracerSpeed = 900, TracerWidth = 0.06, SmokeAfter = 10, Volume = 2, Pitch = 0.9 },
			Mag = 30,
			Spare = 45,
			Reload = "Mag",
			ReloadSeconds = 2.4,
			ReloadTurn = 70,
			HoldWalk = 0.95,
			AimWalk = 0.7,
			ReloadWalk = 0.85,
			Pose = posed(RIFLE, { Hold = 0.45, Aim = 0.34, Sprint = 0.26, Crawl = 0.45 }, 0.25),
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
			FireRate = 11.5,
			Range = 300,
			DropFrom = 65,
			DropTo = 160,
			MinDamage = 0.6,
			Spread = { Hip = 2, Aim = 0.3, Moving = 0.8, Slide = 3, Crouch = 0.65, Crawl = 0.4, PerShot = 0.2, Max = 1.8, Recover = 6 },
			Recoil = {
				Up = 0.5, Side = 0.22, Kick = 0.09,
				Stiff = 400, Damp = 27, Roll = 1.6,
				Recover = 8, Climb = 4.5, Shake = 0.045, Punch = 0.3,
			},
			Fx = { Flash = 1.6, TracerSpeed = 1000, TracerWidth = 0.05, SmokeAfter = 12, Volume = 1, Pitch = 1.4 },
			Mag = 30,
			Spare = 60,
			Reload = "Mag",
			ReloadSeconds = 2.2,
			ReloadTurn = 70,
			HoldWalk = 0.95,
			AimWalk = 0.7,
			ReloadWalk = 0.85,
			Pose = posed(RIFLE, { Hold = 0.66, Aim = 0.49, Sprint = -0.1, Crawl = 0.46 }, 0.25),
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
			Spread = { Hip = 4.6, Aim = 3.2, Moving = 0.5, Slide = 1.5, Crouch = 0.85, Crawl = 0.75, PerShot = 0, Max = 0, Recover = 1 },
			Recoil = {
				Up = 3.2, Side = 0.6, Kick = 0.3,
				Stiff = 150, Damp = 14, Roll = 4,
				Recover = 5.5, Climb = 7, Shake = 0.34, Punch = 2.2,
			},
			Fx = { Flash = 2.8, TracerSpeed = 750, TracerWidth = 0.05, SmokeAfter = 1, Volume = 2.4, Pitch = 0.6 },
			Mag = 5,
			Spare = 5,
			Reload = "Shell",
			ReloadSeconds = 0,
			ShellSeconds = 0.6,
			ReloadTurn = 0,
			HoldWalk = 0.95,
			AimWalk = 0.75,
			ReloadWalk = 0.85,
			Pose = posed(SHOTGUN, { Hold = 0.32, Aim = 0.36, Sprint = 0.27, Crawl = 0.36 }, 0.24, 0.32),
			Sounds = sounds({
				Fire = SOUND.Rifle, -- (there was no shotgun's: this one, slower)
				Shell = SOUND.QuickMagIn,
				Pump = SOUND.PumpBack,
				PumpHome = SOUND.PumpHome,
			}),
			BorrowedFire = "Kodiak",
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
			Recoil = {
				Up = 1.9, Side = 0.5, Kick = 0.2,
				Stiff = 210, Damp = 17, Roll = 3,
				Recover = 6, Climb = 7, Shake = 0.22, Punch = 1.4,
			},
			Fx = { Flash = 2.4, TracerSpeed = 750, TracerWidth = 0.05, SmokeAfter = 3, Volume = 2.2, Pitch = 0.7 },
			Mag = 8,
			Spare = 12,
			Reload = "Shell",
			ReloadSeconds = 0,
			ShellSeconds = 0.5,
			ReloadTurn = 0,
			HoldWalk = 0.95,
			AimWalk = 0.75,
			ReloadWalk = 0.85,
			Pose = posed(SHOTGUN, { Hold = 0.32, Aim = 0.24, Sprint = 0.13, Crawl = 0.32 }, 0.25, 0.25),
			Sounds = sounds({
				Fire = SOUND.Rifle, -- (like the Mule's)
				Shell = SOUND.QuickMagIn,
				Pump = SOUND.PumpBack,
				PumpHome = SOUND.PumpHome,
			}),
			BorrowedFire = "Kodiak",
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
			Recoil = {
				Up = 0.5, Side = 0.35, Kick = 0.1,
				Stiff = 260, Damp = 19, Roll = 3,
				Recover = 6, Climb = 5, Shake = 0.075, Punch = 0.28,
			},
			Fx = { Flash = 2.1, TracerSpeed = 950, TracerWidth = 0.065, SmokeAfter = 12, Volume = 1.2, Pitch = 0.8 },
			Mag = 80,
			Spare = 40,
			Reload = "Mag",
			ReloadSeconds = 5,
			ReloadTurn = 20,
			HoldWalk = 0.75,
			AimWalk = 0.55,
			ReloadWalk = 0.6,
			Pose = posed(RIFLE, { Hold = 0.36, Aim = 0.07, Sprint = 0.08, Crawl = 0.33 }, 0.2),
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
