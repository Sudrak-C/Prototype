--!strict
-- Creates the HUD ScreenGui and a full-screen canvas that is scaled so the
-- layout (designed at UiConfig.Scale.ReferenceSize) fits any screen.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local UiConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiConfig"))

local HudRoot = {}

-- Touch-only devices (phones/tablets) need corner widgets lifted.
function HudRoot.isTouchOnly(): boolean
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

function HudRoot.create(): Frame
	local gui = Instance.new("ScreenGui")
	gui.Name = "MatchHud"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local canvas = Instance.new("Frame")
	canvas.Name = "Canvas"
	canvas.BackgroundTransparency = 1
	canvas.Parent = gui

	local scale = Instance.new("UIScale")
	scale.Parent = canvas

	local function fit()
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local view = camera.ViewportSize
		local ref = UiConfig.Scale.ReferenceSize
		local s = math.clamp(math.min(view.X / ref.X, view.Y / ref.Y), UiConfig.Scale.Min, UiConfig.Scale.Max)
		scale.Scale = s
		-- Canvas is 1/s of the screen so after scaling it covers it exactly.
		canvas.Size = UDim2.fromScale(1 / s, 1 / s)
	end

	fit()
	local viewportConn: RBXScriptConnection? = nil
	local function watchCamera()
		if viewportConn then
			viewportConn:Disconnect()
		end
		local camera = workspace.CurrentCamera
		if camera then
			viewportConn = camera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
		end
		fit()
	end
	watchCamera()
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watchCamera)

	return canvas
end

return HudRoot
