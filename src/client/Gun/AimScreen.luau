--!strict
-- What aiming does to the screen: soft dark corners, and a little less colour. Only on
-- this one, and nothing of it is left while they don't aim. GunConfig.Camera.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("GunConfig")).Camera
local VfxConfig = require(Shared:WaitForChild("VfxConfig"))

local AimScreen = {}

local gui: ScreenGui? = nil
local corners: { ImageLabel } = {}
local colour: ColorCorrectionEffect? = nil
local shown = 0

local function make(): ScreenGui
	local new = Instance.new("ScreenGui")
	new.Name = "AimCorners"
	new.ScreenInsets = Enum.ScreenInsets.None
	new.ResetOnSpawn = false
	new.DisplayOrder = -11 -- behind the HUD
	-- One soft ball in each corner, black.
	local texture = VfxConfig.Textures[Config.Corners.Texture]
	for _, at in { Vector2.new(0, 0), Vector2.new(1, 0), Vector2.new(0, 1), Vector2.new(1, 1) } do
		local image = Instance.new("ImageLabel")
		image.AnchorPoint = Vector2.new(0.5, 0.5)
		image.Position = UDim2.fromScale(at.X, at.Y)
		image.BackgroundTransparency = 1
		image.Image = if texture then texture.Id else ""
		image.ImageColor3 = Color3.new(0, 0, 0)
		image.Parent = new
		table.insert(corners, image)
	end
	new.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui = new
	return new
end

-- `share` = how far into aiming, 0 to 1.
function AimScreen.set(share: number)
	if share == 0 and shown == 0 then
		return
	end
	shown = share
	local on = share > 0
	if on or gui then
		local screen = gui or make()
		screen.Enabled = on
		if on then
			local texture = VfxConfig.Textures[Config.Corners.Texture]
			local size = Config.Corners.Size / (if texture then texture.Fill else 1) -- the picture has an empty margin
			for _, image in corners do
				image.Size = UDim2.fromScale(size, size)
				image.ImageTransparency = 1 - Config.Corners.Opacity * share
			end
		end
	end
	if on or colour then
		local effect = colour
		local camera = workspace.CurrentCamera
		if not effect or effect.Parent ~= camera then
			if effect then
				effect:Destroy()
			end
			effect = Instance.new("ColorCorrectionEffect")
			effect.Name = "AimColour"
			effect.Parent = camera
			colour = effect
		end
		effect.Enabled = on
		effect.Saturation = Config.Saturation * share
	end
end

return AimScreen
