--!strict
-- Runs a melee hit on the attacker's own client, from the body's current
-- position every frame, and reports each new target to the server. A target
-- inside the box or the cone (if the attack has one) counts.
-- The server validates and decides damage (server/Combat/Melee).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("CombatConfig"))
local HitShape = require(Shared:WaitForChild("HitShape"))
local HitboxVisual = require(Shared:WaitForChild("HitboxVisual"))
local Targets = require(Shared:WaitForChild("Targets"))
local Types = require(Shared:WaitForChild("CombatTypes"))
local AimInput = require(script.Parent.AimInput)
local LocalState = require(script.Parent.LocalState)

local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("HitReport") :: RemoteEvent

local ClientHitbox = {}

-- The hit goes where AimInput.frame says.
function ClientHitbox.run(
	seq: number,
	hitbox: Types.HitboxDef,
	maxTargets: number?,
	cone: Types.ConeDef?,
	aim: Types.AimState?
)
	local char, _, root = LocalState.character()
	if not (char and root) then
		return
	end
	local limit = maxTargets or 1

	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char }

	local frame = AimInput.frame(char, root, aim)

	local debugBox: Part? = nil
	local debugCone: Model? = nil
	if ReplicatedStorage:GetAttribute("HitboxDebug") == true then
		local part = HitboxVisual.make(hitbox.Size, HitShape.box(frame, hitbox))
		part.Parent = workspace
		debugBox = part
		if cone then
			local model = HitboxVisual.makeCone(cone, frame)
			model.Parent = workspace
			debugCone = model
		end
	end

	local hit: { [Model]: boolean } = {}
	local count = 0
	local startedAt = os.clock()

	local function scan()
		local found: { { model: Model, distance: number } } = {}
		local seen: { [Model]: boolean } = {}
		local function add(model: Model)
			if not hit[model] and not seen[model] and Targets.canHit(char, model) then
				seen[model] = true
				table.insert(found, {
					model = model,
					distance = (model:GetPivot().Position - root.Position).Magnitude,
				})
			end
		end

		for _, part in workspace:GetPartBoundsInBox(HitShape.box(frame, hitbox), hitbox.Size, params) do
			local model = part:FindFirstAncestorOfClass("Model")
			local humanoid = model and model:FindFirstChildOfClass("Humanoid")
			if model and humanoid and humanoid.Health > 0 then
				add(model)
			end
		end
		if cone then
			for _, target in Targets.list(char) do
				if HitShape.inCone(frame, cone, target.root.Position) then
					add(target.model)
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
			remote:FireServer(seq, target.model, frame.LookVector)
		end
	end

	scan()
	local conn: RBXScriptConnection
	conn = RunService.Heartbeat:Connect(function()
		local elapsed = os.clock() - startedAt
		if elapsed > hitbox.ActiveTime or not root.Parent then
			conn:Disconnect()
			task.delay(math.max(0, Config.Debug.HitboxShowTime - elapsed), function()
				if debugBox then
					debugBox:Destroy()
				end
				if debugCone then
					debugCone:Destroy()
				end
			end)
			return
		end
		frame = AimInput.frame(char, root, aim)
		if debugBox then
			debugBox.CFrame = HitShape.box(frame, hitbox)
		end
		if debugCone then
			debugCone:PivotTo(frame)
		end
		if count < limit then
			scan()
		end
	end)
end

return ClientHitbox
