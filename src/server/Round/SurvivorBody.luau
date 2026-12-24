--!strict
-- The Survivor's body: an R6 version of the player's own avatar, whatever the game's
-- avatar setting is, because the movement (SurvivorMoves) is animated for R6. Only
-- the Survivor gets one; the lobby and everybody else keep the bodies they had.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local MoveRules = require(ReplicatedStorage.Shared.MoveRules)
local CharacterRig = require(script.Parent.Parent.CharacterRig)

local SurvivorBody = {}

local REGEN_PER_SECOND = 0.01 -- of the full health, like Roblox's own script

local function create(description: HumanoidDescription): Model?
	local ok, result = pcall(function()
		return Players:CreateHumanoidModelFromDescriptionAsync(description, Enum.HumanoidRigType.R6)
	end)
	if not ok then
		warn(`[Survivor] couldn't build the R6 body: {result}`)
		return nil
	end
	return result
end

local function build(player: Player): Model?
	local found, description = pcall(Players.GetHumanoidDescriptionFromUserIdAsync, Players, player.UserId)
	-- Test players in Studio have no avatar: they get the plain one.
	local char = if found then create(description) else nil
	char = char or create(Instance.new("HumanoidDescription"))
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	if not (char and humanoid) then
		return nil
	end

	-- No Animate: the animations are client/SurvivorMovement's.
	for _, object in char:GetDescendants() do
		if object:IsA("LuaSourceContainer") then
			object:Destroy()
		end
	end
	if not humanoid:FindFirstChildOfClass("Animator") then
		Instance.new("Animator").Parent = humanoid
	end

	-- What Roblox does with a normal body.
	humanoid.DisplayName = player.DisplayName
	humanoid.UseJumpPower = StarterPlayer.CharacterUseJumpPower
	humanoid.JumpPower = StarterPlayer.CharacterJumpPower
	humanoid.JumpHeight = StarterPlayer.CharacterJumpHeight
	humanoid.MaxSlopeAngle = StarterPlayer.CharacterMaxSlopeAngle
	humanoid.AutoRotate = false -- the client turns it (CameraLock)
	local extras = StarterPlayer:FindFirstChild("StarterCharacterScripts")
	for _, object in if extras then extras:GetChildren() else {} do
		if object.Name ~= "Animate" then
			object:Clone().Parent = char
		end
	end

	char.Name = player.Name
	char.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	char:SetAttribute(MoveRules.ATTRIBUTE, "Walk") -- marks it as the Survivor's body
	return char
end

local function regenerate(char: Model, humanoid: Humanoid)
	while char.Parent and humanoid.Health > 0 do
		local dt = task.wait(1)
		if humanoid.Health > 0 and humanoid.Health < humanoid.MaxHealth then
			local gain = humanoid.MaxHealth * REGEN_PER_SECOND * dt
			humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + gain)
		end
	end
end

-- Where a body goes that has no place yet.
local function anywhere(): CFrame
	local spawn = workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	return if spawn then spawn.CFrame * CFrame.new(0, spawn.Size.Y / 2, 0) else CFrame.new(0, 10, 0)
end

-- Swaps the player's body for the R6 one, stood on `floor`, or where they stand now.
-- CharacterAdded fires for it like for any other. Yields; false if it didn't work.
function SurvivorBody.give(player: Player, floor: CFrame?): boolean
	local char = build(player)
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	if not (char and humanoid) or not player.Parent then
		if char then
			char:Destroy()
		end
		return false
	end

	local old = player.Character
	local standing = old and old:FindFirstChild("HumanoidRootPart")
	CharacterRig.standOn(char, floor or if old and standing then CharacterRig.floorUnder(old) else anywhere())
	char.Parent = workspace
	player.Character = char
	if old then
		old:Destroy()
	end
	if not char:FindFirstChild("Health") then
		task.spawn(regenerate, char, humanoid)
	end
	return true
end

return SurvivorBody
