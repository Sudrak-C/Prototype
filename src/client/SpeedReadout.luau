--!strict
-- Dev tool: your real horizontal speed on screen, measured from how far the
-- body moved. Turned on by /speed (server/SpeedDev) through the player
-- attribute "SpeedReadout".

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CombatConfig")).Debug
local LocalState = require(script.Parent.LocalState)

local SpeedReadout = {}

function SpeedReadout.init()
	local player = Players.LocalPlayer

	local gui = Instance.new("ScreenGui")
	gui.Name = "SpeedReadout"
	gui.ResetOnSpawn = false
	gui.Enabled = false
	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 1)
	label.Position = UDim2.fromScale(0.5, 0.8)
	label.Size = UDim2.fromOffset(330, 30)
	label.BackgroundColor3 = Color3.new(0, 0, 0)
	label.BackgroundTransparency = 0.4
	label.BorderSizePixel = 0
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextSize = 18
	label.Font = Enum.Font.Code
	label.Text = ""
	label.Parent = gui
	gui.Parent = player:WaitForChild("PlayerGui")

	local lastRoot: BasePart? = nil
	local lastPosition = Vector3.zero
	local distance, elapsed = 0, 0

	RunService.Heartbeat:Connect(function(dt)
		gui.Enabled = player:GetAttribute("SpeedReadout") == true and not LocalState.menuOpen
		local _, humanoid, root = LocalState.character()
		if not gui.Enabled or not (humanoid and root) then
			lastRoot = nil
			return
		end
		if root ~= lastRoot then
			lastRoot = root
			lastPosition = root.Position
			distance, elapsed = 0, 0
			return
		end
		distance += ((root.Position - lastPosition) * Vector3.new(1, 0, 1)).Magnitude
		lastPosition = root.Position
		elapsed += dt
		if elapsed >= Config.SpeedReadoutInterval then
			label.Text = string.format("%.1f studs/s  (should be %.1f)", distance / elapsed, humanoid.WalkSpeed)
			distance, elapsed = 0, 0
		end
	end)
end

return SpeedReadout
