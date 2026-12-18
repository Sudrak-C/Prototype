--!strict
-- How the survivor armory looks and moves. Items, prices and stats are in
-- ArmoryConfig. It shares the shop's textures, panel colours, backdrop and
-- button motion (ShopUiConfig); only what's its own is here. Its accent is the
-- survivors' (UiConfig.Accents.SurvivorAccent).

local UiConfig = require(script.Parent.UiConfig)

local ACCENT = UiConfig.Accents.SurvivorAccent -- muted amber / rust

local ArmoryUiConfig = {
	Accent = ACCENT, -- headings, EQUIPPED, the plate's ring, filled slots' edges, icon letters
	-- The backdrop's tint, the panels' edges and the drawer rows: dark and a little warm.
	Tint = Color3.fromRGB(34, 25, 19),

	Colors = {
		-- Empty slots: dim, a faint "+" and their label only.
		EmptyFill = Color3.fromRGB(12, 12, 13),
		EmptyFillTransparency = 0.4,
		EmptyBorder = Color3.fromRGB(110, 106, 101),
		EmptyBorderTransparency = 0.5,
		EmptyLabel = Color3.fromRGB(104, 100, 95),
		Plus = Color3.fromRGB(66, 63, 60),
		-- Filled slots: brighter, with an amber edge and the name on a strip of tape.
		FilledFill = Color3.fromRGB(26, 22, 19),
		FilledBorder = ACCENT,
		FilledLabel = Color3.fromRGB(150, 144, 136),
		Tape = Color3.fromRGB(214, 204, 184), -- the brush strip behind the item name
		TapeText = Color3.fromRGB(18, 14, 12),
		Description = Color3.fromRGB(180, 173, 163),
		ActiveBorder = Color3.fromRGB(255, 253, 246), -- the slot whose drawer is open
		-- Item icons; with no picture, a box with the first letter in the accent.
		IconBack = Color3.fromRGB(28, 26, 25),
		IconBorder = Color3.fromRGB(84, 80, 76),
		ComingSoon = Color3.fromRGB(96, 92, 88),
		BuyButton = Color3.fromRGB(60, 58, 66), -- like the Saviors' PURCHASE
		-- LOADOUT panel: what an item adds, and what it takes away.
		StatUp = ACCENT,
		StatDown = Color3.fromRGB(158, 66, 58),
	},

	-- The strip of tape behind a filled slot's item name: the brush stroke,
	-- drawn thinner than the shop's.
	Tape = {
		Image = "rbxassetid://116677722290661",
		SliceCenter = Rect.new(110, 100, 914, 156),
		SliceScale = 0.11,
		Bleed = 4,
	},

	-- Pixels are on a screen of ReferenceSize and scale with it, like the shop.
	-- Shares are of the area under the top bar, so it fills any screen.
	Layout = {
		ReferenceSize = Vector2.new(1280, 720),
		MaxScale = 2,
		Margin = 0.025, -- share of the screen between everything and its edges
		TopBarMargin = 0.015, -- share of the screen around the title, money and X
		TopBarHeight = 55,
		TopBarGap = 10, -- between the top bar and the rest
		TopBarClearance = 10, -- between Roblox's own buttons and the title
		TitleTextSize = 40,
		TitleWidth = 320,
		MoneyTextSize = 32,
		MoneyWidth = 190,
		MoneyGap = 18, -- between the money and X
		CloseSize = 55,
		CloseTextSize = 28,
		MessageTextSize = 22,

		-- The two columns: weapons on the left (over its full height), gear and
		-- the LOADOUT panel on the right.
		ColumnShare = 0.215, -- of the width...
		ColumnMin = 220, -- ...but at least...
		ColumnMax = 420, -- ...and at most this
		GearSlotShare = 0.175, -- armour and perk slots, of the height
		GearSlotMin = 76,
		GearSlotMax = 140,
		LoadoutMin = 200, -- the gear slots get shorter before the LOADOUT panel gets less
		-- Consumables along the bottom, between the columns.
		ConsumableShare = 0.24, -- of the height
		ConsumableMin = 96,
		ConsumableMax = 220,
		MiddleGap = 18, -- between the columns and the middle
		SlotGap = 12,
		SectionTitleHeight = 30, -- WEAPONS, GEAR, CONSUMABLES
		SectionTitleTextSize = 24,
		StageGap = 4, -- between the avatar's area and what's under it
		AvatarWidthShare = 0.95, -- most of its area's width the avatar and plate may use

		-- Inside a slot.
		SlotPadding = 10,
		IconShare = 0.36, -- the icon square is at most this share of the slot's width
		-- Slots narrower than this (width / height) put the icon and name in a row
		-- above the description, instead of the icon beside both.
		StackBelowRatio = 1.7,
		StackedIconShare = 0.42, -- of the inside height, in that case
		SlotLabelHeight = 17,
		SlotLabelTextSize = 15,
		NameHeight = 32, -- item names are scaled to this tall, smaller if they're long
		NameHeightStacked = 28,
		TapePadding = 7, -- between the tape's ends and the name
		DescriptionTextSize = 15,
		PlusTextSize = 46,

		-- The LOADOUT panel.
		LoadoutPadding = 14,
		LoadoutTitleTextSize = 24,
		LoadoutStatHeight = 25,
		LoadoutStatTextSize = 18,
		LoadoutLineTextSize = 15,

		-- The drawer of items for a slot.
		DrawerSideShare = 0.3, -- weapons from the left, gear from the right: of the width
		DrawerBottomShare = 0.52, -- consumables from the bottom: of the height
		DrawerPadding = 16,
		DrawerTitleHeight = 40,
		DrawerTitleTextSize = 24,
		DrawerRowHeight = 88,
		DrawerRowGap = 8,
		DrawerNameTextSize = 24,
		DrawerDescriptionTextSize = 15,
		DrawerStatusTextSize = 17,
		DrawerButton = Vector2.new(112, 44), -- the price button of an item not owned
		DrawerButtonTextSize = 19,
	},

	-- Overrides of ShopUiConfig.Preview for the avatar: lit like a workbench lamp
	-- on the right, with the other side left dark.
	Preview = {
		SpinSpeed = 0, -- it only turns when dragged
		FieldOfView = 18,
		CameraHeight = 0.62,
		CameraMargin = 0.04,
		ModelHeightFraction = 0.95,
		LightColor = Color3.fromRGB(255, 192, 136), -- warm key light
		LightDirection = Vector3.new(-1, -0.45, -0.35), -- seen from the camera: from the right, a little above and in front
		Ambient = Color3.fromRGB(44, 34, 28), -- the unlit side; darker = more contrast
		ModelFadeTime = 0.6,
		ModelRise = 22,
	},

	-- What the avatar does: R15's default idle.
	AvatarIdle = "rbxassetid://507766666",
	AvatarYaw = 0, -- degrees

	-- Behind the avatar. Both layers are the smoke texture with soft edges.
	Scene = {
		-- A faint warm pool of lamp light on and around the plate.
		PoolColor = Color3.fromRGB(226, 142, 72),
		PoolOpacity = 0.2,
		PoolCentreY = 0.86, -- share of the avatar's area, from the top
		PoolWidth = 0.9, -- shares of the avatar's area
		PoolHeight = 0.34,
		PoolEdge = 0.4, -- how much of each side fades out
		-- Slow smoke drifting behind the avatar.
		SmokeColor = Color3.fromRGB(196, 168, 140),
		SmokeOpacity = 0.12,
		SmokeSize = 1.6, -- x the area's longest side
		SmokeEdge = 0.3,
		SmokeDrift = 0.05, -- share of the area it wanders
		SmokeDriftTime = 22, -- seconds for one wander
		SmokeTurnSpeed = 1.2, -- degrees per second

		-- The lamp flickers now and then: a few quick dips in brightness of the
		-- light pool and the light on the avatar.
		Flicker = {
			EveryMin = 2.5, -- seconds between flickers
			EveryMax = 7,
			DipsMin = 1,
			DipsMax = 3,
			DepthMin = 0.8, -- brightness during a dip; 1 = none
			DepthMax = 0.93,
			DipTimeMin = 0.04,
			DipTimeMax = 0.09,
			GapMin = 0.03, -- full brightness between two dips
			GapMax = 0.12,
		},
		-- The flicker when an item is put in a slot.
		EquipFlicker = {
			Dips = 3,
			DepthMin = 0.55,
			DepthMax = 0.75,
		},
	},

	-- Times in seconds, distances in pixels. Presses, hovers and the backdrop's
	-- fade are the shop's (ShopUiConfig.Motion).
	Motion = {
		-- Opening: the avatar fades in, then the slots drop onto the table one by one.
		SlotsWaitForAvatar = 1.2, -- the most the slots wait for the avatar to arrive
		SlotsAfterAvatar = 0.3, -- after it starts fading in
		SlotDrop = 40,
		SlotDropTime = 0.42,
		SlotDropStyle = Enum.EasingStyle.Back, -- Out: a slight overshoot
		SlotStagger = 0.06,
		TitleDrop = 30, -- the top bar comes down
		TitleDropTime = 0.3,

		DrawerTime = 0.32,
		DrawerStyle = Enum.EasingStyle.Quart, -- Out when opening, In when closing
		DrawerRowStagger = 0.03,
		-- The avatar moves out of an open drawer's way, and back.
		ShiftTime = 0.4,
		ShiftStyle = Enum.EasingStyle.Quart, -- Out

		-- An item put in a slot: the slot is stamped, the lamp flickers and the
		-- avatar turns a little towards the camera and back.
		StampScale = 1.15, -- pops to this, then settles at 1
		StampTime = 0.25,
		StampShake = 3, -- degrees
		StampShakeTime = 0.18,
		StampShakeSteps = 4,
		TurnDegrees = 25,
		TurnTime = 0.8,

		StatTime = 0.45, -- LOADOUT numbers counting to their new values
		StatStyle = Enum.EasingStyle.Quart, -- Out
	},

	Text = {
		Title = "ARMORY",
		Sections = { Left = "WEAPONS", Right = "GEAR", Bottom = "CONSUMABLES" },
		-- Slot labels; numbered when there's more than one of a type.
		Types = { Weapon = "WEAPON", Armour = "ARMOUR", Perk = "PERK", Consumable = "CONSUMABLE" },
		Plus = "+",
		Close = "X",
		Owned = "OWNED",
		Equipped = "EQUIPPED",
		EquippedElsewhere = "IN %s", -- %s = the other slot's label
		ComingSoon = "COMING SOON",
		Remove = "EMPTY SLOT",
		RemoveHint = "Take the item out of this slot.",
		Loadout = "LOADOUT",
		Stats = {
			Health = "Health",
			DamageReduction = "Damage reduction",
			MoveSpeed = "Move speed",
			Stamina = "Stamina",
		},
		NothingEquipped = "No perks or consumables yet.",
		Count = " x%d", -- after a consumable's name when it's in more than one slot
	},

	-- For the errors ArmoryService answers with.
	Messages = {
		UnknownItem = "That item doesn't exist.",
		UnknownSlot = "That slot doesn't exist.",
		WrongSlot = "That doesn't go in this slot.",
		ComingSoon = "That isn't ready yet.",
		AlreadyOwned = "You already own that.",
		NotEnoughMoney = "You can't afford that.",
		NotOwned = "Buy it first.",
		AlreadyEquipped = "That's already in another slot.",
		Failed = "The server didn't answer. Try again.",
	} :: { [string]: string },
}

return ArmoryUiConfig
