--!strict
-- Hold Shift to sprint; on phones a "Sprint" button toggles it.
-- Only tells the server what we want; the server owns stamina and speed.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SprintInput = {}

local ACTION = "Sprint"

function SprintInput.init()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SprintRequest") :: RemoteEvent

	local keyHeld = false
	local touchOn = false
	local sent = false

	local function push()
		local want = keyHeld or touchOn
		if want ~= sent then
			sent = want
			remote:FireServer(want)
		end
	end

	ContextActionService:BindAction(ACTION, function(_, state, input)
		if input.UserInputType == Enum.UserInputType.Touch then
			if state == Enum.UserInputState.Begin then
				touchOn = not touchOn
				ContextActionService:SetTitle(ACTION, if touchOn then "Sprint ON" else "Sprint")
			end
		else
			keyHeld = state == Enum.UserInputState.Begin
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
end

return SprintInput
