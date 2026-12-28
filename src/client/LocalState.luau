--!strict
-- Small helpers about the local player's state, shared by input scripts.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")
local UserInputService = game:GetService("UserInputService")

local Registry = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CharacterRegistry"))

local AnimationPreload = require(script.Parent.AnimationPreload)

local LocalState = {
	menuOpen = false, -- a full-screen menu (Shop, Armory) is open: no attacks or parry. Set by MenuChrome.
	-- The Survivor's hotbar, set by Survivor/ItemInput: the selected slot (weapons
	-- first, then items; nil = none), the slot of the gun or the item in the hand, and
	-- whether the item is being used.
	selectedSlot = nil :: number?,
	heldWeapon = nil :: number?, -- change it with setWeapon()
	heldItem = nil :: number?,
	usingItem = false,
	-- We let go of these ourselves. Until then (os.clock()) what the server still says about
	-- them doesn't count: its answer is only on the way.
	itemOverUntil = 0, -- set by Survivor/ItemInput
	leverOverUntil = 0, -- set by Round/LeverInput
	gunSlow = 1, -- x the walk speed: carrying, aiming and reloading the gun. Set by Gun.
	shotsWaiting = 0, -- fired, but not taken off the ammo by the server yet. Set by Gun.
	jumpTaken = false, -- Space is for a lever or the heli now. Set by Round/LeverInput.
}

-- Set by Gun: another gun is out, or none.
LocalState.onWeapon = nil :: (() -> ())?

function LocalState.setWeapon(slot: number?)
	if LocalState.heldWeapon ~= slot then
		LocalState.heldWeapon = slot
		if LocalState.onWeapon then
			LocalState.onWeapon()
		end
	end
end

-- "Protector" | "Survivor" | "Hunter" for the local player's character.
function LocalState.role(): string
	return Registry.get(Players.LocalPlayer:GetAttribute("Character")).Role
end

LocalState.ANSWER_SECONDS = 1 -- for those two

local player = Players.LocalPlayer
local seq = 0

-- Unique id for each attack/ability request; ties hit reports to it.
function LocalState.nextSeq(): number
	seq += 1
	return seq
end

-- Server clock, to compare with server-written cooldown attributes.
function LocalState.now(): number
	return workspace:GetServerTimeNow()
end

-- Returns the living character and its parts, or nil.
function LocalState.character(): (Model?, Humanoid?, BasePart?)
	local char = player.Character
	if not char then
		return nil, nil, nil
	end
	local humanoid = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
		return nil, nil, nil
	end
	return char, humanoid, root
end

-- Typing in the chat or any other text box.
function LocalState.isTyping(): boolean
	if UserInputService:GetFocusedTextBox() then
		return true
	end
	local chat = TextChatService:FindFirstChildOfClass("ChatInputBarConfiguration")
	return chat ~= nil and chat.IsFocused
end

-- Why you can't attack or parry right now, or nil if you can. The server checks
-- again; this only avoids sending requests that would be refused.
function LocalState.blockedBy(): string?
	local char = LocalState.character()
	if LocalState.menuOpen then
		return "a menu is open"
	elseif not char then
		return "no living character"
	elseif char:GetAttribute("Stunned") == true then
		return "stunned"
	elseif char:GetAttribute("Busy") == true then
		return "in the middle of a grab or cast"
	elseif char:GetAttribute("AnimationsReady") ~= true or not AnimationPreload.isReady() then
		return "animations are still loading"
	end
	return nil
end

function LocalState.canAct(): boolean
	return LocalState.blockedBy() == nil
end

return LocalState
