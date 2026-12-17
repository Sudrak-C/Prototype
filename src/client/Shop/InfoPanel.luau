--!strict
-- The right panel: the selected entity's name, quote, stat bars and abilities,
-- then its price and the buy / roll list button.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("ShopConfig"))
local Ui = require(Shared:WaitForChild("ShopUiConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local ShopStats = require(Shared:WaitForChild("ShopStats"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local Store = require(script.Parent.Store)
local Widgets = require(script.Parent.Widgets)

local C = Ui.Colors
local Layout = Ui.Layout

export type InfoPanel = {
	show: (entity: Config.Entity) -> (),
	refresh: () -> (), -- after the player's state changed
}

local InfoPanel = {}

local STATS = { "Health", "WalkSpeed", "SprintSpeed", "Stamina" }
local EDGE = Widgets.EDGE
local BLACK = Color3.new(0, 0, 0)

-- `onAction` runs when the big button is clicked, whatever it says.
function InfoPanel.new(panel: Frame, onAction: (entity: Config.Entity) -> ()): InfoPanel
	local pad = Layout.PanelPadding
	local current: Config.Entity? = nil

	-- A full-width line of text at height y.
	local function line(text: string, y: number, height: number, textSize: number, color: Color3?): TextLabel
		local label = Widgets.text(panel, text, textSize, color)
		label.Position = UDim2.fromOffset(pad, y)
		label.Size = UDim2.new(1, -pad * 2, 0, height)
		return label
	end

	local name = line("", pad, 34, 32)
	local quote = line("", pad + 34, 38, 18, UiConfig.Colors.TextDim)
	quote.TextWrapped = true
	quote.FontFace = Font.new(quote.FontFace.Family, Enum.FontWeight.Regular, Enum.FontStyle.Italic)

	local y = pad + 34 + 38 + 6
	local divider = Rough.line(panel, 0, 1, C.BorderDim)
	divider.Size = UDim2.new(1, -pad * 2, 0, 4)
	divider.Position = UDim2.fromOffset(pad, y)
	divider.ZIndex = Widgets.Z.Content
	y += 8

	local bars: { [string]: { value: TextLabel, fill: Frame } } = {}
	local statSize = Widgets.textSize(Layout.StatTextSize)
	for _, key in STATS do
		local label = line((Ui.Text.Stats :: any)[key], y, statSize + 4, statSize, UiConfig.Colors.TextDim)
		label.TextXAlignment = Enum.TextXAlignment.Left
		local value = line("", y, statSize + 4, statSize)
		value.TextXAlignment = Enum.TextXAlignment.Right
		y += statSize + 4
		local back = Rough.new("Frame", {
			Position = UDim2.fromOffset(pad, y),
			Size = UDim2.new(1, -pad * 2, 0, Ui.StatBars.Height),
			BackgroundColor3 = C.BarBack,
			BorderSizePixel = 0,
			ZIndex = Widgets.Z.Content,
		}, panel)
		local fill = Rough.new("Frame", { BorderSizePixel = 0 }, back)
		bars[key] = { value = value, fill = fill }
		y += Ui.StatBars.Height + 5
	end

	y += 5
	local headerSize = Widgets.textSize(Layout.HeaderTextSize)
	local header = line(Ui.Text.Abilities, y, headerSize + 4, headerSize)
	y += headerSize + 6

	-- The button and the price keep to the bottom; abilities get what's left.
	local buttonY = pad + Layout.ButtonHeight -- from the bottom
	local priceSize = Widgets.textSize(Layout.BigPriceTextSize)
	local priceY = buttonY + priceSize + 12
	local price = line("", 0, priceSize + 4, priceSize)
	price.Position = UDim2.new(0, pad, 1, -priceY)
	local scroller, setHeight = Widgets.scroller(panel, pad, y, priceY + 4)
	local boxes: { Frame } = {}

	local button = Widgets.button(
		panel,
		UDim2.new(0, pad, 1, -buttonY),
		UDim2.new(1, -pad * 2, 0, Layout.ButtonHeight),
		Widgets.textSize(Layout.ButtonTextSize),
		{ text = "", fill = C.ButtonQuiet, color = UiConfig.Colors.Text, enabled = false },
		function()
			if current then
				onAction(current)
			end
		end
	)

	local function makeAbility(ability: Config.Ability, index: number): Frame
		local box = Rough.new("Frame", {
			Position = UDim2.fromOffset(EDGE, EDGE + (index - 1) * (Layout.AbilityHeight + Layout.RowGap)),
			Size = UDim2.new(1, -EDGE - Widgets.SCROLLBAR, 0, Layout.AbilityHeight),
			BackgroundColor3 = C.RowFill,
			BorderSizePixel = 0,
		}, scroller)
		Widgets.texture(box, "Double", C.BorderDim, Widgets.Z.Border)
		Widgets.icon(box, ability.Icon, Layout.AbilityIcon, 12)

		local left = 12 + Layout.AbilityIcon + 12
		local titleSize = Widgets.textSize(Layout.AbilityTextSize)
		local title = Widgets.text(box, ability.Name, titleSize)
		title.Position = UDim2.fromOffset(left, 9)
		title.Size = UDim2.new(1, -left - 10, 0, titleSize + 2)
		title.TextXAlignment = Enum.TextXAlignment.Left
		local below = 9 + titleSize + 2
		local description = Widgets.text(
			box,
			ability.Description,
			Widgets.textSize(Layout.DescriptionTextSize),
			UiConfig.Colors.TextDim
		)
		description.Position = UDim2.fromOffset(left, below)
		description.Size = UDim2.new(1, -left - 10, 1, -below - 8)
		description.TextWrapped = true
		description.TextXAlignment = Enum.TextXAlignment.Left
		description.TextYAlignment = Enum.TextYAlignment.Top
		return box
	end

	local function refresh()
		local entity = current
		if not entity then
			return
		end
		local accent = Widgets.accent(entity.Tab)
		local accentFill = accent:Lerp(BLACK, Ui.ButtonShade)
		local owned = Store.owns(entity)
		local affordable = Store.canAfford(entity)
		price.Text = if owned then Ui.Text.Owned else Widgets.price(entity.Price)
		price.TextColor3 = if owned then C.Owned elseif affordable then accent else C.CantAfford

		if not owned then
			button.set({
				text = Ui.Text.Purchase,
				fill = if affordable then accentFill else C.ButtonDisabled,
				color = if affordable then UiConfig.Colors.Text else C.TextDisabled,
				enabled = affordable,
				hover = accent,
			})
		elseif Store.inRollList(entity) then
			button.set({
				text = Ui.Text.Remove,
				fill = C.ButtonQuiet,
				color = UiConfig.Colors.Text,
				enabled = true,
				hover = accent,
			})
		else
			button.set({
				text = Ui.Text.Add,
				fill = accentFill,
				color = UiConfig.Colors.Text,
				enabled = true,
				hover = accent,
			})
		end
	end

	return {
		show = function(entity)
			current = entity
			name.Text = entity.Name
			quote.Text = `"{entity.Quote}"`
			local accent = Widgets.accent(entity.Tab)
			header.TextColor3 = accent
			local stats = ShopStats.of(entity) :: any
			for key, bar in bars do
				local amount: number? = stats and stats[key]
				local full = (Ui.StatBars.Full :: any)[key]
				bar.value.Text = if amount then string.format("%g", math.round(amount * 10) / 10) else "-"
				bar.fill.Size = UDim2.fromScale(math.clamp((amount or 0) / full, 0, 1), 1)
				bar.fill.BackgroundColor3 = accent
			end
			for _, box in boxes do
				box:Destroy()
			end
			table.clear(boxes)
			for i, ability in entity.Abilities do
				boxes[i] = makeAbility(ability, i)
			end
			scroller.CanvasPosition = Vector2.zero
			setHeight(EDGE * 2 + #entity.Abilities * (Layout.AbilityHeight + Layout.RowGap) - Layout.RowGap)
			refresh()
		end,
		refresh = refresh,
	}
end

return InfoPanel
