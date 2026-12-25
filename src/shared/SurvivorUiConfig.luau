--!strict
-- The Survivor's part of the HUD: the weapon and item slots beside the health
-- bar, the bar while an item is being used, the perk rings, and what using an
-- item looks like. Its keys are here too. What the items do and how long they
-- take is in ArmoryConfig.
--   client/Survivor             draws it and reads the keys
--   server/Round/Items          the items themselves
--
-- Pixels are on a screen of UiConfig.Scale.ReferenceSize, like the rest of the
-- HUD. Black and white; the only colours are the edges of the screen and the
-- particles.
--
-- Player attributes it follows (set by the server):
--   Item1, Item2, Item3               the item ids in the slots; nil = empty
--   ItemUsed1, ItemUsed2, ItemUsed3   true once used up
--   HeldItem                          the slot in the hand; nil = nothing
--   UseStartsAt, UseEndsAt            server times, while an item is being used
--   Perk1, Perk2, Perk3               the equipped perks' ids
--   HeldWeapon                        the weapon slot in the hands (Round/Guns)
--   Gun1, GunMag1, GunSpare1, Gun2... the gun in each weapon slot and its ammo

export type Key = { Key: Enum.KeyCode, Label: string }

export type Vignette = {
	Image: string, -- "rbxassetid://..."; "" = plain coloured edges
	ImageColor: Color3,
	ImageOpacity: number,
	EdgeColor: Color3,
	EdgeOpacity: number, -- in the corners
	EdgeSize: number, -- share of the screen
	FadeIn: number, -- seconds
	Hold: number?, -- only for a flash: seconds at its clearest
	FadeOut: number,
	-- Breathes while it's on: down to (1 - Depth) of its opacity and back, every
	-- Seconds.
	Pulse: { Depth: number, Seconds: number }?,
}

local OFF_WHITE = Color3.fromRGB(226, 220, 208)
local GREEN = Color3.fromRGB(96, 190, 92)

