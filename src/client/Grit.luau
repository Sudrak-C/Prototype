--!strict
-- The dirty dark background of the roll screen and the results: a flat dark
-- colour over the game, smoke, the dark grime that is heavy at the edges, and a
-- vignette. All flat textures and gradients, nothing glows.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiConfig"))
local Rough = require(script.Parent.Hud.Rough)

export type Settings = {
	Color: Color3,
	Opacity: number, -- of that colour, over the game
	SmokeOpacity: number,
	SmokeScale: number, -- x the screen's width
	GrimeTransparency: number,
	VignetteOpacity: number, -- black at the very edges
	VignetteSize: number, -- how far in it reaches, as a share of the screen
}

local Grit = {}

local BLACK = Color3.new(0, 0, 0)

local random = Random.new()

-- Covers all of `parent`, and is under anything there with a ZIndex above 1.
-- Keeps the mouse from the game if `active`.
function Grit.background(parent: Instance, settings: Settings, active: boolean): Frame
	local base = Rough.new("Frame", {
		Name = "Background",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = settings.Color,
		BackgroundTransparency = 1 - settings.Opacity,
		BorderSizePixel = 0,
		Active = active,
		ZIndex = 1,
	}, parent)

	local smoke = Rough.new("ImageLabel", {
		Name = "Smoke",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(random:NextNumber(0.4, 0.6), random:NextNumber(0.4, 0.6)),
		Size = UDim2.fromScale(settings.SmokeScale, settings.SmokeScale),
		Rotation = random:NextNumber(0, 360),
		BackgroundTransparency = 1,
		Image = UiConfig.GrungeTextureId,
		ImageTransparency = 1 - settings.SmokeOpacity,
		ZIndex = 1,
	}, base)
	Rough.new("UIAspectRatioConstraint", { AspectRatio = 1, DominantAxis = Enum.DominantAxis.Width }, smoke)

	Rough.new("ImageLabel", {
		Name = "Grime",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Image = UiConfig.GrimeTextureId,
		ImageTransparency = settings.GrimeTransparency,
		ScaleType = Enum.ScaleType.Stretch,
		ZIndex = 2,
	}, base)

	local size = math.clamp(settings.VignetteSize, 0.01, 0.49)
	for _, rotation in { 0, 90 } do
		local edges = Rough.new("Frame", {
			Name = "Vignette",
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = BLACK,
			BackgroundTransparency = 1 - settings.VignetteOpacity,
			BorderSizePixel = 0,
			ZIndex = 3,
		}, base)
		Rough.new("UIGradient", {
			Rotation = rotation,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(size, 1),
				NumberSequenceKeypoint.new(1 - size, 1),
				NumberSequenceKeypoint.new(1, 0),
			}),
		}, edges)
	end
	return base
end

return Grit
