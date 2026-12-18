--!strict
-- Building blocks of the shop and the armory: the uploaded border and brush
-- textures, panels, buttons and lists.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Ui = require(Shared:WaitForChild("ShopUiConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local Motion = require(script.Parent.Motion)
local Sounds = require(script.Parent.Sounds)
local Tint = require(script.Parent.Tint)

local C = Ui.Colors
local M = Ui.Motion

export type Texture = Ui.Texture

export type ButtonLook = {
	text: string,
	fill: Color3,
	color: Color3,
	enabled: boolean,
}

export type Button = {
	frame: TextButton,
	label: TextLabel,
	set: (look: ButtonLook) -> (),
}

local Widgets = {}

-- Layers inside a box. Back: the smoke and the role shading.
Widgets.Z = { Back = 0, Brush = 1, Border = 2, Content = 3 }

-- Inside a scroller: what's kept free on the left, because it would cut off
-- the borders there, and on the right for the scroll bar.
Widgets.EDGE = 4
Widgets.SCROLLBAR = 10

local BORDER_SCALE = "BorderScale"
local SLICE_SCALE = "SliceScale"
local LAYOUT_SCALE = "LayoutScale"

-- The accent colour of a tab.
function Widgets.accent(tab: string): Color3
	return (UiConfig.Accents :: any)[Ui.TabAccents[tab]]
end

-- A text size from ShopUiConfig.Layout, times its TextScale.
function Widgets.textSize(base: number): number
	return math.round(base * Ui.Layout.TextScale)
end

-- 9-slice borders keep their thickness when a UIScale shrinks the box, so on
-- small screens they are thinned here. Call when the gui's scale changes.
function Widgets.setScale(gui: ScreenGui, scale: number)
	local factor = math.min(scale, 1)
	gui:SetAttribute(BORDER_SCALE, factor)
	gui:SetAttribute(LAYOUT_SCALE, scale)
	for _, object in gui:GetDescendants() do
		local base = object:GetAttribute(SLICE_SCALE)
		if base and object:IsA("ImageLabel") then
			object.SliceScale = math.max(base * factor, 0.01)
		end
	end
end

-- One of ShopUiConfig.Textures, filling `parent`.
function Widgets.texture(parent: Instance, kind: string, color: Color3, z: number): ImageLabel
	return Widgets.textureFrom(parent, Ui.Textures[kind], kind, color, z)
end

-- Any 9-sliced texture described like ShopUiConfig.Textures, filling `parent`.
function Widgets.textureFrom(parent: Instance, texture: Texture, name: string, color: Color3, z: number): ImageLabel
	local kind = name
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
		ImageTransparency = 0,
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

-- The role tint coming in from all four edges of `frame` (ShopUiConfig.PanelShade).
local function shadeEdges(frame: GuiObject, tint: Tint.Tint, inset: number)
	local settings = Ui.PanelShade
	if settings.Opacity <= 0 then
		return
	end
	local size = math.clamp(settings.Size, 0.01, 0.5)
	local edge = 1 - settings.Opacity
	local fade = NumberSequence.new({
		NumberSequenceKeypoint.new(0, edge),
		NumberSequenceKeypoint.new(size, 1),
		NumberSequenceKeypoint.new(1 - size, 1),
		NumberSequenceKeypoint.new(1, edge),
	})
	for _, rotation in { 0, 90 } do
		local layer = Rough.new("Frame", {
			Name = "Shade",
			Position = UDim2.fromOffset(inset, inset),
			Size = UDim2.new(1, -inset * 2, 1, -inset * 2),
			BorderSizePixel = 0,
			ZIndex = Widgets.Z.Back,
		}, frame)
		tint.bind(layer, "BackgroundColor3")
		Rough.new("UIGradient", { Rotation = rotation, Transparency = fade }, layer)
	end
end

-- Grunge over the fill of `frame`, under everything else (ShopUiConfig.PanelSmoke).
-- Crop and Tile both stay inside the image's own box, so it never shows outside.
function Widgets.smoke(frame: GuiObject)
	local smoke = Ui.PanelSmoke
	if smoke.Image == "" then
		return
	end
	Rough.new("ImageLabel", {
		Name = "Smoke",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(smoke.Inset, smoke.Inset),
		Size = UDim2.new(1, -smoke.Inset * 2, 1, -smoke.Inset * 2),
		Image = smoke.Image,
		ImageColor3 = smoke.Color,
		ImageTransparency = smoke.Transparency,
		ScaleType = smoke.ScaleType,
		TileSize = UDim2.fromOffset(smoke.TileSize, smoke.TileSize),
		ZIndex = Widgets.Z.Back, -- below the border and the contents
	}, frame)
end

-- A heavy-bordered box: near-black, the smoke texture inside, and the role
-- tint creeping in from its edges when a `tint` is given.
function Widgets.panel(
	parent: Instance,
	position: UDim2,
	size: UDim2,
	fill: Color3,
	transparency: number,
	tint: Tint.Tint?
): Frame
	local frame = Rough.new("Frame", {
		Position = position,
		Size = size,
		BackgroundColor3 = fill,
		BackgroundTransparency = transparency,
		BorderSizePixel = 0,
		Active = true, -- keeps the mouse from what's behind it
		ZIndex = Widgets.Z.Content,
	}, parent)
	Widgets.smoke(frame)
	if tint then
		shadeEdges(frame, tint, Ui.PanelSmoke.Inset)
	end
	Widgets.texture(frame, "Heavy", C.Border, Widgets.Z.Border)
	return frame
end

-- The role tint across a row, strongest on the left (ShopUiConfig.RowShade).
function Widgets.rowShade(row: GuiObject, tint: Tint.Tint)
	local settings = Ui.RowShade
	if settings.Opacity <= 0 then
		return
	end
	local layer = Rough.new("Frame", {
		Name = "Shade",
		Size = UDim2.fromScale(1, 1),
		BorderSizePixel = 0,
		ZIndex = Widgets.Z.Back,
	}, row)
	tint.bind(layer, "BackgroundColor3")
	Rough.new("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1 - settings.Opacity),
			NumberSequenceKeypoint.new(math.clamp(settings.Reach, 0.01, 1), 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, layer)
end

-- A blank square until there's an image.
function Widgets.icon(parent: Instance, image: string, size: number, x: number): ImageLabel
	return Rough.new("ImageLabel", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, x, 0.5, 0),
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = C.IconBack,
		BorderSizePixel = 0,
		Image = image,
		ScaleType = Enum.ScaleType.Crop,
		ZIndex = Widgets.Z.Content,
	}, parent)
end

type Fill = { color: Color3, hovered: boolean }
local fills: { [GuiObject]: Fill } = setmetatable({}, { __mode = "k" }) :: any

local WHITE = Color3.new(1, 1, 1)

local function paintFill(frame: GuiObject, fill: Fill, seconds: number)
	local color = if fill.hovered then fill.color:Lerp(WHITE, M.HoverBrighten) else fill.color
	if seconds > 0 then
		Motion.tween(frame, seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, { BackgroundColor3 = color })
	else
		frame.BackgroundColor3 = color
	end
end

-- The fill of a clickable box. Use this rather than BackgroundColor3, which
-- is brightened while the mouse is over it.
function Widgets.setFill(frame: GuiObject, color: Color3)
	local fill = fills[frame]
	if fill then
		fill.color = color
		-- A tween, so it replaces a hover tween that's still running.
		paintFill(frame, fill, M.HoverTime)
	else
		frame.BackgroundColor3 = color
	end
end

-- An empty clickable box with hover and click sounds. Brightens a little under
-- the mouse, shrinks while pressed and springs back. `position` is its top
-- left corner, as usual, but it's anchored in its middle (for the press), so
-- move it with Position = UDim2 of its middle.
function Widgets.clickable(parent: Instance, position: UDim2, size: UDim2, fill: Color3, onClick: () -> ()): TextButton
	local frame = Rough.new("TextButton", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = position
			+ UDim2.new(size.X.Scale / 2, size.X.Offset / 2, size.Y.Scale / 2, size.Y.Offset / 2),
		Size = size,
		BackgroundColor3 = fill,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
		ZIndex = Widgets.Z.Content,
	}, parent)
	local state: Fill = { color = fill, hovered = false }
	fills[frame] = state
	frame.MouseEnter:Connect(function()
		Sounds.play("Hover")
		state.hovered = true
		paintFill(frame, state, M.HoverTime)
	end)
	frame.MouseLeave:Connect(function()
		state.hovered = false
		paintFill(frame, state, M.HoverTime)
	end)
	Motion.pressable(frame)
	frame.Activated:Connect(onClick)
	return frame
