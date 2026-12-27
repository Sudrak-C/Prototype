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

	-- The guns lying around in Workspace, by name: only ever hidden on the tester's own
	-- screen, or counted. `Holds` = it's only meant if it has at least that many models
	-- in it.
	LooseGuns = {
		{ Name = "ALL GUN MODELS" },
		{ Name = "EFT Gun Models" },
		{ Name = "Model", Holds = 40 },
		{ Name = "HK MOD #1" },
		{ Name = "P90" },
		{ Name = "AK47" },
		{ Name = "UMP 45" },
		{ Name = "MP5" },
		{ Name = "MP5 MOD" },
		{ Name = "SMG" },
		{ Name = "M4A1" },
		{ Name = "M4" },
		{ Name = "M911" },
		{ Name = "HK416" },
		{ Name = "G36C" },
		{ Name = "Glock 17" },
		{ Name = "Vector" },
		{ Name = "Grenade launcher" },
		{ Name = "MP7" },
		{ Name = "Pump Shotgun" },
	} :: { { Name: string, Holds: number? } },

	SoundFolder = "ALL GUN MODELS", -- in Workspace; only read
	-- What a sound seems to be for, by words in its name. The first that fits.
	SoundWords = {
		{ Use = "mag out", Words = { "magout", "clipout", "mag out", "clip out", "unload", "eject" } },
		{ Use = "mag in", Words = { "magin", "clipin", "mag in", "clip in", "insert" } },
		{ Use = "bolt / pump", Words = { "bolt", "pump", "slide", "rack", "cock", "charge", "chamber" } },
		{ Use = "empty", Words = { "empty", "click", "dry", "noammo" } },
		{ Use = "reload", Words = { "reload", "load", "shell" } },
		{ Use = "equip", Words = { "equip", "draw", "deploy", "holster" } },
		{ Use = "fire", Words = { "fire", "shoot", "shot", "gun", "bang", "blast" } },
	},

	-- The gun display, only on the tester's screen. Studs.
	Display = {
		Forward = 26, -- from the player to its middle
		Spacing = 7,
		RowGap = 11,
		GunHeight = 3.4,
		TurnSpeed = 40, -- degrees per second
		Floor = Color3.fromRGB(116, 113, 108),
		Stand = Color3.fromRGB(38, 37, 36),
		Body = Color3.fromRGB(196, 192, 184),
		LoopPause = 0.6, -- seconds between two rounds of a repeated move
		LightRange = 34,
		LightBrightness = 1.4,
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
