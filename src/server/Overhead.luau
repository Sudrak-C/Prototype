--!strict
-- Flat overhead display built on the server (replicates to everyone):
-- status text (OVERLOAD / STUNNED / RECOVERING / "!" wind-up), health bar,
-- and an Overload meter when the model has Overload.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local OverloadConfig = require(ReplicatedStorage.Shared.CombatConfig).Overload

local Overhead = {}

local BACK = Color3.fromRGB(40, 40, 40)
local HEALTH = Color3.fromRGB(80, 200, 90)
local METER = Color3.fromRGB(255, 170, 0)
local METER_ACTIVE = Color3.fromRGB(255, 60, 60)
local TEXT = Color3.fromRGB(255, 255, 255)

local function bar(parent: Instance, y: number, height: number, color: Color3): (Frame, Frame)
	local back = Instance.new("Frame")
	back.BackgroundColor3 = BACK
	back.BorderSizePixel = 0
	back.Position = UDim2.fromScale(0, y)
	back.Size = UDim2.fromScale(1, height)
	back.Parent = parent

	local fill = Instance.new("Frame")
	fill.BackgroundColor3 = color
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(1, 1)
	fill.Parent = back
	return back, fill
end

local function statusText(model: Model): string
	if model:GetAttribute("Telegraph") == true then
		return "!"
	elseif model:GetAttribute("OverloadActive") == true then
		return "OVERLOAD"
	elseif model:GetAttribute("Stunned") == true then
		return "STUNNED"
	elseif model:GetAttribute("OverloadRecovering") == true then
		return "RECOVERING"
	end
	return ""
end

-- hideFrom: the owning player, who sees their own HUD instead.
function Overhead.attach(model: Model, hideFrom: Player?)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local head = model:FindFirstChild("Head")
	if not (humanoid and head and head:IsA("BasePart")) then
		warn(`[Overhead] {model.Name} is missing a Humanoid or Head`)
		return
	end
	local old = head:FindFirstChild("Overhead")
	if old then
		old:Destroy()
	end

	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None

	local gui = Instance.new("BillboardGui")
	gui.Name = "Overhead"
	gui.Size = UDim2.fromScale(4, 1.3) -- studs
	gui.StudsOffset = Vector3.new(0, (model:GetAttribute("OverheadHeight") :: number?) or 3, 0)
	gui.Adornee = head
	gui.PlayerToHideFrom = hideFrom

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 0.45)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = TEXT
	label.Parent = gui

	local _, healthFill = bar(gui, 0.5, 0.3, HEALTH)
	local meterBack, meterFill = bar(gui, 0.85, 0.15, METER)

	local function updateHealth()
		healthFill.Size = UDim2.fromScale(math.clamp(humanoid.Health / humanoid.MaxHealth, 0, 1), 1)
	end
	local function updateState()
		label.Text = statusText(model)
		local enabled = model:GetAttribute("OverloadEnabled") == true
		meterBack.Visible = enabled
		if enabled then
			local active = model:GetAttribute("OverloadActive") == true
			local meter = (model:GetAttribute("OverloadMeter") :: number?) or 0
			meterFill.BackgroundColor3 = if active then METER_ACTIVE else METER
			meterFill.Size = UDim2.fromScale(math.clamp(meter / OverloadConfig.MaxMeter, 0, 1), 1)
		end
	end

	updateHealth()
	updateState()
	humanoid.HealthChanged:Connect(updateHealth)
	humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(updateHealth)
	model.AttributeChanged:Connect(updateState)

	gui.Parent = head
end

return Overhead
