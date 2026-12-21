--!strict
-- /dummyattack: the dummy turns to the nearest player and punches on a fixed
-- rhythm, so parry can be tested. Shows "!" over its head during wind-up.
-- The server owns the dummy, so its hitbox runs on the server.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Shared.CombatConfig)
local Damage = require(script.Parent.Combat.Damage)
local Hitbox = require(script.Parent.Combat.Hitbox)
local Status = require(script.Parent.Combat.Status)
local Commands = require(script.Parent.Commands)
local Dummy = require(script.Parent.Dummy)

local Config = CombatConfig.DummyAttack

local DummyAttack = {}

local enabled = false

local function nearestPlayerRoot(from: Vector3): BasePart?
	local best: BasePart? = nil
	local bestDist = Config.FaceRange
	for _, player in Players:GetPlayers() do
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			local dist = (root.Position - from).Magnitude
			if dist <= bestDist then
				best, bestDist = root, dist
			end
		end
	end
	return best
end

local function punch(dummy: Model)
	local root = dummy:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) or Status.isStunned(dummy) then
		return
	end

	local targetRoot = nearestPlayerRoot(root.Position)
	if targetRoot then
		local look = Vector3.new(targetRoot.Position.X, root.Position.Y, targetRoot.Position.Z)
		if (look - root.Position).Magnitude > 0.01 then
			root.CFrame = CFrame.lookAt(root.Position, look)
		end
	end

	dummy:SetAttribute("Telegraph", true)
	task.wait(Config.WindUp)
	dummy:SetAttribute("Telegraph", nil)

	-- Parried / killed / stunned during the wind-up -> no punch.
	if Dummy.get() ~= dummy or Status.isStunned(dummy) then
		return
	end

	local attack = Config.Attack
	local target = Hitbox.closestInFront(dummy, root, attack.Hitbox.Size, attack.Hitbox.Offset, attack.Range)
	if target then
		Damage.apply({
			attacker = dummy,
			target = target,
			amount = attack.Damage,
			stun = attack.Stun,
			knockback = attack.Knockback,
			parryable = attack.Parryable,
			source = attack.Id,
			feedback = attack.Feedback,
		})
	end
end

function DummyAttack.init()
	Commands.register(CombatConfig.Debug.Commands.DummyAttack, function()
		enabled = not enabled
		print(`[DummyAttack] {enabled and "ON" or "OFF"}`)
	end)

	task.spawn(function()
		while true do
			task.wait(Config.Interval)
			local dummy = Dummy.get()
			if enabled and dummy then
				punch(dummy)
			end
		end
	end)
end

return DummyAttack
