--!strict
-- Developer-only hitbox visualizer. Toggled with the chat command in
-- CombatConfig.Debug. The on/off state is mirrored to the ReplicatedStorage
-- attribute "HitboxDebug" so clients draw the hitboxes they run.
-- Server-run hitboxes (NPCs) are drawn here by Hitbox.lua.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")

local Config = require(ReplicatedStorage.Shared.CombatConfig).Debug
local HitboxVisual = require(ReplicatedStorage.Shared.HitboxVisual)

local HitboxDebug = {}

local function isEnabled(): boolean
	return ReplicatedStorage:GetAttribute("HitboxDebug") == true
end

local function isDeveloper(player: Player): boolean
	if RunService:IsStudio() then
		return true
	end
	if table.find(Config.DeveloperUserIds, player.UserId) then
		return true
	end
	if game.CreatorType == Enum.CreatorType.User then
		return player.UserId == game.CreatorId
	end
	local ok, rank = pcall(player.GetRankInGroup, player, game.CreatorId)
	return ok and rank == 255
end

local function toggle(player: Player)
	if not isDeveloper(player) then
		return
	end
	local on = not isEnabled()
	ReplicatedStorage:SetAttribute("HitboxDebug", on)
	print(`[HitboxDebug] {on and "ON" or "OFF"} (by {player.Name})`)
end

function HitboxDebug.show(cframe: CFrame, size: Vector3)
	if not isEnabled() then
		return
	end
	local part = HitboxVisual.make(size, cframe)
	part.Parent = workspace
	Debris:AddItem(part, Config.HitboxShowTime)
end

function HitboxDebug.init()
	ReplicatedStorage:SetAttribute("HitboxDebug", false)

	if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
		local command = Instance.new("TextChatCommand")
		command.Name = "HitboxDebugCommand"
		command.PrimaryAlias = Config.HitboxCommand
		command.Triggered:Connect(function(source: TextSource)
			local player = Players:GetPlayerByUserId(source.UserId)
			if player then
				toggle(player)
			end
		end)
		command.Parent = TextChatService:WaitForChild("TextChatCommands")
	else
		local function hook(player: Player)
			player.Chatted:Connect(function(message)
				if string.lower(message) == Config.HitboxCommand then
					toggle(player)
				end
			end)
		end
		Players.PlayerAdded:Connect(hook)
		for _, player in Players:GetPlayers() do
			hook(player)
		end
	end
end

return HitboxDebug
