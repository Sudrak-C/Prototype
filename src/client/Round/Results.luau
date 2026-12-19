--!strict
-- The results: one word stamped on a torn sheet with a line saying what happened,
-- a small note per player with the one stat that matters for their role, and the
-- money you got next to CONTINUE. Counts as a menu (MenuChrome): the HUD is
-- hidden and attacks are off while it's up. Looks: RoundConfig.Ui.Results.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("RoundConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local Grit = require(script.Parent.Parent.Grit)
local HudRoot = require(script.Parent.Parent.Hud.HudRoot)
local LocalState = require(script.Parent.Parent.LocalState)
local MenuChrome = require(script.Parent.Parent.MenuChrome)
local Rough = require(script.Parent.Parent.Hud.Rough)
local Motion = require(script.Parent.Parent.Shop.Motion)
local Widgets = require(script.Parent.Parent.Shop.Widgets)

local C = Config.Ui.Colors
local L = Config.Ui.Results
local Textures = Config.Ui.Textures
local T = Config.Text

local Results = {}

local NAME = "RoundResults"
local DISPLAY_ORDER = 60 -- over the menus, under the roll screen

local QUAD, QUART = Enum.EasingStyle.Quad, Enum.EasingStyle.Quart
local OUT, IN = Enum.EasingDirection.Out, Enum.EasingDirection.In
local MIDDLE = Vector2.new(0.5, 0.5)

local canvas: Frame
local page: Frame? = nil
local remote: RemoteEvent
local random = Random.new()

local function bold(label: TextLabel)
	label.FontFace = Font.new(label.FontFace.Family, Enum.FontWeight.Bold)
end

-- A line of text across a card, at `y` in it.
local function cardLine(card: Instance, y: number, text: string, size: number, color: Color3): TextLabel
	local label = Widgets.text(card, text, size, color)
	label.Position = UDim2.fromOffset(L.Card.Padding, y)
	label.Size = UDim2.new(1, -L.Card.Padding * 2, 0, size + 2)
	label.TextScaled = true -- long names shrink
	Rough.new("UITextSizeConstraint", { MaxTextSize = size, MinTextSize = 8 }, label)
	return label
end

local function paper(parent: Instance, name: string, position: UDim2, size: UDim2, rotation: number, z: number): ImageLabel
	return Rough.new("ImageLabel", {
		Name = name,
		AnchorPoint = MIDDLE,
		Position = position,
		Size = size,
		Rotation = rotation,
		BackgroundTransparency = 1,
		Image = Textures.Note,
		ZIndex = z,
	}, parent)
end

-- How wide a label's text is, before any scaling. Yields.
local function measure(label: TextLabel): number
	local params = Instance.new("GetTextBoundsParams")
	params.Text = label.Text
	params.Font = label.FontFace
	params.Size = label.TextSize
	params.Width = math.huge
	local ok, bounds = pcall(TextService.GetTextBoundsAsync, TextService, params)
	return if ok then bounds.X else #label.Text * label.TextSize * 0.68
end

