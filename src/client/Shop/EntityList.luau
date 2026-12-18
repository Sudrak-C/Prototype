--!strict
-- The left panel: one row per entity of the open tab, with its price or OWNED
-- under the name. On a tab switch the rows slide in from the left one after
-- another (ShopUiConfig.Motion).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("ShopConfig"))
local Ui = require(Shared:WaitForChild("ShopUiConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local Motion = require(script.Parent.Motion)
local Sounds = require(script.Parent.Sounds)
local Store = require(script.Parent.Store)
local Tint = require(script.Parent.Tint)
local Widgets = require(script.Parent.Widgets)

local C = Ui.Colors
local Layout = Ui.Layout
local M = Ui.Motion

type Row = { entity: Config.Entity, frame: TextButton, brush: ImageLabel, name: TextLabel, price: TextLabel }

export type EntityList = {
	showTab: (tab: Config.Tab) -> (),
	select: (entity: Config.Entity) -> (),
	refresh: () -> (), -- after the player's state changed
}

local EntityList = {}

local EDGE = Widgets.EDGE

-- The rows' shading follows `tint`.
function EntityList.new(panel: Frame, tint: Tint.Tint, onSelect: (entity: Config.Entity) -> ()): EntityList
	local pad = Layout.PanelPadding
	local scroller, setHeight = Widgets.scroller(panel, pad, pad - EDGE, pad - EDGE)
	local rows: { Row } = {}
	local selected: Config.Entity? = nil

	local function paint(row: Row)
		local chosen = row.entity == selected
		row.brush.Visible = chosen
		row.name.TextColor3 = if chosen then C.OnBrush else UiConfig.Colors.Text
		if Store.owns(row.entity) then
			row.price.Text = Ui.Text.Owned
			row.price.TextColor3 = if chosen then C.OnBrush else C.Owned
		else
			row.price.Text = Widgets.price(row.entity.Price)
			row.price.TextColor3 = if not Store.canAfford(row.entity)
				then (Ui.TabColors :: any)[row.entity.Tab].CantAfford
				elseif chosen then C.OnBrush
				else UiConfig.Colors.Text
		end
	end

	local function refresh()
		for _, row in rows do
			paint(row)
		end
	end

	local function makeRow(entity: Config.Entity, index: number): Row
		local frame = Widgets.clickable(
			scroller,
			UDim2.fromOffset(EDGE, EDGE + (index - 1) * (Layout.RowHeight + Layout.RowGap)),
			UDim2.new(1, -EDGE - Widgets.SCROLLBAR, 0, Layout.RowHeight),
			C.RowFill,
			function()
				Sounds.play("Click")
				onSelect(entity)
			end
		)
		Widgets.rowShade(frame, tint)
		Widgets.hoverBorder(frame, C.BorderDim)
		local brush = Widgets.texture(frame, "Brush", C.Brush, Widgets.Z.Brush)
		brush.Visible = false

		Widgets.icon(frame, entity.Icon, Layout.RowIcon, 12)
		local left = 12 + Layout.RowIcon + 14
		local name = Widgets.text(frame, entity.Name, Widgets.textSize(Layout.RowTextSize))
		name.Position = UDim2.new(0, left, 0.13, 0)
		name.Size = UDim2.new(1, -left - 12, 0.4, 0)
		name.TextXAlignment = Enum.TextXAlignment.Left
		local price = Widgets.text(frame, "", Widgets.textSize(Layout.PriceTextSize))
		price.Position = UDim2.new(0, left, 0.52, 0)
		price.Size = UDim2.new(1, -left - 12, 0.34, 0)
		price.TextXAlignment = Enum.TextXAlignment.Left
		return { entity = entity, frame = frame, brush = brush, name = name, price = price }
	end

	return {
		showTab = function(tab)
			for _, row in rows do
				row.frame:Destroy()
			end
			table.clear(rows)
			for _, entity in Config.Entities do
				if entity.Tab == tab then
					table.insert(rows, makeRow(entity, #rows + 1))
				end
			end
			scroller.CanvasPosition = Vector2.zero
			setHeight(EDGE * 2 + #rows * (Layout.RowHeight + Layout.RowGap) - Layout.RowGap)
			refresh()
			for i, row in rows do
				local delay = (i - 1) * M.RowStagger
				Motion.slideIn(row.frame, Vector2.new(-M.RowSlide, 0), M.RowSlideTime, M.RowSlideStyle, delay)
				Motion.fadeIn(row.frame, M.RowSlideTime, delay)
			end
		end,
		select = function(entity)
			selected = entity
			refresh()
		end,
		refresh = refresh,
	}
end

return EntityList
