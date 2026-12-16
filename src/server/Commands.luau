--!strict
-- Developer chat commands ("/name arg1 arg2"). Only Studio, the place owner,
-- a group owner (rank 255) and CombatConfig.Debug.DeveloperUserIds can use them.
-- Commands made with registerPublic are for everyone.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")

local Config = require(ReplicatedStorage.Shared.CombatConfig).Debug

type Handler = (player: Player, args: { string }) -> ()

local Commands = {}

local handlers: { [string]: Handler } = {}
local public: { [string]: boolean } = {}

local function usesTextChatService(): boolean
	return TextChatService.ChatVersion == Enum.ChatVersion.TextChatService
end

function Commands.isDeveloper(player: Player): boolean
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

local function run(player: Player, text: string)
	local words = {}
	for _, word in string.split(text, " ") do
		if word ~= "" then
			table.insert(words, string.lower(word))
		end
	end
	local name = words[1] or ""
	local handler = handlers[name]
	if not handler or not (public[name] or Commands.isDeveloper(player)) then
		return
	end
	table.remove(words, 1)
	handler(player, words)
end

function Commands.register(name: string, handler: Handler)
	name = string.lower(name)
	handlers[name] = handler

	if usesTextChatService() then
		local command = Instance.new("TextChatCommand")
		command.Name = "Command" .. name
		command.PrimaryAlias = name
		command.Triggered:Connect(function(source: TextSource, text: string)
			local player = Players:GetPlayerByUserId(source.UserId)
			if player then
				run(player, text)
			end
		end)
		command.Parent = TextChatService:FindFirstChild("TextChatCommands") or TextChatService
	end
end

function Commands.registerPublic(name: string, handler: Handler)
	public[string.lower(name)] = true
	Commands.register(name, handler)
end

-- Legacy chat fallback. Call once.
function Commands.init()
	if usesTextChatService() then
		return
	end
	local function hook(player: Player)
		player.Chatted:Connect(function(message)
			run(player, message)
		end)
	end
	Players.PlayerAdded:Connect(hook)
	for _, player in Players:GetPlayers() do
		hook(player)
	end
end

return Commands
