--!strict
-- The right panel: the selected entity's name, quote, stat bars and abilities,
-- then its price and the buy / roll list button. On every selection the bars
-- fill from 0 and their numbers count up (ShopUiConfig.Motion).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("ShopConfig"))
local Ui = require(Shared:WaitForChild("ShopUiConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local ShopStats = require(Shared:WaitForChild("ShopStats"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local Motion = require(script.Parent.Motion)
local Store = require(script.Parent.Store)
local Widgets = require(script.Parent.Widgets)

local C = Ui.Colors
local Layout = Ui.Layout
local M = Ui.Motion

export type InfoPanel = {
	show: (entity: Config.Entity) -> (),
	fadeIn: () -> (), -- the contents, not the panel
	refresh: () -> (), -- after the player's state changed
}

type Bar = { value: TextLabel, fill: Frame, count: NumberValue, target: number, tweens: { Tween } }

local InfoPanel = {}

local STATS = { "Health", "WalkSpeed", "SprintSpeed", "Stamina" }
local EDGE = Widgets.EDGE

-- 24 -> "24", 16.5 -> "16.5", counting up to `target` in its own precision.
local function formatStat(value: number, target: number): string
	if target == math.floor(target) then
		return string.format("%d", math.round(value))
	end
	return string.format("%g", math.round(value * 10) / 10)
end

-- `onAction` runs when the big button is clicked, whatever it says.
function InfoPanel.new(panel: Frame, onAction: (entity: Config.Entity) -> ()): InfoPanel
	local pad = Layout.PanelPadding
	local current: Config.Entity? = nil

	-- Everything inside the border, so it can fade without it.
	local content = Rough.holder(panel, UDim2.fromScale(1, 1))
	content.ZIndex = Widgets.Z.Content

	-- A full-width line of text at height y.
	local function line(text: string, y: number, height: number, textSize: number, color: Color3?): TextLabel
		local label = Widgets.text(content, text, textSize, color)
		label.Position = UDim2.fromOffset(pad, y)
		label.Size = UDim2.new(1, -pad * 2, 0, height)
		return label
	end

	local name = line("", pad, 34, 32)
	local quote = line("", pad + 34, 38, 18, UiConfig.Colors.TextDim)
	quote.TextWrapped = true
	quote.FontFace = Font.new(quote.FontFace.Family, Enum.FontWeight.Regular, Enum.FontStyle.Italic)

	local y = pad + 34 + 38 + 6
	local divider = Rough.line(content, 0, 1, C.BorderDim)
	divider.Size = UDim2.new(1, -pad * 2, 0, 4)
	divider.Position = UDim2.fromOffset(pad, y)
	divider.ZIndex = Widgets.Z.Content
	y += 8

	local bars: { Bar } = {}
	local statSize = Widgets.textSize(Layout.StatTextSize)
	for i, key in STATS do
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
		}, content)
		local fill = Rough.new("Frame", {
			Size = UDim2.fromScale(0, 1),
			BackgroundColor3 = C.Bar,
			BackgroundTransparency = 1 - Ui.StatBars.Opacity,
			BorderSizePixel = 0,
		}, back)
		bars[i] = { value = value, fill = fill, count = Instance.new("NumberValue"), target = 0, tweens = {} }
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
	local scroller, setHeight = Widgets.scroller(content, pad, y, priceY + 4)
	local boxes: { Frame } = {}

	local button = Widgets.button(
		content,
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

	-- Every bar from 0 to its value, one shortly after the other.
	local function fillBars(stats: any)
		for i, bar in bars do
			for _, tween in bar.tweens do
				tween:Cancel()
			end
			table.clear(bar.tweens)
			local key = STATS[i]
			local amount: number? = stats and stats[key]
			local full = (Ui.StatBars.Full :: any)[key]
			bar.fill.Size = UDim2.fromScale(0, 1)
			if not amount then
				bar.value.Text = "-"
				continue
			end
			local target = amount
			bar.target = target
			bar.count.Value = 0
			bar.value.Text = formatStat(0, target)
			local info = TweenInfo.new(
				M.StatFillTime,
				M.StatFillStyle,
				Enum.EasingDirection.Out,
				0,
				false,
				(i - 1) * M.StatStagger
			)
			bar.tweens = {
				TweenService:Create(bar.fill, info, { Size = UDim2.fromScale(math.clamp(target / full, 0, 1), 1) }),
				TweenService:Create(bar.count, info, { Value = target }),
			}
			for _, tween in bar.tweens do
				tween:Play()
			end
		end
	end
	for _, bar in bars do
		bar.count.Changed:Connect(function(value)
			bar.value.Text = formatStat(value, bar.target)
		end)
	end

	local function refresh()
		local entity = current
		if not entity then
			return
		end
		local colors = (Ui.TabColors :: any)[entity.Tab]
		local owned = Store.owns(entity)
		local affordable = Store.canAfford(entity)
		price.Text = if owned then Ui.Text.Owned else Widgets.price(entity.Price)
		price.TextColor3 = if owned then C.Owned elseif affordable then UiConfig.Colors.Text else colors.CantAfford

		if not owned then
			button.set({
				text = Ui.Text.Purchase,
				fill = if affordable then colors.Button else C.ButtonDisabled,
				color = if affordable then UiConfig.Colors.Text else C.TextDisabled,
				enabled = affordable,
			})
		elseif Store.inRollList(entity) then
			button.set({ text = Ui.Text.Remove, fill = C.ButtonQuiet, color = UiConfig.Colors.Text, enabled = true })
		else
			button.set({ text = Ui.Text.Add, fill = colors.Button, color = UiConfig.Colors.Text, enabled = true })
		end
	end

	return {
		show = function(entity)
			current = entity
			name.Text = entity.Name
			quote.Text = `"{entity.Quote}"`
			header.TextColor3 = Widgets.accent(entity.Tab)
			fillBars(ShopStats.of(entity))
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
		fadeIn = function()
			Motion.fadeIn(content, M.InfoFadeTime)
		end,
		refresh = refresh,
	}
end

return InfoPanel
