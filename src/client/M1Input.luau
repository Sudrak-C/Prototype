--!strict
-- Left click -> ask the server for an M1. The server decides everything else.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CombatConfig")).M1

local M1Input = {}

function M1Input.init()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("M1Request") :: RemoteEvent
	local lastSent = -math.huge

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed or input.UserInputType ~= Enum.UserInputType.MouseButton1 then
			return
		end
		-- Local throttle only to avoid spamming the remote; server is the real check.
		local now = os.clock()
		if now - lastSent < Config.HitCooldown then
			return
		end
		lastSent = now
		remote:FireServer()
	end)
end

return M1Input
