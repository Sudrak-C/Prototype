--!strict
-- The slots beside the health bar: weapons on its left, items on its right. The
-- selected one is a bit bigger with a hard white outline, a used item dark with a line
-- through it, an empty slot faint. If they'd touch the teammate cards, the perk rings or the
-- edge of the screen, they shrink; nothing else on the HUD moves for them.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("SurvivorUiConfig"))
local GunConfig = require(Shared:WaitForChild("GunConfig"))
local GunMath = require(Shared:WaitForChild("GunMath"))
local Quality = require(Shared:WaitForChild("GunQuality"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local GunPicture = require(script.Parent.Parent.Gun.Picture)
local LocalState = require(script.Parent.Parent.LocalState)
local Rough = require(script.Parent.Parent.Hud.Rough)
local TeamCards = require(script.Parent.Parent.Hud.TeamCards)
local VitalsView = require(script.Parent.Parent.Hud.VitalsView)
local Motion = require(script.Parent.Parent.Shop.Motion)
local Widgets = require(script.Parent.Parent.Shop.Widgets)
local ItemInfo = require(script.Parent.ItemInfo)
local Perks = require(script.Parent.Perks)

local S = Config.Slots
local A = Config.Ammo

type View = {
	frame: Frame,
	scale: UIScale,
	border: ImageLabel,
	outline: UIStroke,
	icon: ImageLabel,
	gun: ViewportFrame?, -- weapon slots
	letter: TextLabel,
	key: TextLabel,
	line: Frame,
	look: string,
	goal: number, -- the scale it's at or on its way to
	outlineGoal: number, -- the same for the outline's thickness
}

-- A box on the canvas, in its pixels: left, top, right, bottom.
export type Box = { number }

local Slots = {}

local player = Players.LocalPlayer
local canvas: Frame
local holder: Frame
local ammo: Frame
local ammoText: TextLabel
local weapons: { View } = {}
local items: { View } = {}

local size, gap = 0, 0 -- of a slot that isn't selected
local laidOutAt = -math.huge
local ammoShown = "" -- as last written

-- The slot size and gap with which `count` slots fit in `room` pixels.
function Slots.fit(count: number, room: number): (number, number)
	local gaps = math.max(count - 1, 1)
	local loose = math.min(S.Gap, (room - count * S.Size) / gaps)
	if loose >= S.MinGap then
		return S.Size, loose
	end
	return math.clamp((room - (count - 1) * S.MinGap) / count, S.MinSize, S.Size), S.MinGap
end

-- The free pixels on both sides of the health bar on a screen `width` wide, up to
-- the closest of `boxes` or the edge. Only boxes at the slots' height count.
function Slots.room(width: number, height: number, boxes: { Box }): (number, number)
	local middle = width / 2
	local half = VitalsView.WIDTH / 2 + S.BarGap
	local top = height - S.Bottom - S.Size * S.SelectedScale - S.TagOffset
	local leftEnd, rightEnd = S.EdgeMargin, width - S.EdgeMargin
	for _, box in boxes do
		if box[4] > top then
			if (box[1] + box[3]) / 2 < middle then
				leftEnd = math.max(leftEnd, box[3] + S.Clear)
			else
				rightEnd = math.min(rightEnd, box[1] - S.Clear)
			end
		end
	end
	return middle - half - leftEnd, rightEnd - middle - half
end

local function makeSlot(label: string): View
	local frame = Rough.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Size = UDim2.fromOffset(S.Size, S.Size),
		BackgroundColor3 = S.Fill,
		BorderSizePixel = 0,
	}, holder)
	local scale = Rough.new("UIScale", {}, frame)
	local outline = Rough.new("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		LineJoinMode = Enum.LineJoinMode.Miter,
		Color = S.OutlineColor,
		Thickness = 0,
	}, frame)
	local border = Widgets.texture(frame, S.Border, S.Looks.Empty.Border, Widgets.Z.Border)
	local icon = Rough.new("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(S.IconShare, S.IconShare),
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = Widgets.Z.Content,
	}, frame)
	local letter = Widgets.text(frame, "", S.LetterTextSize)
	local line = Rough.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(S.LineLength, 0, 0, S.LineThickness),
		Rotation = S.LineTurn,
		BackgroundColor3 = S.LineColor,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = Widgets.Z.Content + 1,
	}, frame)
	local tag = Rough.panel(frame, Vector2.new(S.TagSize, S.TagSize), {
		transparency = 0,
		outline = UiConfig.Colors.TextDim,
	})
	tag.Position = UDim2.fromOffset(-S.TagOffset, -S.TagOffset)
	tag.ZIndex = Widgets.Z.Content + 2
	local key = Rough.text(tag, label, S.TagTextSize)
	return {
		frame = frame,
		scale = scale,
		border = border,
		outline = outline,
		icon = icon,
		gun = nil,
		letter = letter,
		key = key,
		line = line,
		look = "",
		goal = 0,
		outlineGoal = 0,
	}
