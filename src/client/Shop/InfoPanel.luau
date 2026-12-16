--!strict
-- The right panel: the selected entity's name, quote, stats and abilities,
-- then its price and the buy / roll list button.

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

export type InfoPanel = {
	show: (entity: Config.Entity) -> (),
	refresh: () -> (), -- after the player's state changed
}

local InfoPanel = {}

local STATS = { "Health", "WalkSpeed", "SprintSpeed", "Stamina" }
local EDGE = 4 -- room for the borders, which the scroller would cut off

-- `onAction` runs when the big button is clicked, whatever it says.
function InfoPanel.new(panel: Frame, size: Vector2, onAction: (entity: Config.Entity) -> ()): InfoPanel
	local pad = Layout.PanelPadding
	local width = size.X - pad * 2
	local current: Config.Entity? = nil

	-- A full-width line of text at height y.
	local function line(text: string, y: number, height: number, textSize: number, color: Color3?): TextLabel
		local label = Widgets.text(panel, text, textSize, color)
		label.Position = UDim2.fromOffset(pad, y)
		label.Size = UDim2.fromOffset(width, height)
		return label
	end

	local name = line("", pad, 34, 32)
	local quote = line("", pad + 34, 38, 18, UiConfig.Colors.TextDim)
	quote.TextWrapped = true
	quote.FontFace = Font.new(quote.FontFace.Family, Enum.FontWeight.Regular, Enum.FontStyle.Italic)

	local y = pad + 34 + 38 + 6
	local divider = Rough.line(panel, width, 1, C.BorderDim)
	divider.Position = UDim2.fromOffset(pad, y)
	divider.ZIndex = Widgets.Z.Content
	y += 8

	local values: { [string]: TextLabel } = {}
	for _, key in STATS do
		local label = line((Ui.Text.Stats :: any)[key], y, 24, 19, UiConfig.Colors.TextDim)
		label.TextXAlignment = Enum.TextXAlignment.Left
		local value = line("", y, 24, 19)
		value.TextXAlignment = Enum.TextXAlignment.Right
		values[key] = value
		y += 24
	end

	y += 6
	line(Ui.Text.Abilities, y, 24, 20, C.Warning)
	y += 26

	-- The button and the price keep to the bottom; abilities get what's left.
	local buttonY = size.Y - pad - Layout.ButtonHeight
	local priceY = buttonY - 42
	local price = line("", priceY, 36, 28)
	local area = Vector2.new(width + EDGE * 2, priceY - 6 - y)
	local scroller, setHeight = Widgets.scroller(panel, Vector2.new(pad - EDGE, y), area)
	local boxes: { Frame } = {}

	local button = Widgets.button(
		panel,
		UDim2.fromOffset(pad, buttonY),
		UDim2.fromOffset(width, Layout.ButtonHeight),
		24,
		{ text = "", fill = C.ButtonQuiet, color = UiConfig.Colors.Text, enabled = false },
		function()
			if current then
				onAction(current)
			end
		end
	)

	local function makeAbility(ability: Config.Ability, index: number, boxWidth: number): Frame
		local box = Rough.new("Frame", {
			Position = UDim2.fromOffset(EDGE, EDGE + (index - 1) * (Layout.AbilityHeight + Layout.RowGap)),
			Size = UDim2.fromOffset(boxWidth, Layout.AbilityHeight),
			BackgroundColor3 = C.RowFill,
			BorderSizePixel = 0,
		}, scroller)
		Widgets.texture(box, "Double", C.BorderDim, Widgets.Z.Border)
		Widgets.icon(box, ability.Icon, Layout.AbilityIcon, 12)

		local left = 12 + Layout.AbilityIcon + 10
		local title = Widgets.text(box, ability.Name, 19)
		title.Position = UDim2.new(0, left, 0, 8)
		title.Size = UDim2.new(1, -left - 12, 0, 20)
		title.TextXAlignment = Enum.TextXAlignment.Left
		local description = Widgets.text(box, ability.Description, 15, UiConfig.Colors.TextDim)
		description.Position = UDim2.new(0, left, 0, 27)
		description.Size = UDim2.new(1, -left - 12, 0, 30)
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
		local owned = Store.owns(entity)
		local affordable = Store.canAfford(entity)
		price.Text = if owned then Ui.Text.Owned else Widgets.price(entity.Price)
		price.TextColor3 = if owned then C.Owned elseif affordable then UiConfig.Colors.Text else C.CantAfford

		if not owned then
			button.set({
				text = Ui.Text.Purchase,
				fill = if affordable then C.ButtonFill else C.ButtonDisabled,
				color = if affordable then UiConfig.Colors.Text else C.TextDisabled,
				enabled = affordable,
			})
		elseif Store.inRollList(entity) then
			button.set({ text = Ui.Text.Remove, fill = C.ButtonQuiet, color = UiConfig.Colors.Text, enabled = true })
		else
			button.set({ text = Ui.Text.Add, fill = C.ButtonFill, color = UiConfig.Colors.Text, enabled = true })
		end
	end

	return {
		show = function(entity)
			current = entity
			name.Text = entity.Name
			quote.Text = `"{entity.Quote}"`
			for _, key in STATS do
				values[key].Text = tostring((entity.Stats :: any)[key])
			end
			for _, box in boxes do
				box:Destroy()
			end
			table.clear(boxes)
			local height = EDGE * 2 + #entity.Abilities * (Layout.AbilityHeight + Layout.RowGap) - Layout.RowGap
			-- Narrower when there's a scroll bar.
			local boxWidth = if height > area.Y then width - 6 else width
			for i, ability in entity.Abilities do
				boxes[i] = makeAbility(ability, i, boxWidth)
			end
			scroller.CanvasPosition = Vector2.zero
			setHeight(height)
			refresh()
		end,
		refresh = refresh,
	}
end

return InfoPanel