-- The sheet with the word and the line. Returns what plays the stamp.
local function makeSheet(stage: Frame, data: Config.ResultsData): () -> ()
	local S, W = L.Sheet, L.Stamp
	local sheet =
		paper(stage, "Sheet", UDim2.new(0.5, 0, 0.5, S.Y), UDim2.fromOffset(S.Width, S.Height), S.Rotation, 3)
	local at = UDim2.new(0.5, 0, 0.5, W.Y)

	local splat = Rough.new("ImageLabel", {
		Name = "Splat",
		AnchorPoint = MIDDLE,
		Position = at,
		Size = UDim2.fromOffset(L.Splat.Size * L.Splat.From, L.Splat.Size * L.Splat.From),
		Rotation = random:NextNumber(0, 360),
		BackgroundTransparency = 1,
		Image = Textures.Splat,
		ImageColor3 = C.InkDim,
		ImageTransparency = 1,
		ZIndex = 1,
	}, sheet)

	local stamp = Rough.holder(sheet, UDim2.fromOffset(S.Width, W.Height), at, MIDDLE)
	stamp.Name = "Stamp"
	stamp.Rotation = W.Rotation
	stamp.ZIndex = 2
	stamp.Visible = false
	local scale = Rough.new("UIScale", { Scale = W.From }, stamp)
	local word = Widgets.text(stamp, T.Results.Words[data.Outcome] or data.Outcome, W.TextSize, C.Ink)
	word.TextTruncate = Enum.TextTruncate.None
	bold(word)
	Widgets.texture(stamp, "Heavy", C.Ink, 1)
	task.spawn(function() -- the frame is as wide as the word needs
		local width = measure(word) + W.SidePadding * 2
		stamp.Size = UDim2.fromOffset(math.min(width, S.Width - 50), W.Height)
	end)
	if W.Wear > 0 then
		Rough.new("ImageLabel", { -- paper showing through the ink
			Name = "Wear",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = UiConfig.GrungeTextureId,
			ImageColor3 = C.Border,
			ImageTransparency = 1 - W.Wear,
			ScaleType = Enum.ScaleType.Crop,
			ZIndex = 5,
		}, stamp)
	end

	local text = T.Results.Lines[data.Line] or ""
	local line = Widgets.text(sheet, if data.Detail then string.format(text, data.Detail) else text, L.Line.TextSize, C.Ink)
	line.Name = "Line"
	line.AnchorPoint = MIDDLE
	line.Position = UDim2.new(0.5, 0, 0.5, L.Line.Y)
	line.Size = UDim2.new(1, -90, 0, L.Line.TextSize + 6)

	Motion.slideIn(sheet, Vector2.new(0, S.Slide), S.SlideTime, QUART)
	Motion.fadeIn(line, L.FadeTime, L.Line.Delay)

	return function()
		stamp.Visible = true
		Motion.tween(scale, W.Time, QUAD, IN, { Scale = 1 })
		task.wait(W.Time)
		if not sheet.Parent then
			return
		end
		-- It lands.
		splat.ImageTransparency = 1 - L.Splat.Opacity
		local full = UDim2.fromOffset(L.Splat.Size, L.Splat.Size)
		Motion.tween(splat, L.Splat.GrowTime, QUAD, OUT, { Size = full })
		Motion.tween(splat, L.Splat.FadeTime, QUAD, IN, { ImageTransparency = 1 - L.Splat.Stain }, L.Splat.GrowTime)
		Motion.punch(sheet, W.SheetPunch, W.ShakeTime)
		local step = W.ShakeTime / W.ShakeSteps
		for i = 1, W.ShakeSteps do
			local side = if i % 2 == 1 then 1 else -1
			local off = if i == W.ShakeSteps then 0 else W.Shake * side * (1 - (i - 1) / W.ShakeSteps)
			Motion.tween(sheet, step, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, { Rotation = S.Rotation + off })
			task.wait(step)
			if not sheet.Parent then
				return
			end
		end
	end
end

local function makeCard(stage: Frame, row: Config.ResultRow, x: number, own: boolean, delay: number)
	local K = L.Card
	local card = paper(
		stage,
		"Card",
		UDim2.new(0.5, x, 0.5, K.Y - (if own then K.OwnRaise else 0)),
		UDim2.fromOffset(K.Width, K.Height),
		random:NextNumber(-K.Rotation, K.Rotation),
		if own then 5 else 4
	)
	card:SetAttribute("UserId", row.UserId)
	if own then
		Rough.new("UIScale", { Scale = K.OwnScale }, card)
	end

	local y = 12
	cardLine(card, y, T.Roles[row.Role] or row.Role, K.RoleTextSize, C.InkDim)
	y += K.RoleTextSize + 4
	Rough.new("Frame", {
		Name = "RoleLine",
		Position = UDim2.fromOffset(K.Padding, y),
		Size = UDim2.new(1, -K.Padding * 2, 0, K.LineHeight),
		BackgroundColor3 = if row.Role == "Survivor" then C.Ink else (C.Roles :: any)[row.Role] or C.Ink,
		BorderSizePixel = 0,
		ZIndex = Widgets.Z.Content,
	}, card)
	y += K.LineHeight + 3
	bold(cardLine(card, y, row.Name, K.NameTextSize, C.Ink))
	y += K.NameTextSize + 1
	cardLine(card, y, if row.Entity == "" then T.Results.Human else row.Entity, K.EntityTextSize, C.InkDim)
	y += K.EntityTextSize + 4
	local stat = T.Results.Stats[row.Role]
	local value = (row :: any)[stat.Key] :: number
	bold(cardLine(card, y, tostring(value), K.StatTextSize, C.Ink))
	y += K.StatTextSize
	cardLine(card, y, if value == 1 then stat.One else stat.Many, K.StatLabelTextSize, C.InkDim)

	Motion.fadeIn(card, K.DropTime / 2, delay)
	Motion.slideIn(card, Vector2.new(0, -K.Drop), K.DropTime, QUART, delay)
