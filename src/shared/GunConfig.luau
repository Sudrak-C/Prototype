--!strict
-- The Survivor's guns: every number, name, pose and sound. A new gun is one entry in
-- Guns plus a model with the same name in ReplicatedStorage.GunPack (how that has to
-- be built: GUNS.md). The loadout menu, the HUD and the commands follow by themselves.
--   shared/GunMath, GunRay, GunModel   sums, what a shot hits, the model
--   server/Round/Guns                  decides everything: ammo, fire rate, reload, hits
--   server/Round/GunDev                /gun, /guns, /ammo, /range
--   client/Gun                         keys, aiming, poses, effects, crosshair
--
-- Balance: a Hunter has 400 health. Someone who lands about 70% of ALL the ammo of two
-- guns (magazines and spare) should do roughly 60% of that, 240, so each gun has about
-- 170 damage in it. Damage x (Mag + Spare) x Pellets has to stay there.
--
-- Studs, seconds, degrees. Poses are where the right hand's grip is, from the middle of
-- the chest (right, up, back), while the body faces the aim.

export type Spread = {
	Hip: number, -- degrees to each side
	Aim: number,
	Moving: number, -- added while walking...
	Slide: number, -- ...or sliding
	Crouch: number, -- x all of it
	PerShot: number, -- added by every shot...
	Max: number, -- ...up to this much...
	Recover: number, -- ...and lost again per second
}
export type Recoil = {
	Up: number, -- degrees the camera is kicked, x AimRecoil while aiming
	Side: number, -- at most, to either side at random
	Kick: number, -- studs the gun jumps back in the hands
}
export type Pose = {
	Hip: Vector3,
	Aim: Vector3,
	Twist: number, -- how far the body is turned sideways behind the gun
	Bolt: number, -- studs the bolt or slide goes back
	Pump: number?, -- the same for the pump
	Pistol: boolean?, -- lowered straight down in both hands instead of across the body
}
export type Sounds = {
	Fire: string,
	Empty: string, -- trigger on nothing left
	Equip: string,
	MagOut: string?,
	MagIn: string?,
	Bolt: string?,
	Shell: string?, -- one shell going in
	Pump: string?,
}
export type Gun = {
	Id: string, -- unique; what's stored and sent, and what /gun takes. Never rename one in use.
	Name: string,
	Model: string, -- in ReplicatedStorage.GunPack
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
	Mag: number,
	Spare: number,
	-- "Mag": all at once after ReloadSeconds. "Shell": one per ShellSeconds; firing stops it.
	-- "Tilt": like Mag, for a model without a magazine of its own.
	Reload: "Mag" | "Shell" | "Tilt",
	ReloadSeconds: number,
	ShellSeconds: number?,
	-- x walk speed, also on top of each other.
	HoldWalk: number,
	AimWalk: number,
	ReloadWalk: number,
	Pose: Pose,
	Sounds: Sounds,
}

-- What every kind of gun has in common; a gun can have its own instead.
local LONG: Pose = { Hip = Vector3.new(0.6, 0.1, -0.4), Aim = Vector3.new(0.66, 0.75, -0.38), Twist = 54, Bolt = 0.25 }
local SHORT: Pose = { Hip = Vector3.new(0.7, 0.2, -0.45), Aim = Vector3.new(0.66, 0.75, -0.42), Twist = 50, Bolt = 0.18 }
local PISTOL: Pose = { Hip = Vector3.new(0.1, 0.25, -0.85), Aim = Vector3.new(0.05, 0.75, -0.9), Twist = 5, Bolt = 0.28, Pistol = true }

