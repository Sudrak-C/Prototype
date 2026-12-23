--!strict
-- The right side of the shop, with no frame, on the same dark grime as the
-- sides of the survivor loadout menu, which fades out towards the middle: the
-- selected entity's name, quote, stat bars, and its abilities as stamp rings with a name and a short line (hover one for the full text on a torn
-- note). At the bottom the status line: the price, OWNED or OWNED · IN ROLL
-- LIST, with a hint of what clicking the row (or the status line) does. On
-- every selection the bars fill from 0 and their numbers count up.
-- Settings in ShopUiConfig.Info, StatBars and Status.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("ShopConfig"))
local Ui = require(Shared:WaitForChild("ShopUiConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local ShopStats = require(Shared:WaitForChild("ShopStats"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local Note = require(script.Parent.Parent.Armory.Note)
local Scene = require(script.Parent.Parent.Armory.Scene)
local Motion = require(script.Parent.Motion)
local Sounds = require(script.Parent.Sounds)
local Store = require(script.Parent.Store)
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

-- 24 -> "24", 16.5 -> "16.5", counting up to `target` in its own precision.
local function formatStat(value: number, target: number): string
	if target == math.floor(target) then
		return string.format("%d", math.round(value))
	end
	return string.format("%g", math.round(value * 10) / 10)
end

-- What the right side is on, from the right edge of `canvas`: black, solid
-- behind the text, and over it the grime as in the survivor loadout menu
-- (Armory/Scene): untinted and mirrored, so it's thickest at the edge. Both fade
-- out on their inner side.
local function makeBackground(canvas: Instance)
	local function fade(parent: Instance, share: number)
		Rough.new("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(math.clamp(share, 0.01, 0.99), 0),
				NumberSequenceKeypoint.new(1, 0),
			}),
		}, parent)
	end
	local shade = Rough.new("Frame", {
		Name = "InfoShade",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0, I.ShadeWidth, 1, 0),
		BackgroundColor3 = I.ShadeColor,
		BackgroundTransparency = I.ShadeTransparency,
		BorderSizePixel = 0,
		ZIndex = 2,
	}, canvas)
	fade(shade, I.ShadeFade)
	-- The fade is on this, so mirroring the image doesn't turn it too.
	local clip = Rough.new("CanvasGroup", {
		Name = "InfoGrime",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.new(0, I.GrimeWidth, I.GrimeHeight, 0),
		BackgroundTransparency = 1,
		ZIndex = 2,
	}, canvas)
	fade(clip, I.GrimeFade)
	local grime = Rough.new("ImageLabel", {
		Name = "Grime",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Image = Ui.Images.Grime,
		ImageColor3 = I.GrimeColor,
		ImageTransparency = I.GrimeTransparency,
		ScaleType = Enum.ScaleType.Stretch,
		Visible = false, -- until it's mirrored
	}, clip)
	Scene.mirror({ grime }, function()
		grime.Visible = true
	end)
end

-- On the right of `canvas`. Ability notes go on `note`. `onAction` runs when
-- the status line is clicked.
function InfoPanel.new(canvas: Instance, note: Note.Note, onAction: (entity: Config.Entity) -> ()): InfoPanel
	local current: Config.Entity? = nil
	makeBackground(canvas)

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

	local name = Widgets.text(content, "", I.NameTextSize)
	name.Position = UDim2.fromOffset(0, I.NameY)
	name.Size = UDim2.fromOffset(I.Width, I.NameTextSize + 6)
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.FontFace = Font.new(name.FontFace.Family, Enum.FontWeight.Bold)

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
			BackgroundColor3 = B.TrackColor,
			BorderSizePixel = 0,
			ZIndex = Widgets.Z.Content,
		}, stats)
		local fill = Rough.new("Frame", {
			Name = "Fill",
			Size = UDim2.fromScale(0, 1),
			BackgroundColor3 = B.Color,
			BorderSizePixel = 0,
			ZIndex = Widgets.Z.Content,
		}, band)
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
	hint.Size = UDim2.new(1, 0, 0, (S.HintTextSize + 2) * 2) -- the roll list's takes two lines
	hint.TextYAlignment = Enum.TextYAlignment.Top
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

	-- `size` is the ring's, and so the row's height.
	local function makeAbility(ability: Config.Ability, index: number, size: number): GuiObject
		local row = Rough.new("Frame", {
			Name = ability.Name,
			Position = UDim2.fromOffset(0, abilitiesY + (index - 1) * (size + I.AbilityGap)),
			Size = UDim2.new(1, 0, 0, size),
			BackgroundTransparency = 1,
			Active = false,
			ZIndex = Widgets.Z.Content,
		}, content)
		local ring = Rough.new("ImageLabel", {
			Name = "Ring",
			Size = UDim2.fromOffset(size, size),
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
		local left = size + I.AbilityTextGap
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
			statusText.TextSize = S.RollTextSize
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
				quote.Text = `"{entity.Quote}"`
			header.TextColor3 = Widgets.accent(entity.Tab)
			fillBars(ShopStats.of(entity))
			clearAbilities()
			-- Smaller when there are too many for the space above the status line.
			local count = math.max(#entity.Abilities, 1)
			local room = Ui.Canvas.ReferenceSize.Y - S.Bottom - statusHeight - abilitiesY
			local size = math.min(I.AbilitySize, room / count - I.AbilityGap)
			for i, ability in entity.Abilities do
				abilities[i] = makeAbility(ability, i, size)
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
