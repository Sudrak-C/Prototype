--!strict
-- One loadout slot, with the shop's row border (panel C).
--   empty:  dim, its label and a faint "+"
--   filled: brighter, an amber edge, the item's icon, its name on a strip of
--           tape (the brush stroke) and its description
-- Where its parts go is worked out by Layout.slot(). Clicking it opens its drawer.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("ArmoryConfig"))
local Ui = require(Shared:WaitForChild("ArmoryUiConfig"))
local ShopUi = require(Shared:WaitForChild("ShopUiConfig"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local Motion = require(script.Parent.Parent.Shop.Motion)
local Widgets = require(script.Parent.Parent.Shop.Widgets)
local Icon = require(script.Parent.Icon)
local Layout = require(script.Parent.Layout)

local C = Ui.Colors
local L = Ui.Layout
local M = Ui.Motion

export type Slot = {
	frame: TextButton,
	place: (rect: Layout.Rect) -> (), -- in its parent
	set: (item: Config.Item?) -> (),
	setActive: (active: boolean) -> (), -- its drawer is open
	drop: (delay: number) -> (), -- shows it, dropping into place
	stamp: () -> (), -- the punch of an item put in it
}

local Slot = {}

local function put(object: GuiObject, r: Layout.Rect)
	object.Position, object.Size = Layout.udim(r)
end

function Slot.new(parent: Instance, label: string, onClick: () -> ()): Slot
	local frame = Widgets.clickable(parent, UDim2.new(), UDim2.new(), C.EmptyFill, onClick)
	Widgets.smoke(frame)
	local border = Widgets.texture(frame, "Double", C.EmptyBorder, Widgets.Z.Border)

	local caption = Widgets.text(frame, label, L.SlotLabelTextSize, C.EmptyLabel)
	caption.TextXAlignment = Enum.TextXAlignment.Left

	local plus = Widgets.text(frame, Ui.Text.Plus, L.PlusTextSize, C.Plus)
	local icon = Icon.new(frame)

	-- The name on a strip of tape.
	local tape = Rough.holder(frame, UDim2.new())
	tape.ZIndex = Widgets.Z.Content
	Widgets.textureFrom(tape, Ui.Tape, "Tape", C.Tape, Widgets.Z.Brush)
	local name = Widgets.text(tape, "", 20, C.TapeText)
	name.Position = UDim2.fromOffset(L.TapePadding, 0)
	name.Size = UDim2.new(1, -L.TapePadding * 2, 1, 0)
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.TextScaled = true -- as tall as the tape, smaller when the name is long

	local description = Widgets.text(frame, "", L.DescriptionTextSize, C.Description)
	description.TextWrapped = true
	description.TextXAlignment = Enum.TextXAlignment.Left
	description.TextYAlignment = Enum.TextYAlignment.Top

	local item: Config.Item? = nil
	local active, hovered = false, false
	local dropping: Tween? = nil

	local function paint()
		local filled = item ~= nil
		Widgets.setFill(frame, if filled then C.FilledFill else C.EmptyFill)
		frame.BackgroundTransparency = if filled then 0 else C.EmptyFillTransparency
		border.ImageColor3 = if active
			then C.ActiveBorder
			elseif hovered then ShopUi.Colors.BorderHover
			elseif filled then C.FilledBorder
			else C.EmptyBorder
		border.ImageTransparency = if filled or active or hovered then 0 else C.EmptyBorderTransparency
		caption.TextColor3 = if filled then C.FilledLabel else C.EmptyLabel
		plus.Visible = not filled
		tape.Visible = filled
		description.Visible = filled
		icon.set(item)
		name.Text = if item then item.Name else ""
		description.Text = if item then item.Description else ""
	end
	frame.MouseEnter:Connect(function()
		hovered = true
		paint()
	end)
	frame.MouseLeave:Connect(function()
		hovered = false
		paint()
	end)
	paint()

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
			local parts = Layout.slot(r.w, r.h)
			put(icon.frame, parts.icon)
			put(plus, parts.icon)
			put(caption, parts.label)
			put(tape, parts.name)
			put(description, parts.description)
		end,
		set = function(new)
			item = new
			paint()
		end,
		setActive = function(isActive)
			active = isActive
			paint()
		end,
		drop = function(delay)
			frame.Visible = true
			dropping = Motion.slideIn(frame, Vector2.new(0, -M.SlotDrop), M.SlotDropTime, M.SlotDropStyle, delay)
		end,
		stamp = function()
			Motion.punch(frame, M.StampScale, M.StampTime)
			Motion.shake(frame, M.StampShake, M.StampShakeTime, M.StampShakeSteps)
		end,
	}
end

return Slot
