--!strict
-- The right side of the shop, with no frame, on a faint grime layer that fades
-- out towards the middle: the selected entity's name (a brush stroke in the
-- role colour behind it), quote, sketchy stat bars, and its abilities as stamp
-- rings with a name and a short line (hover one for the full text on a torn
-- note). At the bottom the status line: the price, OWNED or OWNED · IN ROLL
-- LIST, with a hint of what clicking the row (or the status line) does. On
-- every selection the bars fill from 0 and their numbers count up.
-- Settings in ShopUiConfig.Info, StatBars and Status.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("ShopConfig"))
local Ui = require(Shared:WaitForChild("ShopUiConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local ShopStats = require(Shared:WaitForChild("ShopStats"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local Note = require(script.Parent.Parent.Armory.Note)
local Motion = require(script.Parent.Motion)
local Sounds = require(script.Parent.Sounds)
local Store = require(script.Parent.Store)
local Tint = require(script.Parent.Tint)
local Widgets = require(script.Parent.Widgets)

local I = Ui.Info
local B = Ui.StatBars
local S = Ui.Status
local M = Ui.Motion

export type InfoPanel = {
	frame: Frame,
	show: (entity: Config.Entity) -> (),
	-- The ROLL LIST tab: no entity, only the counts and how the list works.
	showRollList: () -> (),
	fadeIn: () -> (), -- the contents
	refresh: () -> (), -- after the player's state changed
}

type Bar = { value: TextLabel, fill: Frame, count: NumberValue, target: number, tweens: { Tween } }

local InfoPanel = {}

local STATS = { "Health", "WalkSpeed", "SprintSpeed", "Stamina" }
local BLACK = Color3.new(0, 0, 0)

-- 24 -> "24", 16.5 -> "16.5", counting up to `target` in its own precision.
local function formatStat(value: number, target: number): string
	if target == math.floor(target) then
		return string.format("%d", math.round(value))
	end
	return string.format("%g", math.round(value * 10) / 10)
end

-- A few thin lines across `parent`, `width` long, a little uneven: each one
-- in pieces at slightly different heights, some stopping a bit early.
local function sketch(parent: Instance, width: number, seed: number, color: Color3, transparency: { number }, lines: number)
	local random = Random.new(seed)
	for line = 1, lines do
		local thickness = random:NextInteger(B.Thickness[1], B.Thickness[2])
		local base = (B.Height - thickness) * (line - 0.5) / lines
		local length = width * (1 - random:NextNumber(0, B.Shorten))
		local start = random:NextNumber(0, width * B.Shorten / 2)
		local alpha = random:NextNumber(transparency[1], transparency[2])
		local pieces = math.max(B.Pieces, 1)
		for piece = 1, pieces do
			local from = start + (length - start) * (piece - 1) / pieces
			local to = start + (length - start) * piece / pieces
			local y = math.clamp(base + random:NextInteger(-B.Wobble, B.Wobble), 0, B.Height - thickness)
			Rough.new("Frame", {
				Position = UDim2.fromOffset(math.round(from), math.round(y)),
				Size = UDim2.fromOffset(math.max(math.round(to - from) + 1, 1), thickness),
				BackgroundColor3 = color,
				BackgroundTransparency = alpha,
				BorderSizePixel = 0,
				ZIndex = Widgets.Z.Content,
			}, parent)
		end
	end
end

-- On the right of `canvas`. The grime and the brush follow `tint`. Ability
-- notes go on `note`. `onAction` runs when the status line is clicked.
function InfoPanel.new(canvas: Instance, tint: Tint.Tint, note: Note.Note, onAction: (entity: Config.Entity) -> ()): InfoPanel
	local current: Config.Entity? = nil

	-- The faint grime, from the right edge, fading in from its inner edge.
	local grime = Rough.new("ImageLabel", {
		Name = "InfoGrime",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0, I.GrimeWidth, 1, 0),
		BackgroundTransparency = 1,
		Image = Ui.Images.Grime,
		ImageTransparency = I.GrimeTransparency,
		ScaleType = Enum.ScaleType.Crop,
		ZIndex = 2,
	}, canvas)
	tint.bind(grime, "ImageColor3", function(color)
		return color:Lerp(BLACK, I.GrimeDarken)
	end)
	Rough.new("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(math.clamp(I.GrimeFade, 0.01, 0.99), 0),
			NumberSequenceKeypoint.new(1, 0),
		}),
	}, grime)

	local frame = Rough.new("Frame", {
		Name = "Info",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -I.Right, 0, 0),
		Size = UDim2.new(0, I.Width, 1, 0),
		BackgroundTransparency = 1,
		ZIndex = 3,
	}, canvas)
	local content = Rough.holder(frame, UDim2.fromScale(1, 1))
	content.Name = "Content"
	content.ZIndex = Widgets.Z.Content

	-- The name, with the brush stroke behind it as wide as the text.
	local name = Widgets.text(content, "", I.NameTextSize)
	name.Position = UDim2.fromOffset(0, I.NameY)
	name.Size = UDim2.fromOffset(I.Width, I.NameTextSize + 6)
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.FontFace = Font.new(name.FontFace.Family, Enum.FontWeight.Bold)
	local brushHolder: Frame? = nil
	if I.NameBrushTransparency < 1 then
		local holder = Rough.new("Frame", {
			Name = "NameBrush",
			Position = UDim2.fromOffset(-14, I.NameY - 2),
			Size = UDim2.fromOffset(I.Width, I.NameTextSize + 10),
			BackgroundTransparency = 1,
			ZIndex = Widgets.Z.Brush,
		}, content)
		local brush = Widgets.texture(holder, "Brush", Color3.new(1, 1, 1), Widgets.Z.Brush)
		brush.ImageTransparency = I.NameBrushTransparency
		tint.bind(brush, "ImageColor3")
		brushHolder = holder
	end
	-- The brush as long as the name (+ a little), measured in layout pixels.
	local function fitBrush(text: string)
		local holder = brushHolder
		if not holder then
			return
		end
		local params = Instance.new("GetTextBoundsParams")
		params.Text = text
		params.Font = name.FontFace
		params.Size = I.NameTextSize
		params.Width = I.Width
		local ok, bounds = pcall(TextService.GetTextBoundsAsync, TextService, params)
		local width = if ok then bounds.X + 36 else I.Width
		holder.Size = UDim2.fromOffset(math.min(width, I.Width + 14), I.NameTextSize + 10)
	end

	local y = I.NameY + I.NameTextSize + 6 + I.QuoteGap
	local quote = Widgets.text(content, "", I.QuoteTextSize, UiConfig.Colors.TextDim)
	quote.Position = UDim2.fromOffset(0, y)
	quote.Size = UDim2.new(1, 0, 0, I.QuoteTextSize + 4)
	quote.TextXAlignment = Enum.TextXAlignment.Left
	quote.FontFace = Font.new(quote.FontFace.Family, Enum.FontWeight.Regular, Enum.FontStyle.Italic)
	y += I.QuoteTextSize + 4 + I.StatsGap

	-- The stats: the label on the left, the number on the right, the bar under.
	local stats = Rough.holder(content, UDim2.fromScale(1, 1))
	stats.Name = "Stats"
	local bars: { Bar } = {}
	for i, key in STATS do
		local label = Widgets.text(stats, (Ui.Text.Stats :: any)[key], I.StatTextSize, UiConfig.Colors.TextDim)
		label.Position = UDim2.fromOffset(0, y)
		label.Size = UDim2.new(1, 0, 0, I.StatTextSize + 4)
		label.TextXAlignment = Enum.TextXAlignment.Left
		local value = Widgets.text(stats, "", I.StatTextSize)
		value.Position = UDim2.fromOffset(0, y)
		value.Size = UDim2.new(1, 0, 0, I.StatTextSize + 4)
		value.TextXAlignment = Enum.TextXAlignment.Right
		value.FontFace = Font.new(value.FontFace.Family, Enum.FontWeight.Bold)
		y += I.StatTextSize + 4

		local band = Rough.new("Frame", {
			Name = key,
			Position = UDim2.fromOffset(0, y),
			Size = UDim2.new(1, 0, 0, B.Height),
			BackgroundTransparency = 1,
			ZIndex = Widgets.Z.Content,
		}, stats)
		sketch(band, I.Width, i * 101, B.TrackColor, { B.TrackTransparency, B.TrackTransparency }, 1)
		-- The filled part: the sketched lines, cut off at the stat's share.
		local fill = Rough.new("Frame", {
			Name = "Fill",
			Size = UDim2.fromScale(0, 1),
			BackgroundTransparency = 1,
			ClipsDescendants = true,
			ZIndex = Widgets.Z.Content,
		}, band)
		sketch(fill, I.Width, i * 37 + 5, B.Color, B.Transparency, B.Lines)
		bars[i] = { value = value, fill = fill, count = Instance.new("NumberValue"), target = 0, tweens = {} }
		y += B.Height + I.StatGap
	end
	for _, bar in bars do
		bar.count.Changed:Connect(function(value)
			bar.value.Text = formatStat(value, bar.target)
		end)
	end

	y += I.AbilitiesGap - I.StatGap
	local header = Widgets.text(content, Ui.Text.Abilities, I.HeadingTextSize)
	header.Position = UDim2.fromOffset(0, y)
	header.Size = UDim2.new(1, 0, 0, I.HeadingTextSize + 4)
	header.TextXAlignment = Enum.TextXAlignment.Left
	header.FontFace = Font.new(header.FontFace.Family, Enum.FontWeight.Bold)
	local abilitiesY = y + I.HeadingTextSize + 4 + 10
	local abilities: { GuiObject } = {}

	-- The status line and its hint, at the bottom; a click on it does the action.
	local statusHeight = S.TextSize + S.HintGap + S.HintTextSize + 4
	local status = Rough.new("TextButton", {
		Name = "Status",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, -S.Bottom),
		Size = UDim2.new(1, 0, 0, statusHeight),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Text = "",
		ZIndex = Widgets.Z.Content,
	}, frame)
	local statusText = Widgets.text(status, "", S.TextSize, S.Owned)
	statusText.Size = UDim2.new(1, 0, 0, S.TextSize + 2)
	statusText.TextXAlignment = Enum.TextXAlignment.Left
	statusText.FontFace = Font.new(statusText.FontFace.Family, Enum.FontWeight.Bold)
	local hint = Widgets.text(status, "", S.HintTextSize, S.Hint)
	hint.Position = UDim2.fromOffset(0, S.TextSize + 2 + S.HintGap)
	hint.Size = UDim2.new(1, 0, 0, S.HintTextSize + 2)
	hint.TextXAlignment = Enum.TextXAlignment.Left
	hint.TextWrapped = true
	hint.TextTruncate = Enum.TextTruncate.None
	local statusColor = S.Owned
	local hovered = false
	local function paintStatus()
		statusText.TextColor3 = if hovered and current then S.Hover else statusColor
	end
	status.MouseEnter:Connect(function()
		hovered = true
		if current then
			Sounds.play("Hover")
		end
		paintStatus()
	end)
	status.MouseLeave:Connect(function()
		hovered = false
		paintStatus()
	end)
	status.Activated:Connect(function()
		local entity = current
		if entity then
			Sounds.play("Click")
			onAction(entity)
		end
	end)

	local function makeAbility(ability: Config.Ability, index: number): GuiObject
		local row = Rough.new("Frame", {
			Name = ability.Name,
			Position = UDim2.fromOffset(0, abilitiesY + (index - 1) * (I.AbilitySize + I.AbilityGap)),
			Size = UDim2.new(1, 0, 0, I.AbilitySize),
			BackgroundTransparency = 1,
			Active = false,
			ZIndex = Widgets.Z.Content,
		}, content)
		local ring = Rough.new("ImageLabel", {
			Name = "Ring",
			Size = UDim2.fromOffset(I.AbilitySize, I.AbilitySize),
			BackgroundTransparency = 1,
			Image = Ui.Images.Ring,
			ImageColor3 = I.AbilityRingColor,
			ZIndex = Widgets.Z.Content,
		}, row)
		if ability.Icon ~= "" then
			Rough.new("ImageLabel", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(0.56, 0.56),
				BackgroundTransparency = 1,
				Image = ability.Icon,
				ScaleType = Enum.ScaleType.Fit,
				ZIndex = Widgets.Z.Content + 1,
			}, ring)
		else
			local letter = Widgets.text(ring, string.upper(string.sub(ability.Name, 1, 1)), I.AbilityLetterTextSize)
			letter.FontFace = Font.new(letter.FontFace.Family, Enum.FontWeight.Bold)
			letter.TextTruncate = Enum.TextTruncate.None
			letter.ZIndex = Widgets.Z.Content + 1
		end
		local left = I.AbilitySize + I.AbilityTextGap
		local nameLabel = Widgets.text(row, ability.Name, I.AbilityNameTextSize)
		nameLabel.Position = UDim2.new(0, left, 0.5, -I.AbilityNameTextSize - 2)
		nameLabel.Size = UDim2.new(1, -left, 0, I.AbilityNameTextSize + 2)
		nameLabel.TextXAlignment = Enum.TextXAlignment.Left
		nameLabel.FontFace = Font.new(nameLabel.FontFace.Family, Enum.FontWeight.Bold)
		local short = Widgets.text(row, ability.Short or ability.Description, I.AbilityShortTextSize, UiConfig.Colors.TextDim)
		short.Position = UDim2.new(0, left, 0.5, 2)
		short.Size = UDim2.new(1, -left, 0, I.AbilityShortTextSize + 4)
		short.TextXAlignment = Enum.TextXAlignment.Left

		-- The full text on a note beside the ring while the mouse is on the row.
		local hover = Rough.new("TextButton", {
			Name = "Hover",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			AutoButtonColor = false,
			Text = "",
			ZIndex = Widgets.Z.Content + 2,
		}, row)
		hover.MouseEnter:Connect(function()
			Sounds.play("Hover")
			ring.ImageColor3 = I.AbilityHoverColor
			note.show(ring, ability.Name, ability.Description, "")
		end)
		hover.MouseLeave:Connect(function()
			ring.ImageColor3 = I.AbilityRingColor
			if note.anchor() == ring then
				note.hide()
			end
		end)
		-- On touch a tap shows it.
		hover.Activated:Connect(function()
			note.show(ring, ability.Name, ability.Description, "")
		end)
		return row
	end

	-- Every bar from 0 to its value, one shortly after the other.
	local function fillBars(values: any)
		for i, bar in bars do
			for _, tween in bar.tweens do
				tween:Cancel()
			end
			table.clear(bar.tweens)
			local key = STATS[i]
			local amount: number? = values and values[key]
			local full = (B.Full :: any)[key]
			bar.fill.Size = UDim2.fromScale(0, 1)
			if not amount then
				bar.value.Text = "-"
				continue
			end
			bar.target = amount
			bar.count.Value = 0
			bar.value.Text = formatStat(0, amount)
			local info = TweenInfo.new(M.StatFillTime, M.StatFillStyle, Enum.EasingDirection.Out, 0, false, (i - 1) * M.StatStagger)
			bar.tweens = {
				TweenService:Create(bar.fill, info, { Size = UDim2.fromScale(math.clamp(amount / full, 0, 1), 1) }),
				TweenService:Create(bar.count, info, { Value = amount }),
			}
			for _, tween in bar.tweens do
				tween:Play()
			end
		end
	end

	local function clearAbilities()
		for _, row in abilities do
			row:Destroy()
		end
		table.clear(abilities)
		note.hide()
	end

	local function refresh()
		local entity = current
		if not entity then
			local state = Store.get()
			local limits = Config.RollListLimits
			statusText.Text = string.format(
				Ui.Text.RollStatus,
				#state.RollList.Protectors,
				limits.Protectors,
				#state.RollList.Hunters,
				limits.Hunters
			)
			statusText.TextSize = S.HintTextSize + 4
			statusColor = S.Owned
			hint.Text = Ui.Text.RollNote
			paintStatus()
			return
		end
		statusText.TextSize = S.TextSize
		if not Store.owns(entity) then
			local affordable = Store.canAfford(entity)
			statusText.Text = Widgets.money(entity.Price)
			statusColor = if affordable then S.Price else S.CantAfford
			hint.Text = if affordable then Ui.Text.HintBuy else Ui.Text.HintCantAfford
		elseif Store.inRollList(entity) then
			statusText.Text = Ui.Text.InRollList
			statusColor = S.Owned
			hint.Text = Ui.Text.HintRemove
		else
			statusText.Text = Ui.Text.Owned
			statusColor = S.Owned
			hint.Text = Ui.Text.HintAdd
		end
		paintStatus()
	end

	return {
		frame = frame,
		show = function(entity)
			current = entity
			content.Visible = true
			name.Text = entity.Name
			task.spawn(fitBrush, entity.Name)
			quote.Text = `"{entity.Quote}"`
			header.TextColor3 = Widgets.accent(entity.Tab)
			fillBars(ShopStats.of(entity))
			clearAbilities()
			for i, ability in entity.Abilities do
				abilities[i] = makeAbility(ability, i)
			end
			refresh()
		end,
		showRollList = function()
			current = nil
			content.Visible = false
			clearAbilities()
			refresh()
		end,
		fadeIn = function()
			Motion.fadeIn(content, M.InfoFadeTime)
			Motion.fadeIn(status, M.InfoFadeTime)
		end,
		refresh = refresh,
	}
end

return InfoPanel
