--!strict
-- The open shop: background, window, tabs and everything in it. Made when the
-- shop opens and destroyed when it closes.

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

type TabName = Config.Tab | "RollList"

export type Window = { destroy: () -> () }

local Window = {}

-- Over the HUD, under the roll screen (100).
local BACKGROUND_ORDER = 50
local WINDOW_ORDER = 51

local TABS: { TabName } = { "Protectors", "Hunters", "RollList" }
local BLACK = Color3.new(0, 0, 0)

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

-- Black, the smoke texture and darker edges. Keeps clicks from the game.
local function makeBackground(): ScreenGui
	local settings = Ui.Background
	local gui = makeGui("ShopBackground", Enum.ScreenInsets.None, BACKGROUND_ORDER)
	local black = Rough.new("TextButton", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = BLACK,
		BackgroundTransparency = 1 - settings.Opacity,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
		Selectable = false,
		Modal = true, -- frees the mouse in first person
	}, gui)

	if UiConfig.GrungeTextureId ~= "" then
		local camera = workspace.CurrentCamera
		local screen = if camera then camera.ViewportSize else UiConfig.Scale.ReferenceSize
		local side = math.max(screen.X, screen.Y) * settings.SmokeScale
		Rough.new("ImageLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(random:NextNumber(0.4, 0.6), random:NextNumber(0.4, 0.6)),
			Size = UDim2.fromOffset(side, side),
			Rotation = random:NextNumber(0, 360),
			BackgroundTransparency = 1,
			Image = UiConfig.GrungeTextureId,
			ImageTransparency = 1 - settings.SmokeOpacity,
			ZIndex = 1,
		}, black)
	end

	local size = math.clamp(settings.VignetteSize, 0.01, 0.49)
	for _, rotation in { 0, 90 } do
		local edges = Rough.new("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = BLACK,
			BackgroundTransparency = 1 - settings.VignetteOpacity,
			BorderSizePixel = 0,
			ZIndex = 2,
		}, black)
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
	return gui
end

-- The window's frame, always scaled to fit the screen below the top bar.
local function makeFrame(): (ScreenGui, Frame)
	local gui = makeGui("Shop", Enum.ScreenInsets.CoreUISafeInsets, WINDOW_ORDER)
	local size = Layout.Window
	local frame = Widgets.panel(
		gui,
		UDim2.fromScale(0.5, 0.5),
		UDim2.fromOffset(size.X, size.Y),
		C.WindowFill,
		Ui.WindowTransparency
	)
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	local scale = Rough.new("UIScale", {}, frame)
	local function fit()
		local space = gui.AbsoluteSize
		if space.X > 0 and space.Y > 0 then
			local margin = Layout.Margin * 2
			scale.Scale = math.min(space.X / (size.X + margin), space.Y / (size.Y + margin), Layout.MaxScale)
			Widgets.setScale(gui, scale.Scale)
		end
	end
	fit()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit) -- ends with the gui
	return gui, frame
end

