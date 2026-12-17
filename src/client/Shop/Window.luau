--!strict
-- The open shop, covering the whole screen: a solid dark backdrop, the top bar,
-- a panel on each side and the model in between. Made when the shop opens and
-- destroyed when it closes.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("ShopConfig"))
local Ui = require(Shared:WaitForChild("ShopUiConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local EntityList = require(script.Parent.EntityList)
local InfoPanel = require(script.Parent.InfoPanel)
local Preview = require(script.Parent.Preview)
local RollListView = require(script.Parent.RollListView)
local Sounds = require(script.Parent.Sounds)
local Store = require(script.Parent.Store)
local Widgets = require(script.Parent.Widgets)

local C = Ui.Colors
local Layout = Ui.Layout
local Screen = Ui.Screen

type TabName = Config.Tab | "RollList"

export type Window = { destroy: () -> () }

local Window = {}

-- Over the HUD, under the roll screen (100).
local BACKGROUND_ORDER = 50
local WINDOW_ORDER = 51

local TABS: { TabName } = { "Protectors", "Hunters", "RollList" }
local BLACK = Color3.new(0, 0, 0)
local WHITE = Color3.new(1, 1, 1)

local random = Random.new()

local function makeGui(name: string, insets: Enum.ScreenInsets, order: number): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ScreenInsets = insets
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = order
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return gui
end

-- The backdrop: a solid dark gradient, the smoke texture and darker edges, over
-- the whole screen. Keeps clicks from the game. The returned function
-- tints it with an accent.
local function makeBackground(): (ScreenGui, (accent: Color3) -> ())
	local settings = Ui.Background
	local gui = makeGui("ShopBackground", Enum.ScreenInsets.None, BACKGROUND_ORDER)
	local back = Rough.new("TextButton", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = WHITE, -- the gradient's colours
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
		Selectable = false,
		Modal = true, -- frees the mouse in first person
	}, gui)
	local gradient = Rough.new("UIGradient", { Rotation = 90 }, back)

	local smoke: ImageLabel? = nil
	if UiConfig.GrungeTextureId ~= "" then
		local camera = workspace.CurrentCamera
		local screen = if camera then camera.ViewportSize else UiConfig.Scale.ReferenceSize
		local side = math.max(screen.X, screen.Y) * settings.SmokeScale
		smoke = Rough.new("ImageLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(random:NextNumber(0.4, 0.6), random:NextNumber(0.4, 0.6)),
			Size = UDim2.fromOffset(side, side),
			Rotation = random:NextNumber(0, 360),
			BackgroundTransparency = 1,
			Image = UiConfig.GrungeTextureId,
			ImageTransparency = 1 - settings.SmokeOpacity,
			ZIndex = 1,
		}, back)
	end

	local size = math.clamp(settings.VignetteSize, 0.01, 0.49)
	for _, rotation in { 0, 90 } do
		local edges = Rough.new("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = BLACK,
			BackgroundTransparency = 1 - settings.VignetteOpacity,
			BorderSizePixel = 0,
			ZIndex = 2,
		}, back)
		Rough.new("UIGradient", {
			Rotation = rotation,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(size, 1),
				NumberSequenceKeypoint.new(1 - size, 1),
				NumberSequenceKeypoint.new(1, 0),
			}),
		}, edges)
	end

	return gui, function(accent)
		gradient.Color = ColorSequence.new(
			settings.TopColor:Lerp(accent, settings.AccentTint),
			settings.BottomColor:Lerp(accent, settings.AccentTint)
		)
		if smoke then
			smoke.ImageColor3 = WHITE:Lerp(accent, settings.AccentTint)
		end
	end
end

-- Everything in front of the backdrop. The frame covers the screen but is laid
-- out at 1/scale of its size, so all of it scales together.
type Canvas = { frame: Frame, topBar: Frame, tabRow: Frame, body: Frame, destroy: () -> () }

