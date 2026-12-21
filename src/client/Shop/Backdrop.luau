--!strict
-- The full-screen backdrop behind the shop and the armory: near-black, a faint
-- role tint, the smoke texture and a heavy vignette. Flat colours only, no glow.
-- Keeps clicks from reaching the game. Settings in ShopUiConfig.Background.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Ui = require(Shared:WaitForChild("ShopUiConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local Motion = require(script.Parent.Motion)
local Tint = require(script.Parent.Tint)

export type Backdrop = {
	gui: ScreenGui,
	fadeIn: (seconds: number) -> (),
	destroy: () -> (),
}

local Backdrop = {}

local BLACK = Color3.new(0, 0, 0)
local WHITE = Color3.new(1, 1, 1)

local random = Random.new()

-- The colours follow `tint`. With `world` (a scene in the world behind it) only
-- a lighter vignette is drawn, so the world shows through (Background.World*).
function Backdrop.new(name: string, order: number, tint: Tint.Tint, world: boolean?): Backdrop
	local settings = Ui.Background
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = order
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local back = Rough.new("TextButton", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = WHITE, -- the gradient's colours
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
		Selectable = false,
		Modal = true, -- frees the mouse in first person
	}, gui)
	if world then
		back.BackgroundTransparency = 1
	end
	Rough.new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(settings.TopColor, settings.BottomColor),
	}, back)

	if not world then
		-- The role tint, a little stronger towards the bottom.
		local wash = Rough.new("Frame", {
			Size = UDim2.fromScale(1, 1),
			BorderSizePixel = 0,
			ZIndex = 1,
		}, back)
		tint.bind(wash, "BackgroundColor3")
		Rough.new("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new(1 - settings.TintTopOpacity, 1 - settings.TintOpacity),
		}, wash)

		local image = if settings.SmokeImage ~= "" then settings.SmokeImage else UiConfig.GrungeTextureId
		if image ~= "" then
			local camera = workspace.CurrentCamera
			local screen = if camera then camera.ViewportSize else UiConfig.Scale.ReferenceSize
			local side = math.max(screen.X, screen.Y) * settings.SmokeScale
			local smoke = Rough.new("ImageLabel", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(random:NextNumber(0.4, 0.6), random:NextNumber(0.4, 0.6)),
				Size = UDim2.fromOffset(side, side),
				Rotation = random:NextNumber(0, 360),
				BackgroundTransparency = 1,
				Image = image,
				ImageTransparency = 1 - settings.SmokeOpacity,
				ZIndex = 2,
			}, back)
			tint.bind(smoke, "ImageColor3", function(color)
				return WHITE:Lerp(color, settings.SmokeTint)
			end)
		end
	end

	-- Dark edges: every layer darkens both pairs of sides once more.
	local size = math.clamp(if world then settings.WorldVignetteSize else settings.VignetteSize, 0.01, 0.49)
	local opacity = if world then settings.WorldVignetteOpacity else settings.VignetteOpacity
	local edges = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(size, 1),
		NumberSequenceKeypoint.new(1 - size, 1),
		NumberSequenceKeypoint.new(1, 0),
	})
	for _ = 1, math.max(if world then settings.WorldVignetteLayers else settings.VignetteLayers, 0) do
		for _, rotation in { 0, 90 } do
			local layer = Rough.new("Frame", {
				Size = UDim2.fromScale(1, 1),
				BackgroundColor3 = BLACK,
				BackgroundTransparency = 1 - opacity,
				BorderSizePixel = 0,
				ZIndex = 3,
			}, back)
			Rough.new("UIGradient", { Rotation = rotation, Transparency = edges }, layer)
		end
	end

	return {
		gui = gui,
		fadeIn = function(seconds)
			Motion.fadeIn(back, seconds)
		end,
		destroy = function()
			gui:Destroy()
		end,
	}
end

return Backdrop
