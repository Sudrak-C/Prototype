--!strict
-- Left click -> ask the server to punch. The server decides everything else.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CombatConfig")).Punch

local PunchInput = {}

function PunchInput.init()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("PunchRequest") :: RemoteEvent
	local lastSent = -math.huge

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed or input.UserInputType ~= Enum.UserInputType.MouseButton1 then
			return
		end
		-- Local throttle only to avoid spamming the remote; server is the real check.
		local now = os.clock()
		if now - lastSent < Config.Cooldown then
			return
		end
		lastSent = now
		remote:FireServer()
	end)
end

return PunchInput
