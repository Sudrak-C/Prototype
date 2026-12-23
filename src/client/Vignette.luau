--!strict
-- Colours your own screen edges while one of your abilities' buffs is active.
-- An ability gets this with a `Vignette` table (see WendigoConfig.Frenzy); its
-- buff must use the ability's Name as id. The Survivor's items have theirs in
-- SurvivorUiConfig.BuffVignettes, by buff id. flash() shows one once.
-- Other players never see it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Registry = require(Shared:WaitForChild("CharacterRegistry"))
local SurvivorUi = require(Shared:WaitForChild("SurvivorUiConfig"))

type Layer = { set: (shown: boolean) -> () }

local Vignette = {}

local gui: ScreenGui
local layers: { [any]: Layer } = {} -- by Vignette table
local shown: any = nil
local flashes: { [any]: number } = {} -- by Vignette table: how many so far

-- Fades `objects` in to `opacity` and out again. With a Pulse it breathes in between.
local function fader(objects: { GuiObject }, property: string, opacity: number, settings: any): Layer
	local turn = 0
	local running: { Tween } = {}
	local function tween(info: TweenInfo, transparency: number)
		for _, old in running do
			old:Cancel()
		end
		table.clear(running)
		for _, object in objects do
			local new = TweenService:Create(object, info, { [property] = transparency })
			table.insert(running, new)
			new:Play()
		end
	end
	return {
		set = function(on)
			turn += 1
			local mine = turn
			local seconds = if on then settings.FadeIn else settings.FadeOut
			tween(TweenInfo.new(seconds, Enum.EasingStyle.Sine), if on then 1 - opacity else 1)
			local pulse = settings.Pulse
			if on and pulse then
				task.delay(seconds, function()
					if turn == mine then
						local info =
							TweenInfo.new(pulse.Seconds / 2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
						tween(info, 1 - opacity * (1 - pulse.Depth))
					end
				end)
			end
		end,
	}
end

local function makeImage(settings: any): Layer
	local image = Instance.new("ImageLabel")
	image.Size = UDim2.fromScale(1, 1)
	image.BackgroundTransparency = 1
	image.Image = settings.Image
	image.ImageColor3 = settings.ImageColor
	image.ImageTransparency = 1
	image.Parent = gui
	return fader({ image }, "ImageTransparency", settings.ImageOpacity, settings)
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
	local frames: { GuiObject } = {}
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
	return fader(frames, "BackgroundTransparency", opacity, settings)
end

local function layerOf(settings: any): Layer
	local layer = layers[settings]
	if not layer then
		layer = if settings.Image ~= "" then makeImage(settings) else makeEdges(settings)
		layers[settings] = layer
	end
	return layer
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
	for id, settings in SurvivorUi.BuffVignettes do
		if char:GetAttribute("Active_" .. id) == true then
			return settings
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
		layerOf(settings).set(true)
	end
end

-- Shows a vignette once: FadeIn, Hold, FadeOut. Works over one that's on.
function Vignette.flash(settings: any)
	local layer = layerOf(settings)
	local count = (flashes[settings] or 0) + 1
	flashes[settings] = count
	layer.set(true)
	task.delay(settings.FadeIn + (settings.Hold or 0), function()
		if flashes[settings] == count then
			layer.set(false)
		end
	end)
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