end

local function setLook(view: View, name: string)
	if view.look == name then
		return
	end
	view.look = name
	local look = (S.Looks :: any)[name]
	view.frame.BackgroundTransparency = look.FillTransparency
	view.border.ImageColor3 = look.Border
	view.border.ImageTransparency = look.Fade
	view.icon.ImageColor3 = look.Text
	view.icon.ImageTransparency = look.Fade
	if view.gun then
		view.gun.ImageColor3 = look.Text
		view.gun.ImageTransparency = look.Fade
	end
	view.letter.TextColor3 = look.Text
	view.letter.TextTransparency = look.Fade
	view.key.TextColor3 = look.Text
	view.key.TextTransparency = look.Fade
	view.line.Visible = name == "Used"
end

local function setSelected(view: View, on: boolean)
	local thickness = if on then S.OutlineThickness else 0
	if view.outlineGoal ~= thickness then
		view.outlineGoal = thickness
		view.frame.ZIndex = if on then 2 else 1
		Motion.tween(view.outline, S.SelectTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, {
			Thickness = thickness,
		})
	end
end

local function setScale(view: View, goal: number, atOnce: boolean)
	if view.goal == goal then
		return
	end
	view.goal = goal
	Motion.tween(
		view.scale,
		if atOnce then 0 else S.SelectTime,
		Enum.EasingStyle.Quad,
		Enum.EasingDirection.Out,
		{ Scale = goal }
	)
end

-- A visible part of the HUD as a Box.
local function boxOf(object: GuiObject, scale: number): Box
	local at = (object.AbsolutePosition - canvas.AbsolutePosition) / scale
	local far = at + object.AbsoluteSize / scale
	return { at.X, at.Y, far.X, far.Y }
end

