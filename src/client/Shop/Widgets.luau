--!strict
-- Building blocks of the shop: the uploaded border and brush textures,
-- panels, buttons and lists.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Ui = require(Shared:WaitForChild("ShopUiConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local Sounds = require(script.Parent.Sounds)

local C = Ui.Colors

export type ButtonLook = { text: string, fill: Color3, color: Color3, enabled: boolean }

export type Button = {
	frame: TextButton,
	label: TextLabel,
	set: (look: ButtonLook) -> (),
}

local Widgets = {}

-- Layers inside a box.
Widgets.Z = { Brush = 1, Border = 2, Content = 3 }

local BORDER_SCALE = "BorderScale"
local SLICE_SCALE = "SliceScale"

-- 9-slice borders keep their thickness when a UIScale shrinks the box, so on
-- small screens they are thinned here. Call when the gui's scale changes.
function Widgets.setScale(gui: ScreenGui, scale: number)
	local factor = math.min(scale, 1)
	gui:SetAttribute(BORDER_SCALE, factor)
	for _, object in gui:GetDescendants() do
		local base = object:GetAttribute(SLICE_SCALE)
		if base and object:IsA("ImageLabel") then
			object.SliceScale = math.max(base * factor, 0.01)
		end
	end
end

-- One of ShopUiConfig.Textures, filling `parent`.
function Widgets.texture(parent: Instance, kind: string, color: Color3, z: number): ImageLabel
	local texture = Ui.Textures[kind]
	local bleed = texture.Bleed
	local gui = parent:FindFirstAncestorOfClass("ScreenGui")
	local factor = (gui and gui:GetAttribute(BORDER_SCALE) :: number?) or 1
	local image = Rough.new("ImageLabel", {
		Name = kind,
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(-bleed, -bleed),
		Size = UDim2.new(1, bleed * 2, 1, bleed * 2),
		Image = texture.Image,
		ImageColor3 = color,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = texture.SliceCenter,
		SliceScale = math.max(texture.SliceScale * factor, 0.01),
		ZIndex = z,
	}, parent)
	image:SetAttribute(SLICE_SCALE, texture.SliceScale)
	return image
end

function Widgets.text(parent: Instance, text: string, size: number, color: Color3?): TextLabel
	local label = Rough.text(parent, text, size, color)
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.ZIndex = Widgets.Z.Content
	return label
end

-- A heavy-bordered box.
function Widgets.panel(parent: Instance, position: UDim2, size: UDim2, fill: Color3, transparency: number): Frame
	local frame = Rough.new("Frame", {
		Position = position,
		Size = size,
		BackgroundColor3 = fill,
		BackgroundTransparency = transparency,
		BorderSizePixel = 0,
		ZIndex = Widgets.Z.Content,
	}, parent)
	Widgets.texture(frame, "Heavy", C.Border, Widgets.Z.Border)
	return frame
end

-- A blank square until there's an image.
function Widgets.icon(parent: Instance, image: string, size: number, x: number): ImageLabel
	return Rough.new("ImageLabel", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, x, 0.5, 0),
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = UiConfig.Colors.PanelLight,
		BorderSizePixel = 0,
		Image = image,
		ScaleType = Enum.ScaleType.Crop,
		ZIndex = Widgets.Z.Content,
	}, parent)
end

-- An empty clickable box with hover and click sounds.
function Widgets.clickable(parent: Instance, position: UDim2, size: UDim2, fill: Color3, onClick: () -> ()): TextButton
	local frame = Rough.new("TextButton", {
		Position = position,
		Size = size,
		BackgroundColor3 = fill,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
		ZIndex = Widgets.Z.Content,
	}, parent)
	frame.MouseEnter:Connect(function()
		Sounds.play("Hover")
	end)
	frame.Activated:Connect(onClick)
	return frame
end

-- The border turns red while the mouse is over the box.
function Widgets.hoverBorder(frame: TextButton, normal: Color3): ImageLabel
	local border = Widgets.texture(frame, "Double", normal, Widgets.Z.Border)
	frame.MouseEnter:Connect(function()
		border.ImageColor3 = C.BorderHover
	end)
	frame.MouseLeave:Connect(function()
		border.ImageColor3 = normal
	end)
	return border
end

function Widgets.button(
	parent: Instance,
	position: UDim2,
	size: UDim2,
	textSize: number,
	look: ButtonLook,
	onClick: () -> ()
): Button
	local frame = Widgets.clickable(parent, position, size, look.fill, onClick)
	local border = Widgets.texture(frame, "Double", C.Border, Widgets.Z.Border)
	local label = Widgets.text(frame, look.text, textSize, look.color)

	local enabled = true
	local hovered = false
	local function paint()
		border.ImageColor3 = if not enabled then C.BorderDim elseif hovered then C.BorderHover else C.Border
	end
	frame.MouseEnter:Connect(function()
		hovered = true
		paint()
	end)
	frame.MouseLeave:Connect(function()
		hovered = false
		paint()
	end)

	local function set(new: ButtonLook)
		label.Text = new.text
		label.TextColor3 = new.color
		frame.BackgroundColor3 = new.fill
		enabled = new.enabled
		paint()
	end
	set(look)
	return { frame = frame, label = label, set = set }
end

-- A scrolling area. `setHeight` says how tall its contents are.
function Widgets.scroller(parent: Instance, position: Vector2, size: Vector2): (ScrollingFrame, (height: number) -> ())
	local frame = Rough.new("ScrollingFrame", {
		Position = UDim2.fromOffset(position.X, position.Y),
		Size = UDim2.fromOffset(size.X, size.Y),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = C.BorderDim,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		CanvasSize = UDim2.new(),
		ZIndex = Widgets.Z.Content,
	}, parent)
	return frame, function(height)
		-- As a share of the frame, so a UIScale can't throw it off.
		frame.CanvasSize = UDim2.fromScale(0, if height > size.Y then height / size.Y else 0)
	end
end

-- 18682 -> "$18,682"
function Widgets.money(amount: number): string
	local digits = string.format("%d", amount)
	local grouped = string.gsub(string.reverse(digits), "(%d%d%d)", "%1,")
	return "$" .. (string.gsub(string.reverse(grouped), "^,", ""))
end

-- 1000 -> "$1000"
function Widgets.price(amount: number): string
	return string.format("$%d", amount)
end

return Widgets
