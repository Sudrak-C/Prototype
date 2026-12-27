--!strict
-- Keeps the arm with an item in it out in front while a Survivor moves, for everyone
-- who sees them. The movement clips swing both arms, so the right shoulder is turned
-- after the animations each frame. SurvivorMovementConfig.HoldArm.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("SurvivorMovementConfig")).HoldArm
local MoveRules = require(Shared:WaitForChild("MoveRules"))

local HoldArm = {}

local POSE = CFrame.Angles(0, 0, math.rad(Config.Angle))

local blends: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any -- 1 = all the way up

local function update(dt: number)
	for _, player in Players:GetPlayers() do
		local char = player.Character
		if not char or not MoveRules.isSurvivorBody(char) then
			continue
		end
		-- Not in a crawl: the arms carry them then.
		local crawling = char:GetAttribute(MoveRules.ATTRIBUTE) == "Crawl"
		local goal = if not crawling and char:FindFirstChild("HeldItem") then 1 else 0 -- server/Round/Items
		local blend = blends[char] or 0
		local step = dt / math.max(Config.BlendSeconds, 0.001)
		blend = if blend < goal then math.min(blend + step, goal) else math.max(blend - step, goal)
		blends[char] = blend
		if blend == 0 then
			continue
		end
		local torso = char:FindFirstChild("Torso")
		local shoulder = torso and torso:FindFirstChild("Right Shoulder")
		-- A Motor6D, or an AnimationConstraint on newer avatars.
		if shoulder and (shoulder:IsA("Motor6D") or shoulder:IsA("AnimationConstraint")) then
			local joint = shoulder :: any
			joint.Transform = (joint.Transform :: CFrame):Lerp(POSE, blend)
		end
	end
end

function HoldArm.init()
	RunService.PreSimulation:Connect(update) -- after the animations have been applied
end

return HoldArm
