--!strict
-- Server side of player melee. The attacker's client runs the hitbox (so it
-- follows the attacker with no lag) and reports targets. The server only
-- accepts hits for an attack window it opened itself, then checks timing,
-- target, distance and facing before handing off to Damage.apply.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.CombatConfig).Melee
local Types = require(ReplicatedStorage.Shared.CombatTypes)
local Damage = require(script.Parent.Damage)
local Status = require(script.Parent.Status)

type Window = {
	attack: Types.AttackDef,
	openedAt: number,
	hits: { [Model]: boolean },
	count: number,
}

local Melee = {}

local windows: { [Player]: { [number]: Window } } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function aliveParts(model: Model): (Humanoid?, BasePart?)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return humanoid, root
	end
	return nil, nil
end

-- Called by the server when it accepts an attack. seq comes from the client
-- and ties its hit reports to this window. With `delay`, the window opens
-- that many seconds from now (the moment the swing connects).
function Melee.open(player: Player, seq: number, attack: Types.AttackDef, delay: number?)
	local opensIn = delay or 0
	local list = windows[player]
	if not list then
		list = {}
		windows[player] = list
	end
	local window: Window = { attack = attack, openedAt = now() + opensIn, hits = {}, count = 0 }
	list[seq] = window

	task.delay(opensIn + attack.Hitbox.ActiveTime + Config.LatencyTolerance + 1, function()
		local current = windows[player]
		if current and current[seq] == window then
			current[seq] = nil
		end
	end)
end

-- Flat direction the attacker faced when it hit. Uses the client's own report,
-- because the server's copy of the body turns a moment later than the client's.
local function attackLook(reported: any, root: BasePart): Vector3
	if typeof(reported) == "Vector3" then
		local flat = reported * Vector3.new(1, 0, 1)
		if flat.Magnitude > 0.1 and flat.Magnitude < 2 then -- also refuses NaN
			return flat
		end
	end
	return root.CFrame.LookVector * Vector3.new(1, 0, 1)
end

local function onHit(player: Player, seq: any, target: any, reportedLook: any)
	if typeof(seq) ~= "number" or typeof(target) ~= "Instance" or not target:IsA("Model") then
		return
	end
	local list = windows[player]
	local window = list and list[seq]
	if not window then
		return
	end

	local attack = window.attack
	local age = now() - window.openedAt
	if age < -Config.EarlyTolerance or age > attack.Hitbox.ActiveTime + Config.LatencyTolerance then
		return
	end
	if window.hits[target] or window.count >= (attack.MaxTargets or 1) then
		return
	end

	local char = player.Character
	if not char or target == char or not target:IsDescendantOf(workspace) then
		return
	end
	local _, attackerRoot = aliveParts(char)
	local targetHumanoid, targetRoot = aliveParts(target)
	-- A stunned attacker (e.g. parried mid-swing) can't land the rest of the swing.
	if not (attackerRoot and targetHumanoid and targetRoot) or Status.isStunned(char) then
		return
	end

	-- Distance: allow for the attacker's movement during network delay.
	local offset = targetRoot.Position - attackerRoot.Position
	local dist = offset.Magnitude
	local speed = attackerRoot.AssemblyLinearVelocity.Magnitude
	local maxDist = attack.Range + Config.DistanceTolerance + speed * Config.LatencyTolerance
	if dist > maxDist then
		return
	end

	-- Facing: target must be roughly in front (ignored when very close).
	if dist > Config.FacingCheckMinDistance then
		local flat = offset * Vector3.new(1, 0, 1)
		local look = attackLook(reportedLook, attackerRoot)
		if flat.Magnitude > 0 and look.Magnitude > 0 and flat.Unit:Dot(look.Unit) < Config.MinFacingDot then
			return
		end
	end

	window.hits[target] = true
	window.count += 1

	Damage.apply({
		attacker = char,
		target = targetHumanoid,
		amount = attack.Damage,
		stun = attack.Stun,
		knockback = attack.Knockback,
		parryable = attack.Parryable ~= false,
		source = attack.Id,
	})
end

function Melee.init()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("HitReport") :: RemoteEvent
	remote.OnServerEvent:Connect(onHit)
	Players.PlayerRemoving:Connect(function(player)
		windows[player] = nil
	end)
end

return Melee
