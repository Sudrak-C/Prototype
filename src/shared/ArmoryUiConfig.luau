--!strict
-- How the survivor armory looks and moves. Items and prices are in
-- ArmoryConfig. It shares the shop's textures, panel colours, backdrop and
-- button motion (ShopUiConfig); only what's its own is here.

local ArmoryUiConfig = {
	-- The backdrop's tint, the panels' edges and the drawer rows: neutral and dark.
	Tint = Color3.fromRGB(30, 28, 26),
	-- The ring around the avatar's platform.
	Accent = Color3.fromRGB(232, 226, 208), -- off-white, like UiConfig.Accents.SurvivorAccent

	Colors = {
		SlotFill = Color3.fromRGB(14, 14, 16),
		SlotBorder = Color3.fromRGB(126, 121, 116), -- empty or filled
		SlotBorderActive = Color3.fromRGB(255, 253, 246), -- its drawer is open
		Plus = Color3.fromRGB(78, 75, 72), -- the "+" of an empty slot
		Label = Color3.fromRGB(140, 135, 128), -- "WEAPON 1" in the corner
		ComingSoon = Color3.fromRGB(96, 92, 88),
		BuyButton = Color3.fromRGB(60, 58, 66), -- like the Saviors' PURCHASE
	},

	-- In pixels on a screen of ReferenceSize; everything scales together, like the shop.
	Layout = {
		ReferenceSize = Vector2.new(1280, 720),
		MaxScale = 2,
		Margin = 0.03, -- share of the screen between the slots and its edges
		TopBarMargin = 0.015, -- share of the screen around the title, money and X
		TopBarHeight = 55,
		TopBarGap = 14, -- between the top bar and the slots
		TopBarClearance = 10, -- between Roblox's own buttons and the title
		TitleTextSize = 38,
		TitleWidth = 300,
		MoneyTextSize = 32,
		MoneyWidth = 190,
		MoneyGap = 18, -- between the money and X
		CloseSize = 55,
		CloseTextSize = 28,
		MessageTextSize = 22,

		ColumnWidth = 230, -- the weapon column and the armour/perk column
		ColumnTitleHeight = 30,
		ColumnTitleTextSize = 22,
		SlotHeight = 92,
		SlotGap = 12,
		BottomSlotWidth = 210, -- the consumable row
		AvatarGap = 18, -- kept free between the avatar and the slots
		AvatarWidthShare = 0.85, -- most of the space between the columns the avatar may use
		SlotPadding = 10,
		SlotLabelTextSize = 15,
		SlotItemTextSize = 22,
		SlotDescriptionTextSize = 14,
		PlusTextSize = 46,

		-- The drawer of items for a slot.
		DrawerWidth = 410, -- from the left or right
		DrawerBottomWidth = 700, -- from the bottom
		DrawerBottomHeight = 340,
		DrawerPadding = 16,
		DrawerTitleHeight = 40,
		DrawerTitleTextSize = 24,
		DrawerRowHeight = 80,
		DrawerRowGap = 8,
		DrawerNameTextSize = 21,
		DrawerDescriptionTextSize = 15,
		DrawerStatusTextSize = 17,
		DrawerButton = Vector2.new(112, 44), -- the price button of an item not owned
		DrawerButtonTextSize = 19,
	},

	-- Overrides of ShopUiConfig.Preview for the avatar.
	Preview = {
		SpinSpeed = 0, -- it only turns when dragged
		CameraHeight = 0.62,
		ModelHeightFraction = 0.92,
		ModelFadeTime = 0.6,
		ModelRise = 22,
	},

	-- What the avatar does: R15's default idle.
	AvatarIdle = "rbxassetid://507766666",
	AvatarYaw = 0, -- degrees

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

		-- An item stamped into a slot.
		StampScale = 1.15, -- pops to this, then settles at 1
		StampTime = 0.25,
		StampShake = 3, -- degrees
		StampShakeTime = 0.18,
		StampShakeSteps = 4,
	},

	Text = {
		Title = "ARMORY",
		Columns = { Left = "WEAPONS", Right = "GEAR", Bottom = "CONSUMABLES" },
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
