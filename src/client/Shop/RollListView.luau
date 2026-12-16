--!strict
-- The ROLL LIST tab: the Protectors and Hunters the player can be rolled as,
-- each with a remove button.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("ShopConfig"))
local Ui = require(Shared:WaitForChild("ShopUiConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local Store = require(script.Parent.Store)
local Widgets = require(script.Parent.Widgets)

local C = Ui.Colors
local Layout = Ui.Layout

export type RollListView = {
	refresh: () -> (), -- after the player's state changed
}

local RollListView = {}

local EDGE = 4 -- room for the borders, which the scroller would cut off
local SCROLLBAR = 10
local HEADER = 36
local WARNING = 30
local NOTE = 56
local REMOVE = Vector2.new(112, 38)

local entities: { [string]: Config.Entity } = {}
for _, entity in Config.Entities do
	entities[entity.Name] = entity
end

local function makeGroup(
	parent: Instance,
	position: UDim2,
	size: Vector2,
	tab: Config.Tab,
	title: string,
	warningText: string,
	onRemove: (entity: Config.Entity) -> ()
): () -> ()
	local pad = Layout.PanelPadding
	local panel = Widgets.panel(
		parent,
		position,
		UDim2.fromOffset(size.X, size.Y),
		C.PanelFill,
		Ui.PanelTransparency
	)
	local header = Widgets.text(panel, "", 24)
	header.Position = UDim2.fromOffset(pad, pad)
	header.Size = UDim2.fromOffset(size.X - pad * 2, HEADER)
	local warning = Widgets.text(panel, warningText, 19, C.Warning)
	warning.Position = UDim2.fromOffset(pad, pad + HEADER + 6)
	warning.Size = UDim2.fromOffset(size.X - pad * 2, WARNING)

	local top = pad + HEADER + 4
	local area = Vector2.new(size.X - (pad - EDGE) * 2, size.Y - top - pad)
	local scroller, setHeight = Widgets.scroller(panel, Vector2.new(pad - EDGE, top), area)
	local rows: { Frame } = {}

	return function()
		local list = Store.get().RollList[tab]
		header.Text = `{title}   {#list} / {Config.RollListLimits[tab]}`
		warning.Visible = #list == 0
		for _, row in rows do
			row:Destroy()
		end
		table.clear(rows)
		for i, name in list do
			local entity = entities[name]
			if not entity then
				continue
			end
			local row = Rough.new("Frame", {
				Position = UDim2.fromOffset(EDGE, EDGE + (i - 1) * (Layout.RowHeight + Layout.RowGap)),
				Size = UDim2.fromOffset(area.X - EDGE - SCROLLBAR, Layout.RowHeight),
				BackgroundColor3 = C.RowFill,
				BorderSizePixel = 0,
			}, scroller)
			Widgets.texture(row, "Double", C.BorderDim, Widgets.Z.Border)
			Widgets.icon(row, entity.Icon, Layout.RowIcon, 12)
			local left = 12 + Layout.RowIcon + 12
			local label = Widgets.text(row, name, Layout.RowTextSize)
			label.Position = UDim2.fromOffset(left, 0)
			label.Size = UDim2.new(1, -left - REMOVE.X - 24, 1, 0)
			label.TextXAlignment = Enum.TextXAlignment.Left
			Widgets.button(
				row,
				UDim2.new(1, -REMOVE.X - 12, 0.5, -REMOVE.Y / 2),
				UDim2.fromOffset(REMOVE.X, REMOVE.Y),
				17,
				{ text = Ui.Text.RemoveShort, fill = C.ButtonQuiet, color = UiConfig.Colors.Text, enabled = true },
				function()
					onRemove(entity)
				end
			)
			table.insert(rows, row)
		end
		setHeight(EDGE * 2 + #list * (Layout.RowHeight + Layout.RowGap) - Layout.RowGap)
	end
end

function RollListView.new(parent: Frame, size: Vector2, onRemove: (entity: Config.Entity) -> ()): RollListView
	local groupSize = Vector2.new((size.X - Layout.Gap) / 2, size.Y - NOTE)
	local refreshProtectors = makeGroup(
		parent,
		UDim2.new(),
		groupSize,
		"Protectors",
		Ui.Text.Tabs.Protectors,
		Ui.Text.EmptyProtectors,
		onRemove
	)
	local refreshHunters = makeGroup(
		parent,
		UDim2.fromOffset(groupSize.X + Layout.Gap, 0),
		groupSize,
		"Hunters",
		Ui.Text.Tabs.Hunters,
		Ui.Text.EmptyHunters,
		onRemove
	)
	local note = Widgets.text(parent, Ui.Text.RollNote, 19, UiConfig.Colors.TextDim)
	note.Position = UDim2.fromOffset(0, size.Y - NOTE + 8)
	note.Size = UDim2.fromOffset(size.X, NOTE - 8)
	note.TextWrapped = true

	return {
		refresh = function()
			refreshProtectors()
			refreshHunters()
		end,
	}
end

return RollListView
