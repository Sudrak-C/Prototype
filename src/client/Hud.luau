--!strict
-- Bottom-center HUD for the local player: status text, Overload meter (only
-- if the character has Overload) and health bar. Flat frames, no effects.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")

local OverloadConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CombatConfig")).Overload
local LocalState = require(script.Parent.LocalState)

local Hud = {}

local WIDTH = 320
local BACK = Color3.fromRGB(40, 40, 40)
local HEALTH = Color3.fromRGB(80, 200, 90)
local METER = Color3.fromRGB(255, 170, 0)
local METER_ACTIVE = Color3.fromRGB(255, 60, 60)

local function bar(parent: Instance, yOffset: number, height: number, color: Color3): (Frame, Frame)
	local back = Instance.new("Frame")
	back.AnchorPoint = Vector2.new(0.5, 1)
	back.Position = UDim2.new(0.5, 0, 1, yOffset)
	back.Size = UDim2.fromOffset(WIDTH, height)
	back.BackgroundColor3 = BACK
	back.BorderSizePixel = 0
	back.Parent = parent

	local fill = Instance.new("Frame")
	fill.BackgroundColor3 = color
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(1, 1)
	fill.Parent = back
	return back, fill
end

local function text(parent: Instance, size: number): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextSize = size
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Text = ""
	label.Parent = parent
	return label
end

function Hud.init()
	pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.Health, false)

	local gui = Instance.new("ScreenGui")
	gui.Name = "CombatHud"
	gui.ResetOnSpawn = false
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local healthBack, healthFill = bar(gui, -24, 20, HEALTH)
	local healthText = text(healthBack, 14)
	local meterBack, meterFill = bar(gui, -50, 10, METER)

	local statusHolder = Instance.new("Frame")
	statusHolder.BackgroundTransparency = 1
	statusHolder.AnchorPoint = Vector2.new(0.5, 1)
	statusHolder.Position = UDim2.new(0.5, 0, 1, -64)
	statusHolder.Size = UDim2.fromOffset(WIDTH, 22)
	statusHolder.Parent = gui
	local statusText = text(statusHolder, 20)

	RunService.RenderStepped:Connect(function()
		local char = Players.LocalPlayer.Character
		local humanoid = char and char:FindFirstChildOfClass("Humanoid")
		gui.Enabled = humanoid ~= nil
		if not (char and humanoid) then
			return
		end

		local health = math.max(0, humanoid.Health)
		healthFill.Size = UDim2.fromScale(math.clamp(health / humanoid.MaxHealth, 0, 1), 1)
		healthText.Text = `{math.ceil(health)} / {math.ceil(humanoid.MaxHealth)}`

		local now = LocalState.now()
		local status = ""
		meterBack.Visible = char:GetAttribute("OverloadEnabled") == true
		if meterBack.Visible then
			if char:GetAttribute("OverloadActive") == true then
				local left = math.max(0, ((char:GetAttribute("OverloadEndsAt") :: number?) or now) - now)
				meterFill.BackgroundColor3 = METER_ACTIVE
				meterFill.Size = UDim2.fromScale(left / OverloadConfig.Duration, 1) -- drains
				status = string.format("OVERLOAD  %.1fs", left)
			else
				local meter = (char:GetAttribute("OverloadMeter") :: number?) or 0
				meterFill.BackgroundColor3 = METER
				meterFill.Size = UDim2.fromScale(math.clamp(meter / OverloadConfig.MaxMeter, 0, 1), 1)
				if char:GetAttribute("OverloadRecovering") == true then
					status = "RECOVERING"
				end
			end
		end
		if char:GetAttribute("Stunned") == true then
			status = "STUNNED"
		end
		statusText.Text = status
	end)
end

return Hud
