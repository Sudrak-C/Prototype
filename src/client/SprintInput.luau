--!strict
-- Hold Shift to sprint; on phones a "Sprint" button toggles it.
-- Only tells the server what we want; the server owns stamina and speed.
-- The guns stop a sprint with pause().

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local SprintInput = {
	pressedAt = -math.huge, -- os.clock() of the last time they asked to sprint
}

local ACTION = "Sprint"

local remote: RemoteEvent
local keyHeld = false
local touchOn = false
local sent = false
local pausedUntil = 0

local function push()
	local want = (keyHeld or touchOn) and os.clock() >= pausedUntil
	if want ~= sent then
		sent = want
		remote:FireServer(want)
	end
end

-- No sprinting for this long. A key still held then works again.
function SprintInput.pause(seconds: number)
	pausedUntil = math.max(pausedUntil, os.clock() + seconds)
	push()
end

function SprintInput.isPaused(): boolean
	return os.clock() < pausedUntil
end

function SprintInput.init()
	remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SprintRequest") :: RemoteEvent

	ContextActionService:BindAction(ACTION, function(_, state, input)
		if input.UserInputType == Enum.UserInputType.Touch then
			if state == Enum.UserInputState.Begin then
				touchOn = not touchOn
				ContextActionService:SetTitle(ACTION, if touchOn then "Sprint ON" else "Sprint")
			end
		else
			keyHeld = state == Enum.UserInputState.Begin
		end
		if state == Enum.UserInputState.Begin and (keyHeld or touchOn) then
			SprintInput.pressedAt = os.clock()
		end
		push()
		return Enum.ContextActionResult.Sink
	end, true, Enum.KeyCode.LeftShift, Enum.KeyCode.RightShift, Enum.KeyCode.ButtonL3)
	ContextActionService:SetTitle(ACTION, "Sprint")

	Players.LocalPlayer.CharacterAdded:Connect(function()
		keyHeld = false
		touchOn = false
		ContextActionService:SetTitle(ACTION, "Sprint")
		push()
	end)
	RunService.Heartbeat:Connect(push) -- for when a pause is over
end

return SprintInput
