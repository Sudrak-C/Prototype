--!strict
-- The open armory, covering the whole screen with no outer frame: the shop's
-- dark backdrop in a warm tint, ARMORY and the money on top, the player's own
-- avatar under a workbench lamp in the middle (Scene), and around it like a
-- character sheet: weapon slots down the left, gear slots and the LOADOUT panel
-- down the right, consumables along the bottom. Where everything goes comes
-- from Layout, worked out again whenever the screen changes size.
-- Made when the armory opens and destroyed when it closes.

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
local Layout = require(script.Parent.Layout)
local Loadout = require(script.Parent.Loadout)
local Scene = require(script.Parent.Scene)
local Slot = require(script.Parent.Slot)
local Store = require(script.Parent.Store)

local L = Ui.Layout
local M = Ui.Motion
local SC = ShopUi.Colors

export type Window = { destroy: () -> () }

local Window = {}

-- Over the shop's layers (50, 51), under the roll screen (100).
local BACKGROUND_ORDER = 52
local WINDOW_ORDER = 53

local function put(object: GuiObject, r: Layout.Rect)
	object.Position, object.Size = Layout.udim(r)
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
	local alive = true

	-- Everything in front of the backdrop, laid out at 1/scale of the screen.
	local gui = Instance.new("ScreenGui")
	gui.Name = "Armory"
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = WINDOW_ORDER
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local canvas = Rough.holder(gui, UDim2.fromScale(1, 1))
	local scale = Rough.new("UIScale", {}, canvas)
	local body = Rough.holder(canvas, UDim2.fromScale(1, 1))
	body.ZIndex = 2
	local topBar = Rough.holder(canvas, UDim2.fromScale(1, 1))
	topBar.ZIndex = 3

	-- Top bar: ARMORY, the money and X.
	local title = Widgets.text(topBar, Ui.Text.Title, Widgets.textSize(L.TitleTextSize))
	title.Size = UDim2.new(0, L.TitleWidth, 1, 0)
	title.TextXAlignment = Enum.TextXAlignment.Left
	local close = Widgets.button(
		topBar,
		UDim2.new(1, -L.CloseSize, 0, 0),
		UDim2.fromOffset(L.CloseSize, L.CloseSize),
		Widgets.textSize(L.CloseTextSize),
		{ text = Ui.Text.Close, fill = SC.ButtonQuiet, color = UiConfig.Colors.Text, enabled = true },
		onClose
	)
	close.frame.Name = "Close"
	local money = Widgets.text(topBar, "", L.MoneyTextSize)
	money.Position = UDim2.new(1, -L.CloseSize - L.MoneyGap - L.MoneyWidth, 0, 0)
	money.Size = UDim2.fromOffset(L.MoneyWidth, L.CloseSize)
	money.TextXAlignment = Enum.TextXAlignment.Right

	-- Why something failed: across the top of the avatar's area.
	local message = Widgets.text(body, "", L.MessageTextSize, SC.Warning)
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

	-- The avatar under the lamp. Its area moves out of an open drawer's way.
	local stage = Rough.holder(body, UDim2.new())
	stage.ZIndex = 1
	local preview = Preview.new(stage, L.AvatarWidthShare, Ui.Preview :: any)
	local scene = Scene.new(stage, preview)

	-- Section headings, in the accent.
	local titles: { [Layout.Side]: TextLabel } = {}
	local alignments: { [Layout.Side]: Enum.TextXAlignment } =
		{ Left = Enum.TextXAlignment.Left, Right = Enum.TextXAlignment.Left, Bottom = Enum.TextXAlignment.Center }
	for side, text in Ui.Text.Sections :: { [string]: string } do
		local label = Widgets.text(body, text, L.SectionTitleTextSize, Ui.Accent)
		label.TextXAlignment = alignments[side :: Layout.Side]
		label.Visible = false -- until the slots drop in
		titles[side :: Layout.Side] = label
	end

	local loadout = Loadout.new(body, tint)
	loadout.frame.Visible = false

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

	local labels = slotLabels()
	local slots: { [string]: Slot.Slot } = {}
	local order: { Slot.Slot } = {} -- as they drop in
	local drawer: Drawer.Drawer? = nil
	local drawerSide: Layout.Side? = nil
	local current: Layout.Body? = nil -- the layout in use
	local stageTween: Tween? = nil
	local openDrawer: (slot: Config.Slot) -> ()

	-- The avatar's area: all of the middle, or what an open drawer leaves.
	local function placeStage(animate: boolean)
		local layout = current
		if not layout then
			return
		end
		local r = if drawerSide then layout.stageWith[drawerSide] else layout.stage
		local position, size = Layout.udim(r)
		if stageTween then
			stageTween:Cancel()
			stageTween = nil
		end
		if animate then
			stageTween =
				Motion.tween(stage, M.ShiftTime, M.ShiftStyle, Enum.EasingDirection.Out, { Position = position, Size = size })
		else
			stage.Position, stage.Size = position, size
		end
	end

	local function closeDrawer()
		local old = drawer
		if not old then
			return
		end
		drawer = nil
		drawerSide = nil
		dismiss.Visible = false
		old.close()
		slots[old.slotId].setActive(false)
		placeStage(true)
	end
	dismiss.Activated:Connect(closeDrawer)

	for _, slot in Config.Slots do
		local widget = Slot.new(body, labels[slot.Id], function()
			Sounds.play("Click")
			openDrawer(slot)
		end)
		widget.frame.Visible = false -- until it drops in
		slots[slot.Id] = widget
		table.insert(order, widget)
	end

	-- Everything into place for the screen's size.
	local function fit()
		local space = gui.AbsoluteSize
		if space.X <= 0 or space.Y <= 0 then
			return
		end
		local inset = GuiService.TopbarInset
		local frame = Layout.canvas(space, inset.Min.X, inset.Max.Y)
		scale.Scale = frame.scale
		canvas.Size = UDim2.fromOffset(frame.size.X, frame.size.Y)
		put(topBar, frame.topBar)
		put(body, frame.body)

		local layout = Layout.body(Vector2.new(frame.body.w, frame.body.h))
		current = layout
		for side, label in titles do
			put(label, layout.titles[side])
		end
		for id, widget in slots do
			widget.place(layout.slots[id])
		end
		loadout.place(layout.loadout)
		put(message, layout.message)
		placeStage(false)
		if drawer and drawerSide then
			drawer.place(layout.drawers[drawerSide])
		end
		Widgets.setScale(gui, frame.scale)
	end
	fit()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit) -- ends with the gui
	local topbarChanged = GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(fit)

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
			scene.flicker(true)
			preview.turn(M.TurnDegrees, M.TurnTime)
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
		local layout = current
		if same or not layout then
			return
		end
		local side = Layout.SIDES[slot.Type]
		slots[slot.Id].setActive(true)
		dismiss.Visible = true
		drawerSide = side
		drawer = Drawer.new(body, slot, side, layout.drawers[side], labels, tint, {
			pick = function(item)
				pick(slot, item)
			end,
			buy = buy,
			say = say,
			close = closeDrawer,
		})
		placeStage(true)
	end

	local function refresh()
		money.Text = Widgets.money(ShopStore.get().Money)
		local equipped: { [string]: Config.Item } = {}
		for id, widget in slots do
			local item = Store.equipped(id)
			widget.set(item)
			if item then
				equipped[id] = item
			end
		end
		loadout.show(equipped, true)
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
			widget.drop((i - 1) * M.SlotStagger)
		end
		-- The LOADOUT panel last, in place under the gear.
		loadout.frame.Visible = true
		Motion.fadeIn(loadout.frame, M.SlotDropTime, #order * M.SlotStagger)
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
			topbarChanged:Disconnect()
			scene.destroy()
			preview.destroy()
			gui:Destroy()
			background.destroy()
		end,
	}
end

return Window
