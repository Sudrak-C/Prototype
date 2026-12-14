--!strict
-- Developer-only hitbox visualizer. Toggled with the chat command in
-- CombatConfig.Debug. Hitbox.lua calls show() for every query, so any attack
-- that uses Hitbox is drawn automatically.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")

local Config = require(ReplicatedStorage.Shared.CombatConfig).Debug

local HitboxDebug = {}

local enabled = false
local folder: Folder? = nil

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
	enabled = not enabled
	print(`[HitboxDebug] {enabled and "ON" or "OFF"} (by {player.Name})`)
end

local function getFolder(): Folder
	if not folder or not folder.Parent then
		local f = Instance.new("Folder")
		f.Name = "HitboxDebug"
		f.Parent = workspace
		folder = f
	end
	return folder :: Folder
end

function HitboxDebug.show(cframe: CFrame, size: Vector3)
	if not enabled then
		return
	end

	local part = Instance.new("Part")
	part.Name = "Hitbox"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = Color3.fromRGB(255, 0, 0)
	part.Transparency = 0.7
	part.Size = size
	part.CFrame = cframe

	local outline = Instance.new("SelectionBox")
	outline.Adornee = part
	outline.Color3 = Color3.fromRGB(255, 0, 0)
	outline.LineThickness = 0.03
	outline.Parent = part

	part.Parent = getFolder()
	Debris:AddItem(part, Config.HitboxShowTime)
end

function HitboxDebug.init()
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
