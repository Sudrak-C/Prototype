--!strict
-- M1 combo: the server picks the combo step and opens a melee window;
-- the client's hitbox reports targets into it (see Combat/Melee).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.CombatConfig).M1
local Animations = require(script.Parent.Parent.Combat.Animations)
local Melee = require(script.Parent.Parent.Combat.Melee)

local M1 = {}

type ComboState = {
	step: number, -- last hit done (0 = none)
	lastHit: number, -- server time of last hit
	readyAt: number, -- server time when the next hit is allowed
}

local states: { [Player]: ComboState } = {}

-- Hooks later steps fill in (stun check, attack-speed buffs).
M1.canAttack = function(_character: Model): boolean
	return true
end
M1.cooldownMultiplier = function(_character: Model): number
	return 1
end

local function getState(player: Player): ComboState
	local state = states[player]
	if not state then
		state = { step = 0, lastHit = -math.huge, readyAt = 0 }
		states[player] = state
	end
	return state
end

local function onRequest(player: Player, seq: any)
	if typeof(seq) ~= "number" then
		return
	end
	local state = getState(player)
	local now = workspace:GetServerTimeNow()
	if now < state.readyAt then
		return
	end

	local char = player.Character
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	if not (char and humanoid) or humanoid.Health <= 0 or not M1.canAttack(char) then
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
	local cooldown = if isFinisher then Config.FinisherCooldown else Config.HitCooldown
	state.readyAt = now + cooldown * M1.cooldownMultiplier(char)
	player:SetAttribute("M1ReadyAt", state.readyAt)

	local hit = Config.Hits[state.step] :: any
	Animations.play(humanoid, hit.Animation)

	-- A whiff still advances the combo and uses the cooldown.
	Melee.open(player, seq, {
		Id = "M1",
		Damage = hit.Damage,
		Stun = hit.Stun,
		Knockback = hit.Knockback,
		Parryable = Config.Parryable,
		Range = Config.Range,
		MaxTargets = Config.MaxTargets,
		Hitbox = Config.Hitbox,
	})
end

function M1.init()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("M1Request") :: RemoteEvent
	remote.OnServerEvent:Connect(onRequest)

	local function watch(player: Player)
		player.CharacterAdded:Connect(function()
			states[player] = nil -- fresh combo after respawn
			player:SetAttribute("M1ReadyAt", nil)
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
