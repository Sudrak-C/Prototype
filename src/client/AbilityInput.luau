--!strict
-- Q / E / R -> ask the server to use an ability of the current character and
-- run its Client part right away (e.g. a leap + hitbox). The server checks
-- everything again and decides all damage.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CameraConfig = require(Shared:WaitForChild("CameraConfig"))
local Config = require(Shared:WaitForChild("CombatConfig"))
local Registry = require(Shared:WaitForChild("CharacterRegistry"))
local Types = require(Shared:WaitForChild("CombatTypes"))
local CameraLock = require(script.Parent.CameraLock)
local ClientHitbox = require(script.Parent.ClientHitbox)
local LocalState = require(script.Parent.LocalState)

local AbilityInput = {}

local KEYS: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.Q] = "Q",
	[Enum.KeyCode.E] = "E",
	[Enum.KeyCode.R] = "R",
}

local function makeLeap(root: BasePart, humanoid: Humanoid)
	return function(forwardSpeed: number, upSpeed: number, duration: number)
		local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
		local dir = if look.Magnitude > 0 then look.Unit else Vector3.zAxis

		local attachment = Instance.new("Attachment")
		attachment.Parent = root
		local velocity = Instance.new("LinearVelocity")
		velocity.Attachment0 = attachment
		velocity.RelativeTo = Enum.ActuatorRelativeTo.World
		velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane -- horizontal only
		velocity.PrimaryTangentAxis = Vector3.xAxis
		velocity.SecondaryTangentAxis = Vector3.zAxis
		velocity.PlaneVelocity = Vector2.new(dir.X, dir.Z) * forwardSpeed
		velocity.MaxForce = Config.AbilityMovement.MaxForce
		velocity.Parent = root

		if upSpeed > 0 then
			humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
			local v = root.AssemblyLinearVelocity
			root.AssemblyLinearVelocity = Vector3.new(v.X, upSpeed, v.Z)
		end

		Debris:AddItem(velocity, duration)
		Debris:AddItem(attachment, duration)
	end
end

function AbilityInput.init()
	local player = Players.LocalPlayer
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("AbilityRequest") :: RemoteEvent

	-- Local lockout so double-presses don't re-run the client part before the
	-- server's cooldown attribute arrives.
	local localReadyAt: { [string]: number } = {}
	local function resetLocal()
		table.clear(localReadyAt)
	end
	player.CharacterAdded:Connect(resetLocal)
	player:GetAttributeChangedSignal("Character"):Connect(resetLocal)
	player:GetAttributeChangedSignal("NoCooldowns"):Connect(resetLocal)

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		local key = KEYS[input.KeyCode]
		if gameProcessed or not key then
			return
		end
		local char, humanoid, root = LocalState.character()
		if not (char and humanoid and root) or not LocalState.canAct() then
			return
		end

		local def = Registry.get(player:GetAttribute("Character"))
		local ability = (def.Abilities :: any)[key]
		if not ability or not ability.Server or (key == "R" and def.Role ~= "Hunter") then
			return
		end
		local now = LocalState.now()
		if now < ((player:GetAttribute("CD_" .. key) :: number?) or 0) or now < (localReadyAt[key] or 0) then
			return
		end
		if player:GetAttribute("NoCooldowns") ~= true then
			localReadyAt[key] = now + ability.Cooldown
		end

		if CameraConfig.FaceCameraOnAbility then
			CameraLock.faceCamera()
		end
		local seq = LocalState.nextSeq()
		remote:FireServer(key, seq)

		if ability.Client then
			local ctx: Types.ClientContext = {
				player = player,
				character = char,
				humanoid = humanoid,
				root = root,
				ability = ability,
				seq = seq,
				startHitbox = function(attack)
					if CameraConfig.FaceCameraOnAbility then
						CameraLock.faceCamera(attack.Hitbox.ActiveTime)
					end
					ClientHitbox.run(seq, attack.Hitbox, attack.MaxTargets, attack.Cone)
				end,
				leap = makeLeap(root, humanoid),
			}
			task.spawn(ability.Client, ctx)
		end
	end)
end

return AbilityInput
