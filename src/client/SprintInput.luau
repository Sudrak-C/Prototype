--!strict
-- Hold Shift to sprint; on phones a "Sprint" button toggles it.
-- Tells the server what we want, which owns the stamina and everyone's real speed. The
-- Survivor doesn't wait for it: client/SurvivorMovement asks wants() every frame.
-- Aiming and firing keep a sprint back with hold(), only for as long as they last.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local SprintInput = {
	-- Set by SurvivorMovement: the key was just pressed.
	onPress = nil :: (() -> ())?,
}

local ACTION = "Sprint"
local KEYS = { Enum.KeyCode.LeftShift, Enum.KeyCode.RightShift, Enum.KeyCode.ButtonL3 }

local remote: RemoteEvent
local keyHeld = false
local touchOn = false
local onHold = false
local sent = false
local pressCount = 0

-- Whether the key is down (or the button on), whatever else is going on.
function SprintInput.isDown(): boolean
	return keyHeld or touchOn
end

-- ...and nothing keeps the sprint back.
function SprintInput.wants(): boolean
	return SprintInput.isDown() and not onHold
end

-- Another number after every press.
function SprintInput.presses(): number
	return pressCount
end

local function push()
	local want = SprintInput.wants()
	if want ~= sent then
		sent = want
		remote:FireServer(want)
	end
end

-- While this is on there's no sprinting. A key still held works again the moment it's off.
function SprintInput.hold(on: boolean)
	if on ~= onHold then
		onHold = on
		push()
	end
end

local function set(key: boolean, touch: boolean)
	local wasDown = SprintInput.isDown()
	keyHeld, touchOn = key, touch
	push()
	if not wasDown and SprintInput.isDown() then
		pressCount += 1
		if SprintInput.onPress then
			SprintInput.onPress()
		end
	end
end

local function isKeyDown(): boolean
	return UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
		or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
		or UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonL3)
end

function SprintInput.init()
	remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SprintRequest") :: RemoteEvent

	ContextActionService:BindAction(ACTION, function(_, state, input)
		if input.UserInputType == Enum.UserInputType.Touch then
			if state == Enum.UserInputState.Begin then
				set(keyHeld, not touchOn)
				ContextActionService:SetTitle(ACTION, if touchOn then "Sprint ON" else "Sprint")
			end
		else
			set(state == Enum.UserInputState.Begin, touchOn)
		end
		return Enum.ContextActionResult.Sink
	end, true, table.unpack(KEYS))
	ContextActionService:SetTitle(ACTION, "Sprint")

	Players.LocalPlayer.CharacterAdded:Connect(function()
		ContextActionService:SetTitle(ACTION, "Sprint")
		set(isKeyDown(), false) -- (a key that's still held goes on working)
	end)
end

return SprintInput