-- Sizes the slots to the free room. Returns whether anything changed.
local function layout(): boolean
	local scale = (canvas:FindFirstChildOfClass("UIScale") :: UIScale).Scale
	local screen = canvas.AbsoluteSize / scale
	local boxes: { Box } = {}
	for _, object in TeamCards.visibleCards() do
		table.insert(boxes, boxOf(object, scale))
	end
	for _, object in Perks.visibleRings() do
		table.insert(boxes, boxOf(object, scale))
	end
	local left, right = Slots.room(screen.X, screen.Y, boxes)
	local leftSize, leftGap = Slots.fit(#weapons, left)
	local rightSize, rightGap = Slots.fit(#items, right)
	local newSize, newGap = math.min(leftSize, rightSize), math.min(leftGap, rightGap)
	if newSize == size and newGap == gap then
		return false
	end
	size, gap = newSize, newGap

	local start = VitalsView.WIDTH / 2 + S.BarGap + size / 2
	for i, view in items do
		view.frame.Position = UDim2.new(0.5, start + (i - 1) * (size + gap), 1, -S.Bottom)
	end
	for i, view in weapons do
		view.frame.Position = UDim2.new(0.5, -start - (#weapons - i) * (size + gap), 1, -S.Bottom)
	end
	local middle = start + (#weapons - 1) * (size + gap) / 2
	ammo.Position = UDim2.new(0.5, -middle, 1, -S.Bottom - size * S.SelectedScale - A.Gap)
	return true
end

-- Every frame; only what has changed is written.
function Slots.update()
	if not holder.Visible or not Quality.On.Hud then
		return
	end
	local resized = false
	local now = os.clock()
	if now - laidOutAt >= Quality.HudSeconds then
		laidOutAt = now
		resized = layout()
	end
	local base = size / S.Size
	for i, view in weapons do
		local id = player:GetAttribute("Gun" .. i)
		local held = id ~= nil and LocalState.heldWeapon == i
		GunPicture.show(view.gun :: ViewportFrame, id)
		setLook(view, if not id then "Empty" elseif held then "Held" else "Ready")
		setSelected(view, held)
		setScale(view, base * (if held then S.SelectedScale else 1), resized)
	end
	local slot = LocalState.heldWeapon
	local mag = if slot then player:GetAttribute("GunMag" .. slot) :: number? else nil
	local shown = mag ~= nil
	if ammo.Visible ~= shown then
		ammo.Visible = shown
	end
	if slot and mag then
		local left = math.max(mag - LocalState.shotsWaiting, 0)
		local text = string.format(A.Format, left, (player:GetAttribute("GunSpare" .. slot) :: number?) or 0)
		local gun = GunMath.get(player:GetAttribute("Gun" .. slot))
		local low = gun ~= nil and left <= gun.Mag * GunConfig.Hud.LowAmmo
		local all = if low then text .. "!" else text
		if all ~= ammoShown then
			ammoShown = all
			ammoText.Text = text
			ammoText.TextColor3 = if low then GunConfig.Hud.LowColor else UiConfig.Colors.Text
		end
	end
	for i, view in items do
		local item = ItemInfo.get(player:GetAttribute("Item" .. i))
		local used = player:GetAttribute("ItemUsed" .. i) == true
		local held = item ~= nil and not used and LocalState.heldItem == i
		ItemInfo.show(item, view.icon, view.letter)
		setSelected(view, held)
		setLook(view, if not item then "Empty" elseif used then "Used" elseif held then "Held" else "Ready")
		setScale(view, base * (if held then S.SelectedScale else 1), resized)
	end
end

-- The slot under a finger (InputObject.Position), weapons first, then items; if any.
function Slots.at(point: Vector3): number?
	if not holder.Visible then
		return nil
	end
	for i, view in table.move(items, 1, #items, #weapons + 1, table.clone(weapons)) do
		local at = Vector2.new(point.X, point.Y) - view.frame.AbsolutePosition
		local area = view.frame.AbsoluteSize
		if at.X >= 0 and at.Y >= 0 and at.X <= area.X and at.Y <= area.Y then
			return i
		end
	end
	return nil
end

-- The item can't be used now.
function Slots.refuse(slot: number)
	local view = items[slot]
	if view then
		Motion.shake(view.frame, S.Shake, S.ShakeTime, S.ShakeSteps)
	end
end

function Slots.setVisible(visible: boolean)
	holder.Visible = visible
end

function Slots.init(parent: Frame)
	canvas = parent
	holder = Rough.holder(parent, UDim2.fromScale(1, 1))
	holder.Name = "SurvivorSlots"
	for _, key in Config.Keys.Weapons do
		local view = makeSlot(key.Label)
		view.frame.Active = true -- a finger on it doesn't turn the camera
		local share = GunConfig.Picture.SlotShare
		view.gun = GunPicture.new(view.frame, UDim2.fromScale(share, share), Widgets.Z.Content)
		table.insert(weapons, view)
	end
	for _, key in Config.Keys.Items do
		local view = makeSlot(key.Label)
		view.frame.Active = true
		table.insert(items, view)
	end

	ammo = Rough.panel(holder, Vector2.new(A.Width, A.Height), { outline = UiConfig.Colors.TextDim, grunge = true })
	ammo.AnchorPoint = Vector2.new(0.5, 1)
	ammo.Visible = false
	ammoText = Rough.text(ammo, A.Empty, A.TextSize)
	ammoText.Name = "Count"
end

return Slots
