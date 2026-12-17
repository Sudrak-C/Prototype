--!strict
-- /bubbletest: blows the tutorial's glass bubbles at one place, over and over, only on
-- this client. server/VfxDev sends where, how big and whether they're pushed back like
-- the attacks' bubbles, or nothing to stop. Numbers are in shared/VfxConfig.BubbleTest.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local VFX = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("VfxConfig"))
local DistortionBubble = require(script.Parent.DistortionBubble)

local BubbleTest = {}

local Settings = VFX.BubbleTest
local run = 0 -- of the last test; older ones stop by themselves

local function changed(at: Vector3?, size: number, pushed: boolean)
	run += 1
	if not at then
		return
	end
	local mine = run
	local look: DistortionBubble.Look = if pushed then VFX.Glass else Settings.Look
	task.spawn(function()
		while run == mine do
			DistortionBubble.create(at, size, Settings.Time, Settings.StartTransparency, look)
			task.wait(Settings.Interval)
		end
	end)
end

function BubbleTest.init()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Effects") :: RemoteEvent
	remote.OnClientEvent:Connect(function(action: string, _id: number, ...: any)
		if action == "BubbleTest" then
			changed(...)
		end
	end)
end

return BubbleTest