local SurvivorUiConfig = {
	Keys = {
		Weapons = {
			{ Key = Enum.KeyCode.One, Label = "1" },
			{ Key = Enum.KeyCode.Two, Label = "2" },
		} :: { Key },
		-- In the order of the ITEMS slots in the loadout menu.
		Items = {
			{ Key = Enum.KeyCode.Three, Label = "3" },
			{ Key = Enum.KeyCode.Four, Label = "4" },
			{ Key = Enum.KeyCode.Five, Label = "5" },
		} :: { Key },
	},

	Slots = {
		Size = 62,
		Gap = 11, -- between two slots
		BarGap = 18, -- between the health bar and the first slot
		Bottom = 14, -- from the bottom of the screen
		SelectedScale = 1.15, -- the one in the hand
		SelectTime = 0.12, -- seconds it takes to grow
		OutlineColor = Color3.new(1, 1, 1), -- around the selected one
		OutlineThickness = 3,

		-- When they'd touch the teammate cards, the perk rings or the edge of the
		-- screen: first the gap shrinks to MinGap, then the slots down to MinSize.
		MinGap = 5,
		MinSize = 28,
		Clear = 12, -- kept free beside those
		EdgeMargin = 16,

		Border = "Double", -- a key of ShopUiConfig.Textures
		IconShare = 0.66, -- of the slot
		LetterTextSize = 32,
		TagSize = 19, -- the key, over the top left corner
		TagTextSize = 14,
		TagOffset = 6, -- it sticks out this far
		LineThickness = 2, -- through a used item
		LineLength = 1.1, -- x the slot
		LineTurn = -38, -- degrees

		Fill = Color3.fromRGB(10, 10, 10),
		-- Border and Text colours; FillTransparency; Fade = transparency of the
		-- border, the letter and the key.
		Looks = {
			Empty = { Border = Color3.fromRGB(110, 106, 100), Text = OFF_WHITE, FillTransparency = 0.6, Fade = 0.55 },
			Ready = { Border = Color3.fromRGB(158, 153, 144), Text = OFF_WHITE, FillTransparency = 0.12, Fade = 0 },
			Held = { Border = Color3.fromRGB(255, 252, 244), Text = Color3.fromRGB(255, 252, 244), FillTransparency = 0, Fade = 0 },
			Used = { Border = Color3.fromRGB(74, 71, 67), Text = Color3.fromRGB(78, 75, 71), FillTransparency = 0.3, Fade = 0.15 },
		},
		LineColor = Color3.fromRGB(150, 145, 137),

		-- A heal at full health.
		Shake = 5, -- degrees
		ShakeTime = 0.25,
		ShakeSteps = 5,
	},

	-- "30 / 90" over the weapon slots, only while a gun is in the hands. Red when low
	-- (GunConfig.Hud).
	Ammo = { Width = 135, Height = 34, Gap = 16, TextSize = 24, Format = "%d / %d", Empty = "- / -" },

	-- While an item is being used, over the health bar.
	UseBar = {
		Bottom = 82, -- from the bottom of the screen: over the "exhausted" line
		Height = 8,
		Color = OFF_WHITE,
		TrackColor = Color3.fromRGB(8, 8, 8),
		TrackTransparency = 0.25,
		TextSize = 20,
		TextGap = 4,
		TextStroke = 2, -- the hard outline that keeps it readable
		Format = "%s  %.1fs", -- the item's name, the seconds left
	},

	-- The equipped perks, bottom left.
	Perks = {
		Image = "rbxassetid://119023801379966", -- the stamp ring
		Size = 32,
		Gap = 11,
		Left = 22,
		Bottom = 20,
		LetterTextSize = 16,
		IconShare = 0.55,
		Color = OFF_WHITE,
		FaintTransparency = 0.62,
		-- When a perk does something: at full brightness, PunchScale x its size,
		-- then back.
		PunchScale = 1.3,
		PunchTime = 0.25,
		HoldSeconds = 0.6,
		FadeSeconds = 0.9,
	},

	-- Fingers: a tap on a slot selects it, holding it for this long uses it. An item's
	-- key let go before this puts away the item in the hand.
	Touch = { HoldSeconds = 0.2 },

	-- How long the client believes its own key press before going by the server.
	AnswerTime = 1,

	-- The part in the hand, unless ReplicatedStorage.ItemModels has a Model with
	-- the item's name.
	Placeholder = {
		Folder = "ItemModels",
		Size = Vector3.new(0.7, 0.5, 0.9),
		Color = Color3.fromRGB(190, 190, 184),
		Material = Enum.Material.SmoothPlastic,
	},

	-- The edges of the Survivor's own screen (client/Vignette).
	HealFlash = {
		Image = "",
		ImageColor = Color3.new(1, 1, 1),
		ImageOpacity = 0.5,
		EdgeColor = GREEN,
		EdgeOpacity = 0.35,
		EdgeSize = 0.22,
		FadeIn = 0.12,
		Hold = 0.08,
		FadeOut = 0.4,
	} :: Vignette,
	-- By buff id, which is the item's Id: on for as long as the buff lasts.
	BuffVignettes = {
		AdrenalineShot = {
			Image = "",
			ImageColor = Color3.new(1, 1, 1),
			ImageOpacity = 0.5,
			EdgeColor = Color3.fromRGB(150, 14, 18),
			EdgeOpacity = 0.32,
			EdgeSize = 0.22,
			FadeIn = 0.35,
			FadeOut = 0.8,
			Pulse = { Depth = 0.4, Seconds = 1.1 },
		},
	} :: { [string]: Vignette },

	-- What everyone sees when a heal is done: crosses bursting out of the torso and
	-- one ring growing around it. Both stay with the body.
	Heal = {
		Color = GREEN,
		LightEmission = 0, -- no glow
		LightInfluence = 0, -- 0 = its own flat colour, also at night; 1 = lit like the map
		Crosses = {
			Texture = "rbxassetid://72455873352379",
			Count = 16,
			Size = 0.5, -- studs
			Speed = NumberRange.new(5, 9), -- studs/s, outwards
			Drag = 3,
			Rise = 3, -- studs/s², upwards
			Lifetime = NumberRange.new(0.7, 1.1),
			FadeFrom = 0.5, -- share of its life after which it fades
		},
		Ring = {
			Texture = "rbxassetid://81198251431967",
			StartSize = 0.6, -- studs across
			EndSize = 8,
			Seconds = 0.7,
			Transparency = 0.15, -- at the start
			ZOffset = 1.5, -- studs towards the camera, so the body doesn't hide it at the start
		},
		-- x the crosses' Count, Size and Speed, by item id; left out = 1.
		Burst = {
			Medkit = { Count = 1.5, Size = 1.2, Speed = 1.15 },
		} :: { [string]: { Count: number, Size: number, Speed: number } },
	},
}

return SurvivorUiConfig