local function posed(base: Pose, change: { [string]: any }): Pose
	local pose = table.clone(base) :: any
	for key, value in change do
		pose[key] = value
	end
	return pose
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
	CrouchRecoil = 0.8,
	RecoilSnap = 28, -- how fast the kick comes (higher = harder)
	RecoilSettle = 7, -- how fast it settles back

	-- How far the arms go along with looking up and down, degrees.
	MaxPitch = 65,
	MaxYaw = 100, -- from where the body faces, in a slide

	-- What the server allows for the network.
	Server = {
		StateSeconds = 0.25, -- a MoveState that allowed it this recently still does
		RateSlack = 0.15, -- seconds a shot may come early, made up for by the next ones
		MuzzleReach = 11, -- from the server's copy of the body to where the shot starts
		LagSeconds = 0.35, -- how far back a target's place still counts
		LagSlack = 1.6, -- studs a shot may miss the body the server sees
		HeadSlack = 0.9, -- the same for the head
		WallSlack = 1.5, -- studs a wall may cover of the last bit before the target
	},
	-- How the client tells where it aims, for the others.
	AimReport = { Interval = 0.1, MinChange = 3 }, -- seconds, degrees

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
		MaxDistance = 300, -- from the camera; further shots aren't drawn
		Tracer = {
			Color = Color3.fromRGB(236, 230, 216),
			Width = 0.05,
			Length = 9, -- of the streak
			Speed = 900, -- it's only for the eyes: the shot itself has already hit
			Transparency = 0.35,
			MinDistance = 6, -- closer shots have none
		},
		Flash = {
			Textures = { "light_2", "circle_5" }, -- keys of VfxConfig.Textures
			Tint = Color3.fromRGB(255, 236, 200),
			Size = 1.5,
			PelletSize = 2.3, -- for shotguns
			Time = 0.06,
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
			Life = 0.9,
			Max = 24, -- at once; the oldest makes room
		},
		Wall = {
			Textures = { "smoke_2", "smoke_3", "smoke_4" },
			Tint = Color3.fromRGB(150, 146, 140),
			StartSize = 0.4,
			EndSize = 1.8,
			Time = 0.4,
			Transparency = 0.3,
			Max = 3, -- per shot
		},
		Blood = {
			Textures = { "smoke_2", "smoke_3", "smoke_4" },
			Tint = Color3.fromRGB(70, 6, 8),
			StartSize = 0.5,
			EndSize = 2.1,
			Time = 0.38,
			Transparency = 0.1,
			Max = 3,
		},
		Sound = { Volume = 0.8, Quiet = 0.45, PitchVary = 0.04, MaxDistance = 260, QuietDistance = 45 },
	},

	Hud = {
		Color = Color3.new(1, 1, 1),
		Outline = Color3.new(0, 0, 0),
		Line = Vector2.new(2, 7), -- pixels: thickness, length of one crosshair line
		MinGap = 4, -- from the middle
		Blocked = 0.65, -- transparency while it can't fire
		Dot = 2,
		Hit = { Length = 8, Thickness = 2, Gap = 6, Seconds = 0.16 },
		HeadHit = { Length = 14, Thickness = 3, Gap = 7, Seconds = 0.26 },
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
			Spread = { Hip = 1.5, Aim = 0.3, Moving = 0.6, Slide = 3, Crouch = 0.7, PerShot = 0.35, Max = 1.6, Recover = 5 },
			Recoil = { Up = 1, Side = 0.25, Kick = 0.14 },
			Mag = 12,
			Spare = 24,
			Reload = "Mag",
			ReloadSeconds = 1.5,
			HoldWalk = 1,
			AimWalk = 0.8,
			ReloadWalk = 1,
			Pose = PISTOL,
			Sounds = { Fire = "", Empty = "", Equip = "", MagOut = "", MagIn = "", Bolt = "" },
		},
		{
			Id = "Wasp",
			Name = "Wasp",
			Model = "MP7A1",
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
			Spread = { Hip = 2.2, Aim = 0.7, Moving = 0.6, Slide = 2.5, Crouch = 0.7, PerShot = 0.16, Max = 1.8, Recover = 6 },
			Recoil = { Up = 0.34, Side = 0.2, Kick = 0.07 },
			Mag = 40,
			Spare = 80,
			Reload = "Mag",
			ReloadSeconds = 1.8,
			HoldWalk = 1,
			AimWalk = 0.8,
			ReloadWalk = 0.95,
			Pose = SHORT,
			Sounds = { Fire = "", Empty = "", Equip = "", MagOut = "", MagIn = "", Bolt = "" },
		},
		{
			Id = "Shrike",
			Name = "Shrike",
			Model = "Kriss Vector .45",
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
			Spread = { Hip = 2.4, Aim = 0.8, Moving = 0.6, Slide = 2.5, Crouch = 0.7, PerShot = 0.18, Max = 2, Recover = 6 },
			Recoil = { Up = 0.36, Side = 0.24, Kick = 0.07 },
			Mag = 25,
			Spare = 75,
			Reload = "Mag",
			ReloadSeconds = 1.9,
			HoldWalk = 1,
			AimWalk = 0.8,
			ReloadWalk = 0.95,
			Pose = posed(SHORT, { Bolt = 0.14 }),
			Sounds = { Fire = "", Empty = "", Equip = "", MagOut = "", MagIn = "", Bolt = "" },
		},
		{
			Id = "Kodiak",
			Name = "Kodiak",
			Model = "AKM",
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
			Spread = { Hip = 2.4, Aim = 0.4, Moving = 0.9, Slide = 3.5, Crouch = 0.65, PerShot = 0.3, Max = 2.2, Recover = 5 },
			Recoil = { Up = 0.8, Side = 0.4, Kick = 0.13 },
			Mag = 30,
			Spare = 45,
			Reload = "Mag",
			ReloadSeconds = 2.4,
			HoldWalk = 0.95,
			AimWalk = 0.7,
			ReloadWalk = 0.85,
			Pose = LONG,
			Sounds = { Fire = "", Empty = "", Equip = "", MagOut = "", MagIn = "", Bolt = "" },
		},
		{
			Id = "Ranger",
			Name = "Ranger",
			Model = "M4A1",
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
			Spread = { Hip = 2, Aim = 0.3, Moving = 0.8, Slide = 3, Crouch = 0.65, PerShot = 0.2, Max = 1.8, Recover = 6 },
			Recoil = { Up = 0.5, Side = 0.22, Kick = 0.09 },
			Mag = 30,
			Spare = 60,
			Reload = "Mag",
			ReloadSeconds = 2.2,
			HoldWalk = 0.95,
			AimWalk = 0.7,
			ReloadWalk = 0.85,
			Pose = LONG,
			Sounds = { Fire = "", Empty = "", Equip = "", MagOut = "", MagIn = "", Bolt = "" },
		},
		{
			Id = "Mule",
			Name = "Mule",
			Model = "Mossberg",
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
			Spread = { Hip = 4.6, Aim = 3.2, Moving = 0.5, Slide = 1.5, Crouch = 0.85, PerShot = 0, Max = 0, Recover = 1 },
			Recoil = { Up = 3.2, Side = 0.6, Kick = 0.3 },
			Mag = 5,
			Spare = 5,
			Reload = "Shell",
			ReloadSeconds = 0,
			ShellSeconds = 0.6,
			HoldWalk = 0.95,
			AimWalk = 0.75,
			ReloadWalk = 0.85,
			Pose = posed(LONG, {
				Hip = Vector3.new(0.55, 0.25, -0.35),
				Aim = Vector3.new(0.62, 0.75, -0.32),
				Twist = 58,
				Pump = 0.32,
				Bolt = 0.24,
			}),
			Sounds = { Fire = "", Empty = "", Equip = "", Shell = "", Pump = "" },
		},
		{
			Id = "Breaker",
			Name = "Breaker",
			Model = "Spas 12",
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
			Spread = { Hip = 5.2, Aim = 3.8, Moving = 0.5, Slide = 1.5, Crouch = 0.85, PerShot = 0.5, Max = 1.5, Recover = 3 },
			Recoil = { Up = 1.9, Side = 0.5, Kick = 0.2 },
			Mag = 8,
			Spare = 12,
			Reload = "Shell",
			ReloadSeconds = 0,
			ShellSeconds = 0.5,
			HoldWalk = 0.95,
			AimWalk = 0.75,
			ReloadWalk = 0.85,
			Pose = posed(LONG, {
				Hip = Vector3.new(0.55, 0.25, -0.35),
				Aim = Vector3.new(0.64, 0.75, -0.35),
				Twist = 56,
				Pump = 0.25,
				Bolt = 0.25,
			}),
			Sounds = { Fire = "", Empty = "", Equip = "", Shell = "", Pump = "" },
		},
		{
			Id = "Hail",
			Name = "Hail",
			Model = "M249",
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
			Spread = { Hip = 3.2, Aim = 0.9, Moving = 1.6, Slide = 4, Crouch = 0.5, PerShot = 0.12, Max = 1.6, Recover = 4 },
			Recoil = { Up = 0.5, Side = 0.35, Kick = 0.1 },
			Mag = 80,
			Spare = 40,
			Reload = "Mag",
			ReloadSeconds = 5,
			HoldWalk = 0.75,
			AimWalk = 0.55,
			ReloadWalk = 0.6,
			Pose = posed(LONG, { Hip = Vector3.new(0.7, 0.05, -0.42), Aim = Vector3.new(0.68, 0.6, -0.42), Bolt = 0.2 }),
			Sounds = { Fire = "", Empty = "", Equip = "", MagOut = "", MagIn = "", Bolt = "" },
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
