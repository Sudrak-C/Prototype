--!strict
-- Sets up each player character when it spawns.

local Players = game:GetService("Players")

local Movement = require(script.Parent.Combat.Movement)
local Overhead = require(script.Parent.Overhead)

local CharacterService = {}

local function onCharacter(player: Player, char: Model)
	char:WaitForChild("Humanoid")
	char:WaitForChild("Head")
	Movement.refresh(char)
	Overhead.attach(char, player)
end

function CharacterService.init()
	local function watch(player: Player)
		player.CharacterAdded:Connect(function(char)
			onCharacter(player, char)
		end)
		if player.Character then
			task.spawn(onCharacter, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

return CharacterService
