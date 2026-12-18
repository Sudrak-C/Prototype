--!strict
-- An item's icon in a square: its picture (ArmoryConfig Icon), or until it has
-- one, a dim box with the item's first letter in the survivor accent.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("ArmoryConfig"))
local Ui = require(Shared:WaitForChild("ArmoryUiConfig"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local Widgets = require(script.Parent.Parent.Shop.Widgets)

local C = Ui.Colors

export type Icon = {
	frame: Frame,
	set: (item: Config.Item?) -> (), -- nil hides it
}

local Icon = {}

function Icon.new(parent: Instance): Icon
	local frame = Rough.new("Frame", {
		Name = "Icon",
		BackgroundColor3 = C.IconBack,
		BorderSizePixel = 0,
		ZIndex = Widgets.Z.Content,
	}, parent)
	local border = Widgets.texture(frame, "Double", C.IconBorder, Widgets.Z.Border)
	local picture = Rough.new("ImageLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = Widgets.Z.Content,
	}, frame)
	local letter = Widgets.text(frame, "", 20, Ui.Accent)
	letter.AnchorPoint = Vector2.new(0.5, 0.5)
	letter.Position = UDim2.fromScale(0.5, 0.52)
	letter.Size = UDim2.fromScale(0.62, 0.62)
	letter.TextScaled = true
	letter.FontFace = Font.new(letter.FontFace.Family, Enum.FontWeight.Bold)

	return {
		frame = frame,
		set = function(item)
			frame.Visible = item ~= nil
			if not item then
				return
			end
			local hasPicture = item.Icon ~= ""
			picture.Image = item.Icon
			picture.Visible = hasPicture
			letter.Visible = not hasPicture
			letter.Text = string.upper(string.sub(item.Name, 1, 1))
			-- A picture brings its own look; the placeholder keeps the box.
			frame.BackgroundTransparency = if hasPicture then 1 else 0
			border.Visible = not hasPicture
		end,
	}
end

return Icon
