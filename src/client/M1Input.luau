--!strict
-- Left click -> ask the server for an M1 and run the hitbox locally.
-- The server decides the combo step and all damage.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CombatConfig"))
local CameraLock = require(script.Parent.CameraLock)
local CameraConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CameraConfig"))
local ClientHitbox = require(script.Parent.ClientHitbox)
local LocalState = require(script.Parent.LocalState)

local M1Input = {}

function M1Input.init()
	local player = Players.LocalPlayer
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("M1Request") :: RemoteEvent
	local lastSent = -math.huge

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed or input.UserInputType ~= Enum.UserInputType.MouseButton1 then
			return
		end
		local char = LocalState.character()
		if not char or not LocalState.canAct() then
			return
		end
		if LocalState.now() < (player:GetAttribute("M1ReadyAt") or 0) then
			return
		end
		-- Local throttle so we don't run hitboxes the server will refuse.
		local mult = char:GetAttribute("Buff_AttackCooldown") or 1
		if os.clock() - lastSent < Config.M1.HitCooldown * mult * Config.Melee.ClientThrottleScale then
			return
		end
		lastSent = os.clock()

		if CameraConfig.FaceCameraOnM1 then
			CameraLock.faceCamera(Config.M1.Hitbox.ActiveTime)
		end
		local seq = LocalState.nextSeq()
		remote:FireServer(seq)
		ClientHitbox.run(seq, Config.M1.Hitbox, Config.M1.MaxTargets)
	end)
end

return M1Input