local function makeCanvas(): Canvas
	-- Up to the edges of the screen, except for a phone's notch.
	local gui = makeGui("Shop", Enum.ScreenInsets.DeviceSafeInsets, WINDOW_ORDER)
	local frame = Rough.holder(gui, UDim2.fromScale(1, 1))
	local scale = Rough.new("UIScale", {}, frame)
	local body = Rough.holder(frame, UDim2.fromScale(1, 1))
	body.ZIndex = 2
	local topBar = Rough.holder(frame, UDim2.fromScale(1, 1))
	topBar.ZIndex = 3
	local tabRow = Rough.holder(topBar, UDim2.fromScale(1, 1))

	local function fit()
		local space = gui.AbsoluteSize
		if space.X <= 0 or space.Y <= 0 then
			return
		end
		local reference = Layout.ReferenceSize
		local s = math.min(space.X / reference.X, space.Y / reference.Y, Layout.MaxScale)
		local size = space / s
		scale.Scale = s
		frame.Size = UDim2.fromOffset(size.X, size.Y)

		-- Roblox's own buttons are in the top left corner: the tabs start right of
		-- them, the panels below them.
		local free = GuiService.TopbarInset -- in screen pixels
		local edge = size * Screen.TopBarMargin
		local left = edge.X
		if free.Min.X > 0 then
			left = math.max(left, free.Min.X / s + Layout.TopBarClearance)
		end
		topBar.Position = UDim2.fromOffset(left, edge.Y)
		local barWidth = size.X - left - edge.X
		topBar.Size = UDim2.fromOffset(barWidth, Layout.TabSize.Y)
		-- The tabs, narrower if they would reach the money.
		local full = #TABS * (Layout.TabSize.X + Layout.TabGap) - Layout.TabGap
		local room = barWidth - Layout.CloseSize - Layout.MoneyGap - Layout.MoneyWidth - Layout.TabGap
		tabRow.Size = UDim2.new(0, math.min(full, room), 1, 0)

		local margin = size * Screen.Margin
		local top = math.max(edge.Y + Layout.TabSize.Y, free.Max.Y / s) + Layout.TopBarGap
		body.Position = UDim2.fromOffset(margin.X, top)
		body.Size = UDim2.fromOffset(size.X - margin.X * 2, size.Y - top - margin.Y)
		Widgets.setScale(gui, s)
	end
	fit()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit) -- ends with the gui
	local topbarChanged = GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(fit)
	return {
		frame = frame,
		topBar = topBar,
		tabRow = tabRow,
		body = body,
		destroy = function()
			topbarChanged:Disconnect()
			gui:Destroy()
		end,
	}
end

