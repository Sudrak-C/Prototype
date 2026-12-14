--!strict
-- HUD look and feel. All icon image IDs live here ("rbxassetid://123" or ""
-- for a blank icon).

local UiConfig = {
	-- 9-slice frame for panels and bars: a white/light torn-edge (ink) shape
	-- on a transparent background, tinted at runtime. "" = clean flat panels
	-- with a thin outline.
	FrameImageId = "",
	-- Tiling grunge texture laid subtly over panels. "" = none.
	GrungeTextureId = "",

	Frame = {
		SliceCenter = Rect.new(32, 32, 96, 96), -- the stretchable middle of the frame image, in its pixels
		SliceScale = 0.35, -- how large the torn border is drawn (1 = image pixels)
		OutlineWidth = 2, -- outlined panels draw the frame again in white this much bigger
		Inset = 3, -- bars/overlays stay this far inside the torn edge
	},

	Grunge = {
		Color = Color3.new(0, 0, 0),
		Transparency = 0.82, -- higher = subtler
		TileSize = 128,
	},

	Icons = {
		Abilities = { -- keyed by ability Name
			Pounce = "",
			Frenzy = "",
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
		Health = Color3.fromRGB(128, 34, 34), -- muted red
		HealthBack = Color3.fromRGB(38, 16, 16),
		Stamina = Color3.fromRGB(190, 184, 170),
		StaminaExhausted = Color3.fromRGB(95, 70, 60),
		StaminaBack = Color3.fromRGB(30, 30, 28),
		OverloadFill = Color3.fromRGB(150, 112, 50),
		OverloadActive = Color3.fromRGB(150, 40, 36),
		Deceased = Color3.fromRGB(120, 40, 36),
		Roles = {
			Protector = Color3.fromRGB(122, 150, 168),
			Survivor = Color3.fromRGB(188, 160, 96),
			Hunter = Color3.fromRGB(160, 62, 56),
		},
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
			FlickerChance = 0.1, -- per re-randomisation, scaled by intensity
			FlickerTransparency = 0.45, -- label transparency during a flicker (stays readable)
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
