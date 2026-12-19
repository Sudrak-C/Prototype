--!strict
-- HUD look and feel. All icon image IDs live here ("rbxassetid://123" or ""
-- for a blank icon).

local UiConfig = {
	-- The guis besides the HUD itself that are hidden while a full-screen menu
	-- (the shop, the survivor loadout) is open, by name in PlayerGui. Put back on
	-- close, unless they were off already. (MenuChrome; SpeedReadout sees to itself.)
	HiddenInMenus = {
		"ShopButton", -- SHOP [B]
		"CameraLock", -- the crosshair and the touch lock button
		"Vignette", -- dark screen edges of abilities
		"SoundWave", -- Siren Head's screen effects
	},

	-- Panel edge style: "blocky" (stepped jagged chips + rough segment
	-- outlines) or "smooth" (torn 9-slice frame image, or, with no image,
	-- clean flat panels with slightly rounded corners and a thin outline).
	-- Devs can switch live with /edges.
	EdgeStyle = "smooth",

	-- 9-slice frame for the smooth style: a white/light torn-edge (ink) shape
	-- on a transparent background, tinted at runtime. "" = clean flat fallback.
	FrameImageId = "",
	-- Texture shown as a large, randomly rotated/offset crop inside every
	-- large panel (cards, slots, portraits, bar backings). "" = none.
	-- Must be an Image asset id (not a Decal id).
	GrungeTextureId = "rbxassetid://79267713786011",
	-- Dark see-through grime, heavy at all four edges: over the background of the
	-- roll screen and the results (client/Grit).
	GrimeTextureId = "rbxassetid://107319694680539",

	Frame = {
		SliceCenter = Rect.new(32, 32, 96, 96), -- the stretchable middle of the frame image, in its pixels
		SliceScale = 0.35, -- how large the torn border is drawn (1 = image pixels)
		OutlineWidth = 2, -- outlined panels draw the frame again in white this much bigger
		Inset = 3, -- bars/overlays/texture stay this far inside the torn edge
		FlatCornerRadius = 3, -- smooth style without a frame image
	},

	Grunge = {
		Color = Color3.fromRGB(255, 255, 255), -- tint of the texture
		Opacity = 0.14, -- 0..1, keep low so text stays readable
		Scale = 2.6, -- texture size relative to the panel's longest side (bigger = larger crop)
		MinPanelSize = 18, -- panels smaller than this (e.g. key tags) get no texture
	},

	Icons = {
		Abilities = { -- keyed by ability Name
			Pounce = "",
			Frenzy = "",
			Headbutt = "",
			["Sonic Blast"] = "",
			["Deafening Cry"] = "",
			Parry = "",
		},
		Portrait = "", -- teammate card portrait
		Ammo = "",
	},

	Fonts = {
		Body = Enum.Font.Garamond,
		Timer = Enum.Font.Garamond,
	},

	Colors = {
		Panel = Color3.fromRGB(14, 14, 14),
		PanelLight = Color3.fromRGB(32, 31, 30), -- portraits / blank icons
		Text = Color3.fromRGB(226, 220, 208), -- off-white
		TextDim = Color3.fromRGB(140, 135, 128),
		Outline = Color3.fromRGB(226, 220, 208),
		OutlineDim = Color3.fromRGB(72, 69, 64), -- default thin outline of flat panels
		Health = Color3.fromRGB(205, 24, 30), -- vibrant red
		HealthBack = Color3.fromRGB(48, 10, 12),
		Stamina = Color3.fromRGB(190, 184, 170),
		StaminaExhausted = Color3.fromRGB(95, 70, 60),
		StaminaBack = Color3.fromRGB(30, 30, 28),
		OverloadFill = Color3.fromRGB(215, 62, 22), -- building up: hot red-orange
		OverloadActive = Color3.fromRGB(238, 18, 26), -- during Overload: vibrant red
		OverloadText = Color3.fromRGB(255, 246, 236),
		OverloadTextStroke = Color3.fromRGB(0, 0, 0),
		Deceased = Color3.fromRGB(170, 30, 34),
		Roles = {
			Protector = Color3.fromRGB(122, 150, 168),
			Survivor = Color3.fromRGB(188, 160, 96),
			Hunter = Color3.fromRGB(160, 62, 56),
		},
	},

	-- One accent per side, for small details in the shop and on the roll screen.
	-- Flat colours only.
	Accents = {
		HunterAccent = Color3.fromRGB(205, 24, 30), -- vibrant red, the same as Colors.Health
		SaviorAccent = Color3.fromRGB(70, 110, 150), -- muted steel blue
		SurvivorAccent = Color3.fromRGB(232, 226, 208), -- off-white
		NeutralAccent = Color3.fromRGB(232, 226, 208), -- the shop's ROLL LIST tab
	},

	PanelTransparency = 0.15,

	-- The HUD is laid out for this screen size and scaled to fit others.
	Scale = {
		ReferenceSize = Vector2.new(1280, 720),
		Min = 0.5,
		Max = 1.5,
	},
	TouchLift = 130, -- on touch-only devices, corner widgets move up this much (clear of thumbstick/jump)

	Timer = {
		Caption = "until extraction",
	},

	-- Timer + Overload sit at the very top. If the timer would overlap
	-- Roblox's top-left buttons (small phones), they drop below them.
	Top = {
		Margin = 4, -- screen pixels from the top edge
		Clearance = 6, -- screen pixels kept clear of Roblox's buttons
	},

	Overload = {
		ShowThreshold = 40, -- bar fades in once the Hunter's meter passes this
		FadeTime = 0.4,
		-- Unstable blocky edges. "Active" values apply during Overload.
		Glitch = {
			Speed = 10, -- edge re-randomisations per second
			ActiveSpeed = 22,
			Intensity = 0.45, -- 0..1: spike count/size and jitter
			ActiveIntensity = 1,
			Spikes = 18, -- max spikes on the bar edge
			MaxSpikeDepth = 5, -- pixels
			MaxSpikeLength = 14, -- pixels
			JitterPx = 2.5, -- max horizontal shake of the bar
		},
		-- OVERLOAD label: always fully opaque when shown, with a hard dark
		-- outline. Glitch events happen at most Rate times per second.
		Label = {
			TextSize = 36,
			StrokeThickness = 2.5,
			Rate = 3, -- glitch events per second (keep low: no strobing)
			BlinkChance = 0.3, -- chance an event hides the text for BlinkDuration
			BlinkDuration = 0.08,
			JitterPx = 3, -- max offset per event
			FlashChance = 0.35, -- chance an event flashes a colour until the next event
			FlashColors = {
				Color3.fromRGB(238, 18, 26),
				Color3.fromRGB(255, 255, 255),
			},
		},
	},

	TeamCards = {
		RefreshInterval = 0.25,
		-- Shown by /fakecards.
		Fake = {
			{ Name = "Ashgrove", Character = "The Rake", Role = "Protector", Health = 0.8 },
			{ Name = "Velloran", Character = "Default", Role = "Survivor", Health = 0.45 },
			{ Name = "Mirelle", Character = "Default", Role = "Survivor", Health = 1 },
			{ Name = "Cobb", Character = "The Rake", Role = "Protector", Health = 0 },
		},
	},
}

return UiConfig
