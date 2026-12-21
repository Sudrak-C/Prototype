--!strict
-- The list in the left panel: one dark card per entity of the open tab, with
-- its round portrait, name, quote and price (or OWNED). The selected card has
-- a bright border and an ink splat faintly behind it; cards the player doesn't
-- own are dimmed; the mouse brightens them a little. On a tab switch they slide
-- in from the left one after another. Settings in ShopUiConfig.Rows.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("ShopConfig"))
local Ui = require(Shared:WaitForChild("ShopUiConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local Motion = require(script.Parent.Motion)
local Portrait = require(script.Parent.Portrait)
local Sounds = require(script.Parent.Sounds)
local Store = require(script.Parent.Store)
local Widgets = require(script.Parent.Widgets)

local R = Ui.Rows
local M = Ui.Motion

type Row = {
	entity: Config.Entity,
	frame: TextButton,
	border: ImageLabel,
	splat: ImageLabel,
	portrait: Portrait.Portrait,
	name: TextLabel,
	quote: TextLabel,
	price: TextLabel,
}

export type EntityList = {
	showTab: (tab: Config.Tab) -> (),
	select: (entity: Config.Entity) -> (),
	refresh: () -> (), -- after the player's state changed
	setVisible: (visible: boolean) -> (),
}

local EntityList = {}

local EDGE = Widgets.EDGE

-- In `panel`, from `top` to `bottom` pixels off its edges, `padding` in from
-- its sides. `onClick` runs when a card is clicked.
function EntityList.new(
	panel: Frame,
	padding: number,
	top: number,
	bottom: number,
	onClick: (entity: Config.Entity) -> ()
): EntityList
	local scroller, setHeight = Widgets.scroller(panel, padding, top, bottom)
	local rows: { Row } = {}
	local selected: Config.Entity? = nil

	local function paint(row: Row)
		local chosen = row.entity == selected
		local owned = Store.owns(row.entity)
		row.border.ImageColor3 = if chosen then R.SelectedBorder else R.BorderColor
		row.splat.Visible = chosen
		Widgets.setFill(row.frame, if owned then R.Fill else R.LockedFill)
		row.portrait.setDim(not owned)
		row.portrait.setRingColor(if chosen then R.SelectedBorder else Ui.Portrait.RingColor)
		row.name.TextColor3 = if owned or chosen then UiConfig.Colors.Text else R.LockedText
		row.quote.TextColor3 = if owned then UiConfig.Colors.TextDim else R.LockedQuote
		if owned then
			row.price.Text = Ui.Text.Owned
			row.price.TextColor3 = Ui.Colors.Owned
		else
			row.price.Text = Widgets.money(row.entity.Price)
			row.price.TextColor3 = if Store.canAfford(row.entity) then R.Price else R.CantAfford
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
			UDim2.fromOffset(EDGE, EDGE + (index - 1) * (R.Height + R.Gap)),
			UDim2.new(1, -EDGE - Widgets.SCROLLBAR, 0, R.Height),
			R.Fill,
			function()
				Sounds.play("Click")
				onClick(entity)
			end
		)
		frame.Name = entity.Name
		frame.BackgroundTransparency = R.FillTransparency
		local border = Widgets.texture(frame, R.Border, R.BorderColor, Widgets.Z.Border)
		local splat = Rough.new("ImageLabel", {
			Name = "Splat",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(R.SplatSize, R.SplatSize),
			BackgroundTransparency = 1,
			Image = Ui.Images.Splat,
			ImageColor3 = R.SplatColor,
			ImageTransparency = R.SplatTransparency,
			ScaleType = Enum.ScaleType.Stretch,
			Visible = false,
			ZIndex = Widgets.Z.Brush,
		}, frame)

		local portrait = Portrait.new(frame, entity, R.PortraitSize)
		portrait.frame.AnchorPoint = Vector2.new(0, 0.5)
		portrait.frame.Position = UDim2.new(0, R.PortraitX, 0.5, 0)

		local left = R.PortraitX + R.PortraitSize + R.TextGap
		local function line(text: string, size: number, y: number): TextLabel
			local label = Widgets.text(frame, text, size)
			label.Position = UDim2.fromOffset(left, y)
			label.Size = UDim2.new(1, -left - 12, 0, size + 2)
			label.TextXAlignment = Enum.TextXAlignment.Left
			return label
		end
		-- Name, quote and price, spread over the card's height.
		local gap = (R.Height - R.NameTextSize - R.QuoteTextSize - R.PriceTextSize - 6) / 4
		local name = line(entity.Name, R.NameTextSize, gap)
		name.FontFace = Font.new(name.FontFace.Family, Enum.FontWeight.Bold)
		local quote = line(`"{entity.Quote}"`, R.QuoteTextSize, gap * 2 + R.NameTextSize + 2)
		quote.FontFace = Font.new(quote.FontFace.Family, Enum.FontWeight.Regular, Enum.FontStyle.Italic)
		local price = line("", R.PriceTextSize, gap * 3 + R.NameTextSize + R.QuoteTextSize + 4)
		price.FontFace = Font.new(price.FontFace.Family, Enum.FontWeight.Bold)

		return {
			entity = entity,
			frame = frame,
			border = border,
			splat = splat,
			portrait = portrait,
			name = name,
			quote = quote,
			price = price,
		}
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
			setHeight(EDGE * 2 + #rows * (R.Height + R.Gap) - R.Gap)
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
		setVisible = function(visible)
			scroller.Visible = visible
		end,
	}
end

return EntityList
