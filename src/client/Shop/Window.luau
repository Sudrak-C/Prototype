--!strict
-- The open shop, covering the whole screen: the dark backdrop, the top bar, a
-- panel on each side and the model in between. Made when the shop opens and
-- destroyed when it closes. The role tint (ShopUiConfig.RoleTints) follows the
-- tab; what moves and how fast is in ShopUiConfig.Motion.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("ShopConfig"))
local Ui = require(Shared:WaitForChild("ShopUiConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local Backdrop = require(script.Parent.Backdrop)
local EntityList = require(script.Parent.EntityList)
local InfoPanel = require(script.Parent.InfoPanel)
local Motion = require(script.Parent.Motion)
local Preview = require(script.Parent.Preview)
local RollListView = require(script.Parent.RollListView)
local Sounds = require(script.Parent.Sounds)
local Store = require(script.Parent.Store)
local Tint = require(script.Parent.Tint)
local Widgets = require(script.Parent.Widgets)

local C = Ui.Colors
local Layout = Ui.Layout
local Screen = Ui.Screen
local M = Ui.Motion

type TabName = Config.Tab | "RollList"

export type Window = { destroy: () -> () }

local Window = {}

-- Over the HUD, under the roll screen (100).
local BACKGROUND_ORDER = 50
local WINDOW_ORDER = 51

local TABS: { TabName } = { "Protectors", "Hunters", "RollList" }
local OUT = Enum.EasingDirection.Out

-- Everything in front of the backdrop. The frame covers the screen but is laid
-- out at 1/scale of its size, so all of it scales together.
type Canvas = { frame: Frame, topBar: Frame, tabRow: Frame, body: Frame, destroy: () -> () }

local function makeCanvas(): Canvas
	-- Up to the edges of the screen, except for a phone's notch.
	local gui = Instance.new("ScreenGui")
	gui.Name = "Shop"
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = WINDOW_ORDER
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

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
	local tint = Tint.new(Ui.RoleTints.Protectors)
	local background = Backdrop.new("ShopBackground", BACKGROUND_ORDER, tint)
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
		Widgets.panel(shopView, UDim2.new(), UDim2.fromScale(listShare, 1), C.PanelFill, Ui.PanelTransparency, tint)
	local infoFrame = Widgets.panel(
		shopView,
		UDim2.fromScale(1 - infoShare, 0),
		UDim2.fromScale(infoShare, 1),
		C.PanelFill,
		Ui.PanelTransparency,
		tint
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
		info.fadeIn()
		updatePreview(entity)
	end
	list = EntityList.new(listFrame, tint, function(entity)
		if lastSelected[entity.Tab] ~= entity then
			select(entity)
		end
	end)
	local rollList = RollListView.new(rollView, tint, function(entity)
		local ok, problem = Store.setEquipped(entity, false)
		finish(ok, problem, "Click")
	end)

	-- Tabs. The line under the selected one spreads out from its middle.
	type Tab = { brush: ImageLabel, label: TextLabel, line: Frame, lineTween: Tween? }
	local tabs: { [TabName]: Tab } = {}
	local currentTab: TabName? = nil
	local function setLine(tab: Tab, shown: boolean, animate: boolean)
		if tab.lineTween then
			tab.lineTween:Cancel()
			tab.lineTween = nil
		end
		local full = UDim2.new(Ui.TabLine.Width, 0, 0, Ui.TabLine.Height)
		local none = UDim2.fromOffset(0, Ui.TabLine.Height)
		if not animate then
			tab.line.Size = if shown then full else none
			tab.line.Visible = shown
			return
		end
		tab.line.Visible = true
		if shown then
			tab.line.Size = none
			tab.lineTween = Motion.tween(tab.line, M.TabLineGrowTime, M.TabLineGrowStyle, OUT, { Size = full })
		else
			local tween =
				Motion.tween(tab.line, M.TabLineShrinkTime, Enum.EasingStyle.Quad, Enum.EasingDirection.In, { Size = none })
			tab.lineTween = tween
			tween.Completed:Connect(function(state)
				if state == Enum.PlaybackState.Completed then
					tab.line.Visible = false
				end
			end)
		end
	end
	local function showTab(name: TabName, animate: boolean)
		if name == currentTab then
			return
		end
		local old = currentTab
		currentTab = name
		for other, tab in tabs do
			tab.brush.Visible = other == name
			tab.label.TextColor3 = if other == name then C.OnBrush else UiConfig.Colors.Text
			if other == name or other == old then
				setLine(tab, other == name, animate)
			end
		end
		tint.set(Ui.RoleTints[name], if animate then M.TintTime else 0)
		rollView.Visible = name == "RollList"
		shopView.Visible = name ~= "RollList"
		stage.Visible = name ~= "RollList"
		if name == "RollList" then
			preview.clear()
			previewed = nil
			if animate then
				Motion.fadeIn(rollView, M.InfoFadeTime)
			end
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
				showTab(name, true)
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
				Size = UDim2.fromOffset(0, Ui.TabLine.Height),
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
	showTab("Protectors", true)
	refresh()

	-- Opening: the backdrop fades in, the panels slide in from their sides and
	-- the top bar comes down.
	background.fadeIn(M.BackgroundFadeTime)
	local style = M.PanelSlideStyle
	Motion.slideIn(listFrame, Vector2.new(-M.PanelSlide, 0), M.PanelSlideTime, style)
	Motion.slideIn(infoFrame, Vector2.new(M.PanelSlide, 0), M.PanelSlideTime, style)
	Motion.slideIn(rollView, Vector2.new(0, M.PanelSlide), M.PanelSlideTime, style)
	Motion.slideIn(canvas.topBar, Vector2.new(0, -M.TopBarDrop), M.TopBarDropTime, style)

	return {
		destroy = function()
			alive = false
			stopListening()
			preview.destroy()
			canvas.destroy()
			background.destroy()
		end,
	}
end

return Window