function Window.new(onClose: () -> ()): Window
	local background = makeBackground()
	local gui, frame = makeFrame()
	local alive = true

	local padding = Layout.Padding
	local content = Rough.holder(
		frame,
		UDim2.new(1, -padding * 2, 1, -padding * 2),
		UDim2.fromOffset(padding, padding)
	)
	content.ZIndex = Widgets.Z.Content
	local width = Layout.Window.X - padding * 2
	local bodyY = Layout.TabSize.Y + 14
	local bodyHeight = Layout.Window.Y - padding * 2 - bodyY

	-- Top bar: tabs, a message, the money and X.
	local close = Widgets.button(
		content,
		UDim2.new(1, -Layout.CloseSize, 0, 0),
		UDim2.fromOffset(Layout.CloseSize, Layout.CloseSize),
		22,
		{ text = Ui.Text.Close, fill = C.ButtonQuiet, color = UiConfig.Colors.Text, enabled = true },
		onClose
	)
	close.frame.Name = "Close"
	local moneyWidth = 220
	local moneyX = width - Layout.CloseSize - 18 - moneyWidth
	local money = Widgets.text(content, "", Layout.MoneyTextSize)
	money.Position = UDim2.fromOffset(moneyX, 0)
	money.Size = UDim2.fromOffset(moneyWidth, Layout.CloseSize)
	money.TextXAlignment = Enum.TextXAlignment.Right

	local tabsWidth = #TABS * (Layout.TabSize.X + Layout.TabGap)
	local message = Widgets.text(content, "", 19, C.Warning)
	message.Position = UDim2.fromOffset(tabsWidth, 0)
	message.Size = UDim2.fromOffset(moneyX - tabsWidth, Layout.CloseSize)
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
	local shopView = Rough.holder(content, UDim2.fromOffset(width, bodyHeight), UDim2.fromOffset(0, bodyY))
	local rollView = Rough.holder(content, UDim2.fromOffset(width, bodyHeight), UDim2.fromOffset(0, bodyY))
	rollView.Visible = false

	local listSize = Vector2.new(Layout.ListWidth, bodyHeight)
	local infoSize = Vector2.new(Layout.InfoWidth, bodyHeight)
	local listFrame = Widgets.panel(
		shopView,
		UDim2.new(),
		UDim2.fromOffset(listSize.X, listSize.Y),
		C.PanelFill,
		Ui.PanelTransparency
	)
	local infoFrame = Widgets.panel(
		shopView,
		UDim2.fromOffset(width - infoSize.X, 0),
		UDim2.fromOffset(infoSize.X, infoSize.Y),
		C.PanelFill,
		Ui.PanelTransparency
	)
	local middleSize = Vector2.new(width - listSize.X - infoSize.X - Layout.Gap * 2, bodyHeight)
	local middle = Rough.holder(
		shopView,
		UDim2.fromOffset(middleSize.X, middleSize.Y),
		UDim2.fromOffset(listSize.X + Layout.Gap, 0)
	)

	local preview = Preview.new(middle, middleSize)
	local info = InfoPanel.new(infoFrame, infoSize, function(entity)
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
	local function select(entity: Config.Entity)
		lastSelected[entity.Tab] = entity
		list.select(entity)
		info.show(entity)
		preview.show(entity)
	end
	list = EntityList.new(listFrame, listSize, function(entity)
		if lastSelected[entity.Tab] ~= entity then
			select(entity)
		end
	end)
	local rollList = RollListView.new(rollView, Vector2.new(width, bodyHeight), function(entity)
		local ok, problem = Store.setEquipped(entity, false)
		finish(ok, problem, "Click")
	end)

	-- Tabs.
	local tabs: { [TabName]: { brush: ImageLabel, label: TextLabel } } = {}
	local currentTab: TabName? = nil
	local function showTab(name: TabName)
		if name == currentTab then
			return
		end
		currentTab = name
		for other, tab in tabs do
			tab.brush.Visible = other == name
			tab.label.TextColor3 = if other == name then C.OnBrush else UiConfig.Colors.Text
		end
		rollView.Visible = name == "RollList"
		shopView.Visible = name ~= "RollList"
		if name == "RollList" then
			preview.clear()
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
	for i, name in TABS do
		local button = Widgets.clickable(
			content,
			UDim2.fromOffset((i - 1) * (Layout.TabSize.X + Layout.TabGap), 0),
			UDim2.fromOffset(Layout.TabSize.X, Layout.TabSize.Y),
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
			label = Widgets.text(button, (Ui.Text.Tabs :: any)[name], Layout.TabTextSize),
		}
	end

	local function refresh()
		money.Text = Widgets.money(Store.get().Money)
		list.refresh()
		info.refresh()
		rollList.refresh()
	end
	local stopListening = Store.onChange(refresh)
	showTab("Protectors")
	refresh()

	frame.Position = UDim2.new(0.5, 0, 0.5, Ui.OpenSlide)
	TweenService:Create(
		frame,
		TweenInfo.new(Ui.OpenTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Position = UDim2.fromScale(0.5, 0.5) }
	):Play()

	return {
		destroy = function()
			alive = false
			stopListening()
			preview.destroy()
			gui:Destroy()
			background:Destroy()
		end,
	}
end

return Window
