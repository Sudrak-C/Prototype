--!strict
-- F -> ask the server to parry. The server owns the window and cooldown.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local LocalState = require(script.Parent.LocalState)

local ParryInput = {}

function ParryInput.init()
	local player = Players.LocalPlayer
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ParryRequest") :: RemoteEvent

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed or input.KeyCode ~= Enum.KeyCode.F then
			return
		end
		if not LocalState.canAct() or LocalState.now() < (player:GetAttribute("CD_F") or 0) then
			return
		end
		remote:FireServer()
	end)
end

return ParryInput
