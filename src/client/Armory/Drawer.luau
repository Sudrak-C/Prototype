--!strict
-- The items for one slot, in a panel that slides in from the side of the
-- screen nearest to the slot. Each row shows the item's name, a short
-- description and OWNED / EQUIPPED / COMING SOON, or a price button.
-- Picking an owned item, or EMPTY SLOT, is handed to `pick`.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("ArmoryConfig"))
local Ui = require(Shared:WaitForChild("ArmoryUiConfig"))
local ShopUi = require(Shared:WaitForChild("ShopUiConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local Motion = require(script.Parent.Parent.Shop.Motion)
local Sounds = require(script.Parent.Parent.Shop.Sounds)
local Tint = require(script.Parent.Parent.Shop.Tint)
local Widgets = require(script.Parent.Parent.Shop.Widgets)
local Store = require(script.Parent.Store)

local C = Ui.Colors
local SC = ShopUi.Colors
local Layout = Ui.Layout
local M = Ui.Motion

export type Side = "Left" | "Right" | "Bottom"

export type Handlers = {
	pick: (item: Config.Item?) -> (), -- an owned item, or nil for EMPTY SLOT
	buy: (item: Config.Item) -> (),
	say: (problem: string) -> (), -- a key of ArmoryUiConfig.Messages
	close: () -> (),
}

export type Drawer = {
	slotId: string,
	refresh: () -> (), -- after the player's state changed
	close: () -> (), -- slides out, then it's gone
}

type Row = { paint: () -> () }

local Drawer = {}

local EDGE = Widgets.EDGE
local OFFSCREEN = 80 -- pixels past the edge it slides from

-- `labels` names every slot ("PERK 1"), for "IN PERK 1".
function Drawer.new(
	parent: Instance,
	slot: Config.Slot,
	side: Side,
	labels: { [string]: string },
	tint: Tint.Tint,
	handlers: Handlers
): Drawer
	local pad = Layout.DrawerPadding
	local position: UDim2, size: UDim2, away: Vector2
	if side == "Left" then
		position, size = UDim2.new(), UDim2.new(0, Layout.DrawerWidth, 1, 0)
		away = Vector2.new(-Layout.DrawerWidth - OFFSCREEN, 0)
	elseif side == "Right" then
		position, size = UDim2.new(1, -Layout.DrawerWidth, 0, 0), UDim2.new(0, Layout.DrawerWidth, 1, 0)
		away = Vector2.new(Layout.DrawerWidth + OFFSCREEN, 0)
	else
		local width, height = Layout.DrawerBottomWidth, Layout.DrawerBottomHeight
		position, size = UDim2.new(0.5, -width / 2, 1, -height), UDim2.fromOffset(width, height)
		away = Vector2.new(0, height + OFFSCREEN)
	end
	local panel = Widgets.panel(parent, position, size, SC.PanelFill, ShopUi.PanelTransparency, tint)
	panel.Name = "Drawer"
	panel.ZIndex = 9

	-- Title and X.
	local title = Widgets.text(panel, labels[slot.Id], Widgets.textSize(Layout.DrawerTitleTextSize))
	title.Position = UDim2.fromOffset(pad, pad)
	title.Size = UDim2.new(1, -pad * 2 - Layout.DrawerTitleHeight, 0, Layout.DrawerTitleHeight)
	title.TextXAlignment = Enum.TextXAlignment.Left
	local close = Widgets.button(
		panel,
		UDim2.new(1, -pad - Layout.DrawerTitleHeight, 0, pad),
		UDim2.fromOffset(Layout.DrawerTitleHeight, Layout.DrawerTitleHeight),
		Widgets.textSize(Layout.DrawerButtonTextSize),
		{ text = Ui.Text.Close, fill = SC.ButtonQuiet, color = UiConfig.Colors.Text, enabled = true },
		function()
			Sounds.play("Click")
			handlers.close()
		end
	)
	close.frame.Name = "Close"

	local top = pad + Layout.DrawerTitleHeight + 8
	local scroller, setHeight = Widgets.scroller(panel, pad, top, pad - EDGE)
	local rows: { Row } = {}
	local frames: { GuiObject } = {}
	local rowHeight, gap = Layout.DrawerRowHeight, Layout.DrawerRowGap
	local button = Layout.DrawerButton

	local function makeRow(index: number, item: Config.Item?): Row
		local frame = Widgets.clickable(
			scroller,
			UDim2.fromOffset(EDGE, EDGE + (index - 1) * (rowHeight + gap)),
			UDim2.new(1, -EDGE - Widgets.SCROLLBAR, 0, rowHeight),
			SC.RowFill,
			function()
				Sounds.play("Click")
				if not item then
					handlers.pick(nil)
				elseif item.ComingSoon then
					handlers.say("ComingSoon")
				elseif not Store.owns(item) then
					handlers.say("NotOwned")
				elseif Store.equipped(slot.Id) == item then
					handlers.close()
				elseif Config.Types[item.Type].Unique and Store.slotOf(item, slot.Id) then
					handlers.say("AlreadyEquipped")
				else
					handlers.pick(item)
				end
			end
		)
		table.insert(frames, frame)
		Widgets.rowShade(frame, tint)
		Widgets.hoverBorder(frame, SC.BorderDim)
		local brush = Widgets.texture(frame, "Brush", SC.Brush, Widgets.Z.Brush)
		brush.Visible = false

		local right = button.X + 24 -- kept for the status or the price button
		local nameSize = Widgets.textSize(Layout.DrawerNameTextSize)
		local name = Widgets.text(frame, if item then item.Name else Ui.Text.Remove, nameSize)
		name.Position = UDim2.fromOffset(12, 8)
		name.Size = UDim2.new(1, -12 - right, 0, nameSize + 4)
		name.TextXAlignment = Enum.TextXAlignment.Left
		local below = 8 + nameSize + 4
		local description = Widgets.text(
			frame,
			if item then item.Description else Ui.Text.RemoveHint,
			Layout.DrawerDescriptionTextSize,
			UiConfig.Colors.TextDim
		)
		description.Position = UDim2.fromOffset(12, below)
		description.Size = UDim2.new(1, -12 - right, 1, -below - 6)
		description.TextWrapped = true
		description.TextXAlignment = Enum.TextXAlignment.Left
		description.TextYAlignment = Enum.TextYAlignment.Top

		local status = Widgets.text(frame, "", Layout.DrawerStatusTextSize)
		status.Position = UDim2.new(1, -right, 0, 0)
		status.Size = UDim2.new(0, right - 12, 1, 0)
		status.TextXAlignment = Enum.TextXAlignment.Right
		status.TextWrapped = true

		local buy: Widgets.Button? = nil
		if item and not item.ComingSoon then
			buy = Widgets.button(
				frame,
				UDim2.new(1, -button.X - 12, 0.5, -button.Y / 2),
				UDim2.fromOffset(button.X, button.Y),
				Widgets.textSize(Layout.DrawerButtonTextSize),
				{ text = Widgets.price(item.Price), fill = C.BuyButton, color = UiConfig.Colors.Text, enabled = true },
				function()
					handlers.buy(item)
				end
			)
		end

		local function paint()
			local here = item ~= nil and Store.equipped(slot.Id) == item
			brush.Visible = here
			local onBrush = if here then SC.OnBrush else nil
			name.TextColor3 = onBrush or (if item and item.ComingSoon then C.ComingSoon else UiConfig.Colors.Text)
			description.TextColor3 = onBrush or UiConfig.Colors.TextDim
			local owned = item ~= nil and Store.owns(item)
			if buy and item then
				buy.frame.Visible = not owned
				local affordable = Store.canAfford(item)
				buy.set({
					text = Widgets.price(item.Price),
					fill = if affordable then C.BuyButton else SC.ButtonDisabled,
					color = if affordable then UiConfig.Colors.Text else SC.TextDisabled,
					enabled = affordable,
				})
			end
			status.Visible = true
			if not item then
				status.Text = ""
			elseif item.ComingSoon then
				status.Text = Ui.Text.ComingSoon
				status.TextColor3 = C.ComingSoon
			elseif not owned then
				status.Visible = false -- the price button instead
			elseif here then
				status.Text = Ui.Text.Equipped
				status.TextColor3 = SC.OnBrush
			else
				local elsewhere = Config.Types[item.Type].Unique and Store.slotOf(item, slot.Id)
				status.Text = if elsewhere
					then string.format(Ui.Text.EquippedElsewhere, labels[elsewhere])
					else Ui.Text.Owned
				status.TextColor3 = SC.Owned
			end
		end
		return { paint = paint }
	end

	-- EMPTY SLOT first when there's something to take out.
	local list: { Config.Item | false } = {}
	if Store.equipped(slot.Id) then
		table.insert(list, false)
	end
	for _, item in Config.Items do
		if item.Type == slot.Type then
			table.insert(list, item)
		end
	end
	for i, entry in list do
		rows[i] = makeRow(i, if entry then entry else nil)
	end
	setHeight(EDGE * 2 + #list * (rowHeight + gap) - gap)

	local function refresh()
		for _, row in rows do
			row.paint()
		end
	end
	refresh()

	-- In from its side; the rows follow one after another.
	Motion.slideIn(panel, away, M.DrawerTime, M.DrawerStyle)
	for i, frame in frames do
		local delay = M.DrawerTime * 0.4 + (i - 1) * M.DrawerRowStagger
		Motion.fadeIn(frame, M.DrawerTime, delay)
	end

	local closed = false
	return {
		slotId = slot.Id,
		refresh = refresh,
		close = function()
			if closed then
				return
			end
			closed = true
			panel.Active = false
			local tween = Motion.tween(
				panel,
				M.DrawerTime,
				M.DrawerStyle,
				Enum.EasingDirection.In,
				{ Position = position + UDim2.fromOffset(away.X, away.Y) }
			)
			tween.Completed:Connect(function()
				panel:Destroy()
			end)
		end,
	}
end

return Drawer
