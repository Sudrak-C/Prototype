--!strict
-- The Survivor's hotbar: weapon slots 1 and 2, item slots 3 to 5, picked with their
-- keys. A weapon's key takes the gun in the hands, or puts it away again; what the gun
-- does then is client/Gun. Holding an item's key takes it in the hand and uses it at
-- once; a quick tap only takes it, or puts it away again. Fingers: tap a slot to take
-- what's in it or put it away, hold an item's slot to use it. The server decides
-- (Round/Items, Round/Guns).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("SurvivorUiConfig"))
local MoveRules = require(Shared:WaitForChild("MoveRules"))
local LocalState = require(script.Parent.Parent.LocalState)
local SurvivorMovement = require(script.Parent.Parent.SurvivorMovement)
local ItemInfo = require(script.Parent.ItemInfo)
local Slots = require(script.Parent.Slots)

local ItemInput = {}

local WEAPONS = #Config.Keys.Weapons

local player = Players.LocalPlayer
local remote: RemoteEvent
local gunRemote: RemoteEvent

local guessUntil = 0 -- until then our own choice is shown, not the server's
-- What's being held down to use the item: a key or a finger. `answered` once the
-- server has started it; `done`: the time is up, only the server hasn't said so yet.
local using: { by: any, answered: boolean, done: boolean }? = nil
local tap: { key: Enum.KeyCode, slot: number, since: number }? = nil -- on the item in the hand
local finger: { input: InputObject, slot: number, since: number }? = nil

-- Not while typing or in a menu.
local function listening(): boolean
	return MoveRules.isSurvivorBody((LocalState.character())) and not LocalState.menuOpen and not LocalState.isTyping()
end

-- Whether another slot can be selected now: not at a lever, in the heli, while using
-- an item, stunned or grabbed either.
local function canSwitch(): boolean
	local char = LocalState.character()
	return listening() and not using and char ~= nil and not MoveRules.isBlocked(player, char)
end

-- The body is free again, before the server says so.
local function freeBody()
	if LocalState.usingItem then
		LocalState.usingItem = false
		LocalState.itemOverUntil = os.clock() + LocalState.ANSWER_SECONDS
	end
end

local function forgetUse()
	using = nil
	freeBody()
end

local function stop()
	local current = using
	if current then
		forgetUse()
		if not current.done then
			remote:FireServer("Stop")
		end
	end
end

local function start(by: any)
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
	elseif not SurvivorMovement.hasRoomToStand() then
		Slots.refuse(slot) -- it stands them up, and there's something right above
		return
	end
	using = { by = by, answered = false, done = false }
	LocalState.usingItem = true -- ends a slide or wall run at once
	LocalState.itemOverUntil = 0
	remote:FireServer("Start", slot)
end

-- `slot` counts weapons first, then items; nil = nothing.
local function pick(slot: number?)
	stop()
	LocalState.selectedSlot = slot
	local item = if slot and slot > WEAPONS then slot - WEAPONS else nil
	local weapon = if slot and slot <= WEAPONS then slot else nil
	local oldItem, oldWeapon = LocalState.heldItem, LocalState.heldWeapon
	LocalState.heldItem = item
	LocalState.setWeapon(weapon)
	-- Taking one of them puts the other away on the server too.
	if item ~= oldItem and (item or not weapon) then
		guessUntil = os.clock() + Config.AnswerTime
		remote:FireServer("Hold", item)
	end
	if weapon ~= oldWeapon and (weapon or not item) then
		guessUntil = os.clock() + Config.AnswerTime
		gunRemote:FireServer("Equip", weapon)
	end
end

local function canHold(item: number): boolean
	return player:GetAttribute("Item" .. item) ~= nil and player:GetAttribute("ItemUsed" .. item) ~= true
end

local function pressItem(item: number, key: Enum.KeyCode)
	if not canSwitch() or not canHold(item) then
		return
	end
	if LocalState.heldItem == item then
		tap = { key = key, slot = item, since = os.clock() }
	else
		pick(WEAPONS + item)
	end
	start(key)
