--!strict
-- Everything about the role roll screen: the demo lobby, entities, layout,
-- timings and sounds. Colours (UiConfig.Accents) and fonts come from UiConfig.
--   server/RollService   picks the results
--   client/RollScreen    animates towards them

export type Member = {
	Name: string,
	UserId: number, -- whose headshot to show; 0 = none
	Image: string, -- shown instead of a headshot, if not ""
	Fake: boolean,
	Protectors: { string }, -- unlocked entities
	Hunters: { string },
}
-- Member is a position in Lobby.
export type Pick = { Member: number, Entity: string? }
export type Results = { Lobby: { Member }, Survivor: Pick, Protectors: { Pick }, Hunter: Pick }

local RollConfig = {
	-- In pixels. Only the proportions matter: the whole layout is scaled as one
	-- to fit the screen, and starts at the top.
	Layout = {
		SquareSize = 180, -- every card, frame included, always 1:1
		PlateHeight = 0.16, -- the name plate inside the card, as a share of its height
		FaceVerticalOffset = 0.08, -- moves the faces up, as a share of the card; half of
		-- PlateHeight centres them in the part above the plate
		CardGap = 16, -- between the Protectors
		RowGap = 6,
		LabelHeight = 22,
		LabelTextSize = 20,
		TopMargin = 8, -- above the Survivor label
		BottomMargin = 30, -- at least this much below the Hunter card
		SideMargin = 20,
		ImageInset = 1, -- keeps the contents inside the borders
	},

	-- The dark plate with the names, across the bottom of every card.
	Plate = {
		Color = Color3.fromRGB(10, 10, 10),
		Padding = 4,
		NameTextSize = 20, -- at most; long names shrink to fit
		EntityTextSize = 16,
		IconSize = 21,
	},

	-- The Hunter's name and entity while hidden.
	Corruption = {
		Glyphs = "█▓▒#%@?XZ01AEHKMNRSTVWaeknrsxz", -- one is picked at random each time
		CorruptRate = 12, -- scrambles per second
		MinLength = 6, -- characters
		MaxLength = 10,
		FlickerChance = 0.15, -- per character: dimmer for a moment...
		FlickerDim = 0.65, -- ...by up to this much; 1 = black
		ShiftChance = 0.25, -- per scramble: the line jumps...
		ShiftPixels = 2, -- ...by 1 to this many pixels
		SettleDelay = 0.04, -- seconds per character at the reveal
	},

	Command = "/roll",
	ProtectorCount = 5,

	-- Entity icons: "rbxassetid://..." or "" for a blank square.
	Entities = {
		-- Protectors
		["Rake"] = { Icon = "" },
		["El Silbon"] = { Icon = "" },
		["Mothman"] = { Icon = "" },
		["Placeholder A"] = { Icon = "" },
		["Placeholder B"] = { Icon = "" },
		-- Hunters
		["Wendigo"] = { Icon = "" },
		["Grim Reaper"] = { Icon = "" },
		["The Glitch"] = { Icon = "" },
	} :: { [string]: { Icon: string } },

	-- What real players have unlocked, until that is saved somewhere.
	RealPlayers = {
		Protectors = { "Rake", "El Silbon", "Mothman" },
		Hunters = { "Wendigo", "Grim Reaper", "The Glitch" },
	},

	-- Fill the lobby up when there aren't enough real players.
	-- Optional per fake: FaceUserId or FaceImage instead of FakeFace's.
	FakeLobby = {
		{ Name = "Ghoulwick", Protectors = { "Rake", "Mothman" }, Hunters = { "Wendigo" } },
		{ Name = "Mara_Vex", Protectors = { "El Silbon" }, Hunters = { "Wendigo", "The Glitch" } },
		{ Name = "Nightjar", Protectors = { "Mothman", "Placeholder A" }, Hunters = { "Grim Reaper" } },
		{ Name = "OldBriar", Protectors = { "Rake", "El Silbon" }, Hunters = { "Wendigo", "Grim Reaper" } },
		{ Name = "Sable_Finch", Protectors = { "Placeholder B", "Rake" }, Hunters = { "The Glitch" } },
		{ Name = "Crowmarsh", Protectors = { "El Silbon", "Mothman" }, Hunters = { "Grim Reaper", "The Glitch" } },
		{ Name = "Hollis", Protectors = { "Placeholder A", "Placeholder B" }, Hunters = { "Wendigo" } },
	} :: { { Name: string, Protectors: { string }, Hunters: { string }, FaceUserId: number?, FaceImage: string? } },

	-- The placeholder face of the fakes: this user's headshot (1 = the Roblox
	-- account), or Image if it isn't "", tinted dark.
	FakeFace = {
		UserId = 1,
		Image = "",
		Color = Color3.fromRGB(78, 74, 70),
	},

	Labels = {
		Survivor = "SURVIVOR",
		Protectors = "SAVIORS",
		Hunter = "HUNTER",
	},

	Background = {
		Opacity = 0.9, -- black over the game
		SmokeOpacity = 0.12, -- UiConfig.GrungeTextureId
		SmokeScale = 1.9, -- x the screen's longest side
		VignetteImage = "", -- "rbxassetid://..."; "" = plain darker edges
		VignetteOpacity = 0.85,
		VignetteSize = 0.3, -- plain edges: how far in, as a share of the screen
	},

	FaceBack = Color3.fromRGB(44, 42, 40), -- behind the headshots
	SilhouetteBack = Color3.fromRGB(112, 14, 18), -- behind the black silhouettes

	Reel = {
		SwapsPerSecond = 14, -- on average; with Quad it starts twice as fast
		EasingStyle = Enum.EasingStyle.Quad, -- Cubic or Quart = faster start, slower end
		EasingDirection = Enum.EasingDirection.Out,
		Overshoot = 0.14, -- of a card, past the result
		SettleTime = 0.16, -- seconds to snap back
	},

	-- Seconds.
	Timing = {
		FadeIn = 0.4,
		FaceTimeout = 2.5, -- longest wait for the headshots to load
		SurvivorRoll = 4.2,
		AfterSurvivor = 0.7,
		ProtectorRoll = 2.4, -- the leftmost one
		ProtectorGap = 0.3, -- each next one locks in this much later
		AfterProtectors = 0.8,
		HunterRoll = 3.4,
		HunterHold = 1.5, -- landed, still a silhouette
		RevealFlash = 0.12, -- fully white outline before the reveal
		EndHold = 3,
		FadeOut = 0.8,
	},

	Landing = {
		Pop = 0.08, -- how much bigger the card gets
		PopTime = 0.3,
		FlashHold = 0.06, -- seconds the outline stays white
		FlashFade = 0.35,
		FlashThickness = 3,
		RevealPop = 0.14, -- the Hunter's reveal
	},

	Heartbeat = {
		Interval = 0.72, -- seconds between beats while the Hunter holds
		Shake = 5, -- pixels, at each beat
		ShakeDecay = 7, -- higher = dies down faster
	},

	-- Id = "" for no sound.
	Sounds = {
		Tick = { Id = "", Volume = 0.4, PlaybackSpeed = 1 },
		Thunk = { Id = "", Volume = 0.8, PlaybackSpeed = 1 },
		Heartbeat = { Id = "", Volume = 1, PlaybackSpeed = 1 },
		Reveal = { Id = "", Volume = 1, PlaybackSpeed = 1 },
	} :: { [string]: { Id: string, Volume: number, PlaybackSpeed: number } },
	TickMinGap = 0.035, -- seconds; faster ticks are skipped
}

return RollConfig
