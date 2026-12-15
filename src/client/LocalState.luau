--!strict
-- Small helpers about the local player's state, shared by input scripts.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CharacterRegistry"))

local AnimationPreload = require(script.Parent.AnimationPreload)

local LocalState = {}

-- "Protector" | "Survivor" | "Hunter" for the local player's character.
function LocalState.role(): string
	return Registry.get(Players.LocalPlayer:GetAttribute("Character")).Role
end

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

-- Alive, animations loaded, not stunned and not in the middle of a grab. The
-- server checks again; this only avoids sending requests that would be refused.
function LocalState.canAct(): boolean
	local char = LocalState.character()
	return char ~= nil
		and char:GetAttribute("Stunned") ~= true
		and char:GetAttribute("Busy") ~= true
		and char:GetAttribute("AnimationsReady") == true
		and AnimationPreload.isReady()
end

return LocalState
