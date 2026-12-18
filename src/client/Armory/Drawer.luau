--!strict
-- The items for one slot, in a panel that slides in from the slot's side of the
-- screen: weapons from the left, gear from the right, consumables up from the
-- bottom (Layout.SIDES). Each row shows the item's icon, name, description and
-- an amber EQUIPPED tag, OWNED / IN PERK 1 / COMING SOON, or a price button.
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
local Icon = require(script.Parent.Icon)
local Layout = require(script.Parent.Layout)
local Store = require(script.Parent.Store)

local C = Ui.Colors
local SC = ShopUi.Colors
local L = Ui.Layout
local M = Ui.Motion

export type Handlers = {
	pick: (item: Config.Item?) -> (), -- an owned item, or nil for EMPTY SLOT
	buy: (item: Config.Item) -> (),
	say: (problem: string) -> (), -- a key of ArmoryUiConfig.Messages
	close: () -> (),
}

export type Drawer = {
	slotId: string,
	place: (rect: Layout.Rect) -> (), -- after the screen changed size
	refresh: () -> (), -- after the player's state changed
	close: () -> (), -- slides out, then it's gone
}

type Row = { paint: () -> () }

local Drawer = {}

local EDGE = Widgets.EDGE
local OFFSCREEN = 80 -- pixels past the edge it slides from

-- How far it moves to be out of sight on its side.
local function away(side: Layout.Side, r: Layout.Rect): Vector2
	if side == "Left" then
		return Vector2.new(-(r.x + r.w + OFFSCREEN), 0)
	elseif side == "Right" then
		return Vector2.new(r.w + OFFSCREEN, 0)
	end
	return Vector2.new(0, r.h + OFFSCREEN)
end

-- `labels` names every slot ("PERK 1"), for "IN PERK 1".
function Drawer.new(
	parent: Instance,
	slot: Config.Slot,
	side: Layout.Side,
	rect: Layout.Rect,
	labels: { [string]: string },
	tint: Tint.Tint,
	handlers: Handlers
): Drawer
	local pad = L.DrawerPadding
	local position, size = Layout.udim(rect)
	local panel = Widgets.panel(parent, position, size, SC.PanelFill, ShopUi.PanelTransparency, tint)
	panel.Name = "Drawer"
	panel.ZIndex = 9

	-- Title and X.
	local title = Widgets.text(panel, labels[slot.Id], L.DrawerTitleTextSize, Ui.Accent)
	title.Position = UDim2.fromOffset(pad, pad)
	title.Size = UDim2.new(1, -pad * 2 - L.DrawerTitleHeight, 0, L.DrawerTitleHeight)
	title.TextXAlignment = Enum.TextXAlignment.Left
	local close = Widgets.button(
		panel,
		UDim2.new(1, -pad - L.DrawerTitleHeight, 0, pad),
		UDim2.fromOffset(L.DrawerTitleHeight, L.DrawerTitleHeight),
		L.DrawerButtonTextSize,
		{ text = Ui.Text.Close, fill = SC.ButtonQuiet, color = UiConfig.Colors.Text, enabled = true },
		function()
			Sounds.play("Click")
			handlers.close()
		end
	)
	close.frame.Name = "Close"

	local top = pad + L.DrawerTitleHeight + 8
	local scroller, setHeight = Widgets.scroller(panel, pad, top, pad - EDGE)
	local rows: { Row } = {}
	local frames: { GuiObject } = {}
	local rowHeight, gap = L.DrawerRowHeight, L.DrawerRowGap
	local button = L.DrawerButton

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
		local border = Widgets.texture(frame, "Double", SC.BorderDim, Widgets.Z.Border)

		-- The icon square on the left (none for EMPTY SLOT).
		local iconSize = rowHeight - 20
		local icon = Icon.new(frame)
		icon.frame.Position = UDim2.fromOffset(10, 10)
		icon.frame.Size = UDim2.fromOffset(iconSize, iconSize)
		icon.set(item)
		local left = if item then 10 + iconSize + 12 else 14

		local right = button.X + 24 -- kept for the status or the price button
		local name = Widgets.text(frame, if item then item.Name else Ui.Text.Remove, L.DrawerNameTextSize)
		name.Position = UDim2.fromOffset(left, 8)
		name.Size = UDim2.new(1, -left - right, 0, L.DrawerNameTextSize + 4)
		name.TextXAlignment = Enum.TextXAlignment.Left
		local below = 8 + L.DrawerNameTextSize + 4
		local description = Widgets.text(
			frame,
			if item then item.Description else Ui.Text.RemoveHint,
			L.DrawerDescriptionTextSize,
			C.Description
		)
		description.Position = UDim2.fromOffset(left, below)
		description.Size = UDim2.new(1, -left - right, 1, -below - 6)
		description.TextWrapped = true
		description.TextXAlignment = Enum.TextXAlignment.Left
		description.TextYAlignment = Enum.TextYAlignment.Top

		local status = Widgets.text(frame, "", L.DrawerStatusTextSize)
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
				L.DrawerButtonTextSize,
				{ text = Widgets.price(item.Price), fill = C.BuyButton, color = UiConfig.Colors.Text, enabled = true },
				function()
					handlers.buy(item)
				end
			)
		end

		local hovered = false
		local function paint()
			local here = item ~= nil and Store.equipped(slot.Id) == item
			border.ImageColor3 = if hovered then SC.BorderHover elseif here then Ui.Accent else SC.BorderDim
			name.TextColor3 = if item and item.ComingSoon then C.ComingSoon else UiConfig.Colors.Text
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
				status.TextColor3 = Ui.Accent
			else
				local elsewhere = Config.Types[item.Type].Unique and Store.slotOf(item, slot.Id)
				status.Text = if elsewhere
					then string.format(Ui.Text.EquippedElsewhere, labels[elsewhere])
					else Ui.Text.Owned
				status.TextColor3 = if elsewhere then Ui.Accent else SC.Owned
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
	local slide = Motion.slideIn(panel, away(side, rect), M.DrawerTime, M.DrawerStyle)
	for i, frame in frames do
		Motion.fadeIn(frame, M.DrawerTime, M.DrawerTime * 0.4 + (i - 1) * M.DrawerRowStagger)
	end

	local closed = false
	return {
		slotId = slot.Id,
		place = function(r)
			if closed then
				return
			end
			slide:Cancel()
			rect = r
			panel.Position, panel.Size = Layout.udim(r)
		end,
		refresh = refresh,
		close = function()
			if closed then
				return
			end
			closed = true
			slide:Cancel()
			panel.Active = false
			local offset = away(side, rect)
			local from = Layout.udim(rect)
			local target = from + UDim2.fromOffset(offset.X, offset.Y)
			local tween = Motion.tween(panel, M.DrawerTime, M.DrawerStyle, Enum.EasingDirection.In, { Position = target })
			tween.Completed:Connect(function()
				panel:Destroy()
			end)
		end,
	}
end

return Drawer
