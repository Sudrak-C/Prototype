--!strict
-- Taking an item in the hand and using it. A key takes it, the same key puts it
-- away; the click uses it for as long as it's held. Fingers: tap a slot to take
-- the item, hold the slot to use it. The server decides (Round/Items). The mouse
-- wheel is left to the camera.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SurvivorUiConfig"))
local LocalState = require(script.Parent.Parent.LocalState)
local ItemInfo = require(script.Parent.ItemInfo)
local Slots = require(script.Parent.Slots)

local ItemInput = {}

local player = Players.LocalPlayer
local remote: RemoteEvent

local guessUntil = 0 -- until then our own choice is shown, not the server's
local using = false -- the click or the finger is down on an item
local finger: { input: InputObject, slot: number, since: number }? = nil

-- Not while typing or in a menu.
local function listening(): boolean
	return LocalState.role() == "Survivor"
		and not LocalState.menuOpen
		and UserInputService:GetFocusedTextBox() == nil
		and LocalState.character() ~= nil
end

local function stop()
	if using then
		using = false
		remote:FireServer("Stop")
	end
end

local function start()
	local slot = LocalState.heldItem
	if not slot or using then
		return
	end
	local _, humanoid = LocalState.character()
	local item = ItemInfo.get(player:GetAttribute("Item" .. slot))
	if not (humanoid and item and item.Use) then
		return
	end
	if item.Use.Kind == "Heal" and humanoid.Health >= humanoid.MaxHealth then
		Slots.refuse(slot)
		return
	end
	using = true
	remote:FireServer("Start", slot)
end

local function hold(slot: number?)
	stop()
	LocalState.heldItem = slot
	guessUntil = os.clock() + Config.AnswerTime
	remote:FireServer("Hold", slot)
end

local function canHold(slot: number): boolean
	return player:GetAttribute("Item" .. slot) ~= nil and player:GetAttribute("ItemUsed" .. slot) ~= true
end

local function toggle(slot: number)
	if LocalState.heldItem == slot then
		hold(nil)
	elseif canHold(slot) then
		hold(slot)
	end
end

-- Every frame.
function ItemInput.update()
	if os.clock() >= guessUntil then
		LocalState.heldItem = player:GetAttribute("HeldItem") :: number?
	end
	if (using or finger) and not listening() then
		stop()
		finger = nil
	end
	local current = finger
	if current and not using and os.clock() - current.since >= Config.Touch.HoldSeconds then
		current.since = math.huge -- once per finger
		if LocalState.heldItem ~= current.slot and canHold(current.slot) then
			hold(current.slot)
		end
		if LocalState.heldItem == current.slot then
			start()
		end
	end
end

function ItemInput.init(itemRemote: RemoteEvent)
	remote = itemRemote

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if not listening() then
			return
		end
		if input.UserInputType == Enum.UserInputType.Touch then
			-- The slots are part of the UI, so these are always "processed".
			local slot = if finger then nil else Slots.itemAt(input.Position)
			if slot then
				finger = { input = input, slot = slot, since = os.clock() }
			end
		elseif gameProcessed then
			return
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
			start()
		else
			for slot, key in Config.Keys.Items do
				if input.KeyCode == key.Key then
					toggle(slot)
				end
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			stop()
		elseif finger and input == finger.input then
			local tapped = finger.since ~= math.huge
			local slot = finger.slot
			finger = nil
			if tapped then
				toggle(slot)
			else
				stop()
			end
		end
	end)
	UserInputService.WindowFocusReleased:Connect(function()
		finger = nil
		stop()
	end)

	player:GetAttributeChangedSignal("HeldItem"):Connect(function()
		if player:GetAttribute("HeldItem") == LocalState.heldItem then
			guessUntil = 0 -- the server agrees; from here on it leads
		end
	end)
end

return ItemInput