function Window.new(onClose: () -> ()): Window
	local background, tintBackground = makeBackground()
	local canvas = makeCanvas()
	local topBar, body = canvas.topBar, canvas.body
	local alive = true

	-- Top bar: tabs, the money and X.
	local close = Widgets.button(
		topBar,
		UDim2.new(1, -Layout.CloseSize, 0, 0),
		UDim2.fromOffset(Layout.CloseSize, Layout.CloseSize),
		Widgets.textSize(Layout.ButtonTextSize),
		{ text = Ui.Text.Close, fill = C.ButtonQuiet, color = UiConfig.Colors.Text, enabled = true },
		onClose
	)
	close.frame.Name = "Close"
	local money = Widgets.text(topBar, "", Layout.MoneyTextSize)
	money.Position = UDim2.new(1, -Layout.CloseSize - Layout.MoneyGap - Layout.MoneyWidth, 0, 0)
	money.Size = UDim2.fromOffset(Layout.MoneyWidth, Layout.CloseSize)
	money.TextXAlignment = Enum.TextXAlignment.Right

	-- The panels' widths as shares of the body, which leaves out the margins.
	local bodyShare = 1 - Screen.Margin * 2
	local listShare, infoShare = Screen.ListWidth / bodyShare, Screen.InfoWidth / bodyShare

	-- Why something failed: above the model.
	local message = Widgets.text(body, "", 22, C.Warning)
	message.Position = UDim2.fromScale(listShare, 0)
	message.Size = UDim2.new(1 - listShare - infoShare, 0, 0, 30)
	message.ZIndex = Widgets.Z.Content + 1
	local messageId = 0
	local function say(text: string)
		messageId += 1
		local id = messageId
		message.Text = text
		task.delay(Ui.MessageTime, function()
			if alive and messageId == id then
				message.Text = ""
			end
		end)
	end

	-- Shows why a request failed, or plays the sound of one that worked.
	local function finish(ok: boolean, problem: string?, sound: string)
		if not alive then
			return
		end
		if ok then
			Sounds.play(sound)
		elseif problem then
			Sounds.play("Error")
			say(Ui.Messages[problem] or Ui.Messages.Failed)
		end
	end

	-- Body: the two entity tabs share one view, the roll list has its own.
	local shopView = Rough.holder(body, UDim2.fromScale(1, 1))
	local rollView = Rough.holder(body, UDim2.fromScale(1, 1))
	rollView.Visible = false
	local listFrame =
		Widgets.panel(shopView, UDim2.new(), UDim2.fromScale(listShare, 1), C.PanelFill, Ui.PanelTransparency)
	local infoFrame = Widgets.panel(
		shopView,
		UDim2.fromScale(1 - infoShare, 0),
		UDim2.fromScale(infoShare, 1),
		C.PanelFill,
		Ui.PanelTransparency
	)

	-- The model: as wide as the screen and behind the panels, but centred between
	-- them and never wider than that gap.
	local left = Screen.Margin + Screen.ListWidth
	local right = 1 - Screen.Margin - Screen.InfoWidth
	local stage = Rough.holder(
		canvas.frame,
		UDim2.fromScale(1, Ui.Preview.ViewBottom - Ui.Preview.ViewTop),
		UDim2.fromScale((left + right) / 2, Ui.Preview.ViewTop),
		Vector2.new(0.5, 0)
	)
	stage.ZIndex = 1

	local preview = Preview.new(stage, right - left)
	local info = InfoPanel.new(infoFrame, function(entity)
		if not Store.owns(entity) then
			if not Store.canAfford(entity) then
				finish(false, "NotEnoughMoney", "Error")
				return
			end
			local ok, problem = Store.buy(entity)
			finish(ok, problem, "Purchase")
		else
			local ok, problem = Store.setEquipped(entity, not Store.inRollList(entity))
			finish(ok, problem, "Click")
		end
	end)
	local list: EntityList.EntityList
	local lastSelected: { [string]: Config.Entity } = {}
	local previewed: Config.Entity? = nil
	local previewLocked = false
	local function updatePreview(entity: Config.Entity)
		previewed = entity
		previewLocked = not Store.owns(entity)
		preview.show(entity, previewLocked, Widgets.accent(entity.Tab))
	end
	local function select(entity: Config.Entity)
		lastSelected[entity.Tab] = entity
		list.select(entity)
		info.show(entity)
		updatePreview(entity)
	end
	list = EntityList.new(listFrame, function(entity)
		if lastSelected[entity.Tab] ~= entity then
			select(entity)
		end
	end)
	local rollList = RollListView.new(rollView, function(entity)
		local ok, problem = Store.setEquipped(entity, false)
		finish(ok, problem, "Click")
	end)

	-- Tabs.
	local tabs: { [TabName]: { brush: ImageLabel, label: TextLabel, line: Frame } } = {}
	local currentTab: TabName? = nil
	local function showTab(name: TabName)
		if name == currentTab then
			return
		end
		currentTab = name
		for other, tab in tabs do
			tab.brush.Visible = other == name
			tab.line.Visible = other == name
			tab.label.TextColor3 = if other == name then C.OnBrush else UiConfig.Colors.Text
		end
		tintBackground(Widgets.accent(name))
		rollView.Visible = name == "RollList"
		shopView.Visible = name ~= "RollList"
		stage.Visible = name ~= "RollList"
		if name == "RollList" then
			preview.clear()
			previewed = nil
			return
		end
		list.showTab(name)
		local entity = lastSelected[name]
		if not entity then
			for _, candidate in Config.Entities do
				if candidate.Tab == name then
					entity = candidate
					break
				end
			end
		end
		if entity then
			select(entity)
		end
	end
	local gaps = (#TABS - 1) * Layout.TabGap
	for i, name in TABS do
		-- Equal shares of the row, with TabGap in between.
		local share = (i - 1) / #TABS
		local button = Widgets.clickable(
			canvas.tabRow,
			UDim2.new(share, share * Layout.TabGap, 0, 0),
			UDim2.new(1 / #TABS, -gaps / #TABS, 1, 0),
			C.RowFill,
			function()
				Sounds.play("Click")
				showTab(name)
			end
		)
		button.BackgroundTransparency = 1
		local brush = Widgets.texture(button, "Brush", C.Brush, Widgets.Z.Brush)
		brush.Visible = false
		tabs[name] = {
			brush = brush,
			line = Rough.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 1, Ui.TabLine.Gap),
				Size = UDim2.new(Ui.TabLine.Width, 0, 0, Ui.TabLine.Height),
				BackgroundColor3 = Widgets.accent(name),
				BorderSizePixel = 0,
				Visible = false,
				ZIndex = Widgets.Z.Content,
			}, button),
			label = Widgets.text(button, (Ui.Text.Tabs :: any)[name], Widgets.textSize(Layout.TabTextSize)),
		}
	end

	local function refresh()
		money.Text = Widgets.money(Store.get().Money)
		list.refresh()
		info.refresh()
		rollList.refresh()
		-- Bought: the silhouette becomes the real thing.
		local entity = previewed
		if entity and previewLocked == Store.owns(entity) then
			updatePreview(entity)
		end
	end
	local stopListening = Store.onChange(refresh)
	showTab("Protectors")
	refresh()

	canvas.frame.Position = UDim2.fromOffset(0, Ui.OpenSlide)
	TweenService:Create(
		canvas.frame,
		TweenInfo.new(Ui.OpenTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Position = UDim2.new() }
	):Play()

	return {
		destroy = function()
			alive = false
			stopListening()
			preview.destroy()
			canvas.destroy()
			background:Destroy()
		end,
	}
end

return Window
