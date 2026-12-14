--!strict
-- HUD look and feel. All icon image IDs live here ("rbxassetid://123" or ""
-- for a blank icon).

local UiConfig = {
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

	Overload = {
		ShowThreshold = 40, -- bar fades in once the Hunter's meter passes this
		FadeTime = 0.4,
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
