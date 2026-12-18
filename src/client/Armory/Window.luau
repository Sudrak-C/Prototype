--!strict
-- The open armory, covering the whole screen with no outer frame: the shop's
-- dark backdrop in a neutral tint, ARMORY and the money on top, the player's
-- own avatar in the middle, and the loadout slots around it like a character
-- sheet: weapons on the left, armour and perks on the right, consumables along
-- the bottom. Made when the armory opens and destroyed when it closes.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("ArmoryConfig"))
local Ui = require(Shared:WaitForChild("ArmoryUiConfig"))
local ShopUi = require(Shared:WaitForChild("ShopUiConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local Backdrop = require(script.Parent.Parent.Shop.Backdrop)
local Motion = require(script.Parent.Parent.Shop.Motion)
local Preview = require(script.Parent.Parent.Shop.Preview)
local ShopStore = require(script.Parent.Parent.Shop.Store)
local Sounds = require(script.Parent.Parent.Shop.Sounds)
local Tint = require(script.Parent.Parent.Shop.Tint)
local Widgets = require(script.Parent.Parent.Shop.Widgets)
local Drawer = require(script.Parent.Drawer)
local Slot = require(script.Parent.Slot)
local Store = require(script.Parent.Store)

local Layout = Ui.Layout
local M = Ui.Motion
local SC = ShopUi.Colors

export type Window = { destroy: () -> () }

local Window = {}

-- Over the shop's layers (50, 51), under the roll screen (100).
local BACKGROUND_ORDER = 52
local WINDOW_ORDER = 53

-- Which side of the screen each type of slot sits on; its drawer comes from there.
local SIDES: { [Config.SlotType]: Drawer.Side } = {
	Weapon = "Left",
	Armour = "Right",
	Perk = "Right",
	Consumable = "Bottom",
}

type Canvas = { frame: Frame, topBar: Frame, body: Frame, destroy: () -> () }

-- Laid out at 1/scale of the screen so all of it scales together, like the shop.
local function makeCanvas(): Canvas
	local gui = Instance.new("ScreenGui")
	gui.Name = "Armory"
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

		-- Right of Roblox's own buttons, and the slots below them.
		local free = GuiService.TopbarInset -- in screen pixels
		local edge = size * Layout.TopBarMargin
		local left = edge.X
		if free.Min.X > 0 then
			left = math.max(left, free.Min.X / s + Layout.TopBarClearance)
		end
		topBar.Position = UDim2.fromOffset(left, edge.Y)
		topBar.Size = UDim2.fromOffset(size.X - left - edge.X, Layout.TopBarHeight)

		local margin = size * Layout.Margin
		local top = math.max(edge.Y + Layout.TopBarHeight, free.Max.Y / s) + Layout.TopBarGap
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
		body = body,
		destroy = function()
			topbarChanged:Disconnect()
			gui:Destroy()
		end,
	}
end

-- "WEAPON 1" when there's more than one slot of a type, "ARMOUR" otherwise.
local function slotLabels(): { [string]: string }
	local counts: { [string]: number } = {}
	for _, slot in Config.Slots do
		counts[slot.Type] = (counts[slot.Type] or 0) + 1
	end
	local seen: { [string]: number } = {}
	local labels = {}
	for _, slot in Config.Slots do
		seen[slot.Type] = (seen[slot.Type] or 0) + 1
		local name = (Ui.Text.Types :: any)[slot.Type] or string.upper(slot.Type)
		labels[slot.Id] = if counts[slot.Type] > 1 then `{name} {seen[slot.Type]}` else name
	end
	return labels
end

function Window.new(onClose: () -> ()): Window
	local tint = Tint.new(Ui.Tint)
	local background = Backdrop.new("ArmoryBackground", BACKGROUND_ORDER, tint)
	local canvas = makeCanvas()
	local topBar, body = canvas.topBar, canvas.body
	local alive = true

	-- Top bar: ARMORY, the money and X.
	local title = Widgets.text(topBar, Ui.Text.Title, Widgets.textSize(Layout.TitleTextSize))
	title.Size = UDim2.new(0, Layout.TitleWidth, 1, 0)
	title.TextXAlignment = Enum.TextXAlignment.Left
	local close = Widgets.button(
		topBar,
		UDim2.new(1, -Layout.CloseSize, 0, 0),
		UDim2.fromOffset(Layout.CloseSize, Layout.CloseSize),
		Widgets.textSize(Layout.CloseTextSize),
		{ text = Ui.Text.Close, fill = SC.ButtonQuiet, color = UiConfig.Colors.Text, enabled = true },
		onClose
	)
	close.frame.Name = "Close"
	local money = Widgets.text(topBar, "", Layout.MoneyTextSize)
	money.Position = UDim2.new(1, -Layout.CloseSize - Layout.MoneyGap - Layout.MoneyWidth, 0, 0)
	money.Size = UDim2.fromOffset(Layout.MoneyWidth, Layout.CloseSize)
	money.TextXAlignment = Enum.TextXAlignment.Right

	-- Why something failed: across the top of the avatar.
	local side = Layout.ColumnWidth + Layout.AvatarGap
	local message = Widgets.text(body, "", Layout.MessageTextSize, SC.Warning)
	message.Position = UDim2.fromOffset(side, 0)
	message.Size = UDim2.new(1, -side * 2, 0, 30)
	message.ZIndex = 7
	local messageId = 0
	local function say(problem: string)
		Sounds.play("Error")
		messageId += 1
		local id = messageId
		message.Text = Ui.Messages[problem] or Ui.Messages.Failed
		task.delay(ShopUi.MessageTime, function()
			if alive and messageId == id then
				message.Text = ""
			end
		end)
	end

	-- The avatar, between the columns and above the bottom row.
	local bottom = Layout.SlotHeight + Layout.ColumnTitleHeight + Layout.AvatarGap
	local stage = Rough.holder(body, UDim2.new(1, -side * 2, 1, -bottom), UDim2.fromOffset(side, 0))
	stage.ZIndex = 1
	local preview = Preview.new(stage, Layout.AvatarWidthShare, Ui.Preview :: any)

	-- Column titles and slots.
	local function columnTitle(text: string, position: UDim2, width: number, alignment: Enum.TextXAlignment): TextLabel
		local label = Widgets.text(body, text, Widgets.textSize(Layout.ColumnTitleTextSize), UiConfig.Colors.TextDim)
		label.Position = position
		label.Size = UDim2.fromOffset(width, Layout.ColumnTitleHeight)
		label.TextXAlignment = alignment
		return label
	end
	local bottomCount = 0
	for _, slot in Config.Slots do
		if SIDES[slot.Type] == "Bottom" then
			bottomCount += 1
		end
	end
	local rowWidth = bottomCount * (Layout.BottomSlotWidth + Layout.SlotGap) - Layout.SlotGap
	local titles = {
		columnTitle(Ui.Text.Columns.Left, UDim2.new(), Layout.ColumnWidth, Enum.TextXAlignment.Left),
		columnTitle(
			Ui.Text.Columns.Right,
			UDim2.new(1, -Layout.ColumnWidth, 0, 0),
			Layout.ColumnWidth,
			Enum.TextXAlignment.Right
		),
		columnTitle(
			Ui.Text.Columns.Bottom,
			UDim2.new(0.5, -rowWidth / 2, 1, -Layout.SlotHeight - Layout.ColumnTitleHeight),
			rowWidth,
			Enum.TextXAlignment.Center
		),
	}

	local labels = slotLabels()
	local slots: { [string]: Slot.Slot } = {}
	local order: { Slot.Slot } = {} -- as they drop in
	local drawer: Drawer.Drawer? = nil
	local openDrawer: (slot: Config.Slot) -> ()

	-- Clicks outside the drawer close it.
	local dismiss = Rough.new("TextButton", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Text = "",
		Selectable = false,
		Visible = false,
		ZIndex = 8,
	}, body)

	local function closeDrawer()
		local old = drawer
		if not old then
			return
		end
		drawer = nil
		dismiss.Visible = false
		old.close()
		slots[old.slotId].setActive(false)
	end
	dismiss.Activated:Connect(closeDrawer)

	local counts: { [string]: number } = {}
	for _, slot in Config.Slots do
		local where = SIDES[slot.Type]
		counts[where] = (counts[where] or 0) + 1
		local i = counts[where]
		local step = Layout.SlotHeight + Layout.SlotGap
		local position, width
		if where == "Left" then
			position = UDim2.fromOffset(0, Layout.ColumnTitleHeight + (i - 1) * step)
			width = Layout.ColumnWidth
		elseif where == "Right" then
			position = UDim2.new(1, -Layout.ColumnWidth, 0, Layout.ColumnTitleHeight + (i - 1) * step)
			width = Layout.ColumnWidth
		else
			local x = -rowWidth / 2 + (i - 1) * (Layout.BottomSlotWidth + Layout.SlotGap)
			position = UDim2.new(0.5, x, 1, -Layout.SlotHeight)
			width = Layout.BottomSlotWidth
		end
		local widget = Slot.new(body, position, Vector2.new(width, Layout.SlotHeight), labels[slot.Id], function()
			Sounds.play("Click")
			openDrawer(slot)
		end)
		widget.frame.Visible = false -- until it drops in
		slots[slot.Id] = widget
		table.insert(order, widget)
	end

	-- Puts `item` in the slot (nil empties it).
	local function pick(slot: Config.Slot, item: Config.Item?)
		local ok, problem = Store.equip(slot.Id, item)
		if not alive then
			return
		end
		if not ok then
			if problem then
				say(problem)
			end
			return
		end
		closeDrawer()
		if item then
			Sounds.play("Equip")
			slots[slot.Id].stamp()
		else
			Sounds.play("Click")
		end
	end

	local function buy(item: Config.Item)
		if not Store.canAfford(item) then
			say("NotEnoughMoney")
			return
		end
		local ok, problem = Store.buy(item)
		if not alive then
			return
		end
		if ok then
			Sounds.play("Purchase")
		elseif problem then
			say(problem)
		end
	end

	openDrawer = function(slot)
		local same = drawer and drawer.slotId == slot.Id
		closeDrawer()
		if same then
			return
		end
		slots[slot.Id].setActive(true)
		dismiss.Visible = true
		drawer = Drawer.new(body, slot, SIDES[slot.Type], labels, tint, {
			pick = function(item)
				pick(slot, item)
			end,
			buy = buy,
			say = say,
			close = closeDrawer,
		})
	end

	local function refresh()
		money.Text = Widgets.money(ShopStore.get().Money)
		for id, widget in slots do
			widget.set(Store.equipped(id))
		end
		if drawer then
			drawer.refresh()
		end
	end
	local stopListening = Store.onChange(refresh)
	refresh()

	-- Opening: the backdrop fades in and the top bar comes down; the avatar
	-- fades in, then the slots drop in one by one like gear laid on a table.
	background.fadeIn(ShopUi.Motion.BackgroundFadeTime)
	Motion.slideIn(topBar, Vector2.new(0, -M.TitleDrop), M.TitleDropTime, Enum.EasingStyle.Quart)
	for _, label in titles do
		label.Visible = false
	end

	local dropped = false
	local function dropSlots()
		if dropped or not alive then
			return
		end
		dropped = true
		for _, label in titles do
			label.Visible = true
			Motion.fadeIn(label, M.SlotDropTime)
		end
		for i, widget in order do
			local delay = (i - 1) * M.SlotStagger
			widget.frame.Visible = true
			Motion.slideIn(widget.frame, Vector2.new(0, -M.SlotDrop), M.SlotDropTime, M.SlotDropStyle, delay)
			Motion.fadeIn(widget.frame, M.SlotDropTime * 0.6, delay)
		end
	end
	task.spawn(function()
		local avatar = Store.avatar()
		if not alive then
			return
		end
		preview.showModel(avatar, {
			idle = Ui.AvatarIdle,
			yaw = Ui.AvatarYaw,
			locked = false,
			accent = Ui.Accent,
			name = "the avatar",
		})
		task.delay(M.SlotsAfterAvatar, dropSlots)
	end)
	task.delay(M.SlotsWaitForAvatar, dropSlots) -- the avatar is taking too long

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
