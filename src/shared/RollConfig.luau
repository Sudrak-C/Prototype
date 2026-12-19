--!strict
-- Everything about the role roll screen: the demo lobby, entities, layout,
-- timings and sounds. The side colours (UiConfig.Accents) and fonts come from UiConfig.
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
		LabelHeight = 32, -- the headings on their brush strokes
		LabelTextSize = 21,
		LabelWidth = 210,
		LabelGap = 5, -- down to the cards
		TopMargin = 4, -- above the Survivor label
		BottomMargin = 16, -- at least this much below the Hunter card
		SideMargin = 20,
		ImageInset = 4, -- keeps the contents inside the borders
	},

	-- The headings: dark text on a brush stroke.
	Heading = {
		Brush = { -- 1024x256, drawn like ShopUiConfig.Textures
			Image = "rbxassetid://116677722290661",
			SliceCenter = Rect.new(110, 100, 914, 156),
			SliceScale = 0.18,
			Bleed = 6,
		},
		Color = Color3.fromRGB(206, 201, 190),
		TextColor = Color3.fromRGB(14, 13, 12),
	},

	-- The cards' sketched borders, dim until the card has landed. Heavy and Double
	-- are panels E and C (ShopUiConfig.Textures).
	Card = {
		BigBorder = "Heavy", -- the Survivor and the Hunter
		SmallBorder = "Double", -- the Saviors
		Border = Color3.fromRGB(226, 220, 208),
		BorderDim = Color3.fromRGB(112, 108, 102),
		SmokeColor = Color3.fromRGB(214, 208, 198), -- behind the portrait
		SmokeOpacity = 0.34,
		SmokeScale = 1.9, -- x the card
		LineHeight = 2, -- in the side's colour, between the picture and the plate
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
		["Siren Head"] = { Icon = "" },
		["Placeholder A"] = { Icon = "" },
		["Placeholder B"] = { Icon = "" },
		-- Hunters
		["Wendigo"] = { Icon = "" },
		["Grim Reaper"] = { Icon = "" },
		["The Glitch"] = { Icon = "" },
	} :: { [string]: { Icon: string } },

	-- Real players roll from their own roll lists (the shop's ROLL LIST). These
	-- fill the lobby up when there aren't enough of them: for /roll, and for a
	-- round in Studio, where they are only shown.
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
		-- Each fake gets the next one, so they're told apart as the wheel turns.
		Colors = {
			Color3.fromRGB(96, 92, 88),
			Color3.fromRGB(176, 170, 162),
			Color3.fromRGB(62, 60, 58),
			Color3.fromRGB(136, 128, 118),
			Color3.fromRGB(206, 200, 192),
			Color3.fromRGB(78, 82, 86),
			Color3.fromRGB(156, 156, 158),
		},
	},

	Labels = {
		Survivor = "SURVIVOR",
		Protectors = "SAVIORS",
		Hunter = "HUNTER",
	},

	Background = { -- client/Grit
		Color = Color3.fromRGB(13, 13, 14),
		Opacity = 0.96, -- over the game
		SmokeOpacity = 0.3,
		SmokeScale = 1.6, -- x the screen's width
		GrimeTransparency = 0.05,
		VignetteOpacity = 0.85,
		VignetteSize = 0.3, -- how far in, as a share of the screen
	},

	FaceBack = Color3.fromRGB(44, 42, 40), -- behind the headshots
	SilhouetteBack = Color3.fromRGB(98, 94, 89), -- behind the black silhouettes

	Reel = {
		SwapsPerSecond = 14, -- on average; with Quad it starts twice as fast
		EasingStyle = Enum.EasingStyle.Quad, -- Cubic or Quart = faster start, slower end
		EasingDirection = Enum.EasingDirection.Out,
		Overshoot = 0.14, -- of a card, past the result
		SettleTime = 0.16, -- seconds to snap back

		-- The Survivor's is a wheel: every player comes by in turn, slow enough to
		-- see each face, and the last few tick past one by one.
		SurvivorSwapsPerSecond = 8,
		SurvivorPop = 0.14, -- Landing.Pop for this card
	},

	-- Seconds.
	Timing = {
		FadeIn = 0.4,
		FaceTimeout = 2.5, -- longest wait for the headshots to load
		SurvivorRoll = 4.6,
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
		FlashThickness = 1.6, -- x the border's, for a moment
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
