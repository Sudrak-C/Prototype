--!strict
-- One loadout slot: a box with the shop's row border (panel C), its label in
-- the corner and the item in it, or a dim "+" when it's empty. Clicking it
-- opens its drawer.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("ArmoryConfig"))
local Ui = require(Shared:WaitForChild("ArmoryUiConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local ShopUi = require(Shared:WaitForChild("ShopUiConfig"))
local Motion = require(script.Parent.Parent.Shop.Motion)
local Widgets = require(script.Parent.Parent.Shop.Widgets)

local C = Ui.Colors
local Layout = Ui.Layout
local M = Ui.Motion

export type Slot = {
	frame: TextButton,
	set: (item: Config.Item?) -> (),
	setActive: (active: boolean) -> (), -- its drawer is open
	stamp: () -> (), -- the punch of an item put in it
}

local Slot = {}

-- `position` is its top left corner, `size` in pixels.
function Slot.new(parent: Instance, position: UDim2, size: Vector2, label: string, onClick: () -> ()): Slot
	local pad = Layout.SlotPadding
	local frame = Widgets.clickable(parent, position, UDim2.fromOffset(size.X, size.Y), C.SlotFill, onClick)
	Widgets.smoke(frame)
	local border = Widgets.texture(frame, "Double", C.SlotBorder, Widgets.Z.Border)

	local corner = Widgets.text(frame, label, Widgets.textSize(Layout.SlotLabelTextSize), C.Label)
	corner.Position = UDim2.fromOffset(pad, pad - 2)
	corner.Size = UDim2.new(1, -pad * 2, 0, Layout.SlotLabelTextSize + 4)
	corner.TextXAlignment = Enum.TextXAlignment.Left

	local plus = Widgets.text(frame, Ui.Text.Plus, Layout.PlusTextSize, C.Plus)
	plus.Position = UDim2.fromOffset(0, Layout.SlotLabelTextSize / 2)
	plus.Size = UDim2.fromScale(1, 1)

	local top = pad + Layout.SlotLabelTextSize + 4
	local nameSize = Widgets.textSize(Layout.SlotItemTextSize)
	local name = Widgets.text(frame, "", nameSize)
	name.Position = UDim2.fromOffset(pad, top)
	name.Size = UDim2.new(1, -pad * 2, 0, nameSize + 4)
	name.TextXAlignment = Enum.TextXAlignment.Left
	local below = top + nameSize + 4
	local description = Widgets.text(frame, "", Layout.SlotDescriptionTextSize, UiConfig.Colors.TextDim)
	description.Position = UDim2.fromOffset(pad, below)
	description.Size = UDim2.new(1, -pad * 2, 1, -below - pad + 4)
	description.TextWrapped = true
	description.TextXAlignment = Enum.TextXAlignment.Left
	description.TextYAlignment = Enum.TextYAlignment.Top

	local active, hovered = false, false
	local function paint()
		border.ImageColor3 = if active
			then C.SlotBorderActive
			elseif hovered then ShopUi.Colors.BorderHover
			else C.SlotBorder
	end
	frame.MouseEnter:Connect(function()
		hovered = true
		paint()
	end)
	frame.MouseLeave:Connect(function()
		hovered = false
		paint()
	end)

	return {
		frame = frame,
		set = function(item)
			plus.Visible = item == nil
			name.Text = if item then item.Name else ""
			description.Text = if item then item.Description else ""
		end,
		setActive = function(isActive)
			active = isActive
			paint()
		end,
		stamp = function()
			Motion.punch(frame, M.StampScale, M.StampTime)
			Motion.shake(frame, M.StampShake, M.StampShakeTime, M.StampShakeSteps)
		end,
	}
end

return Slot