end

local function makeFooter(stage: Frame, data: Config.ResultsData, earned: number?)
	local F = L.Footer
	local width = F.ButtonWidth + (if earned then F.MoneyWidth + F.Gap else 0)
	local footer = Rough.holder(
		stage,
		UDim2.fromOffset(width, F.ButtonHeight),
		UDim2.new(0.5, 0, 0.5, F.Y),
		MIDDLE
	)
	footer.Name = "Footer"
	footer.ZIndex = 4

	local money: TextLabel? = nil
	if earned then
		local label = Widgets.text(footer, "+$0", F.MoneyTextSize, C.Text)
		label.Name = "Earned"
		label.Size = UDim2.new(0, F.MoneyWidth, 1, 0)
		label.TextXAlignment = Enum.TextXAlignment.Right
		bold(label)
		money = label
	end
	local button = Widgets.button(
		footer,
		UDim2.new(1, -F.ButtonWidth, 0, 0),
		UDim2.fromOffset(F.ButtonWidth, F.ButtonHeight),
		F.ButtonTextSize,
		{ text = "", fill = C.Box, color = C.Text, enabled = true },
		function()
			remote:FireServer("Continue")
			Results.hide()
		end
	)
	button.frame.Name = "Continue"
	Motion.fadeIn(footer, L.FadeTime, F.Delay)

	-- The countdown on the button, and the money counting up.
	local opened = LocalState.now()
	task.spawn(function()
		while footer.Parent do
			local left = math.max(0, math.ceil(data.EndsAt - LocalState.now()))
			button.label.Text = string.format(T.Results.Continue, left)
			if money and earned then
				local t = math.clamp((LocalState.now() - opened - F.Delay) / F.CountTime, 0, 1)
				money.Text = "+" .. Widgets.money(math.floor(earned * (1 - (1 - t) ^ 2) + 0.5))
			end
			task.wait()
		end
	end)
end

local function build(data: Config.ResultsData): Frame
	local new = Rough.holder(canvas, UDim2.fromScale(1, 1))
	new.Name = "Page"
	local back = Grit.background(new, L.Background, true)
	local size = UiConfig.Scale.ReferenceSize
	local stage = Rough.holder(new, UDim2.fromOffset(size.X, size.Y), UDim2.fromScale(0.5, 0.5), MIDDLE)
	stage.Name = "Stage"
	stage.ZIndex = 2

	local playStamp = makeSheet(stage, data)

	-- The cards side by side; your own is wider, so the row is measured first.
	local own: Config.ResultRow? = nil
	local widths: { number } = {}
	local total = -L.Card.Gap
	for i, row in data.Rows do
		local mine = row.UserId == Players.LocalPlayer.UserId
		own = if mine then row else own
		widths[i] = L.Card.Width * (if mine then L.Card.OwnScale else 1)
		total += widths[i] + L.Card.Gap
	end
	local x = -total / 2
	for i, row in data.Rows do
		makeCard(stage, row, x + widths[i] / 2, row == own, L.Card.Delay + (i - 1) * L.Card.Stagger)
		x += widths[i] + L.Card.Gap
	end
	makeFooter(stage, data, if own then own.Earned else nil)

	Motion.fadeIn(back, L.FadeTime)
	task.delay(L.Stamp.Delay, function()
		if new.Parent then
			playStamp()
		end
	end)
	return new
end

function Results.hide()
	local old = page
	if old then
		page = nil
		old:Destroy()
		;(canvas.Parent :: ScreenGui).Enabled = false
		MenuChrome.leave(NAME)
	end
end

function Results.show(data: Config.ResultsData)
	Results.hide()
	MenuChrome.closeOthers(NAME)
	page = build(data)
	;(canvas.Parent :: ScreenGui).Enabled = true
	MenuChrome.enter(NAME, Results.hide)
end

function Results.init()
	remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RoundEvent") :: RemoteEvent
	canvas = HudRoot.makeCanvas(NAME, DISPLAY_ORDER)
	;(canvas.Parent :: ScreenGui).Enabled = false
end

return Results
