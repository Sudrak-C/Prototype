--!strict
-- The developers' test panel for the guns (F8 or /gunpanel): client/GunLab draws it,
-- server/GunLab checks who may use it and does what only the server can. Nothing of it
-- runs while it's closed. What each part does: GUNS.md.

local GunLabConfig = {
	Command = "/gunpanel",
	Keys = {
		Panel = Enum.KeyCode.F8, -- opens and closes it; closing removes everything it made
		Mouse = Enum.KeyCode.F6, -- the mouse to the gun and back, while the panel stays open
	},

	Speeds = { 0.25, 0.5, 1 }, -- slow motion

	Panel = {
		Width = 276, -- pixels
		HeightShare = 0.74, -- of the screen
		Left = 14,
		Row = 24,
		TextSize = 15,
		Black = Color3.fromRGB(10, 10, 10),
		Dark = Color3.fromRGB(26, 25, 24),
		White = Color3.fromRGB(226, 220, 208),
		Dim = Color3.fromRGB(140, 135, 128),
		Transparency = 0.08,
	},

	-- RUN TEST: this long with everything on, then with each switch off.
	Test = { Seconds = 10, Settle = 1 },

	-- MATCH VIEW: the moments of the reference pictures, in their order. Shot = seconds
	-- after it, Reload = share of it.
	Views = {
		{ Name = "1 aim", Aiming = true },
		{ Name = "2 shot 0.00", Aiming = true, Shot = 0 },
		{ Name = "3 shot 0.02", Aiming = true, Shot = 0.02 },
		{ Name = "4 shot 0.05", Aiming = true, Shot = 0.05 },
		{ Name = "5 hold", Reload = 0 },
		{ Name = "6 reload 5%", Reload = 0.05 },
		{ Name = "7 reload 25%", Reload = 0.25 },
		{ Name = "8 reload 30%", Reload = 0.3 },
		{ Name = "9 reload 36%", Reload = 0.36 },
		{ Name = "10 reload 42%", Reload = 0.42 },
		{ Name = "11 reload 62%", Reload = 0.62 },
		{ Name = "12 reload 88%", Reload = 0.88 },
	} :: { { Name: string, Aiming: boolean?, Shot: number?, Reload: number? } },

	SoundFolder = "OldGuns", -- in ServerStorage: every Sound in there is listed
	-- What a sound seems to be for, by words in its name. The first that fits.
	SoundWords = {
		{ Use = "mag out", Words = { "magout", "clipout", "mag out", "clip out", "unload", "eject" } },
		{ Use = "mag in", Words = { "magin", "clipin", "mag in", "clip in", "insert" } },
		{ Use = "bolt / pump", Words = { "bolt", "pump", "slidepull", "sliderelease", "rack", "cock", "charge", "chamber" } },
		{ Use = "empty", Words = { "empty", "click", "dry", "noammo" } },
		{ Use = "reload", Words = { "reload", "load", "shell" } },
		{ Use = "equip", Words = { "equip", "draw", "deploy", "holster" } },
		{ Use = "aim", Words = { "aim" } },
		{ Use = "fire", Words = { "fire", "echo", "supressor", "shoot", "shot", "gun", "bang", "blast" } },
	},

	-- The gun display, only on the tester's screen. Studs. The game's own Lighting stays on in
	-- it, and in its sun one side of everything glows while the other is almost black. So it
	-- has a roof, and lamps in front of and behind the dummies. Colours and light belong
	-- together: brighter lamps make the arms glow (its Bloom).
	Display = {
		Forward = 26, -- from the player to its middle
		Spacing = 7,
		RowGap = 11,
		GunHeight = 3.4,
		TurnSpeed = 40, -- degrees per second
		Material = Enum.Material.Concrete, -- of the floor and the stands: matte
		Floor = Color3.fromRGB(70, 69, 66),
		Stand = Color3.fromRGB(38, 37, 36),
		Body = Color3.fromRGB(104, 102, 98), -- of the dummies: mid-grey...
		Arms = Color3.fromRGB(168, 165, 158), -- ...and lighter, to see how they hold the gun
		Mark = Color3.fromRGB(114, 112, 108), -- on the floor of the MOVEMENT section
		LoopPause = 0.6, -- seconds between two rounds of a repeated move
		RoofHeight = 12,
		RoofOver = 12, -- further than the floor, to every side
		LampSpacing = 16,
		LampHeight = 9,
		LampAway = 6.5, -- in front of the dummies, and behind them
		LightRange = 24,
		LightBrightness = 0.22,
		-- One gun from close up: what the camera looks at, from the middle of the dummy's
		-- chest, and from where. Degrees around it: 0 = behind it, 90 = its right.
		CloseUp = {
			Look = Vector3.new(0.2, 0.45, -0.9),
			Views = {
				{ Name = "front", Degrees = 180, Distance = 5.5 },
				{ Name = "right", Degrees = 90, Distance = 4.6 },
				{ Name = "left", Degrees = -90, Distance = 4.6 },
				{ Name = "behind", Degrees = 0, Distance = 5 },
			},
			First = 2, -- of Views
		},
	},

	-- The dummy of the MOVEMENT section. It uses the colours, the roof and the light of Display.
	MoveDummy = {
		Forward = 11, -- from the player
		Floor = 14, -- studs wide
		Marks = 6, -- in a row, on the floor under it...
		MarkGap = 2, -- ...and how far apart. They pass at the speed it goes.
		Pause = 0.6, -- seconds between two rounds of a clip that plays once
		Clips = {
			{ "Idle", "idle" },
			{ "Walk", "walk" },
			{ "Sprint", "sprint" },
			{ "Jump", "jump" },
			{ "Fall", "fall" },
			{ "Climb", "ladder" },
			{ "LandSoft", "land soft" },
			{ "LandShort", "land short" },
			{ "LandLong", "land long" },
			{ "CrouchIdle", "crouch idle" },
			{ "CrouchWalk", "crouch walk" },
			{ "CrouchToCrawl", "into crawl" },
			{ "CrawlIdle", "crawl idle" },
			{ "Crawl", "crawl" },
			{ "CrawlToCrouch", "out of crawl" },
			{ "SlideStart", "slide start" },
			{ "SlideLoop", "slide" },
			{ "SlideJump", "slide jump" },
			{ "VaultLow1", "vault low 1" },
			{ "VaultLow2", "vault low 2" },
			{ "VaultMedium", "vault high" },
			{ "WallRunLeft", "wall run left" },
			{ "WallRunRight", "wall run right" },
			{ "WallJumpLeft", "wall jump left" },
			{ "WallJumpRight", "wall jump right" },
		} :: { { any } },
	},

	-- The monster line-up. Built by the server from every character with a rig.
	Monsters = {
		Distances = { Near = 28, Medium = 60, Far = 120 },
		Gap = 7, -- between two of them
		SideStep = 11, -- studs to each side while they move
		ReviveSeconds = 2,
		HitboxRate = 10, -- times a second
		SendSeconds = 0.1, -- hits and numbers
		Marks = 40, -- of hits, at most
		BodyColor = Color3.fromRGB(92, 156, 196),
		HeadColor = Color3.fromRGB(214, 48, 40),
		Good = Color3.fromRGB(70, 190, 90),
		Bad = Color3.fromRGB(214, 48, 40),
	},
}

return GunLabConfig
