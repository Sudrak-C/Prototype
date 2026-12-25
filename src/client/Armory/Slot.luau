--!strict
-- One ring or box with an item in it: a loadout slot, or a tile in the grid.
--   Ring  the stamp ring (perks)
--   Box   panel C's sketchy border (armour, items, weapons)
-- It shows the item's icon (ArmoryConfig Icon), a gun without one its model
-- (Gun/Picture), or until there is one its first letter, or a "+" when empty. ITEMS and
-- WEAPONS slots also have the item's name at the bottom, and grid tiles have it under
-- them. Its state (ArmoryUiConfig.Colors.Looks)
-- sets colours and opacity; set it before fading it in (Motion.fadeIn).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("ArmoryConfig"))
local Ui = require(Shared:WaitForChild("ArmoryUiConfig"))
local GunConfig = require(Shared:WaitForChild("GunConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local GunPicture = require(script.Parent.Parent.Gun.Picture)
local Rough = require(script.Parent.Parent.Hud.Rough)
local Motion = require(script.Parent.Parent.Shop.Motion)
local Widgets = require(script.Parent.Parent.Shop.Widgets)
local Layout = require(script.Parent.Layout)

local C = Ui.Colors
local L = Ui.Layout
local M = Ui.Motion

export type Shape = "Ring" | "Box"
export type Look = "Empty" | "Dim" | "Owned" | "Filled" | "Equipped" | "Selected"

export type Options = {
	shape: Shape,
	caption: boolean, -- the item's name at the bottom (ITEMS, WEAPONS)
	plusSize: number, -- text size of the "+"
	splats: Instance?, -- where its splat goes, behind it; nil = no splat
	nameBelow: number?, -- the item's name under it, this share of its width wide (grid tiles)
	key: string?, -- the key that uses it in a round, over the top left corner (the same)
}

export type Slot = {
	frame: TextButton,
	place: (rect: Layout.Rect) -> (), -- in its parent
	set: (item: Config.Item?, look: Look) -> (),
	drop: (delay: number) -> (), -- shows it, dropping into place and fading in
	pop: (delay: number) -> (), -- shows it, growing from small and fading in
	stamp: () -> (), -- an item went in: the splat, the punch and a shake
	destroy: () -> (),
}

local Slot = {}

local WHITE = Color3.new(1, 1, 1)
local PRESS = "Press" -- the UIScale Motion.pressable() gives the frame

local random = Random.new()

function Slot.new(parent: Instance, options: Options, onClick: () -> ()): Slot
	local ring = options.shape == "Ring"
	local frame = Widgets.clickable(parent, UDim2.new(), UDim2.new(), C.BoxFill, onClick)
	frame.BackgroundTransparency = if ring then 1 else C.BoxFillTransparency

	-- The outline: a ring around a dark disc, or a sketchy box.
	local outline: ImageLabel
	if ring then
		local inset = C.RingFillInset
		local disc = Rough.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1 - inset * 2, 1 - inset * 2),
			BackgroundColor3 = C.RingFill,
			BackgroundTransparency = C.RingFillTransparency,
			BorderSizePixel = 0,
			ZIndex = Widgets.Z.Back,
		}, frame)
		Rough.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, disc)
		outline = Rough.new("ImageLabel", {
			Name = "Ring",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = Ui.Textures.Ring,
			ScaleType = Enum.ScaleType.Fit,
			ZIndex = Widgets.Z.Border,
		}, frame)
	else
		outline = Widgets.textureFrom(frame, Ui.Textures.Box, "Border", WHITE, Widgets.Z.Border)
	end

	-- What's inside, over the top part when there's a name under it.
	local content = Rough.holder(frame, UDim2.fromScale(1, if options.caption then 1 - L.ItemNameHeight else 1))
	content.ZIndex = Widgets.Z.Content
	local share = if ring then L.RingLetterShare else L.LetterShare
	local letter = Widgets.text(content, "", 20)
	letter.AnchorPoint = Vector2.new(0.5, 0.5)
	letter.Position = UDim2.fromScale(0.5, 0.52)
	letter.Size = UDim2.fromScale(share, share)
	letter.TextScaled = true
	Rough.new("UIAspectRatioConstraint", { AspectRatio = 1 }, letter)
	local picture = Rough.new("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(L.PictureShare, L.PictureShare),
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = Widgets.Z.Content,
	}, content)
	local share3d = GunConfig.Picture.MenuShare
	local gunPicture = GunPicture.new(content, UDim2.fromScale(share3d, share3d), Widgets.Z.Content)
	local plus = Widgets.text(content, Ui.Text.Plus, options.plusSize)

	local caption: TextLabel? = nil
	if options.caption then
		local label = Widgets.text(frame, "", L.ItemNameTextSize, C.ItemName)
		label.AnchorPoint = Vector2.new(0, 1)
		local pad = L.ItemNamePadding
		label.Position = UDim2.new(0, pad, 1, -pad / 2)
		label.Size = UDim2.new(1, -pad * 2, L.ItemNameHeight, -pad / 2)
		caption = label
	end

	if options.key then
		local tag = Rough.panel(frame, Vector2.new(L.KeyTagSize, L.KeyTagSize), {
			transparency = 0,
			outline = UiConfig.Colors.TextDim,
		})
		tag.Name = "Key"
		tag.Position = UDim2.fromOffset(-L.KeyTagOffset, -L.KeyTagOffset)
		tag.ZIndex = Widgets.Z.Content + 2
		Rough.text(tag, options.key, L.KeyTagTextSize)
	end

	-- Under it, outside its box: the grid's tiles.
	local below: TextLabel? = nil
	if options.nameBelow then
		local label = Widgets.text(frame, "", L.GridNameTextSize, C.Looks.Owned.Text)
		label.AnchorPoint = Vector2.new(0.5, 0)
		label.Position = UDim2.fromScale(0.5, 1)
		label.Size = UDim2.new(options.nameBelow, 0, 0, L.GridNameHeight)
		label.TextScaled = true
		label.TextTruncate = Enum.TextTruncate.None
		Rough.new("UITextSizeConstraint", { MaxTextSize = L.GridNameTextSize, MinTextSize = 10 }, label)
		below = label
	end

	-- The ink splat, behind the slot in `options.splats`.
	local splat: ImageLabel? = nil
	if options.splats then
		splat = Rough.new("ImageLabel", {
			Name = "Splat",
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundTransparency = 1,
			Image = Ui.Textures.Splat,
			ImageColor3 = C.Splat,
			ImageTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			Visible = false,
			ZIndex = Widgets.Z.Content - 1,
		}, options.splats)
	end

	local look: Look = "Empty"
	local hovered = false
	local size = Vector2.zero

	local function paint()
		local colors = C.Looks[look] or C.Looks.Empty
		local border = colors.Border
		if hovered then
			border = border:Lerp(WHITE, C.HoverBrighten)
		end
		outline.ImageColor3 = border
		letter.TextColor3 = colors.Text
		plus.TextColor3 = colors.Text
		-- Not owned: everything half see-through.
		local clear = 1 - math.clamp(colors.Opacity, 0, 1)
		outline.ImageTransparency = clear
		letter.TextTransparency = clear
		picture.ImageTransparency = clear
		gunPicture.ImageTransparency = clear
		if below then
			below.TextColor3 = colors.Text
			below.TextTransparency = clear
		end
		if not ring then
			Widgets.setFill(frame, if look == "Selected" then C.SelectedFill else C.BoxFill)
		end
	end
	frame.MouseEnter:Connect(function()
		hovered = true
		paint()
	end)
	frame.MouseLeave:Connect(function()
		hovered = false
		paint()
	end)

	local function set(item: Config.Item?, newLook: Look)
		look = newLook
		local hasPicture = item ~= nil and item.Icon ~= ""
		local hasModel = GunPicture.show(gunPicture, if item and not hasPicture then item.Id else nil)
		plus.Visible = item == nil
		letter.Visible = item ~= nil and not hasPicture and not hasModel
		picture.Visible = hasPicture
		picture.Image = if item then item.Icon else ""
		letter.Text = if item then string.upper(string.sub(item.Name, 1, 1)) else ""
		if caption then
			caption.Text = if item then item.Name else ""
		end
		if below then
			below.Text = if item then item.Name else ""
		end
		paint()
	end
	set(nil, "Empty")

	local dropping: Tween? = nil
	local function scale(): UIScale?
		local found = frame:FindFirstChild(PRESS)
		return if found and found:IsA("UIScale") then found else nil
	end

	return {
		frame = frame,
		place = function(r)
			if dropping then
				dropping:Cancel()
				dropping = nil
			end
			-- Anchored in its middle, for the press and the stamp.
			frame.Position = UDim2.fromOffset(r.x + r.w / 2, r.y + r.h / 2)
			frame.Size = UDim2.fromOffset(r.w, r.h)
			size = Vector2.new(r.w, r.h)
			if splat then
				splat.Position = frame.Position
			end
		end,
		set = set,
		drop = function(delay)
			frame.Visible = true
			dropping = Motion.slideIn(frame, Vector2.new(0, -M.SlotDrop), M.SlotDropTime, M.SlotDropStyle, delay)
			Motion.fadeIn(frame, M.SlotDropTime, delay)
		end,
		pop = function(delay)
			frame.Visible = true
			local grow = scale()
			if grow then
				grow.Scale = M.TilePopFrom
				Motion.tween(grow, M.TilePopTime, M.TilePopStyle, Enum.EasingDirection.Out, { Scale = 1 }, delay)
			end
			Motion.fadeIn(frame, M.TileFadeTime, delay)
		end,
		stamp = function()
			Motion.punch(frame, M.StampScale, M.StampTime)
			Motion.shake(frame, M.StampShake, M.StampShakeTime, M.StampShakeSteps)
			local ink = splat
			if not ink then
				return
			end
			-- Grows out from behind the slot, holds a moment and fades.
			local side = math.max(size.X, size.Y) * M.SplatSize
			ink.Visible = true
			ink.Rotation = random:NextNumber(0, 360)
			ink.Size = UDim2.fromOffset(side * M.SplatFrom, side * M.SplatFrom)
			ink.ImageTransparency = 1 - M.SplatOpacity
			Motion.tween(ink, M.SplatGrowTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, {
				Size = UDim2.fromOffset(side, side),
			})
			Motion.tween(ink, M.SplatFadeTime, Enum.EasingStyle.Quad, Enum.EasingDirection.In, {
				ImageTransparency = 1,
			}, M.SplatGrowTime + M.SplatHold)
		end,
		destroy = function()
			frame:Destroy()
			if splat then
				splat:Destroy()
			end
		end,
	}
end

return Slot
