--!strict
-- Left click -> ask the server for an M1 and run the hitbox locally.
-- The server decides the combo step and all damage. For characters with their
-- own `Combo` the server also says when the hitbox runs (M1Swing).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CombatConfig"))
local CameraLock = require(script.Parent.CameraLock)
local CameraConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CameraConfig"))
local Registry = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CharacterRegistry"))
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
		local mult = (char:GetAttribute("Buff_AttackCooldown") or 1) / (char:GetAttribute("Buff_AttackSpeed") or 1)
		if os.clock() - lastSent < Config.M1.HitCooldown * mult * Config.Melee.ClientThrottleScale then
			return
		end
		lastSent = os.clock()

		if CameraConfig.FaceCameraOnM1 then
			CameraLock.faceCamera(Config.M1.Hitbox.ActiveTime)
		end
		local seq = LocalState.nextSeq()
		remote:FireServer(seq)
		if not Registry.get(player:GetAttribute("Character")).Combo then
			ClientHitbox.run(seq, Config.M1.Hitbox, Config.M1.MaxTargets)
		end
	end)

	local swing = ReplicatedStorage.Remotes:WaitForChild("M1Swing") :: RemoteEvent
	swing.OnClientEvent:Connect(function(seq: number, delay: number, handIndex: number)
		local char = LocalState.character()
		local combo = Registry.get(player:GetAttribute("Character")).Combo
		local hand = combo and combo.Hands[handIndex]
		if not (combo and hand) then
			return
		end
		task.delay(delay, function()
			if LocalState.character() ~= char or not LocalState.canAct() then
				return
			end
			if CameraConfig.FaceCameraOnM1 then
				CameraLock.faceCamera(hand.Hitbox.ActiveTime)
			end
			ClientHitbox.run(seq, hand.Hitbox, combo.Punch.MaxTargets)
		end)
	end)
end

return M1Input
