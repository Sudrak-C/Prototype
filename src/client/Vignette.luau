--!strict
-- Darkens your own screen edges while one of your abilities' buffs is active.
-- An ability gets this with a `Vignette` table (see WendigoConfig.Frenzy); its
-- buff must use the ability's Name as id. Other players never see it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Registry = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CharacterRegistry"))

type Layer = { set: (shown: boolean) -> () }

local Vignette = {}

local gui: ScreenGui
local layers: { [any]: Layer } = {} -- by Vignette table
local shown: any = nil

local function fade(object: GuiObject, property: string, value: number, seconds: number)
	TweenService:Create(object, TweenInfo.new(seconds, Enum.EasingStyle.Sine), { [property] = value }):Play()
end

local function makeImage(settings: any): Layer
	local image = Instance.new("ImageLabel")
	image.Size = UDim2.fromScale(1, 1)
	image.BackgroundTransparency = 1
	image.Image = settings.Image
	image.ImageColor3 = settings.ImageColor
	image.ImageTransparency = 1
	image.Parent = gui
	return {
		set = function(on)
			fade(
				image,
				"ImageTransparency",
				if on then 1 - settings.ImageOpacity else 1,
				if on then settings.FadeIn else settings.FadeOut
			)
		end,
	}
end

-- Placeholder: four soft edges.
local function makeEdges(settings: any): Layer
	local size = settings.EdgeSize
	local sides = {
		{ position = UDim2.fromScale(0, 0), size = UDim2.fromScale(size, 1), rotation = 0 }, -- left
		{ position = UDim2.fromScale(1 - size, 0), size = UDim2.fromScale(size, 1), rotation = 180 }, -- right
		{ position = UDim2.fromScale(0, 0), size = UDim2.fromScale(1, size), rotation = 90 }, -- top
		{ position = UDim2.fromScale(0, 1 - size), size = UDim2.fromScale(1, size), rotation = 270 }, -- bottom
	}
	local frames: { Frame } = {}
	for _, side in sides do
		local frame = Instance.new("Frame")
		frame.Position = side.position
		frame.Size = side.size
		frame.BackgroundColor3 = settings.EdgeColor
		frame.BackgroundTransparency = 1
		frame.BorderSizePixel = 0
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = side.rotation
		gradient.Transparency = NumberSequence.new(0, 1) -- solid at the screen edge
		gradient.Parent = frame
		frame.Parent = gui
		table.insert(frames, frame)
	end
	-- Two edges overlap in each corner; together they make EdgeOpacity.
	local opacity = 1 - math.sqrt(1 - math.clamp(settings.EdgeOpacity, 0, 1))
	return {
		set = function(on)
			for _, frame in frames do
				fade(
					frame,
					"BackgroundTransparency",
					if on then 1 - opacity else 1,
					if on then settings.FadeIn else settings.FadeOut
				)
			end
		end,
	}
end

-- The vignette that should be showing right now, if any.
local function wanted(): any
	local player = Players.LocalPlayer
	local char = player.Character
	if not char then
		return nil
	end
	for _, ability in Registry.get(player:GetAttribute("Character")).Abilities :: any do
		if ability.Vignette and char:GetAttribute("Active_" .. ability.Name) == true then
			return ability.Vignette
		end
	end
	return nil
end

local function update()
	local settings = wanted()
	if settings == shown then
		return
	end
	if shown then
		layers[shown].set(false)
	end
	shown = settings
	if settings then
		if not layers[settings] then
			layers[settings] = if settings.Image ~= "" then makeImage(settings) else makeEdges(settings)
		end
		layers[settings].set(true)
	end
end

function Vignette.init()
	local player = Players.LocalPlayer
	gui = Instance.new("ScreenGui")
	gui.Name = "Vignette"
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.ResetOnSpawn = false
	gui.DisplayOrder = -10 -- behind the HUD
	gui.Parent = player:WaitForChild("PlayerGui")

	local function watch(char: Model)
		char.AttributeChanged:Connect(update)
		update()
	end
	player.CharacterAdded:Connect(watch)
	player.CharacterRemoving:Connect(function()
		task.defer(update)
	end)
	if player.Character then
		watch(player.Character)
	end
end

return Vignette
