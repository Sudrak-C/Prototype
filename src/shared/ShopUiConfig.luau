--!strict
-- How the shop looks, moves and sounds. Entities and prices are in ShopConfig;
-- fonts, the accents and the colours shared with the HUD come from UiConfig.

export type Texture = {
	Image: string,
	SliceCenter: Rect, -- the stretchable middle, in the image's pixels
	SliceScale: number, -- how big the border is drawn (1 = image pixels)
	Bleed: number, -- drawn this many pixels bigger than its box on every side,
	-- because the images have empty edges
}

local ShopUiConfig = {
	ToggleKey = Enum.KeyCode.B,

	-- Plain white on transparent, tinted with Colors.
	Textures = {
		-- 512x512; rows, ability boxes, buttons
		Double = {
			Image = "rbxassetid://129615977304965",
			SliceCenter = Rect.new(48, 48, 464, 464),
			SliceScale = 0.28,
			Bleed = 2,
		},
		-- 512x512; the panels
		Heavy = {
			Image = "rbxassetid://86530569805943",
			SliceCenter = Rect.new(52, 52, 460, 460),
			SliceScale = 0.28,
			Bleed = 3,
		},
		-- 1024x256; behind the selected tab and row
		Brush = {
			Image = "rbxassetid://116677722290661",
			SliceCenter = Rect.new(110, 100, 914, 156),
			SliceScale = 0.25,
			Bleed = 7,
		},
	} :: { [string]: Texture },

	-- Which of UiConfig.Accents each tab uses: for the line under the tab, the
	-- ABILITIES header, the platform's ring and a hint of it in the backdrop.
	TabAccents = {
		Protectors = "SaviorAccent",
		Hunters = "HunterAccent",
		RollList = "NeutralAccent",
	} :: { [string]: string },

	-- What else differs between the two entity tabs.
	TabColors = {
		Protectors = {
			CantAfford = Color3.fromRGB(120, 116, 112), -- price: muted grey
			Button = Color3.fromRGB(60, 58, 66), -- PURCHASE and ADD TO ROLL LIST
		},
		Hunters = {
			CantAfford = Color3.fromRGB(138, 46, 49), -- price: HunterAccent's hue, muted and dark
			Button = Color3.fromRGB(128, 14, 18),
		},
	},

	-- The dark colour of each side, behind everything: the backdrop, the edges of
	-- the panels and the rows. Changes smoothly with the tab.
	RoleTints = {
		Protectors = Color3.fromRGB(14, 32, 56), -- deep steel blue
		Hunters = Color3.fromRGB(72, 4, 8), -- deep blood red
		RollList = Color3.fromRGB(26, 25, 28), -- neutral
	} :: { [string]: Color3 },

	Colors = {
		Border = Color3.fromRGB(226, 220, 208),
		BorderDim = Color3.fromRGB(126, 121, 116), -- rows and ability boxes
		BorderHover = Color3.fromRGB(255, 253, 246), -- under the mouse
		PanelFill = Color3.fromRGB(12, 12, 14), -- near-black, against the off-white borders
		RowFill = Color3.fromRGB(18, 17, 21),
		IconBack = Color3.fromRGB(50, 48, 55), -- blank icons
		Bar = Color3.fromRGB(226, 220, 208), -- stat bars, in every tab
		BarBack = Color3.fromRGB(46, 45, 52), -- behind them
		Brush = Color3.fromRGB(226, 220, 208), -- selected tab and row
		OnBrush = Color3.fromRGB(14, 12, 12), -- text on it
		Owned = Color3.fromRGB(150, 145, 138),
		ButtonQuiet = Color3.fromRGB(38, 37, 43), -- remove, close, shop
		ButtonDisabled = Color3.fromRGB(32, 30, 34),
		TextDisabled = Color3.fromRGB(106, 100, 98),
		Warning = Color3.fromRGB(205, 24, 30),
	},
	PanelTransparency = 0.04, -- of the fill behind the heavy borders

	-- Grunge inside every panel, over the fill and behind the borders, rows and
	-- text. Clipped to the panel.
	PanelSmoke = {
		Image = "rbxassetid://79267713786011", -- "" = none
		Color = Color3.fromRGB(226, 220, 208),
		Transparency = 0.87, -- 1 = invisible
		ScaleType = Enum.ScaleType.Crop, -- or Tile, which repeats it TileSize apart
		TileSize = 256, -- pixels, only for Tile
		Inset = 4, -- pixels kept free inside the panel's edge, under the border
	},

	-- The role tint creeping in from the edges of every panel, so none looks flat.
	PanelShade = {
		Opacity = 0.6, -- at the very edge; 0 = none
		Size = 0.3, -- how far in it reaches, as a share of the panel (at most 0.5)
	},

	-- The role tint in the entity rows: strongest on the left, gone further right.
	RowShade = {
		Opacity = 0.45, -- at the left edge; 0 = none
		Reach = 0.75, -- share of the row it covers
	},

	-- Solid: nothing of the game shows through. Also behind the armory.
	Background = {
		TopColor = Color3.fromRGB(10, 10, 12),
		BottomColor = Color3.fromRGB(3, 3, 4),
		TintOpacity = 0.35, -- the role tint at the bottom of the screen...
		TintTopOpacity = 0.12, -- ...and at the top
		SmokeImage = "rbxassetid://79267713786011", -- "" = none
		SmokeOpacity = 0.22,
		SmokeTint = 0.5, -- how far the smoke goes towards the role tint
		SmokeScale = 1.9, -- x the screen's longest side
		VignetteOpacity = 0.92, -- black at the very edges
		VignetteSize = 0.34, -- how far in it reaches, as a share of the screen
		VignetteLayers = 2, -- drawn this many times; more = darker corners
	},

	-- The shop covers the whole screen. These are shares of its width and height.
	Screen = {
		Margin = 0.03, -- from the panels to the edges of the screen
		TopBarMargin = 0.015, -- from the tabs, the money and X to the edges
		ListWidth = 0.25, -- left panel
		InfoWidth = 0.28, -- right panel
	},

	-- In pixels on a screen of ReferenceSize; everything scales together.
	Layout = {
		ReferenceSize = Vector2.new(1280, 720),
		MaxScale = 2,
		TopBarGap = 14, -- between the top bar and the panels
		TopBarClearance = 10, -- between Roblox's own buttons and the tabs
		Gap = 16, -- between the two roll list panels
		TabSize = Vector2.new(229, 60), -- narrower if the screen is too
		TabGap = 10,
		MoneyTextSize = 32,
		MoneyWidth = 190,
		MoneyGap = 18, -- between the money and X
		CloseSize = 55,
		PanelPadding = 16,
		RowHeight = 84,
		RowGap = 8,
		RowIcon = 56,
		AbilityHeight = 84,
		AbilityIcon = 56,
		ButtonHeight = 68,
		RemoveButton = Vector2.new(146, 50), -- in the roll list

		TextScale = 1.2, -- multiplies all of these:
		TabTextSize = 23,
		RowTextSize = 22,
		PriceTextSize = 19, -- in the rows
		StatTextSize = 18,
		HeaderTextSize = 20, -- ABILITIES, and the roll list's titles
		AbilityTextSize = 19,
		DescriptionTextSize = 15,
		BigPriceTextSize = 28,
		ButtonTextSize = 24,
		RemoveTextSize = 17,
	},

	-- The button on the left of the screen.
	OpenButton = {
		Text = "SHOP",
		ShowKey = true, -- adds "[B]" when playing with a keyboard
		Size = Vector2.new(112, 46),
		Position = UDim2.new(0, 14, 0.4, 0),
		TextSize = 21,
	},

	-- The thin line under the selected tab, in its accent.
	TabLine = {
		Width = 0.7, -- x the tab's width
		Height = 2, -- pixels
		Gap = 4, -- below the tab
	},

	-- The bars under the stats.
	StatBars = {
		Height = 6, -- pixels
		Opacity = 0.8, -- of the filled part
		Full = { Health = 400, WalkSpeed = 20, SprintSpeed = 30, Stamina = 150 }, -- a full bar
	},

	Preview = {
		FieldOfView = 16, -- lower = flatter, with a little more room for the model
		-- The most the model takes of the view's height. It gets less when the
		-- platform wouldn't fit under it or the panels are too close.
		ModelHeightFraction = 0.9,
		CameraMargin = 0.06, -- kept free above and beside the model, as a share of the view
		CameraHeight = 0.7, -- x the model's height above its feet (0.7 = chest)
		-- The view's top and bottom, as shares of the screen's height: from below
		-- the tabs to just above the edge.
		ViewTop = 0.1,
		ViewBottom = 0.98,
		PoseSamples = 8, -- poses of the idle that are measured before it's shown
		SpinSpeed = 14, -- degrees/s, when not dragging
		DragSpeed = 0.5, -- degrees per pixel
		LoadTimeout = 1.5, -- seconds to wait for the idle before showing the model
		ShowPlatform = true, -- the disc and ring under the model

		-- A ViewportFrame has exactly one light and an even fill.
		LightColor = Color3.fromRGB(222, 234, 255), -- cool key light
		LightDirection = Vector3.new(-0.6, -0.7, -1), -- seen from the camera: from the front, above, right
		Ambient = Color3.fromRGB(70, 76, 94), -- the fill; darker = more contrast

		-- Entities the player doesn't own.
		LockedSilhouette = true,
		SilhouetteColor = Color3.fromRGB(4, 4, 6),

		Platform = {
			Radius = 0.6, -- x the model's widest side...
			MinRadius = 0.3, -- ...but at least this x its height
			Thickness = 0.045, -- x the model's height
			Material = Enum.Material.Slate,
			Color = Color3.fromRGB(92, 91, 98),
			Texture = "rbxassetid://79267713786011", -- worn look on top; "" = none
			TextureColor = Color3.fromRGB(20, 19, 24),
			TextureOpacity = 0.7,
			TextureScale = 1, -- x the platform's width; smaller = repeated
			RingWidth = 0.035, -- x the radius; in the tab's accent
			RingThickness = 0.01, -- x the model's height
		},
	},

	-- Everything that moves, in the shop and the armory. Times in seconds,
	-- distances in pixels on a screen of Layout.ReferenceSize.
	Motion = {
		TintTime = 0.45, -- the role tint following the tab

		-- Opening the shop.
		BackgroundFadeTime = 0.25,
		PanelSlide = 110, -- the panels come in from their sides this far
		PanelSlideTime = 0.4,
		PanelSlideStyle = Enum.EasingStyle.Quart, -- Out
		TopBarDrop = 30, -- the tabs, the money and X come down this far
		TopBarDropTime = 0.3,

		-- Stat bars fill from 0 and their numbers count up, on every selection.
		StatFillTime = 0.45,
		StatFillStyle = Enum.EasingStyle.Quart, -- Out
		StatStagger = 0.06, -- from one bar to the next

		-- The line under the selected tab spreads out from its middle; the old one
		-- shrinks back into its middle.
		TabLineGrowTime = 0.25,
		TabLineGrowStyle = Enum.EasingStyle.Back, -- Out
		TabLineShrinkTime = 0.15,

		-- On a tab switch the rows slide in from the left, one after another.
		RowSlide = 46,
		RowSlideTime = 0.3,
		RowSlideStyle = Enum.EasingStyle.Quart, -- Out
		RowStagger = 0.045,

		-- The model fades in and rises a little whenever it changes.
		ModelFadeTime = 0.35,
		ModelRise = 16,

		InfoFadeTime = 0.25, -- the right panel's contents, on a tab switch or selection

		-- Buttons, tabs, rows and armory slots.
		PressScale = 0.94, -- while held down
		PressTime = 0.06,
		ReleaseTime = 0.25, -- springs back with Back Out
		HoverBrighten = 0.06, -- the fill goes this far towards white; 0 = not at all
		HoverTime = 0.1,
	},

	MessageTime = 2.5, -- seconds a message stays

	Text = {
		Tabs = { Protectors = "SAVIORS", Hunters = "HUNTERS", RollList = "ROLL LIST" },
		Owned = "OWNED",
		NoModel = "NO MODEL",
		Abilities = "ABILITIES",
		Stats = { Health = "Health", WalkSpeed = "Walk Speed", SprintSpeed = "Sprint Speed", Stamina = "Stamina" },
		Purchase = "PURCHASE",
		Add = "ADD TO ROLL LIST",
		Remove = "REMOVE FROM ROLL LIST",
		RemoveShort = "REMOVE",
		Close = "X",
		RollNote = "Each round, your entity is picked at random from this list. With only one in it, you are guaranteed to get it.",
		EmptyProtectors = "No Saviors in your list. Add one from the Saviors tab.",
		EmptyHunters = "No Hunters in your list. Add one from the Hunters tab.",
	},

	-- For the errors ShopService answers with.
	Messages = {
		UnknownEntity = "That entity doesn't exist.",
		AlreadyOwned = "You already own that.",
		NotEnoughMoney = "You can't afford that.",
		NotOwned = "You don't own that.",
		ListFull = "That part of your roll list is full.",
		Failed = "The server didn't answer. Try again.",
	} :: { [string]: string },

	-- Id = "" for no sound.
	Sounds = {
		Hover = { Id = "", Volume = 0.3, PlaybackSpeed = 1 },
		Click = { Id = "", Volume = 0.5, PlaybackSpeed = 1 },
		Purchase = { Id = "", Volume = 0.8, PlaybackSpeed = 1 },
		Error = { Id = "", Volume = 0.6, PlaybackSpeed = 1 },
		Equip = { Id = "", Volume = 0.7, PlaybackSpeed = 1 }, -- an item stamped into an armory slot
	} :: { [string]: { Id: string, Volume: number, PlaybackSpeed: number } },
}

return ShopUiConfig