end

-- `slot` counts weapons first, then items.
local function toggle(slot: number)
	local isWeapon = slot <= WEAPONS
	if LocalState.selectedSlot == slot then
		pick(nil)
	elseif if isWeapon then player:GetAttribute("Gun" .. slot) ~= nil else canHold(slot - WEAPONS) then
		pick(slot)
	end
end

-- The server has the last word on what's in the hand.
local function follow()
	if os.clock() < guessUntil then
		return
	end
	local item = player:GetAttribute("HeldItem") :: number?
	local weapon = player:GetAttribute("HeldWeapon") :: number?
	LocalState.heldItem = item
	LocalState.setWeapon(weapon)
	LocalState.selectedSlot = if item then WEAPONS + item else weapon -- nil: used up, or taken away
end

-- Once the server agrees it leads again.
local function onHeld()
	if
		player:GetAttribute("HeldItem") == LocalState.heldItem
		and player:GetAttribute("HeldWeapon") == LocalState.heldWeapon
	then
		guessUntil = 0
	end
end

-- Every frame.
function ItemInput.update()
	follow()
	if not MoveRules.isSurvivorBody((LocalState.character())) then
		LocalState.selectedSlot = nil
		LocalState.setWeapon(nil)
	end
	local use = using
	local endsAt = player:GetAttribute("UseEndsAt") :: number?
	if use and use.answered and endsAt and LocalState.now() >= endsAt then
		use.done = true
		freeBody()
	end
	if (using or finger) and not listening() then
		stop()
		finger = nil
	end
	local current = finger
	if
		current
		and current.slot > WEAPONS
		and not using
		and os.clock() - current.since >= Config.Touch.HoldSeconds
	then
		current.since = math.huge -- once per finger
		if canSwitch() and canHold(current.slot - WEAPONS) then
			if LocalState.selectedSlot ~= current.slot then
				pick(current.slot)
			end
			start(current.input)
		end
	end
end

-- The server wouldn't start it, or it was pointless by the end.
function ItemInput.refused()
	forgetUse()
end

function ItemInput.init(itemRemote: RemoteEvent)
	remote = itemRemote
	gunRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("GunRequest") :: RemoteEvent

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if not listening() then
			return
		end
		if input.UserInputType == Enum.UserInputType.Touch then
			-- The slots are part of the UI, so these are always "processed".
			local slot = if finger then nil else Slots.at(input.Position)
			if slot then
				finger = { input = input, slot = slot, since = os.clock() }
			end
		elseif not gameProcessed then
			for slot, key in Config.Keys.Weapons do
				if input.KeyCode == key.Key and canSwitch() then
					toggle(slot)
				end
			end
			for item, key in Config.Keys.Items do
				if input.KeyCode == key.Key then
					pressItem(item, key.Key)
				end
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		local by = using and using.by
		if by and (by == input or by == input.KeyCode) then
			stop() -- only letting go of what started it
		end
		if finger and input == finger.input then
			local tapped = finger.since ~= math.huge
			local slot = finger.slot
			finger = nil
			if tapped and canSwitch() then
				toggle(slot)
			end
		elseif tap and input.KeyCode == tap.key then
			local quick = os.clock() - tap.since < Config.Touch.HoldSeconds
			local slot = tap.slot
			tap = nil
			if quick and listening() and LocalState.heldItem == slot then
				pick(nil)
			end
		end
	end)
	UserInputService.WindowFocusReleased:Connect(function()
		finger, tap = nil, nil
		stop()
	end)

	player:GetAttributeChangedSignal("HeldItem"):Connect(onHeld)
	player:GetAttributeChangedSignal("HeldWeapon"):Connect(onHeld)
	player:GetAttributeChangedSignal("UseEndsAt"):Connect(function()
		local current = using
		if not current then
			return
		elseif player:GetAttribute("UseEndsAt") ~= nil then
			current.answered = true
		elseif current.answered then
			stop() -- done, or interrupted: needs a new press
		end
	end)
end

return ItemInput
