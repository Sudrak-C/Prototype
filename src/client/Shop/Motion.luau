--!strict
-- Small animations shared by the shop and the armory: fading a whole group in,
-- sliding things into place, the press and release of buttons and the punch of
-- an item put in a slot. Timings are in ShopUiConfig.Motion.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Ui = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ShopUiConfig"))

local M = Ui.Motion

local Motion = {}

local OUT = Enum.EasingDirection.Out
local PRESS = "Press" -- the UIScale pressable() adds

function Motion.tween(
	object: Instance,
	seconds: number,
	style: Enum.EasingStyle,
	direction: Enum.EasingDirection,
	goal: { [string]: any },
	delay: number?
): Tween
	local tween = TweenService:Create(object, TweenInfo.new(seconds, style, direction, 0, false, delay or 0), goal)
	tween:Play()
	return tween
end

-- What fades, by class. Of the ViewportFrames only a gun's picture (client/Gun/Picture):
-- the preview fades its own.
local function fadedProperties(object: Instance): { string }?
	if object:IsA("ViewportFrame") then
		return if object.Name == "GunPicture" then { "ImageTransparency" } else nil
	elseif object:IsA("TextLabel") or object:IsA("TextButton") or object:IsA("TextBox") then
		return { "BackgroundTransparency", "TextTransparency" }
	elseif object:IsA("ImageLabel") or object:IsA("ImageButton") then
		return { "BackgroundTransparency", "ImageTransparency" }
	elseif object:IsA("ScrollingFrame") then
		return { "BackgroundTransparency", "ScrollBarImageTransparency" }
	elseif object:IsA("GuiObject") then
		return { "BackgroundTransparency" }
	end
	return nil
end

-- How opaque each object is meant to be, read the first time it's faded, so a
-- fade that starts while another is running still ends where it should. An
-- object whose transparency is changed on purpose later must not be faded.
local resting: { [Instance]: { [string]: number } } = setmetatable({}, { __mode = "k" }) :: any

-- Fades `root` and everything in it in from invisible.
function Motion.fadeIn(root: Instance, seconds: number, delay: number?)
	local objects = root:GetDescendants()
	table.insert(objects, root)
	local info = TweenInfo.new(seconds, Enum.EasingStyle.Quad, OUT, 0, false, delay or 0)
	for _, object in objects do
		local properties = fadedProperties(object)
		if not properties then
			continue
		end
		local base = resting[object]
		if not base then
			local values = {}
			for _, property in properties do
				values[property] = (object :: any)[property]
			end
			base = values
			resting[object] = values
		end
		local goal = {}
		for property, value in base do
			if value < 1 then
				(object :: any)[property] = 1
				goal[property] = value
			end
		end
		if next(goal) then
			TweenService:Create(object, info, goal):Play()
		end
	end
end

-- Moves `object` by `offset` pixels and slides it back to `target` (its
-- current position if not given).
function Motion.slideIn(
	object: GuiObject,
	offset: Vector2,
	seconds: number,
	style: Enum.EasingStyle,
	delay: number?,
	target: UDim2?
): Tween
	local goal = target or object.Position
	object.Position = goal + UDim2.fromOffset(offset.X, offset.Y)
	return Motion.tween(object, seconds, style, OUT, { Position = goal }, delay)
end

local function scaleOf(object: GuiObject): UIScale
	local scale = object:FindFirstChild(PRESS)
	if scale and scale:IsA("UIScale") then
		return scale
	end
	local new = Instance.new("UIScale")
	new.Name = PRESS
	new.Parent = object
	return new
end

-- Shrinks a little while held down and springs back when let go. Scales around
-- the AnchorPoint, so give it AnchorPoint (0.5, 0.5).
function Motion.pressable(button: GuiButton)
	local scale = scaleOf(button)
	local held = false
	local function release()
		if held then
			held = false
			Motion.tween(scale, M.ReleaseTime, Enum.EasingStyle.Back, OUT, { Scale = 1 })
		end
	end
	button.InputBegan:Connect(function(input)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
			held = true
			Motion.tween(scale, M.PressTime, Enum.EasingStyle.Quad, OUT, { Scale = M.PressScale })
		end
	end)
	button.InputEnded:Connect(function(input)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
			release()
		end
	end)
	button.MouseLeave:Connect(release)
end

-- Pops `object` to `from` times its size and settles it back. Shares the
-- pressable() scale, so it works on buttons too.
function Motion.punch(object: GuiObject, from: number, seconds: number)
	local scale = scaleOf(object)
	scale.Scale = from
	Motion.tween(scale, seconds, Enum.EasingStyle.Quad, OUT, { Scale = 1 })
end

-- Rocks `object` from side to side, `steps` times, smaller each time.
function Motion.shake(object: GuiObject, degrees: number, seconds: number, steps: number)
	task.spawn(function()
		local step = seconds / math.max(steps, 1)
		for i = 1, steps do
			if not object.Parent then
				return
			end
			local side = if i % 2 == 1 then 1 else -1
			local angle = degrees * side * (1 - (i - 1) / steps)
			Motion.tween(object, step, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, { Rotation = angle })
			task.wait(step)
		end
		if object.Parent then
			Motion.tween(object, step, Enum.EasingStyle.Sine, OUT, { Rotation = 0 })
		end
	end)
end

return Motion
