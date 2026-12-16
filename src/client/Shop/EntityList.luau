--!strict
-- The left panel: one row per entity of the open tab, with its price or OWNED.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("ShopConfig"))
local Ui = require(Shared:WaitForChild("ShopUiConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local Sounds = require(script.Parent.Sounds)
local Store = require(script.Parent.Store)
local Widgets = require(script.Parent.Widgets)

local C = Ui.Colors
local Layout = Ui.Layout

type Row = { entity: Config.Entity, frame: TextButton, brush: ImageLabel, name: TextLabel, price: TextLabel }

export type EntityList = {
	showTab: (tab: Config.Tab) -> (),
	select: (entity: Config.Entity) -> (),
	refresh: () -> (), -- after the player's state changed
}

local EntityList = {}

local EDGE = 4 -- room for the borders, which the scroller would cut off
local SCROLLBAR = 10

function EntityList.new(panel: Frame, size: Vector2, onSelect: (entity: Config.Entity) -> ()): EntityList
	local pad = Layout.PanelPadding - EDGE
	local area = Vector2.new(size.X - pad * 2, size.Y - pad * 2)
	local scroller, setHeight = Widgets.scroller(panel, Vector2.new(pad, pad), area)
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
				then C.CantAfford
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
			UDim2.fromOffset(area.X - EDGE - SCROLLBAR, Layout.RowHeight),
			C.RowFill,
			function()
				Sounds.play("Click")
				onSelect(entity)
			end
		)
		Widgets.hoverBorder(frame, C.BorderDim)
		local brush = Widgets.texture(frame, "Brush", C.Brush, Widgets.Z.Brush)
		brush.Visible = false

		Widgets.icon(frame, entity.Icon, Layout.RowIcon, 12)
		local left = 12 + Layout.RowIcon + 12
		local priceWidth = 76
		local name = Widgets.text(frame, entity.Name, Layout.RowTextSize)
		name.Position = UDim2.fromOffset(left, 0)
		name.Size = UDim2.new(1, -left - priceWidth - 20, 1, 0)
		name.TextXAlignment = Enum.TextXAlignment.Left
		local price = Widgets.text(frame, "", Layout.RowTextSize - 3)
		price.Position = UDim2.new(1, -priceWidth - 14, 0, 0)
		price.Size = UDim2.new(0, priceWidth, 1, 0)
		price.TextXAlignment = Enum.TextXAlignment.Right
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
		end,
		select = function(entity)
			selected = entity
			refresh()
		end,
		refresh = refresh,
	}
end

return EntityList
