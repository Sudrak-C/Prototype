--!strict
-- Parry (F). Opens a short window; Damage.apply asks isParrying() and on a
-- parryable hit blocks it and stuns the attacker.
-- Cooldown is mirrored to the player attribute CD_F (server time).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.CombatConfig).Parry
local Registry = require(ReplicatedStorage.Shared.CharacterRegistry)
local Animations = require(script.Parent.Animations)
local SoundFx = require(script.Parent.SoundFx)
local Status = require(script.Parent.Status)

local Parry = {}

local activeUntil: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any

function Parry.isParrying(model: Model): boolean
	return (activeUntil[model] or 0) >= workspace:GetServerTimeNow()
end

local function onRequest(player: Player)
	local char = player.Character
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	if not (char and humanoid) or humanoid.Health <= 0 or not Status.canAct(char) then
		return
	end
	local now = workspace:GetServerTimeNow()
	if now < ((player:GetAttribute("CD_F") :: number?) or 0) then
		return
	end

	activeUntil[char] = now + Config.Window

	local clip = Registry.get(player:GetAttribute("Character")).ParryAnimation
	if clip then
		Animations.play(humanoid, clip.Animation, clip.PlaybackSpeed, {
			fadeIn = clip.ParryFadeIn,
			fadeOut = clip.ParryFadeOut,
			startOffset = clip.ParryStartOffset,
		})
		SoundFx.play(char:FindFirstChild("HumanoidRootPart"), clip.SoundId)
	end
	if player:GetAttribute("NoCooldowns") ~= true then -- /nocooldowns
		player:SetAttribute("CD_F", now + Config.Cooldown)
	end
end

function Parry.init()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ParryRequest") :: RemoteEvent
	remote.OnServerEvent:Connect(onRequest)

	local function watch(player: Player)
		player.CharacterAdded:Connect(function()
			player:SetAttribute("CD_F", nil)
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

return Parry
