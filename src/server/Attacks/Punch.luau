--!strict
-- Basic punch: the client only asks; the server validates and hits.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.CombatConfig).Punch
local Damage = require(script.Parent.Parent.Combat.Damage)
local Hitbox = require(script.Parent.Parent.Combat.Hitbox)

local Punch = {}

local lastPunch: { [Player]: number } = {}

local function onRequest(player: Player)
	local now = os.clock()
	if now - (lastPunch[player] or -math.huge) < Config.Cooldown then
		return
	end

	local char = player.Character
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not (char and humanoid and root) or humanoid.Health <= 0 then
		return
	end

	lastPunch[player] = now -- a whiff still uses the cooldown

	local target = Hitbox.closestInFront(char, root, Config.HitboxSize, Config.HitboxOffset, Config.Range)
	if target then
		Damage.apply({
			attacker = player,
			target = target,
			amount = Config.Damage,
			source = "Punch",
		})
	end
end

function Punch.init()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("PunchRequest") :: RemoteEvent
	remote.OnServerEvent:Connect(onRequest)
	Players.PlayerRemoving:Connect(function(player)
		lastPunch[player] = nil
	end)
end

return Punch
