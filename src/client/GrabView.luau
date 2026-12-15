--!strict
-- Draws a grabbed character between the attacker's hands, every frame, on
-- every client (the server only knows roughly where the hands are; see
-- server/Combat/Grab). The attacker's own client also reports the spot, so
-- the server's copy of the victim, and where it lands, match.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CombatConfig")).Grab

type View = { left: Bone, right: Bone, from: CFrame, at: number }

local GrabView = {}

local FLAT = Vector3.new(1, 0, 1)

local views: { [Instance]: View } = {}
local lastReport = 0

local function rootOf(model: Instance?): BasePart?
	local root = model and model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function getView(marker: ObjectValue, attacker: Instance, root: BasePart): View?
	local view = views[marker]
	if view then
		return view
	end
	local left = attacker:FindFirstChild(marker:GetAttribute("LeftBone") :: any, true)
	local right = attacker:FindFirstChild(marker:GetAttribute("RightBone") :: any, true)
	if not (left and left:IsA("Bone") and right and right:IsA("Bone")) then
		return nil -- the server's own placement is used instead
	end
	local new: View = { left = left, right = right, from = root.CFrame, at = os.clock() }
	views[marker] = new
	return new
end

local function update()
	for _, marker in CollectionService:GetTagged("Held") do
		if not marker:IsA("ObjectValue") or not marker:IsDescendantOf(workspace) then
			continue
		end
		local attacker = marker.Value
		local attackerRoot, root = rootOf(attacker), rootOf(marker.Parent)
		if not (attacker and attackerRoot and root) then
			continue
		end
		local view = getView(marker, attacker, root)
		local look = attackerRoot.CFrame.LookVector * FLAT
		if not view or look.Magnitude < 0.01 then
			continue
		end
		look = look.Unit

		local left = view.left.TransformedWorldCFrame.Position
		local right = view.right.TransformedWorldCFrame.Position
		local gap = (left - right).Magnitude
		local maxGap = math.max(marker:GetAttribute("MaxHandGap") :: number, 0.1)
		-- Grows with the extra gap, so the victim doesn't jump.
		local nudge = math.clamp((gap - maxGap) / maxGap, 0, 1) * (marker:GetAttribute("NudgeToChest") :: number)

		local point = (left + right) / 2
			- look * nudge
			+ attackerRoot.CFrame:VectorToWorldSpace(marker:GetAttribute("Offset") :: Vector3)
		local ahead = (point - attackerRoot.Position):Dot(look)
		point += look * math.max(0, (marker:GetAttribute("MinForward") :: number) - ahead)
		local pullIn = math.max(marker:GetAttribute("PullInTime") :: number, 0.001)
		local pulled = math.clamp((os.clock() - view.at) / pullIn, 0, 1)
		root.CFrame = view.from:Lerp(CFrame.lookAlong(point, -look), pulled)

		if attacker == Players.LocalPlayer.Character and os.clock() - lastReport >= Config.ReportInterval then
			lastReport = os.clock()
			local remote = ReplicatedStorage.Remotes.GrabHold :: RemoteEvent
			remote:FireServer(attackerRoot.CFrame:PointToObjectSpace(point))
		end
	end
end

function GrabView.init()
	ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("GrabHold")
	CollectionService:GetInstanceRemovedSignal("Held"):Connect(function(marker)
		views[marker] = nil
	end)
	-- Before the camera, so a held player's own view follows smoothly.
	RunService:BindToRenderStep("GrabView", Enum.RenderPriority.Camera.Value - 1, update)
end

return GrabView
