--!strict
-- Simple flat health bar above a humanoid's head. Built on the server so it
-- replicates to everyone.

local HealthBar = {}

local BACK_COLOR = Color3.fromRGB(40, 40, 40)
local FILL_COLOR = Color3.fromRGB(80, 200, 90)

function HealthBar.attach(humanoid: Humanoid, head: BasePart)
	-- Hide Roblox's default overhead bar/name so only ours shows.
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None

	local gui = Instance.new("BillboardGui")
	gui.Name = "HealthBar"
	gui.Size = UDim2.fromScale(4, 0.4) -- studs
	gui.StudsOffset = Vector3.new(0, 2.5, 0)
	gui.Adornee = head

	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = BACK_COLOR
	back.BorderSizePixel = 0
	back.Parent = gui

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BackgroundColor3 = FILL_COLOR
	fill.BorderSizePixel = 0
	fill.Parent = back

	local function update()
		local ratio = math.clamp(humanoid.Health / humanoid.MaxHealth, 0, 1)
		fill.Size = UDim2.fromScale(ratio, 1)
	end
	update()
	humanoid.HealthChanged:Connect(update)

	gui.Parent = head
end

return HealthBar
