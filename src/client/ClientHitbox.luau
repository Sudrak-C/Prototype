--!strict
-- Runs a melee hitbox on the attacker's own client, following the
-- HumanoidRootPart every frame, and reports each new target to the server.
-- The server validates and decides damage (server/Combat/Melee).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("CombatConfig"))
local HitboxVisual = require(Shared:WaitForChild("HitboxVisual"))
local Types = require(Shared:WaitForChild("CombatTypes"))
local LocalState = require(script.Parent.LocalState)

local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("HitReport") :: RemoteEvent

local ClientHitbox = {}

function ClientHitbox.run(seq: number, hitbox: Types.HitboxDef, maxTargets: number?)
	local char, _, root = LocalState.character()
	if not (char and root) then
		return
	end
	local limit = maxTargets or 1

	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char }

	local function boxCFrame(): CFrame
		return root.CFrame * CFrame.new(0, hitbox.Height or 0, -hitbox.Offset)
	end

	local debugPart: Part? = nil
	if ReplicatedStorage:GetAttribute("HitboxDebug") == true then
		local part = HitboxVisual.make(hitbox.Size, boxCFrame())
		part.Parent = workspace
		debugPart = part
	end

	local hit: { [Model]: boolean } = {}
	local count = 0
	local startedAt = os.clock()

	local function scan()
		local found: { { model: Model, distance: number } } = {}
		local seen: { [Model]: boolean } = {}
		for _, part in workspace:GetPartBoundsInBox(boxCFrame(), hitbox.Size, params) do
			local model = part:FindFirstAncestorOfClass("Model")
			if model and not hit[model] and not seen[model] then
				seen[model] = true
				local humanoid = model:FindFirstChildOfClass("Humanoid")
				if humanoid and humanoid.Health > 0 then
					table.insert(found, {
						model = model,
						distance = (model:GetPivot().Position - root.Position).Magnitude,
					})
				end
			end
		end
		-- Closest first, in case there are more than `limit`.
		table.sort(found, function(a, b)
			return a.distance < b.distance
		end)
		for _, target in found do
			if count >= limit then
				return
			end
			hit[target.model] = true
			count += 1
			remote:FireServer(seq, target.model, root.CFrame.LookVector)
		end
	end

	scan()
	local conn: RBXScriptConnection
	conn = RunService.Heartbeat:Connect(function()
		local elapsed = os.clock() - startedAt
		if elapsed > hitbox.ActiveTime or not root.Parent then
			conn:Disconnect()
			if debugPart then
				local part = debugPart
				task.delay(math.max(0, Config.Debug.HitboxShowTime - elapsed), function()
					part:Destroy()
				end)
			end
			return
		end
		if debugPart then
			debugPart.CFrame = boxCFrame()
		end
		if count < limit then
			scan()
		end
	end)
end

return ClientHitbox
