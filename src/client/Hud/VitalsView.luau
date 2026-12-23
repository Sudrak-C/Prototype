--!strict
-- Bottom centre: own health bar with a thinner stamina bar directly below,
-- and a small status word above (stunned / exhausted).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local UiConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiConfig"))
local Rough = require(script.Parent.Rough)

local C = UiConfig.Colors

local VitalsView = {}

VitalsView.WIDTH = 440

local WIDTH = VitalsView.WIDTH
local HEALTH_H = 28
local STAMINA_H = 12
local GAP = 5

function VitalsView.init(canvas: Frame)
	local player = Players.LocalPlayer
	local healthY = 22
	local staminaY = healthY + HEALTH_H + GAP
	local holder = Rough.holder(
		canvas,
		UDim2.fromOffset(WIDTH, staminaY + STAMINA_H),
		UDim2.new(0.5, 0, 1, -14),
		Vector2.new(0.5, 1)
	)

	local status = Rough.text(holder, "", 17, C.TextDim)
	status.Size = UDim2.new(1, 0, 0, 20)

	local healthBack, healthFill = Rough.bar(holder, Vector2.new(WIDTH, HEALTH_H), C.Health, C.HealthBack)
	healthBack.Position = UDim2.fromOffset(0, healthY)
	local healthText = Rough.text(healthBack, "", 17)
	healthText.Size = UDim2.new(1, -12, 1, 0)
	healthText.TextXAlignment = Enum.TextXAlignment.Right

	local staminaBack, staminaFill = Rough.bar(holder, Vector2.new(WIDTH, STAMINA_H), C.Stamina, C.StaminaBack)
	staminaBack.Position = UDim2.fromOffset(0, staminaY)

	RunService.RenderStepped:Connect(function()
		local char = player.Character
		local humanoid = char and char:FindFirstChildOfClass("Humanoid")
		holder.Visible = humanoid ~= nil
		if not (char and humanoid) then
			return
		end

		local health = math.max(0, humanoid.Health)
		healthFill.Size = UDim2.fromScale(math.clamp(health / humanoid.MaxHealth, 0, 1), 1)
		healthText.Text = `{math.ceil(health)} / {math.ceil(humanoid.MaxHealth)}`

		local maxStamina = (player:GetAttribute("MaxStamina") :: number?) or 1
		local stamina = (player:GetAttribute("Stamina") :: number?) or maxStamina
		local exhausted = player:GetAttribute("Exhausted") == true
		staminaFill.Size = UDim2.fromScale(math.clamp(stamina / maxStamina, 0, 1), 1)
		staminaFill.BackgroundColor3 = if exhausted then C.StaminaExhausted else C.Stamina

		if char:GetAttribute("Stunned") == true then
			status.Text = "stunned"
		elseif exhausted then
			status.Text = "exhausted"
		else
			status.Text = ""
		end
	end)
end

return VitalsView
