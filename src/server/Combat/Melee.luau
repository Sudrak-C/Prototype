--!strict
-- Server side of player melee. A hit can come from two places:
--   The attacker's client runs the hit shape (so it follows the attacker with
--   no lag) and reports targets. The server only accepts reports for an attack
--   window it opened itself, and checks timing, target, distance and facing.
--   For attacks with a Cone the server also tests the shape itself, against
--   where everyone was during the last HitLatencyForgiveness seconds.
-- Either way it counts once, and goes through Damage.apply.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.CombatConfig).Melee
local HitShape = require(ReplicatedStorage.Shared.HitShape)
local Targets = require(ReplicatedStorage.Shared.Targets)
local Types = require(ReplicatedStorage.Shared.CombatTypes)
local Damage = require(script.Parent.Damage)
local HitboxDebug = require(script.Parent.HitboxDebug)
local PositionHistory = require(script.Parent.PositionHistory)
local Status = require(script.Parent.Status)

type Window = {
	attack: Types.AttackDef,
	aim: Types.AimState?,
	openedAt: number,
	hits: { [Model]: boolean },
	count: number,
	note: string, -- why it missed, for /hitboxes
	isCast: boolean, -- it's what the attacker is busy with (Cast)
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

local function land(char: Model, window: Window, target: Model, humanoid: Humanoid)
	local attack = window.attack
	window.hits[target] = true
	window.count += 1
	Damage.apply({
		attacker = char,
		target = humanoid,
		amount = attack.Damage,
		stun = attack.Stun,
		knockback = attack.Knockback,
		slow = attack.Slow,
		parryable = attack.Parryable ~= false,
		source = attack.Id,
		feedback = attack.Feedback,
	})
end

-- Tests the shape from where the attacker is right now. Returns false once the
-- attacker can't hit any more.
local function scan(char: Model, window: Window): boolean
	local attack = window.attack
	local _, root = aliveParts(char)
	local busy = Status.isBusy(char) and not window.isCast
	if not root or not char:IsDescendantOf(workspace) or Status.isStunned(char) or busy then
		window.note = "the attacker died, was stunned or became busy"
		return false
	end
	local frame = Targets.hitFrame(char, root, window.aim)
	if window.note == "" then
		window.note = Targets.describeNearest(char, frame)
	end
	local cone = attack.Cone
	if not cone then
		return false
	end

	local box = HitShape.box(frame, attack.Hitbox)
	local found: { { target: Targets.Target, distance: number } } = {}
	for _, target in Targets.hittable(char) do
		if window.hits[target.model] then
			continue
		end
		for _, position in PositionHistory.of(target.model, target.root) do
			if
				HitShape.inCone(frame, cone, position)
				or HitShape.inBox(box, attack.Hitbox.Size, position, target.root.Size / 2)
			then
				table.insert(found, {
					target = target,
					distance = (target.root.Position - root.Position).Magnitude,
				})
				break
			end
		end
	end
	table.sort(found, function(a, b)
		return a.distance < b.distance
	end)
	for _, entry in found do
		if window.count >= (attack.MaxTargets or 1) then
			break
		end
		land(char, window, entry.target.model, entry.target.humanoid)
	end
	return window.count < (attack.MaxTargets or 1)
end

-- Called by the server when it accepts an attack. seq comes from the client
-- and ties its hit reports to this window. With `delay`, the window opens
-- that many seconds from now (the moment the swing connects). With `aim` the
-- hit goes towards the aimed target.
function Melee.open(player: Player, seq: number, attack: Types.AttackDef, delay: number?, aim: Types.AimState?)
	local opensIn = delay or 0
	local list = windows[player]
	if not list then
		list = {}
		windows[player] = list
	end
	local char = player.Character
	local window: Window = {
		attack = attack,
		aim = aim,
		openedAt = now() + opensIn,
		hits = {},
		count = 0,
		note = "",
		isCast = char ~= nil and Status.isBusy(char),
	}
	list[seq] = window

	if char then
		task.delay(opensIn, function()
			local startedAt = os.clock()
			local root = char:FindFirstChild("HumanoidRootPart")
			if window.isCast and attack.Cone and root and root:IsA("BasePart") then
				-- The client doesn't run casts, so it doesn't draw them either.
				local frame = Targets.hitFrame(char, root, aim)
				HitboxDebug.show(HitShape.box(frame, attack.Hitbox), attack.Hitbox.Size)
				HitboxDebug.showCone(frame, attack.Cone)
			end
			if not scan(char, window) then
				return
			end
			local connection: RBXScriptConnection
			connection = RunService.Heartbeat:Connect(function()
				if os.clock() - startedAt > attack.Hitbox.ActiveTime or not scan(char, window) then
					connection:Disconnect()
				end
			end)
		end)
	end

	task.delay(opensIn + attack.Hitbox.ActiveTime + Config.LatencyTolerance, function()
		local current = windows[player]
		if current and current[seq] == window then
			current[seq] = nil
		end
		if window.count == 0 then
			HitboxDebug.log(`[{attack.Id}] {player.Name} hit nothing; {window.note}`)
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
	if not char or target == char or not target:IsDescendantOf(workspace) or not Targets.canHit(char, target) then
		return
	end
	local _, attackerRoot = aliveParts(char)
	local targetHumanoid, targetRoot = aliveParts(target)
	-- A stunned attacker (e.g. parried mid-swing) can't land the rest of the swing.
	if not (attackerRoot and targetHumanoid and targetRoot) or Status.isStunned(char) then
		return
	end

	-- Distance: allow for both bodies' movement during network delay.
	local dist = math.huge
	for _, position in PositionHistory.of(target, targetRoot) do
		dist = math.min(dist, (position - attackerRoot.Position).Magnitude)
	end
	local speed = attackerRoot.AssemblyLinearVelocity.Magnitude
	local maxDist = attack.Range + Config.DistanceTolerance + speed * Config.LatencyTolerance
	if dist > maxDist then
		window.note = string.format("the server refused %s: %.1f studs away, at most %.1f", target.Name, dist, maxDist)
		return
	end

	-- Facing: target must be roughly in front (ignored when close).
	if dist > Config.FacingCheckMinDistance then
		local look = attackLook(reportedLook, attackerRoot)
		if look.Magnitude > 0.01 then
			local angle = HitShape.angleTo(CFrame.lookAlong(attackerRoot.Position, look), targetRoot.Position)
			local maxAngle = if attack.Cone
				then attack.Cone.Angle / 2 + Config.FacingAngleTolerance
				else math.deg(math.acos(Config.MinFacingDot))
			if angle > maxAngle then
				window.note =
					string.format("the server refused %s: %.0f degrees off, at most %.0f", target.Name, angle, maxAngle)
				return
			end
		end
	end

	land(char, window, target, targetHumanoid)
end

function Melee.init()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("HitReport") :: RemoteEvent
	remote.OnServerEvent:Connect(onHit)
	Players.PlayerRemoving:Connect(function(player)
		windows[player] = nil
	end)
end

return Melee