end

-- The border changes colour while the mouse is over the box.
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
	label.TextWrapped = true -- long ones take two lines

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
		Widgets.setFill(frame, new.fill)
		enabled = new.enabled
		paint()
	end
	set(look)
	return { frame = frame, label = label, set = set }
end

-- A scrolling area in a panel, from `top` to `bottom` pixels off its edges.
-- Contents that start at EDGE and stop SCROLLBAR before the right line up with
-- `padding` in the panel. `setHeight` says how tall the contents are.
function Widgets.scroller(
	parent: Instance,
	padding: number,
	top: number,
	bottom: number
): (ScrollingFrame, (height: number) -> ())
	local frame = Rough.new("ScrollingFrame", {
		Position = UDim2.fromOffset(padding - Widgets.EDGE, top),
		Size = UDim2.new(1, -padding * 2 + Widgets.EDGE + Widgets.SCROLLBAR, 1, -top - bottom),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = C.BorderDim,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		CanvasSize = UDim2.new(),
		ZIndex = Widgets.Z.Content,
	}, parent)
	local gui = frame:FindFirstAncestorOfClass("ScreenGui") :: ScreenGui
	local contents = 0
	local function fit()
		-- As a share of the frame, so a UIScale can't throw it off.
		local scale = (gui:GetAttribute(LAYOUT_SCALE) :: number?) or 1
		local share = contents * scale / math.max(frame.AbsoluteSize.Y, 1)
		frame.CanvasSize = UDim2.fromScale(0, if share > 1 then share else 0)
	end
	frame:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	return frame, function(height)
		contents = height
		fit()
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
