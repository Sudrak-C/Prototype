--!strict
-- The open shop, on the whole screen. Left: one framed panel with the tab's
-- title, the tabs and the list (EntityList, or RollListView in ROLL LIST).
-- Middle: the selected entity, large, in a scene in the world (Stage) or,
-- without one, in a viewport over the dark backdrop (Preview). Right: its
-- name, stats and abilities, and the status line (InfoPanel). Top right the
-- money, bottom left < BACK.
-- Click a row to look at it; click the selected row (or the status line) to
-- buy it (after a YES on the "Buy ... for $X?" note), or to put it in or take
-- it out of the roll list.
-- Everything is laid out on a ShopUiConfig.Canvas.ReferenceSize canvas that a
-- UIScale fits to the screen. Made when the shop opens, destroyed when it
-- closes.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("ShopConfig"))
local Ui = require(Shared:WaitForChild("ShopUiConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local Confirm = require(script.Parent.Parent.Armory.Confirm)
local Note = require(script.Parent.Parent.Armory.Note)
local Backdrop = require(script.Parent.Backdrop)
local EntityList = require(script.Parent.EntityList)
local InfoPanel = require(script.Parent.InfoPanel)
local Motion = require(script.Parent.Motion)
local Panel = require(script.Parent.Panel)
local Preview = require(script.Parent.Preview)
local RollListView = require(script.Parent.RollListView)
local Sounds = require(script.Parent.Sounds)
local Stage = require(script.Parent.Stage)
local Store = require(script.Parent.Store)
local Tint = require(script.Parent.Tint)
local Widgets = require(script.Parent.Widgets)

local M = Ui.Motion
local P = Ui.Panel

type TabName = Ui.Tab

export type Window = { destroy: () -> () }

local Window = {}

-- Over the HUD, under the roll screen (100).
local BACKGROUND_ORDER = 50
local WINDOW_ORDER = 51

function Window.new(onClose: () -> ()): Window
	local player = Players.LocalPlayer
	local alive = true
	local world = Stage.find()
	local backTint = Tint.new(Ui.RoleTints.Protectors)
	local tint = Tint.new(Ui.PanelTints.Protectors)
	local background = Backdrop.new("ShopBackground", BACKGROUND_ORDER, backTint, world ~= nil)

	-- The canvas: ReferenceSize pixels high, as wide as the screen's shape asks.
	local gui = Instance.new("ScreenGui")
	gui.Name = "Shop"
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = WINDOW_ORDER
	gui.Parent = player:WaitForChild("PlayerGui")
	local canvas = Rough.holder(gui, UDim2.fromScale(1, 1))
	local scale = Rough.new("UIScale", {}, canvas)
	local canvasSize = Ui.Canvas.ReferenceSize
	local place: (() -> ())? = nil -- what depends on the canvas's size, once it's all there
	local function fit()
		local space = gui.AbsoluteSize
		if space.X <= 0 or space.Y <= 0 then
			return
		end
		local reference = Ui.Canvas.ReferenceSize
		local s = math.clamp(math.min(space.X / reference.X, space.Y / reference.Y), Ui.Canvas.MinScale, Ui.Canvas.MaxScale)
		canvasSize = space / s
		scale.Scale = s
		canvas.Size = UDim2.fromOffset(canvasSize.X, canvasSize.Y)
		Widgets.setScale(gui, s)
		if place then
			place()
		end
	end
	fit()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit) -- ends with the gui
	local topbarChanged = GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(fit)

	-- What's free between the panel and the right side, for the model.
	local function getGap(): Stage.Gap
		-- The canvas leaves out a phone's notch; the camera's view doesn't.
		local width = math.max(canvasSize.X, 1)
		local screen = math.max(workspace.CurrentCamera.ViewportSize.X / scale.Scale, width)
		local notch = (screen - width) / 2
		return {
			left = (notch + P.Left + P.Width + Ui.Stage.LeftGap) / screen,
			right = (notch + width - Ui.Info.Right - Ui.Info.Width - Ui.Stage.RightGap) / screen,
		}
	end

	-- The middle: dragging anywhere behind the panels turns the model.
	local stageArea = Rough.holder(canvas, UDim2.fromScale(1, 1))
	stageArea.Name = "Stage"
	stageArea.ZIndex = 1
	local stage: Stage.Stage? = nil
	local preview: Preview.Preview? = nil
	local previewHolder: Frame? = nil
	if world then
		stage = Stage.new(stageArea, world, getGap)
	else
		local settings = Ui.StageViewport
		local holder = Rough.holder(
			stageArea,
			UDim2.fromScale(1, settings.ViewBottom - settings.ViewTop),
			UDim2.fromScale(0.5, settings.ViewTop),
			Vector2.new(0.5, 0)
		)
		local gap = getGap()
		preview = Preview.new(holder, gap.right - gap.left, settings :: any)
		previewHolder = holder
	end

	-- Tooltips and the buy question, over everything.
	local note = Note.new(canvas, function()
		return scale.Scale
	end, function()
		return canvasSize
	end, Ui.Images.Note)
	local confirm = Confirm.new(canvas, Ui.Images.Note)

	-- Why something failed: at the top, in the middle.
	local message = Widgets.text(canvas, "", Ui.Message.TextSize, Ui.Colors.Warning)
	message.AnchorPoint = Vector2.new(0.5, 0.5)
	message.Position = UDim2.new(0.5, 0, 0, Ui.Message.Y)
	message.Size = UDim2.fromOffset(700, Ui.Message.TextSize + 6)
	message.ZIndex = 6
	local messageId = 0
	local function say(problem: string)
		messageId += 1
		local id = messageId
		message.Text = Ui.Messages[problem] or Ui.Messages.Failed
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
			say(problem)
		end
	end

	-- What clicking the selected row or the status line does.
	local function act(entity: Config.Entity)
		if not Store.owns(entity) then
			if not Store.canAfford(entity) then
				finish(false, "NotEnoughMoney", "Error")
				return
			end
			confirm.open(string.format(Ui.Text.ConfirmBuy, entity.Name, Widgets.money(entity.Price)), function()
				local ok, problem = Store.buy(entity)
				finish(ok, problem, "Purchase")
			end)
		else
			local ok, problem = Store.setEquipped(entity, not Store.inRollList(entity))
			finish(ok, problem, "Click")
		end
	end

	-- The panel, its list and the right side.
	local showTab: (name: TabName, animate: boolean) -> ()
	local panel = Panel.new(canvas, tint, function(tab)
		showTab(tab, true)
	end)
	local info = InfoPanel.new(canvas, note, act)

	local selected: Config.Entity? = nil
	local lastSelected: { [string]: Config.Entity } = {}
	local shownLocked = false -- whether the model on show is a silhouette
	local function showModel(entity: Config.Entity?)
		shownLocked = entity ~= nil and not Store.owns(entity)
		if stage then
			stage.show(entity, shownLocked)
		elseif preview then
			if entity then
				preview.show(entity, shownLocked, Widgets.accent(entity.Tab))
			else
				preview.clear()
			end
		end
	end

	local list: EntityList.EntityList
	local function select(entity: Config.Entity)
		selected = entity
		lastSelected[entity.Tab] = entity
		list.select(entity)
		info.show(entity)
		info.fadeIn()
		showModel(entity)
	end
	list = EntityList.new(panel.frame, P.Padding, P.ListY, P.ListBottom, function(entity)
		if selected == entity then
			act(entity)
		else
			select(entity)
		end
	end)

	local rollList = RollListView.new(panel.frame, P.Padding, P.ListY, P.ListBottom, {
		click = function(entity, inList)
			local ok, problem = Store.setEquipped(entity, not inList)
			finish(ok, problem, "Click")
		end,
		hover = function(entity, frame, inList)
			note.show(frame, entity.Name, `"{entity.Quote}"`, if inList then Ui.Text.HintRemove else Ui.Text.HintAdd)
		end,
		leave = function(frame)
			if note.anchor() == frame then
				note.hide()
			end
		end,
	})

	local currentTab: TabName? = nil
	local function setMood(name: TabName, seconds: number)
		local mood = Ui.Moods[name]
		if stage then
			stage.setMood(name, seconds)
		elseif preview then
			preview.setLighting(mood.ViewportLight, mood.ViewportAmbient, seconds)
		end
	end
	showTab = function(name, animate)
		if name == currentTab then
			return
		end
		currentTab = name
		note.hide()
		local seconds = if animate then M.TintTime else 0
		panel.setTab(name, seconds)
		backTint.set(Ui.RoleTints[name], seconds)
		setMood(name, Ui.Stage.MoodTime)
		local rolls = name == "RollList"
		list.setVisible(not rolls)
		rollList.setVisible(rolls)
		if rolls then
			selected = nil
			showModel(nil)
			rollList.refresh()
			rollList.fadeIn()
			info.showRollList()
			info.fadeIn()
			return
		end
		list.showTab(name :: Config.Tab)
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

	-- Top right: the money. Bottom left: < BACK.
	local money = Widgets.text(canvas, "", Ui.Money.TextSize)
	money.AnchorPoint = Vector2.new(1, 0)
	money.Position = UDim2.new(1, -Ui.Money.Right, 0, Ui.Money.Top)
	money.Size = UDim2.fromOffset(Ui.Money.Width, Ui.Money.TextSize + 6)
	money.TextXAlignment = Enum.TextXAlignment.Right
	money.FontFace = Font.new(money.FontFace.Family, Enum.FontWeight.Bold)
	money.ZIndex = 5

	local back = Rough.new("TextButton", {
		Name = "Back",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, Ui.Back.Left, 1, -Ui.Back.Bottom),
		Size = UDim2.fromOffset(Ui.Back.Width, Ui.Back.Height),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Text = "",
		ZIndex = 5,
	}, canvas)
	local backLabel = Widgets.text(back, Ui.Text.Back, Ui.Back.TextSize, UiConfig.Colors.TextDim)
	backLabel.TextXAlignment = Enum.TextXAlignment.Left
	backLabel.FontFace = Font.new(backLabel.FontFace.Family, Enum.FontWeight.Bold)
	back.MouseEnter:Connect(function()
		Sounds.play("Hover")
		backLabel.TextColor3 = Ui.Colors.BorderHover
	end)
	back.MouseLeave:Connect(function()
		backLabel.TextColor3 = UiConfig.Colors.TextDim
	end)
	back.Activated:Connect(onClose)

	local function refresh()
		money.Text = Widgets.money(Store.get().Money)
		list.refresh()
		info.refresh()
		if currentTab == "RollList" then
			note.hide() -- its portrait is about to be replaced
			rollList.refresh()
		end
		-- Bought: the silhouette becomes the real thing.
		local entity = selected
		if entity and shownLocked == Store.owns(entity) then
			showModel(entity)
		end
	end
	local stopListening = Store.onChange(refresh)

	-- The panel's frame: ShopUiConfig.FrameStyle, or what /frame chose.
	local function applyFrame()
		local style = player:GetAttribute(Ui.FrameAttribute)
		panel.setFrameStyle(if typeof(style) == "string" then style else Ui.FrameStyle)
	end
	applyFrame()
	local frameChanged = player:GetAttributeChangedSignal(Ui.FrameAttribute):Connect(applyFrame)

	-- The panel from under Roblox's own buttons down to < BACK, and the model in
	-- the middle of the gap.
	local function placeAll()
		local topbar = GuiService.TopbarInset.Max.Y / scale.Scale
		local top = math.max(P.Top, topbar + P.TopbarGap)
		panel.setHeight(top, canvasSize.Y - P.Bottom - top)
		local gap = getGap()
		if previewHolder then
			previewHolder.Position = UDim2.fromScale((gap.left + gap.right) / 2, Ui.StageViewport.ViewTop)
		end
	end
	placeAll()
	place = function()
		placeAll()
		if stage then
			task.defer(stage.refit) -- once the camera has the new size too
		end
	end

	showTab("Protectors", false)
	refresh()

	-- Opening: the backdrop fades in, the panel and the right side slide in
	-- from their sides.
	background.fadeIn(M.BackgroundFadeTime)
	local style = M.PanelSlideStyle
	Motion.slideIn(panel.frame, Vector2.new(-M.PanelSlide, 0), M.PanelSlideTime, style)
	Motion.slideIn(info.frame, Vector2.new(M.PanelSlide, 0), M.PanelSlideTime, style)
	Motion.fadeIn(money, M.PanelSlideTime)
	Motion.fadeIn(back, M.PanelSlideTime)

	return {
		destroy = function()
			alive = false
			stopListening()
			frameChanged:Disconnect()
			topbarChanged:Disconnect()
			confirm.destroy()
			note.destroy()
			if stage then
				stage.destroy()
			end
			if preview then
				preview.destroy()
			end
			gui:Destroy()
			background.destroy()
		end,
	}
end

return Window
