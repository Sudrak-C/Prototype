--!strict
-- Creates the HUD ScreenGui and a full-screen canvas that is scaled so the
-- layout (designed at UiConfig.Scale.ReferenceSize) fits any screen. makeCanvas()
-- does the same for another gui (the round's results).
-- The GUI ignores Roblox's top inset so the timer can sit at the very top;
-- topStack() keeps it clear of Roblox's buttons.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local UiConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiConfig"))

local HudRoot = {}

local currentScale = 1
local onRescale: { () -> () } = {}

-- Touch-only devices (phones/tablets) need corner widgets lifted.
function HudRoot.isTouchOnly(): boolean
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

local function viewportSize(): Vector2
	local camera = workspace.CurrentCamera
	return if camera then camera.ViewportSize else UiConfig.Scale.ReferenceSize
end

-- `onFit` is told the scale now and whenever the screen changes.
function HudRoot.makeCanvas(name: string, displayOrder: number, onFit: ((scale: number) -> ())?): Frame
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = displayOrder
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local canvas = Instance.new("Frame")
	canvas.Name = "Canvas"
	canvas.BackgroundTransparency = 1
	canvas.Parent = gui

	local scale = Instance.new("UIScale")
	scale.Parent = canvas

	local function fit()
		local view = viewportSize()
		local ref = UiConfig.Scale.ReferenceSize
		local fitted = math.clamp(math.min(view.X / ref.X, view.Y / ref.Y), UiConfig.Scale.Min, UiConfig.Scale.Max)
		scale.Scale = fitted
		-- Canvas is 1/s of the screen so after scaling it covers it exactly.
		canvas.Size = UDim2.fromScale(1 / fitted, 1 / fitted)
		if onFit then
			onFit(fitted)
		end
	end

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

function HudRoot.create(): Frame
	return HudRoot.makeCanvas("MatchHud", 0, function(scale)
		currentScale = scale
		for _, fn in onRescale do
			fn()
		end
	end)
end

-- Top-centre container at the very top of the screen. If an element of
-- `clearWidth` (layout px, centred) would overlap Roblox's top-left buttons,
-- the container moves down below them.
function HudRoot.topStack(canvas: Frame, size: Vector2, clearWidth: number): Frame
	local holder = Instance.new("Frame")
	holder.Name = "TopStack"
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0)
	holder.Size = UDim2.fromOffset(size.X, size.Y)
	holder.Parent = canvas

	local function place()
		local inset = GuiService.TopbarInset -- free topbar area, right of Roblox's buttons
		local left = viewportSize().X / 2 - clearWidth * currentScale / 2
		local y = UiConfig.Top.Margin
		if left < inset.Min.X + UiConfig.Top.Clearance then
			y = inset.Max.Y + UiConfig.Top.Clearance
		end
		holder.Position = UDim2.new(0.5, 0, 0, y / currentScale) -- screen px -> layout px
	end

	place()
	table.insert(onRescale, place)
	GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(place)
	return holder
end

return HudRoot
