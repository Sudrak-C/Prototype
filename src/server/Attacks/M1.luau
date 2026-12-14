--!strict
-- M1 combo: the client only asks; the server picks the combo step,
-- validates and hits.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.CombatConfig).M1
local Animations = require(script.Parent.Parent.Combat.Animations)
local Damage = require(script.Parent.Parent.Combat.Damage)
local Hitbox = require(script.Parent.Parent.Combat.Hitbox)

local M1 = {}

type ComboState = {
	step: number, -- last hit done (0 = none)
	lastHit: number, -- os.clock() of last hit
	readyAt: number, -- os.clock() when the next hit is allowed
}

local states: { [Player]: ComboState } = {}

local function getState(player: Player): ComboState
	local state = states[player]
	if not state then
		state = { step = 0, lastHit = -math.huge, readyAt = 0 }
		states[player] = state
	end
	return state
end

local function onRequest(player: Player)
	local state = getState(player)
	local now = os.clock()
	if now < state.readyAt then
		return
	end

	local char = player.Character
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not (char and humanoid and root) or humanoid.Health <= 0 then
		return
	end

	-- Pick the combo step. Too slow -> restart; after the finisher -> restart.
	local hitCount = #Config.Hits
	if now - state.lastHit > Config.ComboResetTime or state.step >= hitCount then
		state.step = 0
	end
	state.step += 1
	state.lastHit = now

	local isFinisher = state.step == hitCount
	state.readyAt = now + (if isFinisher then Config.FinisherCooldown else Config.HitCooldown)

	local hit = Config.Hits[state.step]
	Animations.play(humanoid, hit.Animation)

	-- A whiff still advances the combo and uses the cooldown.
	local target = Hitbox.closestInFront(char, root, Config.HitboxSize, Config.HitboxOffset, Config.Range)
	if target then
		Damage.apply({
			attacker = player,
			target = target,
			amount = hit.Damage,
			source = "M1",
		})
	end
end

function M1.init()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("M1Request") :: RemoteEvent
	remote.OnServerEvent:Connect(onRequest)

	local function watch(player: Player)
		player.CharacterAdded:Connect(function()
			states[player] = nil -- fresh combo after respawn
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
end

return M1
