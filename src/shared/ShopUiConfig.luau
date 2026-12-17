--!strict
-- How the shop looks, moves and sounds. Entities and prices are in ShopConfig;
-- fonts and the colours shared with the HUD come from UiConfig.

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

	Colors = {
		Border = Color3.fromRGB(226, 220, 208),
		BorderDim = Color3.fromRGB(110, 105, 98), -- rows and ability boxes
		BorderHover = Color3.fromRGB(205, 24, 30),
		PanelFill = Color3.fromRGB(13, 13, 13),
		RowFill = Color3.fromRGB(20, 19, 19),
		Brush = Color3.fromRGB(226, 220, 208),
		OnBrush = Color3.fromRGB(14, 12, 12), -- text on the brush stroke
		Owned = Color3.fromRGB(140, 135, 128),
		CantAfford = Color3.fromRGB(140, 52, 52), -- muted red
		ButtonFill = Color3.fromRGB(128, 14, 18),
		ButtonQuiet = Color3.fromRGB(26, 25, 24), -- remove, close, shop
		ButtonDisabled = Color3.fromRGB(22, 20, 20),
		TextDisabled = Color3.fromRGB(96, 90, 86),
		Warning = Color3.fromRGB(205, 24, 30),
	},
	PanelTransparency = 0.15, -- of the fill behind the heavy borders

	Background = {
		Opacity = 0.85, -- black over the game
		SmokeOpacity = 0.14, -- UiConfig.GrungeTextureId
		SmokeScale = 1.9, -- x the screen's longest side
		VignetteOpacity = 0.85,
		VignetteSize = 0.3, -- how far in, as a share of the screen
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
		TabSize = Vector2.new(176, 46),
		TabGap = 10,
		TabTextSize = 23,
		MoneyTextSize = 28,
		CloseSize = 42,
		PanelPadding = 16,
		RowHeight = 60,
		RowGap = 8,
		RowIcon = 40,
		RowTextSize = 22,
		AbilityHeight = 64,
		AbilityIcon = 42,
		ButtonHeight = 52,
	},

	-- The button on the left of the screen.
	OpenButton = {
		Text = "SHOP",
		ShowKey = true, -- adds "[B]" when playing with a keyboard
		Size = Vector2.new(112, 46),
		Position = UDim2.new(0, 14, 0.4, 0),
		TextSize = 21,
	},

	Preview = {
		FieldOfView = 30,
		CameraMargin = 0.1, -- kept free around the whole model, as a share of the view
		CameraHeight = 0.7, -- x the model's height above its feet (0.7 = chest)
		-- The view's top and bottom, as shares of the screen's height. The model is
		-- in the middle of it, so a lower top leaves more room above its head.
		ViewTop = 0.12,
		ViewBottom = 1,
		PoseSamples = 8, -- poses of the idle that are measured before it's shown
		SpinSpeed = 14, -- degrees/s, when not dragging
		DragSpeed = 0.5, -- degrees per pixel
		LoadTimeout = 1.5, -- seconds to wait for the idle before showing the model
		Ambient = Color3.fromRGB(96, 92, 92),
		LightColor = Color3.fromRGB(255, 240, 224),
		LightDirection = Vector3.new(-0.6, -1, -0.8), -- seen from the camera: from the upper right front
		Platform = {
			Radius = 0.6, -- x the model's widest side...
			MinRadius = 0.3, -- ...but at least this x its height
			Thickness = 0.05, -- x the model's height
			Color = Color3.fromRGB(30, 28, 28),
			RimColor = Color3.fromRGB(74, 16, 18),
			RimWidth = 0.05, -- x the radius
		},
	},

	OpenTime = 0.18, -- seconds
	OpenSlide = 24, -- pixels the contents slide up
	MessageTime = 2.5, -- seconds a message stays

	Text = {
		Tabs = { Protectors = "PROTECTORS", Hunters = "HUNTERS", RollList = "ROLL LIST" },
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
		EmptyProtectors = "No Protectors in your list. Add one from the Protectors tab.",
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
	} :: { [string]: { Id: string, Volume: number, PlaybackSpeed: number } },
}

return ShopUiConfig
