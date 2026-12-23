--!strict
-- How the shop looks, moves and sounds. Entities and prices are in ShopConfig;
-- fonts, the accents and the colours shared with the HUD come from UiConfig.
-- Gritty and flat: no glows, hard outlines, only the uploaded textures.

export type Texture = {
	Image: string,
	SliceCenter: Rect, -- the stretchable middle, in the image's pixels
	SliceScale: number, -- how big the border is drawn (1 = image pixels)
	Bleed: number, -- drawn this many pixels bigger than its box on every side,
	-- because the images have empty edges
}

export type Tab = "Protectors" | "Hunters" | "RollList"

local ShopUiConfig = {
	ToggleKey = Enum.KeyCode.B,

	-- The border of the big panel on the left: "Stitch" or "Claw" (Frames).
	-- Developers can switch it live with /frame stitch | /frame claw (no
	-- argument = the other one); that lasts until they leave.
	FrameStyle = "Stitch",
	FrameCommand = "/frame",
	FrameAttribute = "ShopFrame", -- the player attribute /frame sets
	-- Both 512x512 white worn borders on transparent, about 45 px deep, so the
	-- slice centre leaves the corners whole.
	Frames = {
		Stitch = {
			Image = "rbxassetid://107618825123482",
			SliceCenter = Rect.new(56, 56, 456, 456),
			SliceScale = 0.5,
			Bleed = 6,
		},
		Claw = {
			Image = "rbxassetid://132292394318085",
			SliceCenter = Rect.new(56, 56, 456, 456),
			SliceScale = 0.5,
			Bleed = 6,
		},
	} :: { [string]: Texture },

	-- Plain white on transparent, tinted with Colors.
	Textures = {
		-- 512x512 "panel C"; tabs, rows, buttons
		Double = {
			Image = "rbxassetid://129615977304965",
			SliceCenter = Rect.new(48, 48, 464, 464),
			SliceScale = 0.28,
			Bleed = 2,
		},
		-- 512x512 "panel E"; heavy panels (the armory, the roll screen)
		Heavy = {
			Image = "rbxassetid://86530569805943",
			SliceCenter = Rect.new(52, 52, 460, 460),
			SliceScale = 0.28,
			Bleed = 3,
		},
		-- 1024x256 brush stroke
		Brush = {
			Image = "rbxassetid://116677722290661",
			SliceCenter = Rect.new(110, 100, 914, 156),
			SliceScale = 0.25,
			Bleed = 7,
		},
	} :: { [string]: Texture },

	-- Whole images (not 9-sliced).
	Images = {
		Grime = "rbxassetid://94217717718082", -- black with see-through parts: over the panel's fill, behind the right side
		Smoke = "rbxassetid://79267713786011",
		Ring = "rbxassetid://119023801379966", -- stamp ring: portraits, abilities
		Splat = "rbxassetid://71525643917226", -- ink splat behind the selected row
		Note = "rbxassetid://96951636226233", -- torn note: tooltips and the buy question
	},

	-- Which of UiConfig.Accents each tab uses: the ABILITIES heading and the
	-- fallback preview's ring.
	TabAccents = {
		Protectors = "SaviorAccent",
		Hunters = "HunterAccent",
		RollList = "NeutralAccent",
	} :: { [string]: string },

	-- The dark colour of each side: the backdrop, the active tab and the grime.
	-- Changes smoothly with the tab.
	RoleTints = {
		Protectors = Color3.fromRGB(14, 32, 56), -- deep steel blue
		Hunters = Color3.fromRGB(72, 4, 8), -- deep blood red
		RollList = Color3.fromRGB(26, 25, 28), -- neutral
	} :: { [string]: Color3 },

	Colors = {
		Border = Color3.fromRGB(226, 220, 208), -- off-white
		BorderDim = Color3.fromRGB(126, 121, 116),
		BorderHover = Color3.fromRGB(255, 253, 246),
		PanelFill = Color3.fromRGB(12, 12, 14),
		RowFill = Color3.fromRGB(18, 17, 21),
		IconBack = Color3.fromRGB(50, 48, 55),
		Brush = Color3.fromRGB(226, 220, 208),
		OnBrush = Color3.fromRGB(14, 12, 12),
		Owned = Color3.fromRGB(150, 145, 138),
		ButtonQuiet = Color3.fromRGB(38, 37, 43), -- the SHOP button
		ButtonDisabled = Color3.fromRGB(32, 30, 34),
		TextDisabled = Color3.fromRGB(106, 100, 98),
		Warning = Color3.fromRGB(205, 24, 30),
	},

	-- Grunge inside the armory's and roll screen's panels (Widgets.panel).
	PanelSmoke = {
		Image = "rbxassetid://79267713786011", -- "" = none
		Color = Color3.fromRGB(226, 220, 208),
		Transparency = 0.87, -- 1 = invisible
		ScaleType = Enum.ScaleType.Crop, -- or Tile, which repeats it TileSize apart
		TileSize = 256, -- pixels, only for Tile
		Inset = 4, -- pixels kept free inside the panel's edge, under the border
	},
	PanelShade = {
		Opacity = 0.6,
		Size = 0.3,
	},
	RowShade = {
		Opacity = 0.45,
		Reach = 0.75,
	},

	-- Behind the shop when there's no scene in the world; also the armory's.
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
		-- In front of a scene in the world only the vignette is drawn, lighter.
		WorldVignetteOpacity = 0.5,
		WorldVignetteSize = 0.22,
		WorldVignetteLayers = 1,
	},

	Layout = {
		TextScale = 1.2, -- the armory and roll screen's text sizes are multiplied by it
	},

	-- The new shop is laid out on a ReferenceSize canvas that a UIScale fits
	-- to the screen (1920x1080 = x1.2, 1366x768 = x0.85), so every number
	-- below is in pixels of a 1600x900 screen. Things on the right are measured
	-- from the right edge, so wider screens just get more room in the middle.
	Canvas = {
		ReferenceSize = Vector2.new(1600, 900),
		MinScale = 0.35,
		MaxScale = 2,
	},

	-- 1. The framed panel on the left.
	Panel = {
		Left = 28, -- from the screen's left edge
		Top = 84, -- from its top; lower when Roblox's own buttons reach further down
		TopbarGap = 10, -- kept free under those buttons
		Bottom = 62, -- from its bottom, over < BACK
		Width = 560,
		Padding = 36, -- from its edges to the title, tabs and list
		-- The fill is the tab's colour (PanelTints). The grime goes over it as it
		-- is: that texture is black with see-through parts, so it can't be tinted.
		GrimeTransparency = 0.25,
		-- Darker towards the bottom: black over it, this opaque at the top and
		-- at the bottom.
		DarkenTop = 0.05,
		DarkenBottom = 0.7,
		SmokeTransparency = 0.92, -- Images.Smoke over that; 1 = none
		FrameColor = Color3.fromRGB(226, 220, 208), -- the border, off-white
		Inset = 10, -- the fill stops this far inside the border's outer edge

		TitleY = 30, -- from the panel's top
		TitleTextSize = 60,
		SubtitleTextSize = 25,
		SubtitleGap = 2, -- under the title
		TabY = 140,
		TabHeight = 47,
		TabGap = 12,
		TabTextSize = 22,
		ListY = 206, -- where the list starts
		ListBottom = 26, -- kept free under it
	},
	-- The panel's fill in each tab.
	PanelTints = {
		Protectors = Color3.fromRGB(30, 54, 88), -- deep steel blue
		Hunters = Color3.fromRGB(104, 10, 15), -- deep blood red
		RollList = Color3.fromRGB(58, 55, 54),
	} :: { [string]: Color3 },
	-- The active tab's fill.
	TabFills = {
		Protectors = Color3.fromRGB(22, 46, 80),
		Hunters = Color3.fromRGB(96, 8, 12),
		RollList = Color3.fromRGB(56, 53, 52),
	} :: { [string]: Color3 },
	TabIdleFill = Color3.fromRGB(14, 13, 16),
	TabIdleTransparency = 0.25,

	-- 2. The rows in the list.
	Rows = {
		Height = 118,
		Gap = 16,
		Border = "Double", -- a key of Textures
		Fill = Color3.fromRGB(14, 13, 16),
		FillTransparency = 0.08,
		BorderColor = Color3.fromRGB(96, 92, 88),
		SelectedBorder = Color3.fromRGB(255, 252, 244), -- bright off-white
		SplatColor = Color3.fromRGB(226, 220, 208),
		SplatTransparency = 0.86, -- faint
		SplatSize = 1, -- x the row
		PortraitSize = 91,
		PortraitX = 16,
		TextGap = 20, -- from the portrait to the text
		NameTextSize = 34,
		QuoteTextSize = 20,
		PriceTextSize = 23,
		-- Entities the player doesn't own.
		LockedText = Color3.fromRGB(122, 117, 112),
		LockedQuote = Color3.fromRGB(88, 84, 80),
		LockedPortrait = Color3.fromRGB(110, 110, 110), -- multiplies the portrait
		LockedFill = Color3.fromRGB(11, 10, 12),
		CantAfford = Color3.fromRGB(150, 60, 60), -- the price when it's too much
		Price = Color3.fromRGB(226, 220, 208),
	},

	-- The round portraits in the rows and the roll list: a small 3D view of
	-- the rig's head and shoulders in its idle pose, lit from the side.
	Portrait = {
		FieldOfView = 30,
		Show = 0.42, -- how much of the model's height, down from the top
		Margin = 1.1, -- room around that
		LightDirection = Vector3.new(-1, -0.35, 0.25), -- from the left, a little above
		LightColor = Color3.fromRGB(226, 214, 200),
		Ambient = Color3.fromRGB(44, 44, 52),
		Back = Color3.fromRGB(26, 25, 30), -- behind the model
		RingColor = Color3.fromRGB(176, 170, 162), -- the stamp ring around it
		RingSize = 1.18, -- x the portrait
		LetterTextSize = 0.5, -- x the portrait, without a model
		LetterColor = Color3.fromRGB(170, 164, 156),
	},

	-- 3. The model in the middle.
	Stage = {
		-- The Workspace models it can stand in, best first (SHOP_SCENE.md). Each
		-- needs LoadoutSceneConfig's SceneCamera and SceneStand parts. With none
		-- of them there's a viewport instead (StageViewport).
		Scenes = { "ShopScene", "LoadoutScene" },

		-- Framing. The model is measured in its idle pose and scaled up or down
		-- until it's HeightShare of the screen's height, or less if it would
		-- leave the gap between the left panel and the right side.
		HeightShare = 0.68,
		FeetScreenY = 0.88, -- where its feet are, as a share of the screen's height
		TopMargin = 0.06, -- a DisplayScale (ShopConfig) never brings its top closer to the screen's top than this share
		LeftGap = 10, -- canvas pixels kept free beside the left panel...
		RightGap = 48, -- ...and beside the right side's text
		-- Turns and tilts the camera so the stand is in the middle of that gap,
		-- at FeetScreenY. false = the camera part's own direction, as it is.
		AimCamera = true,

		DragSpeed = 0.5, -- degrees per pixel
		FadeTime = 0.45, -- fades in and rises on every selection
		Rise = 0.06, -- x the model's height
		SilhouetteColor = Color3.fromRGB(26, 26, 30), -- not owned; not quite black, so the rim shows
		-- Lights behind the model, on both sides, in the tab's colour: the rim.
		RimDistance = 0.55, -- behind it, x its height
		RimSide = 0.6, -- to each side, x its height
		RimHeight = 0.75, -- up, x its height
		RimRange = 1.6, -- x its height
		-- In ShopScene only: a soft cold light from the camera's side, so the
		-- front of the model reads at night.
		KeyColor = Color3.fromRGB(176, 206, 222),
		KeyBrightness = 2.5, -- 0 = none
		KeyDistance = 0.75, -- in front of it, x its height
		KeySide = 0.5, -- to the left, x its height
		KeyHeight = 1, -- up, x its height
		KeyRange = 2, -- x its height
		MoodTime = 0.6, -- seconds the light and fog take to change, and to go back
	},
	-- Per tab: the rim light and Lighting's fog (studs from the camera). The
	-- fog, like everything in Night, is only changed on this player's screen
	-- while the shop is open. A map's Atmosphere is taken out meanwhile.
	Moods = {
		Hunters = {
			Rim = Color3.fromRGB(220, 28, 24), -- red
			RimBrightness = 7,
			FogColor = Color3.fromRGB(16, 15, 18), -- dark
			FogStart = 12,
			FogEnd = 105,
			-- Without a scene: the one light of the viewport, from behind.
			ViewportLight = Color3.fromRGB(230, 60, 50),
			ViewportAmbient = Color3.fromRGB(46, 30, 32),
		},
		Protectors = {
			Rim = Color3.fromRGB(110, 160, 230), -- cold blue
			RimBrightness = 6,
			FogColor = Color3.fromRGB(16, 36, 42), -- teal mist
			FogStart = 12,
			FogEnd = 120,
			ViewportLight = Color3.fromRGB(150, 190, 240),
			ViewportAmbient = Color3.fromRGB(34, 40, 52),
		},
		RollList = {
			Rim = Color3.fromRGB(200, 205, 210),
			RimBrightness = 0, -- nobody's on the stand
			FogColor = Color3.fromRGB(14, 28, 32),
			FogStart = 12,
			FogEnd = 110,
			ViewportLight = Color3.fromRGB(200, 205, 210),
			ViewportAmbient = Color3.fromRGB(40, 40, 44),
		},
	},
	-- The night in ShopScene (not in LoadoutScene): Lighting's properties, and a
	-- starry Sky in place of the map's.
	Night = {
		Lighting = {
			ClockTime = 0,
			Brightness = 0.8, -- the moon
			Ambient = Color3.fromRGB(30, 50, 55),
			OutdoorAmbient = Color3.fromRGB(38, 62, 68),
			ExposureCompensation = 0,
		} :: { [string]: any },
		StarCount = 5000,
		MoonSize = 0, -- MoonAngularSize; 0 = no moon
	},
	-- Without a scene the model is in a viewport, over the backdrop. These
	-- replace some of Preview for it.
	StageViewport = {
		ShowPlatform = false,
		SpinSpeed = 0, -- stands still unless dragged
		LightDirection = Vector3.new(0.55, -0.35, 1), -- seen from the camera: from behind, right
		CameraMargin = 0.02,
		ModelHeightFraction = 0.78, -- of the view: 0.68 of the screen
		ViewTop = 0.1, -- shares of the screen's height
		ViewBottom = 0.97,
	},

	-- 4. The right side.
	Info = {
		Right = 76, -- from the screen's right edge
		Width = 430,
		NameY = 84, -- the top of the name
		NameTextSize = 76,
		QuoteTextSize = 27,
		QuoteGap = 2,
		StatsGap = 22, -- from the quote to the first stat
		StatTextSize = 26,
		StatGap = 16, -- between stats
		AbilitiesGap = 22, -- from the last stat to ABILITIES
		HeadingTextSize = 32,
		AbilitySize = 94, -- the stamp ring; smaller if they wouldn't all fit
		AbilityGap = 18,
		AbilityTextGap = 20, -- from the ring to the text
		AbilityNameTextSize = 30,
		AbilityShortTextSize = 22,
		AbilityLetterTextSize = 40,
		AbilityRingColor = Color3.fromRGB(226, 220, 208),
		AbilityHoverColor = Color3.fromRGB(255, 253, 246),
		-- Behind it, like the sides of the survivor loadout menu: the grime
		-- texture as it is, mirrored so it's thickest at the screen's edge, over
		-- plain black. Both fade out towards the model.
		GrimeColor = Color3.fromRGB(255, 255, 255), -- white = untinted
		GrimeTransparency = 0.05,
		GrimeWidth = 680, -- from the right edge
		GrimeFade = 0.25, -- share of its width that fades out, on its inner side
		GrimeHeight = 1.12, -- share of the screen's height, past the edges
		ShadeColor = Color3.fromRGB(0, 0, 0),
		ShadeTransparency = 0.28, -- 1 = none
		ShadeWidth = 580,
		ShadeFade = 0.12, -- solid behind all of the text, gone soon after
	},
	-- One solid bar per stat.
	StatBars = {
		Height = 12,
		Color = Color3.fromRGB(226, 220, 208),
		TrackColor = Color3.fromRGB(44, 42, 43),
		Full = { Health = 400, WalkSpeed = 20, SprintSpeed = 30, Stamina = 150 }, -- a full bar
	},

	-- 5. The status line at the bottom right.
	Status = {
		Bottom = 44, -- from the screen's bottom to the bottom of the hint under it
		TextSize = 46,
		HintTextSize = 23,
		HintGap = 3,
		RollTextSize = 27, -- the counts in the ROLL LIST tab
		Owned = Color3.fromRGB(226, 220, 208),
		Price = Color3.fromRGB(226, 220, 208),
		CantAfford = Color3.fromRGB(150, 60, 60),
		Hint = Color3.fromRGB(150, 145, 138),
		Hover = Color3.fromRGB(255, 253, 246),
	},

	-- 6. The money and < BACK.
	Money = { Top = 22, Right = 76, TextSize = 44, Width = 360 },
	Back = { Left = 34, Bottom = 8, TextSize = 32, Width = 200, Height = 42 },
	Message = { TextSize = 26, Y = 60 }, -- why something failed, at the top in the middle

	-- 7. The ROLL LIST tab, inside the same panel.
	RollList = {
		HeadingTextSize = 26,
		HeadingGap = 10, -- under a heading
		PortraitSize = 96,
		PortraitGap = 24,
		NameTextSize = 18,
		NameGap = 8,
		SectionGap = 24,
		EmptyRing = Color3.fromRGB(70, 67, 64), -- the free places
		Dim = Color3.fromRGB(105, 102, 98), -- owned but not in the list
		NoteTextSize = 20,
	},

	-- /scene shop: a placeholder ShopScene to try it out, a clearing in a night
	-- forest (server/ForestScene). Positions are studs from Origin, high above
	-- the map and away from /scene's room. The camera looks towards -Z.
	Scene = {
		Origin = Vector3.new(500, 800, 0),
		Seed = 7, -- another number = other bumps, tilts and far trees
		Camera = { Position = Vector3.new(0, 5.2, 19), LookAt = Vector3.new(0, 5.2, 0) },
		CameraFieldOfView = 40,
		Stand = { Position = Vector3.new(0, 0.08, 0), Facing = Vector3.new(2, 0, 10) },

		Grass = { Material = Enum.Material.Grass, Color = Color3.fromRGB(34, 72, 56) },
		Dirt = { Material = Enum.Material.Ground, Color = Color3.fromRGB(58, 50, 44) },
		Bark = { Material = Enum.Material.Wood, Color = Color3.fromRGB(52, 44, 40) },
		Leaves = { Material = Enum.Material.Grass, Color = Color3.fromRGB(20, 56, 48) },
		Rock = { Material = Enum.Material.Slate, Color = Color3.fromRGB(66, 76, 80) },

		GroundSize = 260,
		-- Flat dirt, a little above the grass; the stand is on the first one.
		DirtPatches = {
			{ Position = Vector3.new(0, 0, 0), Size = Vector2.new(9, 8), Turn = 12 },
			{ Position = Vector3.new(2.5, 0, -4), Size = Vector2.new(7, 8), Turn = 50 },
			{ Position = Vector3.new(-3, 0, 5), Size = Vector2.new(7, 6), Turn = 35 },
			{ Position = Vector3.new(5, 0, -12), Size = Vector2.new(6, 9), Turn = -24 },
		},
		-- Low tilted slabs around the clearing.
		Bumps = { Count = 30, From = 13, To = 85, Height = 1.6, Tilt = 6 },
		-- The big trees: Position, Height to the top, Girth of the trunk (studs).
		Trees = {
			{ Position = Vector3.new(-8.5, 0, -19), Height = 25, Girth = 3.8 },
			{ Position = Vector3.new(9.5, 0, -23), Height = 27, Girth = 4 },
			{ Position = Vector3.new(-15, 0, -7), Height = 24, Girth = 3.4 },
			{ Position = Vector3.new(16, 0, -9), Height = 25, Girth = 3.8 },
			{ Position = Vector3.new(-25, 0, -22), Height = 28, Girth = 4.6 },
			{ Position = Vector3.new(27, 0, -25), Height = 28, Girth = 4.4 },
			{ Position = Vector3.new(-23, 0, 4), Height = 25, Girth = 4 },
			{ Position = Vector3.new(24, 0, 3), Height = 25, Girth = 3.8 },
		},
		-- Simpler ones further back, half in the fog.
		FarTrees = { Count = 32, From = 45, To = 100, MinHeight = 14, MaxHeight = 24 },
		Rocks = {
			{ Position = Vector3.new(-4.6, 0, -7), Size = Vector3.new(2.6, 1.8, 2.2) },
			{ Position = Vector3.new(-6.4, 0, -5.6), Size = Vector3.new(1.5, 1, 1.4) },
			{ Position = Vector3.new(5.4, 0, -6), Size = Vector3.new(3, 2.2, 2.4) },
			{ Position = Vector3.new(4.2, 0, -14), Size = Vector3.new(2, 1.4, 1.8) },
			{ Position = Vector3.new(-11, 0, 1), Size = Vector3.new(3.4, 2.4, 3) },
			{ Position = Vector3.new(11, 0, 0), Size = Vector3.new(2.6, 1.6, 2.8) },
		},
		-- Small lanterns on posts.
		Lanterns = { Vector3.new(-5, 0, -14), Vector3.new(6, 0, -18) },
		Lantern = {
			PostHeight = 2.4,
			Pane = Color3.fromRGB(150, 190, 205),
			PaneMaterial = Enum.Material.Neon,
			LightColor = Color3.fromRGB(130, 190, 220),
			Brightness = 1.6,
			Range = 15,
		},
	},

	-- The armory's and the fallback preview's viewport.
	Preview = {
		FieldOfView = 16, -- lower = flatter, with a little more room for the model
		ModelHeightFraction = 0.9,
		CameraMargin = 0.06, -- kept free above and beside the model, as a share of the view
		CameraHeight = 0.7, -- x the model's height above its feet (0.7 = chest)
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

	-- The button on the left of the screen.
	OpenButton = {
		Text = "SHOP",
		ShowKey = true, -- adds "[B]" when playing with a keyboard
		Size = Vector2.new(112, 46),
		Position = UDim2.new(0, 14, 0.4, 0),
		TextSize = 21,
	},

	-- Everything that moves, in the shop and the armory. Times in seconds,
	-- distances in pixels of the canvas.
	Motion = {
		TintTime = 0.45, -- the role colours following the tab

		-- Opening the shop.
		BackgroundFadeTime = 0.25,
		PanelSlide = 110, -- the panel and the right side come in from their sides this far
		PanelSlideTime = 0.4,
		PanelSlideStyle = Enum.EasingStyle.Quart, -- Out

		-- Stat bars fill from 0 and their numbers count up, on every selection.
		StatFillTime = 0.45,
		StatFillStyle = Enum.EasingStyle.Quart, -- Out
		StatStagger = 0.06, -- from one bar to the next

		-- On a tab switch the rows slide in from the left, one after another.
		RowSlide = 46,
		RowSlideTime = 0.3,
		RowSlideStyle = Enum.EasingStyle.Quart, -- Out
		RowStagger = 0.045,

		-- The armory's model fades in and rises a little whenever it changes.
		ModelFadeTime = 0.35,
		ModelRise = 16,

		InfoFadeTime = 0.25, -- the right side's contents, on a selection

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
		Titles = { Protectors = "SAVIORS", Hunters = "HUNTERS", RollList = "ROLL LIST" },
		Subtitles = {
			Protectors = "— pick one to view",
			Hunters = "— pick one to view",
			RollList = "— click one to add or remove",
		},
		Owned = "OWNED",
		InRollList = "OWNED · IN ROLL LIST",
		NoModel = "NO MODEL",
		Abilities = "ABILITIES",
		Stats = { Health = "Health", WalkSpeed = "Walk Speed", SprintSpeed = "Sprint Speed", Stamina = "Stamina" },
		HintBuy = "click the row to buy",
		HintCantAfford = "not enough money",
		HintAdd = "click to add to roll list",
		HintRemove = "click to remove from roll list",
		ConfirmBuy = "Buy %s for %s?", -- the name, the price
		Back = "< BACK",
		-- The ROLL LIST tab.
		RollHeading = "%s  %d / %d", -- SAVIORS  2 / 4
		RollOwned = "OWNED, NOT IN THE LIST",
		RollNoneOwned = "Everything you own is in the list.",
		RollStatus = "SAVIORS %d / %d  ·  HUNTERS %d / %d",
		RollNote = "Each round you're one of these at random. With only one, you always get it.",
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
