--!strict
-- Makes every movement input a full-length direction, so speed depends only
-- on WalkSpeed, which only the server sets (server/Combat/Movement). W+A, W
-- and a half-pushed thumbstick all move at the same speed.
--
-- The one exception is StrafeSpeedMultiplier in AnimationConfig, when it
-- isn't 1. It slows sideways movement in lock mode by shortening the
-- direction here; it can't make anyone faster.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnimationConfig = require(Shared:WaitForChild("AnimationConfig"))
local Registry = require(Shared:WaitForChild("CharacterRegistry"))
local CameraLock = require(script.Parent.CameraLock)
local LocalState = require(script.Parent.LocalState)

local MoveInput = {}

local side, forward = 0, 0

-- Which way the player steers, relative to the camera: side (right = +) and
-- forward. Length is 1 when moving, 0 when not.
function MoveInput.steering(): (number, number)
	return side, forward
end

local function strafeMultiplier(char: Model): number
	if char:GetAttribute("Rig") == nil then
		return 1
	end
	local rig = Registry.get(Players.LocalPlayer:GetAttribute("Character")).Rig
	local set = rig and AnimationConfig[rig.Animations]
	return if set then math.clamp(set.StrafeSpeedMultiplier, 0.1, 1) else 1
end

local function update()
	side, forward = 0, 0
	local char, humanoid = LocalState.character()
	local camera = workspace.CurrentCamera
	if not (char and humanoid and camera) then
		return
	end
	local move = humanoid.MoveDirection * Vector3.new(1, 0, 1)
	if move.Magnitude < 0.01 then
		return
	end
	local direction = move.Unit
	local look = camera.CFrame.LookVector * Vector3.new(1, 0, 1)
	if look.Magnitude > 0.01 then
		look = look.Unit
		side = direction:Dot(look:Cross(Vector3.yAxis))
		forward = direction:Dot(look)
	else
		forward = 1
	end

	local length = 1
	if CameraLock.isFacingCamera() then
		length = 1 - (1 - strafeMultiplier(char)) * side * side
	end
	if math.abs(move.Magnitude - length) > 0.01 then
		humanoid:Move(direction * length, false)
	end
end

function MoveInput.init()
	-- Right after Roblox's control script, before the camera moves.
	RunService:BindToRenderStep("MoveInput", Enum.RenderPriority.Input.Value + 1, update)
end

return MoveInput
