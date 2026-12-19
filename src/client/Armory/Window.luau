--!strict
-- The open armory, on the whole screen with no panels: the foggy scene behind
-- (Scene), ARMORY and the money on top, and on the left ink smear the loadout's
-- top row (ARMOUR, three PERK rings), the grid of one category and the ITEMS
-- slots with < RETURN; WEAPONS down the right on its own smear; the player's
-- avatar in the fog in the middle. When Workspace has a LoadoutScene the
-- character is shown there instead (WorldStage), without the fog. Grunge lies
-- over the scene and the character either way, behind the smears and the UI.
--   One click on a slot picks it to fill, shows its category in the grid and,
--   if it's filled, offers REMOVE.
--   Clicking an owned tile puts it in the picked slot (or the first free one
--   of its type); clicking one not owned asks first (Confirm).
--   Hovering a tile shows its note (Note), with BUY or EQUIP on it; BUY asks
--   first too.
-- Where everything goes comes from Layout, worked out again whenever the
-- screen changes size. Made when the armory opens and destroyed when it closes.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("ArmoryConfig"))
local Ui = require(Shared:WaitForChild("ArmoryUiConfig"))
local ShopUi = require(Shared:WaitForChild("ShopUiConfig"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local Motion = require(script.Parent.Parent.Shop.Motion)
local Preview = require(script.Parent.Parent.Shop.Preview)
local ShopStore = require(script.Parent.Parent.Shop.Store)
local Sounds = require(script.Parent.Parent.Shop.Sounds)
local Widgets = require(script.Parent.Parent.Shop.Widgets)
local Grid = require(script.Parent.Grid)
local Layout = require(script.Parent.Layout)
local Confirm = require(script.Parent.Confirm)
local Note = require(script.Parent.Note)
local Scene = require(script.Parent.Scene)
local Slot = require(script.Parent.Slot)
local Store = require(script.Parent.Store)
local WorldStage = require(script.Parent.WorldStage)

local C = Ui.Colors
local L = Ui.Layout
local M = Ui.Motion

export type Window = {
	-- Escape: closes the buy confirmation if it's up (true), else nothing (false).
	escape: () -> boolean,
	refit: () -> (), -- lays it out again (after a Layout setting changed)
	destroy: () -> (),
}

local Window = {}

-- Over the shop's layers (50, 51), under the roll screen (100).
-- Back to front: the scene, the character, the grunge and smears, the UI.
local BACKGROUND_ORDER = 52
local STAGE_ORDER = 53
local COVER_ORDER = 54
local WINDOW_ORDER = 55

-- The order the slots drop in.
local DROP_ORDER: { Config.SlotType } = { "Armour", "Perk", "Consumable", "Weapon" }
local GRID_TYPES: { [string]: boolean } = { Armour = true, Perk = true, Consumable = true }

local function put(object: GuiObject, r: Layout.Rect)
	object.Position, object.Size = Layout.udim(r)
end

local function hex(color: Color3): string
	return string.format(
		"#%02X%02X%02X",
		math.round(color.R * 255),
		math.round(color.G * 255),
		math.round(color.B * 255)
	)
end

-- A box with a label that brightens under the mouse: < RETURN and REMOVE.
local function textButton(
	parent: Instance,
	text: string,
	size: number,
	border: boolean,
	onClick: () -> ()
): (TextButton, TextLabel)
	local frame = Widgets.clickable(parent, UDim2.new(), UDim2.new(), C.BoxFill, onClick)
	frame.BackgroundTransparency = if border then 0 else 1
	local label = Widgets.text(frame, text, size, C.Return)
	if border then
		Widgets.textureFrom(frame, Ui.Textures.Box, "Border", C.Looks.Filled.Border, Widgets.Z.Border)
	else
		label.TextXAlignment = Enum.TextXAlignment.Left
	end
	frame.MouseEnter:Connect(function()
		label.TextColor3 = C.ReturnHover
	end)
	frame.MouseLeave:Connect(function()
		label.TextColor3 = C.Return
	end)
	return frame, label
end

function Window.new(onClose: () -> ()): Window
	-- In a real LoadoutScene when Workspace has one, else in the viewport.
	local world = WorldStage.find()
	local scene = Scene.new("ArmoryBackground", BACKGROUND_ORDER, COVER_ORDER, world ~= nil)
	local alive = true

	-- Everything in front of the scene, laid out at 1/scale of the screen.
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
	local canvasSize = Vector2.new(1, 1) -- layout pixels; fit() sets it

	-- Top bar: ARMORY and the money.
	local title = Widgets.text(topBar, Ui.Text.Title, L.TitleTextSize, C.Title)
	title.Size = UDim2.fromScale(0.5, 1)
	title.TextXAlignment = Enum.TextXAlignment.Left
	local money = Widgets.text(topBar, "", L.MoneyTextSize, C.Title)
	money.AnchorPoint = Vector2.new(1, 0)
	money.Position = UDim2.fromScale(1, 0)
	money.Size = UDim2.new(0, L.MoneyWidth, 1, 0)
	money.TextXAlignment = Enum.TextXAlignment.Right

	-- The character: in the real scene, or the avatar in the viewport's fog
	-- under its light. Dragging across this area turns it either way. In a gui
	-- of its own, behind the grunge and the smears, scaled like the UI's.
	local stageGui = Instance.new("ScreenGui")
	stageGui.Name = "LoadoutStage"
	stageGui.ScreenInsets = gui.ScreenInsets
	stageGui.ResetOnSpawn = false
	stageGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	stageGui.DisplayOrder = STAGE_ORDER
	stageGui.Parent = gui.Parent
	local stageCanvas = Rough.holder(stageGui, UDim2.fromScale(1, 1))
	local stageScale = Rough.new("UIScale", {}, stageCanvas)
	local stage = Rough.holder(stageCanvas, UDim2.new())
	local preview: Preview.Preview? = nil
	local worldStage: WorldStage.WorldStage? = nil
	if world then
		worldStage = WorldStage.new(stage, world)
	else
		Scene.light(stage)
		preview = Preview.new(stage, L.AvatarWidthShare, Ui.Preview :: any)
	end
	local function turnAvatar()
		if preview then
			preview.turn(M.TurnDegrees, M.TurnTime)
		elseif worldStage then
			worldStage.turn(M.TurnDegrees, M.TurnTime)
		end
	end

	-- Headings, lines and the grid's title.
	local headings: { [string]: TextLabel } = {}
	for slotType, text in Ui.Text.Headings :: { [string]: string } do
		local label = Widgets.text(body, text, L.HeadingTextSize, C.Heading)
		label.TextXAlignment = if slotType == "Weapon" then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left
		headings[slotType] = label
	end
	local dividers: { Frame } = {}
	for _ = 1, 2 do
		table.insert(
			dividers,
			Rough.new("Frame", {
				BackgroundColor3 = C.Divider,
				BorderSizePixel = 0,
				ZIndex = Widgets.Z.Content,
			}, body)
		)
	end
	local gridTitle = Widgets.text(body, "", L.GridTitleTextSize, C.GridHeading)
	gridTitle.TextXAlignment = Enum.TextXAlignment.Left
	gridTitle.RichText = true

	-- Why something didn't work: under the avatar.
	local message = Widgets.text(body, "", L.MessageTextSize, C.Message)
	message.ZIndex = 5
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

	local back, backLabel = textButton(body, Ui.Text.Return, L.ReturnTextSize, false, onClose)
	back.Name = "Return"
	backLabel.TextXAlignment = Enum.TextXAlignment.Left -- on its own line, at the left column's edge

	-- The note over a grid tile. It sits right next to the tile, so it can lie
	-- over the next tiles: moving onto it (for its button) crosses them. So a
	-- tile under the mouse only takes the note over after a moment, and only if
	-- the mouse isn't on the note by then.
	local hovered: Config.Item? = nil -- the tile whose note is up
	local pointed: { item: Config.Item, frame: GuiObject }? = nil -- the tile under the mouse
	local overNote = false
	local hideId = 0
	local switchId = 0
	local hideNote: (item: Config.Item) -> ()
	local switchSoon: () -> ()
	local note = Note.new(canvas, function()
		return scale.Scale
	end, function()
		return canvasSize
	end, function(over)
		overNote = over
		if over then
			return
		end
		local under, item = pointed, hovered
		if under and under.item ~= item then
			switchSoon()
		elseif item and not under then
			hideNote(item)
		end
	end)
	local confirm = Confirm.new(canvas)
	-- Where notes may go (fit() sets them): tiles' notes not over the WEAPONS
	-- column or the loadout's top row; slots' notes let clicks through.
	local tileNotes: Note.Limits = {}
	local slotNotes: Note.Limits = { solid = false }
	local weaponNotes: Note.Limits = { solid = false }
	local function closeNote()
		hovered = nil
		overNote = false
		note.hide()
	end

	-- State: the grid's category, the slot being filled, the slot offering REMOVE.
	local category: Config.SlotType = "Perk"
	local selected: string? = nil
	local removing: string? = nil
	local current: Layout.Body? = nil

	local slotsById: { [string]: Config.Slot } = {}
	local slots: { [string]: Slot.Slot } = {}
	local onSlot: (slot: Config.Slot) -> ()
	local remove: () -> ()

	local removeButton = textButton(body, Ui.Text.Remove, L.RemoveTextSize, true, function()
		remove()
	end)
	removeButton.Name = "Remove"
	removeButton.ZIndex = 6
	removeButton.Visible = false

	-- Under its slot, kept on the canvas.
	local function placeRemove()
		local layout = current
		local id = removing
		if not (layout and id) then
			return
		end
		local r = layout.slots[id]
		local size = L.RemoveSize
		removeButton.Position = UDim2.fromOffset(r.x + r.w / 2, r.y + r.h + L.RemoveGap + size.Y / 2)
		removeButton.Size = UDim2.fromOffset(size.X, size.Y)
	end
	local function hideRemove()
		removing = nil
		removeButton.Visible = false
	end

	-- The weapons' note: they aren't ready.
	local comingSoonId = 0
	local function comingSoon(frame: GuiObject, stay: boolean)
		note.show(frame, Ui.Text.ComingSoonTitle, Ui.Text.ComingSoonBody, "", nil, weaponNotes)
		hovered = nil
		if stay then
			comingSoonId += 1
			local id = comingSoonId
			task.delay(Ui.Note.ComingSoonTime, function()
				if alive and comingSoonId == id and note.anchor() == frame then
					closeNote()
				end
			end)
		end
	end

	for _, slot in Config.Slots do
		slotsById[slot.Id] = slot
		local widget = Slot.new(body, {
			shape = if Layout.isRing(slot.Type) then "Ring" else "Box",
			caption = slot.Type == "Consumable",
			plusSize = if slot.Type == "Weapon" then L.WeaponPlusTextSize else L.SlotPlusTextSize,
			splats = body,
		}, function()
			onSlot(slot)
		end)
		widget.frame.Name = slot.Id
		widget.frame.Visible = false -- until it drops in
		slots[slot.Id] = widget
		if slot.Type == "Weapon" then
			local frame = widget.frame
			frame.MouseEnter:Connect(function()
				comingSoon(frame, false)
			end)
			frame.MouseLeave:Connect(function()
				if note.anchor() == frame then
					closeNote()
				end
			end)
		else
			-- A filled slot: its item's note, which lets clicks through.
			local frame = widget.frame
			frame.MouseEnter:Connect(function()
				local item = Store.equipped(slot.Id)
				if item then
					hovered = nil
					note.show(frame, item.Name, item.Description, Ui.Text.Equipped, nil, slotNotes)
				end
			end)
			frame.MouseLeave:Connect(function()
				if note.anchor() == frame then
					closeNote()
				end
			end)
		end
	end

	-- The note over a tile closes a moment after the mouse leaves the tile,
	-- unless the mouse got to the note (for its button) by then.
	hideNote = function(item)
		hideId += 1
		local id = hideId
		task.delay(Ui.Note.HideDelay, function()
			local under = pointed
			if alive and id == hideId and not overNote and hovered == item and not (under and under.item == item) then
				closeNote()
			end
		end)
	end
	local showNote: (item: Config.Item, frame: GuiObject) -> ()
	switchSoon = function()
		switchId += 1
		local id = switchId
		task.delay(Ui.Note.SwitchDelay, function()
			local under = pointed
			if alive and id == switchId and under and not overNote and under.item ~= hovered then
				showNote(under.item, under.frame)
			end
		end)
	end


	local function paintSlots()
		for id, widget in slots do
			local item = Store.equipped(id)
			local look: Slot.Look = if selected == id then "Selected" elseif item then "Filled" else "Empty"
			widget.set(item, look)
		end
	end

	local function setGridTitle()
		gridTitle.Text = string.format(
			'%s  <font size="%d" color="%s">%s</font>',
			(Ui.Text.GridTitles :: any)[category] or string.upper(category),
			L.GridHintTextSize,
			hex(C.GridHint),
			Ui.Text.GridHint
		)
	end

	-- Where an owned item goes: the picked slot if it's of the item's type,
	-- else the first empty one, else the only one. nil when the player must pick.
	local function targetFor(item: Config.Item): string?
		local picked = selected
		if picked and slotsById[picked].Type == item.Type then
			return picked
		end
		local first, count = nil, 0
		for _, slot in Config.Slots do
			if slot.Type == item.Type then
				count += 1
				first = first or slot.Id
				if not Store.equipped(slot.Id) then
					return slot.Id
				end
			end
		end
		return if count == 1 then first else nil
	end

	local grid: Grid.Grid

	local function equip(slotId: string, item: Config.Item)
		local ok, problem = Store.equip(slotId, item)
		if not alive then
			return
		end
		if not ok then
			if problem then
				say(problem)
			end
			return
		end
		Sounds.play("Equip")
		selected = nil
		paintSlots()
		slots[slotId].stamp()
		turnAvatar()
	end

	local function buy(item: Config.Item)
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

	-- Never on one click: "Buy <name> for $X?" first, and YES buys.
	local function askBuy(item: Config.Item)
		if not Store.canAfford(item) then
			say("NotEnoughMoney")
			return
		end
		closeNote()
		confirm.open(string.format(Ui.Text.ConfirmBuy, item.Name, Widgets.money(item.Price)), function()
			buy(item)
		end)
	end

	-- An owned item into its slot.
	local function use(item: Config.Item)
		hideRemove()
		local target = targetFor(item)
		if not target then
			say("PickSlot")
			return
		end
		if Store.equipped(target) == item then
			return -- already there
		end
		if Config.Types[item.Type].Unique and Store.slotOf(item, target) then
			say("AlreadyEquipped")
			return
		end
		equip(target, item)
	end

	-- A tile clicked: puts it in, or asks to buy it.
	local function onTile(item: Config.Item)
		Sounds.play("Click")
		hideRemove()
		if item.ComingSoon then
			say("ComingSoon")
		elseif Store.owns(item) then
			use(item)
		else
			askBuy(item)
		end
	end

	-- The note over a tile: its name, description, whether it's owned or its
	-- price, and BUY or EQUIP.
	showNote = function(item, frame)
		hideId += 1 -- a hide that was waiting is off
		hovered = item
		local status: string
		local action: Note.Action? = nil
		if Store.slotOf(item) then
			status = Ui.Text.Equipped
		elseif Store.owns(item) then
			status = Ui.Text.Owned
			action = {
				text = Ui.Text.Equip,
				enabled = true,
				onClick = function()
					Sounds.play("Click")
					use(item)
				end,
			}
		else
			local price = Widgets.money(item.Price)
			local affordable = Store.canAfford(item)
			status = string.format(if affordable then Ui.Text.NotOwned else Ui.Text.CantAfford, price)
			action = {
				text = string.format(Ui.Text.Buy, price),
				enabled = affordable,
				onClick = function()
					Sounds.play("Click")
					askBuy(item)
				end,
			}
		end
		note.show(frame, item.Name, item.Description, status, action, tileNotes)
	end


	grid = Grid.new(body, {
		click = onTile,
		hover = function(item, frame)
			pointed = { item = item, frame = frame }
			if hovered and hovered ~= item and note.anchor() then
				switchSoon() -- maybe on the way to the note's button
			else
				showNote(item, frame)
			end
		end,
		leave = function(item)
			local under = pointed
			if under and under.item == item then
				pointed = nil
			end
			hideNote(item)
		end,
	})

	local function showCategory(slotType: Config.SlotType, animate: boolean, delay: number?)
		category = slotType
		setGridTitle()
		closeNote()
		grid.show(slotType, animate, delay)
	end

	-- One click does it all: the slot is picked to fill, its category shows in
	-- the grid and, if something is in it, REMOVE shows under it. Clicking the
	-- picked slot again puts it down. Any note is closed first, so nothing of it
	-- is left over the slots to catch the click.
	onSlot = function(slot)
		Sounds.play("Click")
		closeNote()
		if slot.Type == "Weapon" then
			comingSoon(slots[slot.Id].frame, true)
			return
		end
		local again = selected == slot.Id
		hideRemove()
		if again then
			selected = nil
		else
			selected = slot.Id
			if Store.equipped(slot.Id) then
				removing = slot.Id
				removeButton.Visible = true
				placeRemove()
			end
		end
		if GRID_TYPES[slot.Type] and slot.Type ~= category then
			showCategory(slot.Type, true)
		end
		paintSlots()
	end

	remove = function()
		local id = removing
		hideRemove()
		if not id then
			return
		end
		Sounds.play("Click")
		local ok, problem = Store.equip(id, nil)
		if alive and not ok and problem then
			say(problem)
		end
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
		canvasSize = frame.size
		canvas.Size = UDim2.fromOffset(frame.size.X, frame.size.Y)
		put(topBar, frame.topBar)
		put(body, frame.body)

		local layout = Layout.body(Vector2.new(frame.body.w, frame.body.h))
		current = layout
		for slotType, label in headings do
			local r = layout.headings[slotType]
			label.Visible = r ~= nil
			if r then
				put(label, r)
			end
		end
		for i, line in dividers do
			local r = layout.dividers[i]
			line.Visible = r ~= nil
			if r then
				put(line, r)
			end
		end
		put(gridTitle, layout.gridTitle)
		local notesRight = frame.body.x + layout.headings.Weapon.x - Ui.Note.Gap
		tileNotes.right = notesRight
		tileNotes.top = frame.body.y + layout.dividers[1].y + 1
		slotNotes.right = notesRight
		stageScale.Scale = frame.scale
		stageCanvas.Size = canvas.Size
		local s = layout.stage
		put(stage, { x = frame.body.x + s.x, y = frame.body.y + s.y, w = s.w, h = s.h })
		put(message, layout.message)
		local r = layout.back
		back.Position = UDim2.fromOffset(r.x + r.w / 2, r.y + r.h / 2)
		back.Size = UDim2.fromOffset(r.w, r.h)
		for id, widget in slots do
			widget.place(layout.slots[id])
		end
		grid.place(layout.grid, layout.scrollbar)
		placeRemove()
		closeNote()
		Widgets.setScale(gui, frame.scale)
	end
	fit()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit) -- ends with the gui
	local topbarChanged = GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(fit)

	local function refresh()
		money.Text = Widgets.money(ShopStore.get().Money)
		paintSlots()
		grid.refresh()
		local item, anchor = hovered, note.anchor()
		if item and anchor then
			showNote(item, anchor)
		end
		if removing and not Store.equipped(removing) then
			hideRemove()
		end
	end
	local stopListening = Store.onChange(refresh)
	setGridTitle()
	refresh()

	-- Opening: the scene fades in and the smears are painted in from their
	-- edges; the titles and lines fade in, the slots drop in one by one, the
	-- grid's tiles pop up, and the avatar fades in once it's here.
	scene.open()
	Motion.fadeIn(topBar, M.UiFadeTime)
	for _, label in headings do
		Motion.fadeIn(label, M.UiFadeTime, M.UiDelay)
	end
	for _, line in dividers do
		Motion.fadeIn(line, M.UiFadeTime, M.UiDelay)
	end
	Motion.fadeIn(gridTitle, M.UiFadeTime, M.UiDelay)
	Motion.fadeIn(back, M.UiFadeTime, M.UiDelay)
	local i = 0
	for _, slotType in DROP_ORDER do
		for _, slot in Config.Slots do
			if slot.Type == slotType then
				slots[slot.Id].drop(M.SlotsDelay + i * M.SlotStagger)
				i += 1
			end
		end
	end
	showCategory(category, true, M.GridDelay)

	task.spawn(function()
		if not preview then
			return -- the real scene shows the character itself
		end
		local avatar = Store.avatar()
		if not alive then
			return
		end
		preview.showModel(avatar, {
			idle = Ui.AvatarIdle,
			yaw = Ui.AvatarYaw,
			locked = false,
			accent = C.Looks.Filled.Border, -- the platform's ring, hidden here
			name = "the avatar",
		})
	end)

	return {
		refit = function()
			fit()
		end,
		escape = function()
			if confirm.isOpen() then
				confirm.close()
				return true
			end
			return false
		end,
		destroy = function()
			alive = false
			confirm.destroy()
			stopListening()
			topbarChanged:Disconnect()
			grid.destroy()
			note.destroy()
			if preview then
				preview.destroy()
			end
			if worldStage then
				worldStage.destroy()
			end
			gui:Destroy()
			stageGui:Destroy()
			scene.destroy()
		end,
	}
end

return Window
